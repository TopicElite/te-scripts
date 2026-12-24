-- Price catalogue: te_economy_item (the operator's prices) and te_economy_seed (start values that scripts report
-- with Seed). Effective price = base value x category multiplier, clamped to min/max.
-- Whoever changes the tables raises te_economy_state.revision; polling that single row (every 10 s) keeps the load
-- small, te_bridge's config hint (te_bridge:configChanged for 'catalog') makes it immediate.

local UNITS = { usd = 0, usd_km = 2, usd_h = 2, pct = false, ratio = false, count = false }
local PREFIX_PATTERN = '^[a-z0-9_]+%.[a-z0-9_%.]*$'
local PAGE = 900
local SEED_BATCH = 500
-- Writers outside the server (panel, SQL) only raise te_economy_state.revision; one indexed row per poll is cheap.
local POLL_MS = 10000
local CATEGORY_ENSURE = 'INSERT IGNORE INTO te_economy_category (`key`, label, revision)'
    .. ' SELECT ?, ?, revision FROM te_economy_state WHERE id = 1'
local SEED_OPEN = 'SELECT s.`key`, s.category, s.base_value, s.unit, s.min_value, s.max_value FROM te_economy_seed s'
    .. ' WHERE s.adopted = 0 AND NOT EXISTS (SELECT 1 FROM te_economy_item i WHERE i.`key` = s.`key`)'

local state = { revision = nil, categories = {}, items = {} }
local seeds, verified = {}, {}
local loaded = false
local warned = {}
local lastError

local function Log(msg, ...)
    print(('[te_economy] ' .. msg):format(...))
end

local function Warn(msg, ...)
    print(('^1[te_economy] ' .. msg .. '^0'):format(...))
end

local function Cut(text, length)
    text = tostring(text)
    local ok, cut = pcall(utf8.offset, text, length + 1)
    if ok and cut then return text:sub(1, cut - 1) end
    return text
end

local function Count(list)
    local n = 0
    for _ in pairs(list) do n = n + 1 end
    return n
end

local function Entry(row)
    return {
        category = row.category,
        base = tonumber(row.base_value),
        unit = row.unit,
        min = row.min_value ~= nil and tonumber(row.min_value) or nil,
        max = row.max_value ~= nil and tonumber(row.max_value) or nil,
    }
end

local function FetchAll(sql)
    local rows, offset = {}, 0
    while true do
        local page = MySQL.query.await(sql .. ' ORDER BY `key` LIMIT ? OFFSET ?', { PAGE, offset })
        if not page then return nil end
        for i = 1, #page do rows[#rows + 1] = page[i] end
        if #page < PAGE then return rows end
        offset = offset + PAGE
    end
end

local function Fetch()
    for _ = 1, 3 do
        local before = MySQL.scalar.await('SELECT revision FROM te_economy_state WHERE id = 1')
        local categories = FetchAll('SELECT `key`, multiplier, min_multiplier, max_multiplier FROM te_economy_category')
        local items = FetchAll('SELECT `key`, category, base_value, unit, min_value, max_value FROM te_economy_item')
        local seedRows = FetchAll(SEED_OPEN)
        local after = MySQL.scalar.await('SELECT revision FROM te_economy_state WHERE id = 1')
        if before == after and categories and items and seedRows then
            return tonumber(after) or 0, categories, items, seedRows
        end
    end
end

local function Load()
    local ok, revision, categoryRows, itemRows, seedRows = pcall(Fetch)
    if not ok or not revision then return nil, 'catalog could not be read' end

    local categories, items, newSeeds = {}, {}, {}
    for _, row in ipairs(categoryRows) do
        local multiplier = tonumber(row.multiplier) or 1
        local low, high = tonumber(row.min_multiplier), tonumber(row.max_multiplier)
        if low and multiplier < low then multiplier = low end
        if high and multiplier > high then multiplier = high end
        categories[row.key] = multiplier
    end
    for _, row in ipairs(itemRows) do
        if UNITS[row.unit] == nil then
            return nil, ('unknown unit %s at %s'):format(tostring(row.unit), row.key)
        end
        if not categories[row.category] then
            return nil, ('category %s of %s is missing'):format(tostring(row.category), row.key)
        end
        if not tonumber(row.base_value) then
            return nil, ('base value of %s is missing'):format(row.key)
        end
        items[row.key] = Entry(row)
    end
    for _, row in ipairs(seedRows) do
        if UNITS[row.unit] ~= nil then newSeeds[row.key] = Entry(row) end
    end
    for key, entry in pairs(verified) do
        if items[key] then
            verified[key] = nil
        elseif not newSeeds[key] then
            newSeeds[key] = entry
        end
    end
    MySQL.update('UPDATE te_economy_seed s JOIN te_economy_item i ON i.`key` = s.`key` SET s.adopted = 1 WHERE s.adopted = 0')

    state = { revision = revision, categories = categories, items = items }
    seeds = newSeeds
    warned = {}
    loaded = true
    GlobalState.economyRev = revision -- luacheck: ignore 112
    return revision
end

local function WaitLoaded()
    if loaded or not coroutine.isyieldable() then return loaded end
    local deadline = GetGameTimer() + 10000
    while not loaded and GetGameTimer() < deadline do Wait(100) end
    return loaded
end

local function Missing(key, why)
    key = tostring(key)
    if warned[key] then return end
    warned[key] = true
    Warn('%s: %s (revision %s)', key, why, tostring(state.revision))
end

local function Whole(value)
    return math.tointeger(value) or value
end

local function Effective(entry)
    local decimals = UNITS[entry.unit]
    local value = entry.base
    if decimals then value = value * (state.categories[entry.category] or 1) end
    if entry.min and value < entry.min then value = entry.min end
    if entry.max and value > entry.max then value = entry.max end
    if decimals == 0 then return math.floor(value + 0.5 + 1e-9) end
    if decimals then
        local factor = 10 ^ decimals
        return Whole(math.floor(value * factor + 0.5 + 1e-9) / factor)
    end
    return Whole(value)
end

local function Lookup(key)
    if type(key) ~= 'string' then return nil end
    return state.items[key] or seeds[key]
end

local function Price(key)
    if not WaitLoaded() then
        Missing(key, 'catalog not loaded yet')
        return nil
    end
    local entry = Lookup(key)
    if not entry then
        Missing(key, 'key is missing in the catalog')
        return nil
    end
    return Effective(entry)
end

local function Value(key)
    if not WaitLoaded() then
        Missing(key, 'catalog not loaded yet')
        return nil
    end
    local entry = Lookup(key)
    if not entry then
        Missing(key, 'key is missing in the catalog')
        return nil
    end
    return Whole(entry.base)
end

local function Multiplier(category)
    if not WaitLoaded() then
        Missing('category:' .. tostring(category), 'catalog not loaded yet')
        return nil
    end
    local multiplier = state.categories[category]
    if not multiplier then
        Missing('category:' .. tostring(category), 'category is missing')
        return nil
    end
    return Whole(multiplier)
end

local function Prices(prefix)
    local result = {}
    if type(prefix) ~= 'string' or not WaitLoaded() then return result end
    for _, list in ipairs({ seeds, state.items }) do
        for key, entry in pairs(list) do
            if key:sub(1, #prefix) == prefix then result[key] = Effective(entry) end
        end
    end
    return result
end

local function Revision()
    return state.revision
end

local function Reload(n)
    n = tonumber(n)
    if not n then return { error = 'Revision is missing.' } end
    local revision, err = Load()
    if not revision then return { error = err } end
    if revision ~= n then
        return { error = ('Revision %d is not in the database, revision %d is loaded.'):format(n, revision) }
    end
    Log('Reload: Revision %d', revision)
    return n
end

local function Seed(resource, entries)
    if type(resource) ~= 'string' or resource == '' or type(entries) ~= 'table' then
        return { error = 'resource and entries are required.' }
    end
    local rows, params, keys, categories, accepted = {}, {}, {}, {}, 0
    local function send()
        if not rows[1] then return end
        local batch = keys
        MySQL.insert('INSERT INTO te_economy_seed (`key`, category, label, base_value, unit, min_value, max_value, resource) VALUES '
            .. table.concat(rows, ', ') .. ' ON DUPLICATE KEY UPDATE seen_at = NOW()', params, function()
            MySQL.query(SEED_OPEN .. ' AND s.`key` IN (' .. ('?, '):rep(#batch - 1) .. '?)', batch, function(result)
                for _, row in ipairs(result or {}) do
                    if UNITS[row.unit] ~= nil then
                        local entry = Entry(row)
                        verified[row.key] = entry
                        if not state.items[row.key] then seeds[row.key] = entry end
                    end
                end
            end)
        end)
        rows, params, keys = {}, {}, {}
    end
    for _, e in ipairs(entries) do
        local key, value, unit = e.key, tonumber(e.value), e.unit or 'usd'
        local min, max = tonumber(e.min), tonumber(e.max)
        if not EconomyKeys.valid(key) then
            Warn('seed from %s: invalid key %s', resource, tostring(key))
        elseif not EconomyKeys.validCategory(e.category) then
            Warn('seed from %s: %s without a valid category', resource, key)
        elseif UNITS[unit] == nil then
            Warn('seed from %s: %s with unknown unit %s', resource, key, tostring(unit))
        elseif not value then
            Warn('seed from %s: %s without a value', resource, key)
        else
            keys[#keys + 1] = key
            categories[#categories + 1] = { category = e.category }
            rows[#rows + 1] = '(?, ?, ?, ?, ?, IF(?, ?, NULL), IF(?, ?, NULL), ?)'
            local p = #params
            params[p + 1] = key
            params[p + 2] = e.category
            params[p + 3] = Cut(e.label or key, 128)
            params[p + 4] = value
            params[p + 5] = unit
            params[p + 6] = min and 1 or 0
            params[p + 7] = min or 0
            params[p + 8] = max and 1 or 0
            params[p + 9] = max or 0
            params[p + 10] = Cut(resource, 64)
            accepted = accepted + 1
            if #rows >= SEED_BATCH then send() end
        end
    end
    -- A seed whose category has no row yet gets one with multiplier 1: an operator who later takes the seed over
    -- into te_economy_item must not break the whole load with a missing category.
    for _, category in ipairs(EconomyKeys.categories(categories)) do
        MySQL.insert(CATEGORY_ENSURE, { category, category })
    end
    send()
    return accepted
end

--- price(key, context) of te_bridge's area "prices": keys of that area mapped by EconomyKeys.foreign, silent
--- when there is no price, because the caller then keeps its own.
local function BridgePrice(key)
    local mapped = EconomyKeys.foreign(key)
    if not mapped or not WaitLoaded() then return nil end
    local entry = Lookup(mapped)
    return entry and Effective(entry) or nil
end

--- seed(entries, resource) of te_bridge's area "prices".
local function BridgeSeed(entries, resource)
    resource = type(resource) == 'string' and resource ~= '' and resource or 'te_bridge'
    local result = Seed(resource, EconomyKeys.foreignSeeds(entries))
    return type(result) == 'number' and result or 0
end

exports('Price', Price)
exports('Value', Value)
exports('Multiplier', Multiplier)
exports('Prices', Prices)
exports('Revision', Revision)
exports('Reload', Reload)
exports('Seed', Seed)
exports('BridgePrice', BridgePrice)
exports('BridgeSeed', BridgeSeed)

-- For server/write.lua and server/admin.lua (same resource, loaded after this file).
TeEconomy.Load = Load
TeEconomy.Price = Price
TeEconomy.Cut = Cut
TeEconomy.Count = Count
TeEconomy.CATEGORY_ENSURE = CATEGORY_ENSURE
TeEconomy.UNITS = UNITS
function TeEconomy.Effective(entry) return Effective(entry) end
function TeEconomy.State() return state, seeds end
TeEconomy.Value = Value
TeEconomy.Multiplier = Multiplier
TeEconomy.Prices = Prices
TeEconomy.Reload = Reload

-- Prices for a client (client export Prices(prefix) in client/prices.lua), over TE.callback of te_bridge.
TE.callback.register('prices', function(_, prefix)
    if type(prefix) ~= 'string' or #prefix > 128 or not prefix:match(PREFIX_PATTERN) then return {} end
    return Prices(prefix)
end)

-- Loads when the stored revision differs from the loaded one.
local function Check()
    local ok, current = true, nil
    if loaded then
        ok, current = pcall(MySQL.scalar.await, 'SELECT revision FROM te_economy_state WHERE id = 1')
    end
    if not loaded or (ok and (tonumber(current) or 0) ~= state.revision) then
        local revision, err = Load()
        if revision then
            lastError = nil
            Log('catalog loaded: revision %d, %d entries, %d seeds', revision, Count(state.items), Count(seeds))
        elseif err ~= lastError then
            lastError = err
            Warn('loading failed, the previous state stays: %s', err)
        end
    end
end

-- A panel that wrote the tables sends te_bridge's config hint; the poll below stays the safety net when it is lost.
AddEventHandler('te_bridge:configChanged', function(resource, name)
    if resource == GetCurrentResourceName() and name == 'catalog' then CreateThread(Check) end
end)

CreateThread(function()
    TeEconomy.AwaitSchema()
    while true do
        Check()
        Wait(loaded and POLL_MS or 5000)
    end
end)
