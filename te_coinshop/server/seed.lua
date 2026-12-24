-- Catalogue and Tebex packages from the config (`catalog`, `packages`) for servers without the panel. They go
-- into the tables only while those are empty: once a table holds rows (from here, the panel or SQL) it is the
-- truth and the file is not read again, so nothing the panel changed is ever overwritten.
-- The normalize functions are pure Lua, tested in src/test/lua/te_coinshop_seed_test.lua.

CoinshopSeed = {}

local MAX_PRICE = 1000000
local MAX_COINS = 1000000
local MAX_STORAGE = 1000000

local function text(value, max)
    if type(value) ~= 'string' then return nil end
    value = value:match('^%s*(.-)%s*$')
    if value == '' or #value > max then return nil end
    return value
end

local function whole(value, min, max)
    value = tonumber(value)
    if not value or value ~= math.floor(value) or value < min or value > max then return nil end
    return value
end

local function flag(value, default)
    if value == nil then return default end
    return value == true
end

--- One vehicle of the config → a row, or nil and the reason.
function CoinshopSeed.item(raw)
    if type(raw) ~= 'table' then return nil, 'not a table' end
    local model = type(raw.model) == 'string' and raw.model:match('^[%w_]+$') and #raw.model <= 40 and raw.model
    if not model then return nil, 'model must be 1-40 letters, digits or _' end
    local label = text(raw.label or model, 80)
    if not label then return nil, 'label must be 1-80 characters' end
    local price = whole(raw.price, 0, MAX_PRICE)
    if not price then return nil, ('price must be a whole number from 0 to %d'):format(MAX_PRICE) end
    local discount = whole(raw.discount or 0, 0, 100)
    if not discount then return nil, 'discount must be 0-100' end
    local stock = whole(raw.stock or -1, -1, MAX_COINS)
    if not stock then return nil, 'stock must be -1 (unlimited) or more' end
    local storage = whole(raw.storage or 0, 0, MAX_STORAGE)
    if not storage then return nil, 'storage must be 0 or more' end
    local image = raw.image
    if image == nil or image == '' then
        image = nil
    elseif type(image) ~= 'string' or #image > 255 or not image:match('^https://[%w%.%-]+/?%S*$') then
        return nil, 'image must be an https:// address'
    end
    return {
        model = model, label = label, price = price, discount = discount, stock = stock, storage = storage,
        image = image, testdrive = flag(raw.testdrive, true), enabled = flag(raw.enabled, true),
    }
end

--- `catalog` of the config → { { label, enabled, items = { row… } } }, problems (texts for the console).
function CoinshopSeed.catalog(list)
    local categories, problems = {}, {}
    if type(list) ~= 'table' then return categories, problems end
    for i, raw in ipairs(list) do
        local label = type(raw) == 'table' and text(raw.label, 40)
        if not label then
            problems[#problems + 1] = ('catalog[%d]: label must be 1-40 characters'):format(i)
        else
            local items = {}
            for j, rawItem in ipairs(type(raw.items) == 'table' and raw.items or {}) do
                local item, why = CoinshopSeed.item(rawItem)
                if item then
                    items[#items + 1] = item
                else
                    problems[#problems + 1] = ('catalog[%d].items[%d]: %s'):format(i, j, why)
                end
            end
            categories[#categories + 1] = { label = label, enabled = flag(raw.enabled, true), items = items }
        end
    end
    return categories, problems
end

--- `packages` of the config → { { id, label, coins, enabled } }, problems. A Tebex package id counts once.
function CoinshopSeed.packages(list)
    local rows, problems, seen = {}, {}, {}
    if type(list) ~= 'table' then return rows, problems end
    for i, raw in ipairs(list) do
        local id = type(raw) == 'table' and whole(raw.id, 1, math.maxinteger)
        local label = id and text(raw.label, 80)
        local coins = label and whole(raw.coins, 1, MAX_COINS)
        if not id then
            problems[#problems + 1] = ('packages[%d]: id must be the Tebex package id'):format(i)
        elseif seen[id] then
            problems[#problems + 1] = ('packages[%d]: id %d is listed twice'):format(i, id)
        elseif not label then
            problems[#problems + 1] = ('packages[%d]: label must be 1-80 characters'):format(i)
        elseif not coins then
            problems[#problems + 1] = ('packages[%d]: coins must be 1-%d'):format(i, MAX_COINS)
        else
            seen[id] = true
            rows[#rows + 1] = { id = id, label = label, coins = coins, enabled = flag(raw.enabled, true) }
        end
    end
    return rows, problems
end

--- Whether the config may fill a table: only an empty one, and only when the config has something to give.
function CoinshopSeed.shouldSeed(rowsInTable, rowsInConfig)
    return (tonumber(rowsInTable) or 0) == 0 and (rowsInConfig or 0) > 0
end

local function count(tableName)
    return tonumber(MySQL.scalar.await(('SELECT COUNT(*) FROM `%s`'):format(tableName))) or 0
end

local function report(problems)
    for _, problem in ipairs(problems) do print(('^3[te_coinshop] config %s, skipped^0'):format(problem)) end
end

local function seedCatalog()
    local categories, problems = CoinshopSeed.catalog(Config.catalog)
    report(problems)
    local present = count('te_coinshop_categories') + count('te_coinshop_items')
    if not CoinshopSeed.shouldSeed(present, #categories) then return end
    local items = 0
    for i, category in ipairs(categories) do
        local id = MySQL.insert.await('INSERT INTO `te_coinshop_categories` (`label`, `sort`, `enabled`) VALUES (?, ?, ?)',
            { category.label, i * 10, category.enabled and 1 or 0 })
        for j, it in ipairs(category.items) do
            MySQL.insert.await([[
                INSERT INTO `te_coinshop_items` (`category_id`, `model`, `label`, `vtype`, `price`, `discount`, `stock`, `image`,
                    `storage`, `testdrive`, `enabled`, `sort`) VALUES (?, ?, ?, 'car', ?, ?, ?, ?, ?, ?, ?, ?)
            ]], { id, it.model, it.label, it.price, it.discount, it.stock, it.image, it.storage,
                it.testdrive and 1 or 0, it.enabled and 1 or 0, j * 10 })
            items = items + 1
        end
    end
    print(('[te_coinshop] catalogue taken from the config: %d categories, %d vehicles.'):format(#categories, items))
end

local function seedPackages()
    local rows, problems = CoinshopSeed.packages(Config.packages)
    report(problems)
    if not CoinshopSeed.shouldSeed(count('te_coinshop_packages'), #rows) then return end
    for _, p in ipairs(rows) do
        MySQL.insert.await('INSERT INTO `te_coinshop_packages` (`id`, `label`, `coins`, `enabled`) VALUES (?, ?, ?, ?)',
            { p.id, p.label, p.coins, p.enabled and 1 or 0 })
    end
    print(('[te_coinshop] Tebex packages taken from the config: %d.'):format(#rows))
end

--- Runs once the tables exist (server/db.lua), before the shop reports ready.
function CoinshopSeed.run()
    local ok, err = pcall(function()
        seedCatalog()
        seedPackages()
    end)
    if not ok then print(('^1[te_coinshop] taking catalogue or packages from the config failed: %s^0'):format(tostring(err))) end
end
