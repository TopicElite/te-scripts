-- Game dealer: hunting equipment, buying game, own licenses. Who may trade is set by
-- Config.Shop.access: 'license' = everybody with a hunting license, 'ranger' = only jobs of
-- Config.Ranger.jobs.

local SHOP_RANGE = 5.0

local stock, equipmentByItem = nil, {}

--- The equipment this server can sell: per entry the first of item and `instead` the inventory knows; an entry without
--- any is left out, the player could pay for nothing. Decided once, as soon as the inventory can tell.
local function equipmentEntries()
    if stock then return stock end
    local list, byItem, certain = {}, {}, true
    for _, entry in ipairs(Config.Shop.equipment or {}) do
        local names = { entry.item }
        for _, name in ipairs(type(entry.instead) == 'table' and entry.instead or {}) do names[#names + 1] = name end
        for _, name in ipairs(names) do
            local known, told = Inv.Exists(name)
            if not told then certain = false end
            if known then
                local sold = {}
                for key, value in pairs(entry) do sold[key] = value end
                sold.item = name
                list[#list + 1], byItem[name] = sold, sold
                break
            end
        end
    end
    equipmentByItem = byItem
    if certain then stock = list end
    return list
end

local paymentAllowed = {}
for _, account in ipairs(Config.Shop.payment or {}) do paymentAllowed[account] = true end

-- loot -> species, from the loot lists in Config.Animals.
local speciesByItem = {}
for id, species in pairs(Config.Animals) do
    for _, entry in ipairs(species.loot or {}) do speciesByItem[entry.item] = id end
end

--- Does the item come from a species that is protected right now?
--- The game dealer does not take such goods, the fence pays a markup for them.
function IsPoachedGoods(item)
    local speciesId = speciesByItem[item]
    return speciesId ~= nil and Protection.IsProtected(speciesId)
end

local function atShop(src)
    return Security.DistanceCheck(src, Config.Shop.ped.coords.xyz, SHOP_RANGE)
end

local function rangerMode()
    return Config.Shop.access == 'ranger'
end

--- License an equipment entry needs from this player, nil when none.
local function licenseFor(entry)
    if not Config.LicenseRule.required then return nil end
    if entry.license ~= nil then
        if entry.license == true then return 'hunting' end
        return entry.license or nil
    end
    if rangerMode() then return nil end
    local what = tostring(entry.item):upper():sub(1, 7) == 'WEAPON_' and 'weapons' or 'buy'
    return Licenses.NeededAtDealer(what) and 'hunting' or nil
end

local function mayBuy(src, entry)
    local licenseType = licenseFor(entry)
    if not licenseType then return true end
    return Licenses.Check(src, licenseType)
end

local function canSell(src)
    if rangerMode() then return FW.IsRanger(src, 'sell'), 'shop_sell_denied' end
    if not Licenses.NeededAtDealer('sell') then return true end
    return Licenses.Check(src, 'hunting')
end

--- May the player talk to the dealer? With licenses: as soon as there is anything to trade.
local function access(src)
    if not FW.GetIdentifier(src) then return false, 'failed' end
    if rangerMode() then
        if not FW.IsRanger(src) then return false, 'no_ranger' end
        return true
    end

    local allowed, reason, args = canSell(src)
    if allowed then return true end
    for _, entry in ipairs(equipmentEntries()) do
        if mayBuy(src, entry) then return true end
    end
    return false, reason, args
end

local function equipment(src)
    local list = {}

    for _, entry in ipairs(equipmentEntries()) do
        local licenseType = licenseFor(entry)

        list[#list + 1] = {
            item   = entry.item,
            label  = Inv.Label(entry.item),
            price  = entry.price,
            max    = entry.max or 10,
            locked = licenseType ~= nil and not Licenses.Has(src, licenseType),
            needs  = licenseType and Licenses.Label(licenseType) or nil,
            hint   = licenseType and Licenses.Hint(licenseType) or nil,
        }
    end

    return list
end

local function sellable(src)
    local list = {}

    for item, entry in pairs(Config.Shop.buys) do
        local count = not IsPoachedGoods(item) and Inv.Count(src, item) or 0
        if count > 0 then
            list[#list + 1] = { item = item, label = Inv.Label(item), price = entry.price, count = count }
        end
    end

    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

local function payments(src)
    local list = {}
    for _, account in ipairs(Config.Shop.payment or { 'cash' }) do
        list[#list + 1] = { account = account, balance = FW.GetMoney(src, account) }
    end
    return list
end

--- Every item the shop shows: equipment and what it buys.
local function shopItems()
    local list = {}
    for _, entry in ipairs(equipmentEntries()) do list[#list + 1] = entry.item end
    for item in pairs(Config.Shop.buys or {}) do list[#list + 1] = item end
    return list
end

local function shopData(src)
    local sell = (canSell(src))

    return {
        ok        = true,
        equipment = equipment(src),
        payments  = payments(src),
        canSell   = sell,
        sellable  = sell and sellable(src) or nil,
        licenses  = Licenses.Describe(src),
        images    = Inv.Images(shopItems()),
    }
end

--- Enters the weapon into the register of a police MDT (te_bridge area dispatch, registerWeapon). If that
--- fails the purchase stays valid; the serial is on the weapon and in the log.
local function registerWeapon(src, entry, serial)
    local item = entry.item
    local taken = exports.te_bridge:registerWeapon({
        serial     = serial,
        weapon     = item,
        label      = Inv.Label(item),
        identifier = FW.GetIdentifier(src),
        ownerName  = FW.GetName(src),
        issuer     = TE.locale('weapon_issuer'),
        note       = TE.locale(licenseFor(entry) and 'weapon_note' or 'weapon_note_free'),
    })
    if not taken then Log.Debug('te_wildlife:shop', 'no weapon register took %s', serial) end
end

--- A serial for a weapon: prefix of the shop entry and eight digits.
local function newSerial(prefix)
    return ('%s%08d'):format(prefix or '', math.random(0, 99999999))
end

TE.callback.register('te_wildlife:shop:open', function(src)
    if not atShop(src) then return { ok = false, reason = 'shop_too_far' } end
    local allowed, reason, args = access(src)
    if not allowed then return { ok = false, reason = reason, args = args } end
    return shopData(src)
end)

--- cart = { [item] = amount }, account = account (cash, bank)
TE.callback.register('te_wildlife:shop:buy', function(src, cart, account)
    if not atShop(src) then return { ok = false, reason = 'shop_too_far' } end
    local allowed, reason, args = access(src)
    if not allowed then return { ok = false, reason = reason, args = args } end
    if not Security.Cooldown('shop:buy', 1500, src) then return { ok = false, reason = 'busy' } end
    if type(cart) ~= 'table' or not paymentAllowed[account] then return { ok = false, reason = 'failed' } end

    equipmentEntries()
    local items, total, lines = {}, 0, {}

    for item, amount in pairs(cart) do
        local entry = equipmentByItem[item]
        amount = math.floor(tonumber(amount) or 0)

        if entry and amount > 0 then
            if amount > (entry.max or 10) then return { ok = false, reason = 'failed' } end
            local licensed, missing, missingArgs = mayBuy(src, entry)
            if not licensed then return { ok = false, reason = missing, args = missingArgs } end

            items[item] = amount
            total = total + entry.price * amount
        end
    end

    if total <= 0 then return { ok = false, reason = 'shop_nothing' } end
    if not Inv.CanCarryAll(src, items) then return { ok = false, reason = 'shop_no_space' } end
    if not FW.RemoveMoney(src, account, total, TE.locale('booking_equipment')) then
        return { ok = false, reason = 'shop_no_money' }
    end

    local name = FW.GetName(src)

    for item, amount in pairs(items) do
        local entry = equipmentByItem[item]
        local given = 0

        if entry.serial then
            for _ = 1, amount do
                local serial = newSerial(entry.serial)
                if Inv.Add(src, item, 1, { serial = serial, registered = name }) then
                    given = given + 1
                    lines[#lines + 1] = ('1x %s (%s)'):format(Inv.Label(item), serial)
                    registerWeapon(src, entry, serial)
                end
            end
        elseif Inv.Add(src, item, amount) then
            given = amount
            lines[#lines + 1] = ('%dx %s'):format(amount, Inv.Label(item))
        end

        if given < amount then
            local refund = entry.price * (amount - given)
            FW.AddMoney(src, account, refund, TE.locale('booking_refund'))
            total = total - refund
        end
    end

    Log.Event('EquipmentBought', 'info', src, { items = table.concat(lines, ', '), total = total, account = account })

    local data = shopData(src)
    data.message = TE.locale('shop_bought', TE.money(total))
    return data
end)

--- items = { [item] = amount }
TE.callback.register('te_wildlife:shop:sell', function(src, wanted)
    if not atShop(src) then return { ok = false, reason = 'shop_too_far' } end
    local allowed, reason, args = canSell(src)
    if not allowed then return { ok = false, reason = reason, args = args } end
    if not Security.Cooldown('shop:sell', 1500, src) then return { ok = false, reason = 'busy' } end
    if type(wanted) ~= 'table' then return { ok = false, reason = 'failed' } end

    local payouts, lines, any = {}, {}, false
    local order = {}

    for item, amount in pairs(wanted) do
        local entry = Config.Shop.buys[item]
        amount = math.floor(tonumber(amount) or 0)

        if entry and amount > 0 then
            if IsPoachedGoods(item) then return { ok = false, reason = 'shop_protected' } end
            if Inv.Count(src, item) < amount then return { ok = false, reason = 'shop_changed' } end
            order[#order + 1] = { item = item, amount = amount, entry = entry }
        end
    end

    for _, o in ipairs(order) do
        if Inv.Remove(src, o.item, o.amount) then
            o.removed = true
            local account = o.entry.account or 'cash'
            payouts[account] = (payouts[account] or 0) + o.entry.price * o.amount
            lines[#lines + 1] = ('%dx %s'):format(o.amount, Inv.Label(o.item))
            any = true
        end
    end

    if not any then return { ok = false, reason = 'shop_nothing' } end

    local total = 0
    for account, amount in pairs(payouts) do
        if FW.AddMoney(src, account, amount, TE.locale('booking_game')) then
            total = total + amount
        else
            for _, o in ipairs(order) do
                if o.removed and (o.entry.account or 'cash') == account then Inv.Add(src, o.item, o.amount) end
            end
            Log.Warn('te_wildlife:shop', 'nothing could be paid into the account %s (Shop.buys)', account)
        end
    end
    if total <= 0 then return { ok = false, reason = 'failed' } end

    Log.Event('GameSold', 'info', src, { items = table.concat(lines, ', '), total = total })

    local data = shopData(src)
    data.message = TE.locale('shop_sold', TE.money(total))
    return data
end)

CreateThread(function()
    Wait(2000)

    if not rangerMode() and Licenses.NoScript() then
        local locked = {}
        for _, what in ipairs({ 'buy', 'sell', 'weapons' }) do
            if Licenses.NeededAtDealer(what) then locked[#locked + 1] = what end
        end
        Log.Info('te_wildlife:shop', 'no license script on this server: at the game dealer %s (LicenseRule)',
            #locked > 0 and ('a license is needed for ' .. table.concat(locked, ', ')) or 'nothing needs a license')
    end

    local wanted = {}
    for item in pairs(Config.Shop.buys) do wanted[item] = true end
    for _, species in pairs(Config.Animals) do
        for _, entry in ipairs(species.loot or {}) do wanted[entry.item] = true end
    end
    -- the license item only matters where nothing else can be a license
    local rule = Config.LicenseRule
    if rule.required and (rule.source == 'item' or (rule.source == 'any' and Licenses.NoScript())) then
        wanted[rule.item] = true
    end

    local offered = {}
    for _, entry in ipairs(equipmentEntries()) do offered[entry.item] = true end
    for _, entry in ipairs(Config.Shop.equipment or {}) do
        local sold = offered[entry.item]
        for _, name in ipairs(type(entry.instead) == 'table' and entry.instead or {}) do sold = sold or offered[name] end
        if not sold then
            Log.Warn('te_wildlife:shop', 'the inventory has no item %s, the dealer does not offer it (Shop.equipment)', entry.item)
        end
    end

    local missing = {}
    for item in pairs(wanted) do
        if not Inv.Exists(item) then missing[#missing + 1] = item end
    end

    if #missing > 0 then
        table.sort(missing)
        Log.Warn('te_wildlife:shop', 'items missing in the inventory: %s', table.concat(missing, ', '))
    end
end)
