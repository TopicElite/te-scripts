-- What the stash of a burglary holds: the settings Config.Robbery.stash, checked once at the start, the choice among
-- the things of the residents and the random loot. Nothing is moved here, server/house/warehouse.lua does that.

local RES = GetCurrentResourceName()
local MAX_DRAWS = 100

Loot = {}

local problems = {}

local function problem(text, ...)
    problems[#problems + 1] = text:format(...)
end

-- ---- settings ----

local function whole(value)
    return type(value) == 'number' and math.tointeger(value) or nil
end

--- A whole number from low to high, otherwise the fallback and one line.
local function number(name, value, low, high, fallback)
    local n = whole(value)
    if n and n >= low and (not high or n <= high) then return n end

    problem('%s = %s must be a whole number %s, %d is used', name, tostring(value),
        high and ('from %d to %d'):format(low, high) or ('of at least %d'):format(low), fallback)
    return fallback
end

local function choice(name, value, allowed, fallback)
    if Util.contains(allowed, value) then return value end

    problem("%s = '%s' must be one of %s, '%s' is used", name, tostring(value), table.concat(allowed, ', '), fallback)
    return fallback
end

--- An item list as { name, pattern }: * stands for any text, everything else counts literally.
local function patterns(name, list)
    local out = {}

    for i, entry in ipairs(type(list) == 'table' and list or {}) do
        if type(entry) == 'string' and entry ~= '' then
            local escaped = entry:lower():gsub('[%^%$%(%)%%%.%[%]%+%-%?]', '%%%0'):gsub('%*', '.*')
            out[#out + 1] = { name = entry, pattern = '^' .. escaped .. '$' }
        else
            problem('%s, entry %d is not an item name and is skipped', name, i)
        end
    end

    return out
end

--- The usable lines of a loot table. low is the smallest amount allowed.
local function lootRows(name, list, low)
    local out = {}

    for i, row in ipairs(type(list) == 'table' and list or {}) do
        local where = ('%s, line %d'):format(name, i)

        if type(row) ~= 'table' or type(row.name) ~= 'string' or row.name == '' then
            problem('%s has no item name and is skipped', where)
        elseif not whole(row.min) or not whole(row.max) or row.min < low or row.max < row.min then
            problem('%s (%s): min and max must be whole numbers with %d <= min <= max, the line is skipped', where,
                row.name, low)
        elseif row.weight ~= nil and (type(row.weight) ~= 'number' or not (row.weight > 0)) then
            problem('%s (%s): weight must be above 0, the line is skipped', where, row.name)
        else
            out[#out + 1] = row
        end
    end

    return out
end

local function virtualTables(list)
    local out = {}

    for i, row in ipairs(type(list) == 'table' and list or {}) do
        local name = ('stash.virtual.tables, table %d'):format(i)

        if type(row) ~= 'table' then
            problem('%s is not a table and is skipped', name)
        elseif row.risk ~= nil and not Util.contains({ 'low', 'medium', 'high' }, row.risk) then
            problem("%s: risk = '%s' must be one of low, medium, high, the table is skipped", name, tostring(row.risk))
        else
            local before = #problems
            local items = lootRows(name, row.items, 1)

            if #items == 0 then
                -- the reasons of the single lines are listed already
                if #problems == before then problem('%s is empty and is skipped', name) end
            else
                local least = number(name .. ', drawsMin', row.drawsMin == nil and 1 or row.drawsMin, 0, MAX_DRAWS, 1)
                local most = number(name .. ', drawsMax', row.drawsMax == nil and math.max(least, 1) or row.drawsMax, 0,
                    MAX_DRAWS, math.max(least, 1))

                if most < least then
                    problem('%s: drawsMax = %d is below drawsMin = %d, %d is used', name, most, least, least)
                    most = least
                end

                -- number: its place in the settings, skipped tables leave a gap in this list
                out[#out + 1] = { number = i, interior = row.interior, risk = row.risk, drawsMin = least, drawsMax = most, items = items }
            end
        end
    end

    return out
end

local function stashNumbers(list)
    local out = {}

    for _, index in ipairs(type(list) == 'table' and list or {}) do
        if (index == 1 or index == 2) and not Util.contains(out, index) then
            out[#out + 1] = index
        elseif index ~= 1 and index ~= 2 then
            problem('stash.real.stashes: there is no stash %s, only 1 and 2', tostring(index))
        end
    end

    if #out == 0 then
        problem('stash.real.stashes names no stash, { 1 } is used')
        out[1] = 1
    end

    return out
end

--- Reads Config.Robbery into Loot.rules. Returns one line per mistake; every mistake leaves a value that works.
function Loot.Load()
    problems = {}

    local rob = Config.Robbery
    local stash = rob.stash or {}
    local real, virtual = stash.real or {}, stash.virtual or {}
    local who = { 'any', 'online', 'offline' }

    -- the loot spots draw from this list as well
    rob.items = lootRows('items', rob.items, 0)

    local rules = {
        residents     = choice('residents', rob.residents or 'any', who, 'any'),
        lootSpots     = rob.lootSpots ~= false,
        -- a typo here must not cost the residents their things
        source        = choice('stash.source', stash.source or 'mixed', { 'real', 'virtual', 'mixed' }, 'virtual'),
        realChance    = number('stash.realChance', stash.realChance or 100, 0, 100, 100),
        virtualChance = number('stash.virtualChance', stash.virtualChance or 100, 0, 100, 100),
        part          = number('warehousePart', rob.warehousePart, 0, 100, 30),
        real = {
            chance    = number('realLootChance', rob.realLootChance, 0, 100, 15),
            stashes   = stashNumbers(real.stashes or { 1 }),
            residents = choice('stash.real.residents', real.residents or 'any', who, 'any'),
            order     = choice('stash.real.order', real.order or 'random', { 'random', 'first' }, 'random'),
            minStacks = number('stash.real.minStacks', real.minStacks or 0, 0, nil, 0),
            maxStacks = number('stash.real.maxStacks', real.maxStacks or 0, 0, nil, 0),
            maxPieces = number('stash.real.maxPieces', real.maxPieces or 0, 0, nil, 0),
            maxWeight = number('stash.real.maxWeight', real.maxWeight or 0, 0, nil, 0),
            allow     = patterns('stash.real.allow', real.allow),
            block     = patterns('stash.real.block', real.block),
        },
        tables = virtualTables(virtual.tables),
    }

    -- An allow list of nothing but broken entries would otherwise read as "everything is allowed".
    rules.real.allowOnly = type(real.allow) == 'table' and next(real.allow) ~= nil

    local limits = rules.real
    if limits.maxStacks > 0 and limits.minStacks > limits.maxStacks then
        problem('stash.real.minStacks = %d is above maxStacks = %d, %d is used', limits.minStacks, limits.maxStacks,
            limits.maxStacks)
        limits.minStacks = limits.maxStacks
    end

    if #rob.items == 0 and (rules.lootSpots or (rules.source ~= 'real' and #rules.tables == 0)) then
        problem('items is empty: the loot spots and the random loot without a fitting table give nothing')
    end

    Loot.rules = rules

    return problems
end

--- Every item the inventory knows, or nil when it cannot tell (yet).
local function knownItems()
    local ok, items = pcall(function() return exports.te_bridge:getItems() end)
    if not ok or type(items) ~= 'table' or next(items) == nil then return nil end
    return items
end

local function definition(known, name)
    return known[name] or known[name:lower()] or known[name:upper()]
end

--- One line per item name in the settings that the inventory does not know; nil when the inventory cannot tell.
function Loot.UnknownItems()
    local known = knownItems()
    if not known then return nil end

    local lines, rules = {}, Loot.rules

    local function check(where, name, effect)
        if not definition(known, name) then
            lines[#lines + 1] = ("%s: the inventory does not know the item '%s', %s"):format(where, name, effect)
        end
    end

    for _, row in ipairs(Config.Robbery.items) do
        if row.type == 'item' then check('items', row.name, 'the burglar gets nothing for it') end
    end

    for _, row in ipairs(rules.tables) do
        for _, item in ipairs(row.items) do
            check(('stash.virtual.tables, table %d'):format(row.number), item.name, 'the burglar gets nothing for it')
        end
    end

    for _, key in ipairs({ 'allow', 'block' }) do
        for _, entry in ipairs(rules.real[key]) do
            if not entry.name:find('*', 1, true) then
                check('stash.real.' .. key, entry.name, 'the entry has no effect')
            end
        end
    end

    return lines
end

--- One line per table for an interior that does not exist. Houses with their own interior carry a free name, so this
--- needs the loaded houses.
function Loot.UnknownInteriors()
    local lines = {}

    for _, row in ipairs(Loot.rules.tables) do
        local id = row.interior
        local found = id == nil or Config.Interiors[id] ~= nil or Config.Shells.find(id) ~= nil

        for _, house in pairs(AllHouses) do found = found or house.interior_id == id end

        if not found then
            lines[#lines + 1] = ("stash.virtual.tables, table %d: no house has the interior '%s'"):format(row.number, tostring(id))
        end
    end

    return lines
end

-- ---- who is there ----

--- Does the presence of the residents fit the rule? The burglar can hold a key as well and does not count.
function Loot.ResidentsFit(rule, houseId, burglar)
    if rule == 'any' then return true end

    local house = Houses[houseId]
    if not house then return false end

    local except = FW.GetIdentifier(burglar)

    local function online(identifier)
        return identifier ~= nil and identifier ~= except and FW.GetSource(identifier) ~= nil
    end

    local present = online(house.owner)
    for _, key in ipairs(house.keys or {}) do
        present = present or online(type(key) == 'table' and key.identifier or key)
    end

    return present == (rule == 'online')
end

-- ---- things of the residents ----

local function matches(list, name)
    for _, entry in ipairs(list) do
        if name:find(entry.pattern) then return true end
    end

    return false
end

local function eligible(name)
    local real = Loot.rules.real
    name = tostring(name):lower()

    if matches(real.block, name) then return false end
    return not real.allowOnly or matches(real.allow, name)
end

--- Every stack a burglar could find, in the order of stash and slot.
local function candidates(houseId)
    local list = {}

    for _, index in ipairs(Loot.rules.real.stashes) do
        if Housing.StashSlots(houseId, index) then
            for _, item in ipairs(Housing.StashItems(houseId, index)) do
                if eligible(item.name) then
                    list[#list + 1] = { index = index, item = item }
                end
            end
        end
    end

    table.sort(list, function(a, b)
        if a.index ~= b.index then return a.index < b.index end
        return (tonumber(a.item.slot) or 0) < (tonumber(b.item.slot) or 0)
    end)

    return list
end

--- Can things of the residents turn up in this burglary at all?
local function realAllowed(houseId, burglar)
    local rules = Loot.rules
    return rules.source ~= 'virtual' and Loot.ResidentsFit(rules.real.residents, houseId, burglar)
end

local function shuffle(list)
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end

    return list
end

local function hit(chance)
    return math.random(100) <= chance
end

--- What the burglar finds of the residents: { { index, name, count, metadata, slot } }. index is the house stash.
function Loot.PickReal(houseId, burglar)
    local rules = Loot.rules
    if not realAllowed(houseId, burglar) then return {} end
    if rules.source == 'mixed' and not hit(rules.realChance) then return {} end

    local real = rules.real
    local pool = candidates(houseId)
    if real.order == 'random' then shuffle(pool) end

    local picked, weight = {}, 0

    local function take(entry)
        local item = entry.item
        local count = item.count
        if real.maxPieces > 0 then count = math.min(count, real.maxPieces) end

        -- item.weight is the weight of the whole stack
        local each = (tonumber(item.weight) or 0) / item.count
        if real.maxWeight > 0 and each > 0 then
            count = math.min(count, math.floor((real.maxWeight - weight) / each + 1e-6))
        end
        if count < 1 then return end

        entry.taken = true
        weight = weight + count * each
        picked[#picked + 1] = { index = entry.index, name = item.name, count = count, metadata = item.metadata, slot = item.slot }
    end

    for _, entry in ipairs(pool) do
        if real.maxStacks > 0 and #picked >= real.maxStacks then break end
        if hit(real.chance) then take(entry) end
    end

    for _, entry in ipairs(pool) do
        if #picked >= real.minStacks then break end
        if not entry.taken then take(entry) end
    end

    return picked
end

-- ---- random loot ----

local function tableFor(houseId)
    local house, catalog = Houses[houseId], AllHouses[houseId]
    local interior = house and house.interiorId or catalog and catalog.interior_id
    local risk = Housing.NormalizeRisk(catalog and catalog.risk)

    for _, row in ipairs(Loot.rules.tables) do
        if (row.interior == nil or row.interior == interior)
            and (row.risk == nil or row.risk == risk) then
            return row
        end
    end

    return nil
end

local function drawRow(rows)
    local total = 0
    for _, row in ipairs(rows) do total = total + (row.weight or 1) end

    local roll = math.random() * total
    for _, row in ipairs(rows) do
        roll = roll - (row.weight or 1)
        if roll < 0 then return row end
    end

    return rows[#rows]
end

-- Inventories disagree on the name of the cash item (ox_inventory: money).
local function cashItem(known)
    if known and not definition(known, 'cash') and definition(known, 'money') then return 'money' end
    return 'cash'
end

--- Random loot for one burglary as { { name, amount } } and the slots it needs. Items the inventory does not know give
--- nothing, they do not make the others more frequent.
function Loot.DrawVirtual(houseId)
    local rules = Loot.rules
    if rules.source == 'real' or (rules.source == 'mixed' and not hit(rules.virtualChance)) then return {}, 0 end

    local out, at = {}, {}
    local known = knownItems()

    local function add(row)
        local amount = math.random(row.min, row.max)
        if amount < 1 or (known and not definition(known, row.name)) then return end

        if at[row.name] then
            at[row.name][2] = at[row.name][2] + amount
        else
            at[row.name] = { row.name, amount }
            out[#out + 1] = at[row.name]
        end
    end

    local fitting = tableFor(houseId)

    if fitting then
        for _ = 1, math.random(fitting.drawsMin, fitting.drawsMax) do add(drawRow(fitting.items)) end
    else
        local pool = shuffle({ table.unpack(Config.Robbery.items) })

        for i = 1, math.min(math.ceil(#pool * (rules.part / 100)), #pool) do
            local row = pool[i]
            -- Only items and cash go into the stash; anything else would not be a valid item.
            if row.type == 'item' then
                add(row)
            elseif row.type == 'money' and row.name == 'cash' then
                add({ name = cashItem(known), min = row.min, max = row.max })
            end
        end
    end

    local slots = 0
    for _, entry in ipairs(out) do
        local def = known and definition(known, entry[1])
        -- pieces that do not stack need a slot each
        slots = slots + (type(def) == 'table' and def.stack == false and math.min(entry[2], 50) or 1)
    end

    return out, slots
end

--- Is it worth telling the burglar about the stash?
function Loot.Hint(houseId, burglar)
    if Loot.rules.source == 'virtual' then return true end
    return realAllowed(houseId, burglar) and #candidates(houseId) > 0
end

-- ---- start ----

local function report(lines)
    for _, line in ipairs(lines) do Log.Warn(RES, 'config, Robbery: %s', line) end
end

report(Loot.Load())

-- The inventory can start after this resource, and some need a moment to read their items.
CreateThread(function()
    while not HousingReady do Wait(500) end
    report(Loot.UnknownInteriors())

    for _ = 1, 12 do
        Wait(5000)

        local lines = Loot.UnknownItems()
        if lines then return report(lines) end
    end
end)
