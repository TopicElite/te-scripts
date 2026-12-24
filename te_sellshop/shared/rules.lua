-- Pure rules of te_sellshop: no natives, no exports, so src/test/lua can run them with plain Lua.
-- Everything a client sends passes through here before the server trusts it.

SellshopRules = {}
local R = SellshopRules

R.ACCOUNTS = { cash = true, black = true, bank = true }
R.PERIODS = { hour = 3600, day = 86400, week = 604800 }
R.METADATA_MODES = { plain = true, any = true, durability = true }

local ID_PATTERN = "^[%w_%-]+$"
local MAX_ID = 64

local function isId(value)
    return type(value) == "string" and #value <= MAX_ID and value:match(ID_PATTERN) ~= nil
end

local function number(value, min, max)
    value = tonumber(value)
    if not value or value ~= value or value == math.huge or value == -math.huge then return nil end
    if min and value < min then return nil end
    if max and value > max then return nil end
    return value
end

local function integer(value, min, max)
    value = number(value, min, max)
    if not value or value ~= math.floor(value) then return nil end
    return math.tointeger(value) or value
end

local function text(value, maxLength)
    if type(value) ~= "string" then return nil end
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then return nil end
    return value:sub(1, maxLength or 100)
end

--- Money is paid in whole units: frameworks round fractions differently, so the shop never hands them one.
function R.money(value)
    value = tonumber(value) or 0
    if value <= 0 then return 0 end
    return math.floor(value + 1e-9)
end

--- { x, y, z, h } from a vector4, a { x, y, z, h|w|heading } table or an array; nil when a coordinate is missing.
function R.coords(raw)
    if raw == nil then return nil end
    local ok, x, y, z, h = pcall(function()
        return raw.x or raw[1], raw.y or raw[2], raw.z or raw[3], raw.h or raw.w or raw.heading or raw[4]
    end)
    if not ok then return nil end
    x, y, z = number(x), number(y), number(z)
    if not x or not y or not z then return nil end
    return { x = x, y = y, z = z, h = number(h) or 0.0 }
end

--- A limit { amount, period } or nil (no limit); false when it is set but unusable.
function R.limit(raw)
    if raw == nil or raw == false then return nil end
    if type(raw) ~= "table" then return false end
    local amount = integer(raw.amount, 1, 1e9)
    local period = type(raw.period) == "string" and raw.period:lower() or "day"
    if not amount or not R.PERIODS[period] then return false end
    return { amount = amount, period = period }
end

local function jobRules(raw)
    if raw == nil then return nil end
    if type(raw) ~= "table" then return false end
    local rules = { allow = nil, deny = {} }
    if raw.allow ~= nil then
        if type(raw.allow) ~= "table" then return false end
        rules.allow = {}
        for key, value in pairs(raw.allow) do
            -- { police = 2 } (minimum grade) or { "police" } (every grade)
            local name, grade
            if type(key) == "number" then name, grade = value, 0 else name, grade = key, value end
            grade = integer(grade, 0, 1000)
            if not isId(name) or not grade then return false end
            rules.allow[name] = grade
        end
        if next(rules.allow) == nil then rules.allow = nil end
    end
    if raw.deny ~= nil then
        if type(raw.deny) ~= "table" then return false end
        for _, name in ipairs(raw.deny) do
            if not isId(name) then return false end
            rules.deny[name] = true
        end
    end
    return rules
end

local function hours(raw)
    if raw == nil then return nil end
    if type(raw) ~= "table" then return false end
    local from, to = number(raw.from or raw[1], 0, 24), number(raw.to or raw[2], 0, 24)
    if not from or not to or from == to then return false end
    return { from = from, to = to }
end

local function blip(raw)
    if raw == nil or raw == false then return nil end
    if type(raw) ~= "table" then return false end
    if raw.enabled == false then return nil end
    return {
        sprite = integer(raw.sprite, 0, 1000) or 500,
        colour = integer(raw.colour or raw.color, 0, 100) or 2,
        scale = number(raw.scale, 0.1, 3.0) or 0.7,
        label = text(raw.label, 60),
    }
end

local function ped(raw)
    if type(raw) ~= "table" then return nil end
    local model = text(raw.model, 64)
    if not model then return nil end
    local out = { model = model, scenario = text(raw.scenario, 64) }
    if type(raw.anim) == "table" then
        local dict, clip = text(raw.anim.dict, 128), text(raw.anim.clip, 128)
        if dict and clip then out.anim = { dict = dict, clip = clip } end
    end
    return out
end

--- One merchant entry from a config or a channel revision, cleaned up. Returns the merchant, or nil and the reason.
function R.normalizeMerchant(raw)
    if type(raw) ~= "table" then return nil, "not a table" end
    local id = raw.id
    if not isId(id) then return nil, "id must be letters, digits, _ or - (at most 64)" end
    local label = text(raw.label, 60)
    if not label then return nil, ("%s: label missing"):format(id) end
    local coords = R.coords(raw.coords or (type(raw.ped) == "table" and raw.ped.coords))
    if not coords then return nil, ("%s: coords missing"):format(id) end
    local model = ped(raw.ped)
    if not model then return nil, ("%s: ped.model missing"):format(id) end
    local account = raw.account or "cash"
    if not R.ACCOUNTS[account] then return nil, ("%s: account must be cash, black or bank"):format(id) end
    local jobs = jobRules(raw.jobs)
    if jobs == false then return nil, ("%s: jobs must be { allow = { job = grade }, deny = { job } }"):format(id) end
    local open = hours(raw.hours)
    if open == false then return nil, ("%s: hours must be { from = 0-24, to = 0-24 }, not equal"):format(id) end
    local merchantLimit = R.limit(raw.limit)
    if merchantLimit == false then return nil, ("%s: limit must be { amount > 0, period = hour|day|week }"):format(id) end
    local marker = blip(raw.blip)
    if marker == false then return nil, ("%s: blip must be a table"):format(id) end
    if type(raw.items) ~= "table" then return nil, ("%s: items missing"):format(id) end

    local items, seen = {}, {}
    for index, entry in ipairs(raw.items) do
        if type(entry) ~= "table" or not isId(entry.item) then
            return nil, ("%s: items[%d] needs an item name"):format(id, index)
        end
        if seen[entry.item] then return nil, ("%s: item %s listed twice"):format(id, entry.item) end
        seen[entry.item] = true
        -- 0 or nothing = only bought while a price source names a price
        local price = entry.price == nil and 0 or number(entry.price, 0, 1e9)
        if not price then return nil, ("%s: %s has no valid price"):format(id, entry.item) end
        local itemLimit = R.limit(entry.limit)
        if itemLimit == false then return nil, ("%s: %s has an invalid limit"):format(id, entry.item) end
        items[#items + 1] = { item = entry.item, price = price, limit = itemLimit, label = text(entry.label, 60) }
    end
    if #items == 0 then return nil, ("%s: buys nothing"):format(id) end

    return {
        id = id,
        label = label,
        enabled = raw.enabled ~= false,
        coords = coords,
        ped = model,
        blip = marker,
        account = account,
        jobs = jobs,
        hours = open,
        limit = merchantLimit,
        items = items,
    }
end

--- The whole list. Returns the valid merchants (in order) and a list of problems.
function R.normalizeMerchants(list)
    local merchants, problems, ids = {}, {}, {}
    if type(list) ~= "table" then return merchants, { "merchants must be a list" } end
    for index, raw in ipairs(list) do
        local merchant, problem = R.normalizeMerchant(raw)
        if not merchant then
            problems[#problems + 1] = ("merchants[%d]: %s"):format(index, problem)
        elseif ids[merchant.id] then
            problems[#problems + 1] = ("merchants[%d]: id %s used twice"):format(index, merchant.id)
        else
            ids[merchant.id] = true
            merchants[#merchants + 1] = merchant
        end
    end
    return merchants, problems
end

--- What clients need to place a merchant: no prices, no rules.
function R.publicMerchant(merchant)
    return {
        id = merchant.id, label = merchant.label, coords = merchant.coords, ped = merchant.ped, blip = merchant.blip,
    }
end

--- The basket a client sent → { [item] = amount }, or nil and why. Duplicates are added up, amounts are whole
--- numbers above 0 and capped at maxPerLine; anything else is a manipulated request.
function R.cleanBasket(raw, maxLines, maxPerLine)
    if type(raw) ~= "table" then return nil, "basket" end
    local basket, lines = {}, 0
    for _, entry in pairs(raw) do
        if type(entry) ~= "table" or not isId(entry.item) then return nil, "item" end
        local amount = integer(entry.amount, 0, 1e9)
        if not amount then return nil, "amount" end
        if amount > 0 then
            if not basket[entry.item] then
                lines = lines + 1
                if lines > maxLines then return nil, "lines" end
                basket[entry.item] = 0
            end
            basket[entry.item] = math.min(basket[entry.item] + amount, maxPerLine)
        end
    end
    if lines == 0 then return nil, "empty" end
    return basket
end

--- Is the merchant open at this minute of the in-game day (0–1439)? Without hours always; without a known
--- minute as well (the server cannot read the game clock without a weather script, see server/main.lua).
function R.isOpen(open, minute)
    if not open then return true end
    minute = tonumber(minute)
    if not minute then return true end
    local hour = (minute % 1440) / 60
    if open.from < open.to then return hour >= open.from and hour < open.to end
    return hour >= open.from or hour < open.to
end

--- May a character with this job ({ name, grade }) and gang (QBCore/Qbox, same shape, or nil) sell here? Gang names
--- stand in the same allow/deny lists as jobs: a denied job or gang refuses, an allowed one with the grade admits.
function R.jobAllowed(rules, job, gang)
    if not rules then return true end
    local groups = {}
    for _, g in ipairs({ job, gang }) do
        if type(g) == "table" and type(g.name) == "string" then groups[#groups + 1] = g end
    end
    for _, g in ipairs(groups) do
        if rules.deny[g.name] then return false end
    end
    if not rules.allow then return true end
    for _, g in ipairs(groups) do
        local minimum = rules.allow[g.name]
        if minimum ~= nil and (tonumber(g.grade) or 0) >= minimum then return true end
    end
    return false
end

--- Start of the limit window that holds `now` (epoch seconds, UTC), so every server counts the same windows.
function R.windowStart(period, now)
    local length = R.PERIODS[period] or R.PERIODS.day
    return math.floor(now / length) * length
end

--- Price factor of an item in a slot by its durability (0–100, missing = full).
function R.durabilityFactor(metadata)
    local value = type(metadata) == "table" and tonumber(metadata.durability) or nil
    if not value then return 1 end
    return math.max(0, math.min(100, value)) / 100
end

--- Whether any slot holds the item at all, metadata or not (the window explains a 0 in the plain mode).
function R.ownedAny(slots, item)
    for _, slot in ipairs(type(slots) == "table" and slots or {}) do
        if slot.name == item and (tonumber(slot.count) or 0) > 0 then return true end
    end
    return false
end

--- Does a slot count as plain goods? Only when its metadata holds nothing but the ignored keys.
function R.isPlain(metadata, ignore)
    if type(metadata) ~= "table" then return true end
    for key in pairs(metadata) do
        if not (ignore and ignore[key]) then return false end
    end
    return true
end

--- Lots of one item the shop may buy, from the slots of the inventory. `slots` = nil when the inventory cannot list
--- them: then one lot with the plain count (no metadata known).
function R.lots(item, slots, count, mode, ignore)
    if slots == nil then
        count = math.floor(tonumber(count) or 0)
        return count > 0 and { { count = count, factor = 1 } } or {}
    end
    local lots = {}
    for _, slot in ipairs(slots) do
        local amount = math.floor(tonumber(slot.count) or 0)
        if slot.name == item and amount > 0 then
            local factor = 1
            local take = true
            if mode == "plain" then
                take = R.isPlain(slot.metadata, ignore)
            elseif mode == "durability" then
                factor = R.durabilityFactor(slot.metadata)
                take = factor > 0
            end
            if take then
                lots[#lots + 1] = { slot = slot.slot, count = amount, metadata = slot.metadata, factor = factor }
            end
        end
    end
    -- the best goods first: a player who sells part of a stack keeps the worn pieces
    table.sort(lots, function(a, b)
        if a.factor ~= b.factor then return a.factor > b.factor end
        return (tonumber(a.slot) or 0) < (tonumber(b.slot) or 0)
    end)
    return lots
end

function R.owned(lots)
    local total = 0
    for _, lot in ipairs(lots) do total = total + lot.count end
    return total
end

--- Factor of a dynamic price after `volume` recently sold pieces.
function R.dynamicFactor(volume, dynamic)
    if not dynamic or not dynamic.enabled then return 1 end
    local factor = 1 - (tonumber(dynamic.dropPerUnit) or 0) * math.max(0, tonumber(volume) or 0)
    return math.max(tonumber(dynamic.floor) or 0, math.min(1, factor))
end

--- Volume left after `minutes` with a half-life (minutes); the price recovers as it shrinks.
function R.decay(volume, minutes, halfLife)
    halfLife = tonumber(halfLife) or 0
    if halfLife <= 0 or minutes <= 0 then return volume end
    return volume * 0.5 ^ (minutes / halfLife)
end

--- What a sale takes and pays. `lines` = { { item, wanted, unitPrice, lots, itemLeft } } (itemLeft nil = no limit),
--- `merchantLeft` = pieces left under the merchant limit (nil = none). Takes min(wanted, owned, limits) per item,
--- the best lots first. Returns { lines = { { item, count, total, takes = { { slot, count, metadata, factor } } } },
--- count, total }; a line that takes nothing is left out.
function R.plan(lines, merchantLeft)
    local result = { lines = {}, count = 0, total = 0 }
    for _, line in ipairs(lines) do
        local want = math.min(line.wanted, R.owned(line.lots))
        if line.itemLeft then want = math.min(want, math.max(0, line.itemLeft)) end
        if merchantLeft then want = math.min(want, math.max(0, merchantLeft)) end
        if want > 0 then
            local planned = { item = line.item, count = 0, total = 0, unitPrice = line.unitPrice, takes = {} }
            for _, lot in ipairs(line.lots) do
                if want <= 0 then break end
                local take = math.min(want, lot.count)
                planned.takes[#planned.takes + 1] = { slot = lot.slot, count = take, metadata = lot.metadata,
                    factor = lot.factor }
                planned.count = planned.count + take
                planned.total = planned.total + R.money(line.unitPrice * lot.factor) * take
                want = want - take
            end
            if merchantLeft then merchantLeft = merchantLeft - planned.count end
            result.lines[#result.lines + 1] = planned
            result.count = result.count + planned.count
            result.total = result.total + planned.total
        end
    end
    return result
end

--- Did the price change since the window showed it? `shown` = { [item] = price } from the client.
function R.priceChanged(shown, item, price)
    if type(shown) ~= "table" then return false end
    local seen = tonumber(shown[item])
    return seen ~= nil and math.abs(seen - price) > 0.0001
end

return R
