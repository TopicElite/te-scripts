-- Selling at a merchant. The client only names the merchant and the pieces it wants to sell; prices, the list,
-- possession, rights, opening hours and distance are decided here.
--
-- A sale has two steps so the progress bar is the server's, not the browser's:
--   te_sellshop:prepare  checks everything, locks the player and hands out a ticket with the duration
--   te_sellshop:sell     with the ticket after the bar ran through: checks again, then books
-- Booking is all or nothing: the pieces are taken lot by lot; when one fails, everything taken goes back and nothing
-- is paid. The money is paid after the pieces are gone; when that fails the pieces go back, and whatever cannot go
-- back is owed through te_sellshop_pending.
-- Every callback answers the same shape: { ok = true, … } or { ok = false, code = "<reason>", … }.

local RESOURCE = GetCurrentResourceName()
local bridge = exports.te_bridge

local tickets = {}        -- [src] = { token, merchant, basket, shown, started, duration }
local cooldownUntil = {}  -- [src] = GetGameTimer() value
local volumes = {}        -- [merchant .. "|" .. item] = { volume, at } for dynamic prices
local catalog = nil       -- item catalogue of the inventory (getItems), nil = unknown
local tokenCounter = 0

local INVENTORY_RESOURCES = { ox_inventory = true, ["qb-inventory"] = true, ["qs-inventory"] = true,
    ["ps-inventory"] = true, ["lj-inventory"] = true, te_bridge = true }

-- ---- helpers ----

local function now() return GetGameTimer() end

local function fail(code, extra)
    local answer = { ok = false, code = code }
    for k, v in pairs(extra or {}) do answer[k] = v end
    return answer
end

local function call(fn, ...)
    local args = table.pack(...)
    local ok, a, b = pcall(function() return bridge[fn](bridge, table.unpack(args, 1, args.n)) end)
    if not ok then return nil end
    return a, b
end

local function log(event, level, src, data, test)
    pcall(function()
        bridge:log(event, level, src, data, { category = Config.logCategory, test = test or nil })
    end)
end

local function suspicious(src, merchant, reason, detail)
    log("Suspicious", "warn", src, {
        message = ("suspicious sale attempt: %s"):format(reason),
        merchant = merchant and merchant.id or nil,
        merchantLabel = merchant and merchant.label or nil,
        reason = reason,
        detail = detail,
    })
end

local function refreshCatalog()
    local items = call("getItems")
    catalog = type(items) == "table" and items or nil
end

local function itemLabel(item, entry)
    if entry.label then return entry.label end
    local known = catalog and catalog[item]
    return (known and known.label) or call("getItemLabel", item) or item
end

local function itemImage(item)
    if Config.imageSource == "url" then return Config.imageUrl:format(item) end
    local known = catalog and catalog[item]
    return known and known.image or nil
end

local function itemKnown(item)
    if not catalog then return true end   -- the inventory cannot list items: the merchant list is all we have
    return catalog[item] ~= nil
end

local function distanceOk(src, merchant)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pos = GetEntityCoords(ped)
    if pos.x == 0 and pos.y == 0 and pos.z == 0 then return false end
    local c = merchant.coords
    local dx, dy, dz = pos.x - c.x, pos.y - c.y, pos.z - c.z
    return math.sqrt(dx * dx + dy * dy + dz * dz) <= Config.serverDistance
end

-- The game clock lives on the clients. With a weather script te_bridge knows the in-game minute; without one the
-- minute the client reports is used (it only decides opening hours, never money).
local function gameMinute(merchant, reported)
    local weather = call("getWeather", merchant.coords.x, merchant.coords.y)
    local minute = type(weather) == "table" and tonumber(weather.minute) or nil
    if minute then return minute end
    reported = tonumber(reported)
    if reported and reported >= 0 and reported < 1440 then return math.floor(reported) end
    return nil
end

local function dynamicVolume(merchantId, item)
    local entry = volumes[merchantId .. "|" .. item]
    if not entry then return 0 end
    local minutes = (now() - entry.at) / 60000
    return SellshopRules.decay(entry.volume, minutes, Config.dynamic.halfLife)
end

local function addVolume(merchantId, item, pieces)
    if not Config.dynamic.enabled then return end
    volumes[merchantId .. "|" .. item] = { volume = dynamicVolume(merchantId, item) + pieces, at = now() }
end

--- Unit price of an item at a merchant right now, 0 = not bought.
local function unitPrice(merchant, entry, src)
    local price = entry.price
    if Config.priceSource then
        local fromSource = call("getItemPrice", entry.item,
            { resource = RESOURCE, merchant = merchant.id, account = merchant.account, source = src })
        if tonumber(fromSource) and fromSource > 0 then price = fromSource end
    end
    if not price or price <= 0 then return 0 end
    local factor = SellshopRules.dynamicFactor(dynamicVolume(merchant.id, entry.item), Config.dynamic)
    return SellshopRules.money(price * factor)
end

local function lotsOf(src, item, slots)
    local count = slots == nil and (tonumber(call("getItemCount", src, item)) or 0) or nil
    return SellshopRules.lots(item, slots, count, Config.metadata.mode, Config.metadata.ignore)
end

local function inventorySlots(src)
    local slots = call("getInventory", src)
    if type(slots) ~= "table" then return nil end
    -- ESX without a slot inventory lists items without slots: they cannot be taken one by one
    for _, slot in ipairs(slots) do
        if slot.slot == nil then return nil end
    end
    return slots
end

--- Rights, opening hours and distance; nil when everything is fine, else the code.
local function gate(src, merchant, reportedMinute)
    if not merchant or not merchant.enabled then return "unknown_merchant" end
    if not call("getCharacterId", src) then return "no_character" end
    if not distanceOk(src, merchant) then return "too_far" end
    if not SellshopRules.jobAllowed(merchant.jobs, call("getJob", src), call("getGang", src)) then return "not_allowed" end
    if not SellshopRules.isOpen(merchant.hours, gameMinute(merchant, reportedMinute)) then return "closed" end
    return nil
end

--- The window's content: every item with a price, what the player owns of it and how much the limits leave.
local function offer(src, merchant)
    local characterId = call("getCharacterId", src)
    local slots = inventorySlots(src)
    local items = {}
    for _, entry in ipairs(merchant.items) do
        local price = itemKnown(entry.item) and unitPrice(merchant, entry, src) or 0
        if price > 0 then
            local owned = SellshopRules.owned(lotsOf(src, entry.item, slots))
            local left = SellshopStore.left(characterId, merchant.id, entry.item, entry.limit)
            items[#items + 1] = {
                item = entry.item, label = itemLabel(entry.item, entry), image = itemImage(entry.item),
                price = price, owned = owned, left = left,
                onlyWithMetadata = owned == 0 and Config.metadata.mode == "plain"
                    and SellshopRules.ownedAny(slots, entry.item) or nil,
            }
        end
    end
    if #items == 0 then return nil end
    return {
        id = merchant.id, label = merchant.label, account = merchant.account, items = items,
        left = SellshopStore.left(characterId, merchant.id, nil, merchant.limit),
    }
end

--- Builds the plan of a sale from the current inventory. Returns plan or nil + code (+ detail for the log).
local function planSale(src, merchant, basket, shown)
    local characterId = call("getCharacterId", src)
    local entries = {}
    for _, entry in ipairs(merchant.items) do entries[entry.item] = entry end
    local slots = inventorySlots(src)
    local lines = {}
    for item, wanted in pairs(basket) do
        local entry = entries[item]
        if not entry or not itemKnown(item) then return nil, "unknown_item", item end
        local price = unitPrice(merchant, entry, src)
        if price <= 0 then return nil, "not_bought", item end
        if Config.abortOnPriceChange and SellshopRules.priceChanged(shown, item, price) then
            return nil, "price_changed", item
        end
        lines[#lines + 1] = {
            item = item, wanted = wanted, unitPrice = price, lots = lotsOf(src, item, slots),
            itemLeft = SellshopStore.left(characterId, merchant.id, item, entry.limit), entry = entry,
        }
    end
    -- a fixed order, so the merchant limit is spent the same way every time
    table.sort(lines, function(a, b) return a.item < b.item end)
    local plan = SellshopRules.plan(lines, SellshopStore.left(characterId, merchant.id, nil, merchant.limit))
    if plan.count == 0 then
        local owned = 0
        for _, line in ipairs(lines) do owned = owned + SellshopRules.owned(line.lots) end
        return nil, owned == 0 and "nothing_owned" or "limit_reached"
    end
    for _, line in ipairs(plan.lines) do
        for _, source in ipairs(lines) do
            if source.item == line.item then line.entry = source.entry end
        end
    end
    return plan
end

local function giveBack(src, taken)
    local lost = 0
    for _, t in ipairs(taken) do
        local ok = call("addItem", src, t.item, t.count, t.metadata)
        if not ok then lost = lost + t.value end
    end
    return lost
end

--- Takes every planned lot; on the first failure everything goes back. Returns true, or false + money owed for
--- pieces that could not be given back.
local function takeAll(src, plan)
    local taken = {}
    for _, line in ipairs(plan.lines) do
        for _, take in ipairs(line.takes) do
            local ok = call("removeItem", src, line.item, take.count, take.metadata, take.slot)
            if not ok then return false, giveBack(src, taken) end
            taken[#taken + 1] = { item = line.item, count = take.count, metadata = take.metadata,
                value = SellshopRules.money(line.unitPrice * take.factor) * take.count }
        end
    end
    return true, 0, taken
end

local function pay(src, account, amount, reason)
    if amount <= 0 then return true end
    local ok = call("addMoney", src, account, amount, reason)
    return ok == true
end

local function owe(src, account, amount, reason)
    if amount <= 0 then return end
    local characterId = call("getCharacterId", src)
    if characterId and SellshopStore.owe(characterId, account, amount, reason) then return end
    log("PayoutLost", "error", src, {
        message = ("could not store a debt of %d (%s): pay it by hand"):format(amount, account),
        amount = amount, account = account, reason = reason, character = characterId,
    })
end

local function release(src)
    tickets[src] = nil
    cooldownUntil[src] = now() + Config.cooldown
end

-- ---- callbacks ----

TE.callback.register("te_sellshop:merchants", function()
    local list = {}
    for _, merchant in ipairs(SellshopSource.all()) do
        if merchant.enabled then list[#list + 1] = SellshopRules.publicMerchant(merchant) end
    end
    return { ok = true, merchants = list, revision = SellshopSource.revision() }
end)

TE.callback.register("te_sellshop:open", function(src, merchantId, minute)
    local merchant = type(merchantId) == "string" and SellshopSource.get(merchantId) or nil
    local code = gate(src, merchant, minute)
    if code then
        if code == "too_far" then suspicious(src, merchant, "open_too_far") end
        return fail(code)
    end
    local shop = offer(src, merchant)
    if not shop then return fail("nothing_bought") end
    return { ok = true, shop = shop }
end)

TE.callback.register("te_sellshop:prepare", function(src, merchantId, rawBasket, shown, minute)
    if tickets[src] then
        if now() - tickets[src].started < tickets[src].duration + 30000 then return fail("busy") end
        tickets[src] = nil   -- a ticket nobody finished (client crashed mid-bar)
    end
    if (cooldownUntil[src] or 0) > now() then return fail("cooldown") end
    local merchant = type(merchantId) == "string" and SellshopSource.get(merchantId) or nil
    local code = gate(src, merchant, minute)
    if code then
        if code == "too_far" then suspicious(src, merchant, "sell_too_far") end
        return fail(code)
    end
    local basket, why = SellshopRules.cleanBasket(rawBasket, Config.maxLines, Config.maxPerLine)
    if not basket then
        if why ~= "empty" then suspicious(src, merchant, "basket_" .. why) end
        return fail(why == "empty" and "empty" or "invalid")
    end
    local plan, planCode, detail = planSale(src, merchant, basket, shown)
    if not plan then
        if planCode == "unknown_item" then suspicious(src, merchant, "unknown_item", detail) end
        return fail(planCode, { shop = planCode == "price_changed" and offer(src, merchant) or nil })
    end
    tokenCounter = tokenCounter + 1
    local token = ("%d-%d-%d"):format(src, tokenCounter, math.random(100000, 999999))
    tickets[src] = { token = token, merchant = merchant.id, basket = basket, shown = shown, started = now(),
        duration = Config.sellDuration, minute = minute }
    return { ok = true, token = token, duration = Config.sellDuration, count = plan.count, total = plan.total }
end)

TE.callback.register("te_sellshop:cancel", function(src, token)
    local ticket = tickets[src]
    if ticket and ticket.token == token and not ticket.used then tickets[src] = nil end
    return { ok = true }
end)

TE.callback.register("te_sellshop:sell", function(src, token)
    local ticket = tickets[src]
    if not ticket or ticket.token ~= token then return fail("no_ticket") end
    -- the calls below may wait; the ticket stays so nothing else starts, but it sells once
    if ticket.used then return fail("busy") end
    ticket.used = true
    -- a little slack for the trip of the answer; a bar that "ends" much earlier was skipped
    if now() - ticket.started < ticket.duration - 300 then
        tickets[src] = nil
        suspicious(src, SellshopSource.get(ticket.merchant), "too_fast")
        return fail("too_fast")
    end
    local merchant = SellshopSource.get(ticket.merchant)
    local code = gate(src, merchant, ticket.minute)
    if code then
        release(src)
        return fail(code)
    end
    local plan, planCode = planSale(src, merchant, ticket.basket, ticket.shown)
    if not plan then
        release(src)
        return fail(planCode, { shop = offer(src, merchant) })
    end

    local taken, owed, takenList = takeAll(src, plan)
    if not taken then
        owe(src, merchant.account, owed, "refund")
        release(src)
        log("SaleFailed", "warn", src, { message = "an item could not be taken, the sale was undone",
            merchant = merchant.id, owed = owed })
        return fail("remove_failed", { shop = offer(src, merchant) })
    end

    local reason = ("%s: %s"):format(RESOURCE, merchant.label)
    if not pay(src, merchant.account, plan.total, reason) then
        -- the money did not arrive: the goods go back, what cannot go back is owed
        local lost = giveBack(src, takenList)
        owe(src, merchant.account, lost, "payout")
        release(src)
        log("SaleFailed", "warn", src, { message = "the payout failed, the items were returned",
            merchant = merchant.id, total = plan.total, owed = lost })
        return fail("payout_failed", { shop = offer(src, merchant) })
    end

    local characterId = call("getCharacterId", src)
    for _, line in ipairs(plan.lines) do
        SellshopStore.count(characterId, merchant.id, line.item, line.entry and line.entry.limit, line.count)
        addVolume(merchant.id, line.item, line.count)
    end
    SellshopStore.count(characterId, merchant.id, nil, merchant.limit, plan.count)
    SellshopStore.recordSale(characterId, merchant.id, merchant.account, plan)

    local items = {}
    for _, line in ipairs(plan.lines) do
        items[#items + 1] = { item = line.item, count = line.count, total = line.total }
    end
    log("Sale", "info", src, {
        merchant = merchant.id, merchantLabel = merchant.label, account = merchant.account,
        total = plan.total, pieces = plan.count, items = items, character = characterId,
    })
    release(src)
    return { ok = true, paid = plan.total, count = plan.count, account = merchant.account, shop = offer(src, merchant) }
end)

-- ---- starting values for the price catalogue ----
-- With priceSource the catalogue of te_bridge wins over the file; a new catalogue gets the file prices of every
-- merchant entry as starting values, so it is not empty. The catalogue keeps what it already has.

local function seedCatalogue(merchants)
    if not Config.priceSource then return end
    local entries, seen = {}, {}
    for _, merchant in ipairs(merchants) do
        for _, entry in ipairs(merchant.items or {}) do
            if not seen[entry.item] and tonumber(entry.price) and entry.price > 0 then
                seen[entry.item] = true
                entries[#entries + 1] = { key = entry.item, price = entry.price,
                    label = ("%s · %s"):format(merchant.label or merchant.id, entry.label or entry.item) }
            end
        end
    end
    if #entries > 0 then call("seedPrices", entries) end
end

-- ---- merchants on the clients ----

SellshopSource.onChange(function(merchants, revision)
    seedCatalogue(merchants)
    local list = {}
    for _, merchant in ipairs(merchants) do
        if merchant.enabled then list[#list + 1] = SellshopRules.publicMerchant(merchant) end
    end
    -- a running sale of a merchant that changed is not booked: its ticket goes
    for src, ticket in pairs(tickets) do
        if not ticket.used then tickets[src] = nil end
    end
    TriggerClientEvent("te_sellshop:merchants", -1, list, revision)
end)

-- ---- players ----

AddEventHandler("playerDropped", function()
    local src = source
    tickets[src] = nil
    cooldownUntil[src] = nil
end)

local function payQueue(src, characterId)
    CreateThread(function()
        local paid = SellshopStore.payOwed(src, characterId, function(target, account, amount)
            -- the debt is the character's: after a switch it waits for the next login
            if call("getCharacterId", target) ~= characterId then return false end
            return pay(target, account, amount, RESOURCE .. ": owed")
        end)
        if paid > 0 then TE.notify(src, TE.locale("notify.owed_paid", paid), "success") end
    end)
end

AddEventHandler("te_bridge:characterLoaded", function(src, character)
    local characterId = type(character) == "table" and character.id or call("getCharacterId", src)
    if characterId then payQueue(src, characterId) end
end)

AddEventHandler("te_bridge:characterUnloaded", function(src)
    tickets[src] = nil
end)

-- ---- catalogue and start ----

AddEventHandler("onResourceStart", function(resource)
    if INVENTORY_RESOURCES[resource] then SetTimeout(3000, refreshCatalog) end
    -- started after te_sellshop: its catalogue has not seen the item prices yet
    if resource == "te_economy" then SetTimeout(2000, function() seedCatalogue(SellshopSource.all()) end) end
end)

AddEventHandler("te_sellshop:storeReady", function()
    for _, src in ipairs(call("getCharacterSources") or {}) do
        local characterId = call("getCharacterId", src)
        if characterId then payQueue(src, characterId) end
    end
end)

CreateThread(function()
    refreshCatalog()
    SellshopSource.load()
end)

-- ---- console ----

-- Test entries for the log targets (te_bridge log script, Discord webhook of the category). Console only.
TE.command("sellshoplogtest", { restricted = true }, function(src)
    if src ~= 0 then return end
    log("Sale", "info", nil, { merchant = "test", merchantLabel = "Test", account = "cash", total = 123, pieces = 3,
        items = { { item = "test_item", count = 3, total = 123 } } }, true)
    log("Suspicious", "warn", nil, { message = "test entry", merchant = "test", reason = "test" }, true)
    print(("[%s] two test log entries sent (category %s)"):format(RESOURCE, Config.logCategory))
end)

exports("GetMerchants", function()
    local list = {}
    for _, merchant in ipairs(SellshopSource.all()) do list[#list + 1] = SellshopRules.publicMerchant(merchant) end
    return list
end)
