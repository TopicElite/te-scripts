-- Workshop app: the orders of te_mechanic. The orders are read from te_mechanic's own table (te_mechanic_orders);
-- everything about characters and vehicles comes from te_bridge, so the app works on every framework.
-- te_mechanic bills straight from the bank account, so a billed order is always paid.
local APP = 'workshop'
local EXPORT_MAX = 200
local EXPORT_DAYS = 90
local WAIT_MS = 5000

-- Workshops of te_mechanic (job name -> { label, duty, coords, private }) with the entries of the own config on top. Asked
-- for each time: te_mechanic may start later or again with other workshops.
local function workshops()
    local list = {}
    if GetResourceState('te_mechanic') == 'started' then
        local ok, result = pcall(function() return exports.te_mechanic:GetWorkshops() end)
        for id, shop in pairs(ok and type(result) == 'table' and result or {}) do
            if type(shop) == 'table' then list[id] = shop end
        end
    end
    for id, own in pairs(Config.Workshops or {}) do
        local shop = {}
        for key, value in pairs(list[id] or {}) do shop[key] = value end
        for key, value in pairs(own) do shop[key] = value end
        list[id] = shop
    end
    return list
end

-- An export of te_mechanic without arguments; nil while it does not run or does not know it.
local function mechanic(name)
    if GetResourceState('te_mechanic') ~= 'started' then return nil end
    local ok, result = pcall(function() return exports.te_mechanic[name](exports.te_mechanic) end)
    return ok and result or nil
end

local function flag(value)
    return value == 1 or value == true
end

local function steps(raw)
    local out = {}
    if type(raw) ~= 'string' or raw == '' then return out end
    local ok, list = pcall(json.decode, raw)
    if not ok or type(list) ~= 'table' then return out end
    for _, step in ipairs(list) do
        if type(step) == 'table' then
            out[#out + 1] = {
                label = type(step.label) == 'string' and step.label or TE.locale('workshop_step'),
                variant = type(step.variant) == 'string' and step.variant or nil,
                state = type(step.state) == 'string' and step.state or 'pending',
            }
        end
    end
    return out
end

local function ownedVehicles(identifier)
    local p = promise.new()
    local ok = pcall(function()
        exports.te_bridge:getOwnedVehicles(identifier, function(list) p:resolve(type(list) == 'table' and list or {}) end)
    end)
    if not ok then return {} end
    SetTimeout(WAIT_MS, function() if p.state == 0 then p:resolve({}) end end)
    return Citizen.Await(p)
end

-- Names of the employees of the workshop jobs (offline ones included), for the mechanic of an order.
local function staffNames(jobs, names)
    for job in pairs(jobs) do
        local ok, list = pcall(function() return exports.te_bridge:getJobEmployees(job) end)
        for _, person in ipairs(ok and type(list) == 'table' and list or {}) do
            if person.id and type(person.name) == 'string' and person.name ~= '' then names[person.id] = person.name end
        end
    end
    return names
end

-- Online characters only: te_bridge has no lookup of an offline character's name.
local function onlineName(identifier, names)
    if names[identifier] ~= nil then return names[identifier] end
    local src = exports.te_bridge:getSourceByCharacterId(identifier)
    local name = src and exports.te_bridge:getCharacterName(src) or nil
    names[identifier] = type(name) == 'string' and name ~= '' and name or false
    return names[identifier]
end

local function trim(plate)
    return (tostring(plate or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

-- trimmed plate -> model from the framework's vehicle table: the model column, else the model hash in the properties
-- (ESX keeps nothing else), which only the client can turn into a name.
local function modelsByPlate(plates)
    local models = {}
    if #plates == 0 then return models end
    local spec = exports.te_bridge:getVehicleSchema()
    if not spec or not (spec.model or spec.props) then return models end
    local model = spec.model and ('`%s`'):format(spec.model) or ("JSON_UNQUOTE(JSON_EXTRACT(`%s`, '$.model'))"):format(spec.props)
    local sql = ('SELECT `%s` AS plate, %s AS model FROM `%s` WHERE `%s` IN (?)'):format(spec.plate, model, spec.table, spec.plate)
    local ok, rows = pcall(MySQL.query.await, sql, { plates })
    for _, row in ipairs(ok and rows or {}) do
        if row.model ~= nil and row.model ~= '' then models[trim(row.plate)] = tostring(row.model) end
    end
    return models
end

local function worksAt(xPlayer, shops)
    local job = xPlayer.job
    local shop = job and shops[job.name]
    return shop ~= nil and (tonumber(job.grade) or 0) >= (tonumber(shop.duty) or 0)
end

local function isBoss(xPlayer, shops)
    local job = xPlayer.job
    return job ~= nil and shops[job.name] ~= nil and job.boss == true
end

local function iso(unix)
    unix = tonumber(unix)
    return unix and os.date('!%Y-%m-%dT%H:%M:%SZ', math.floor(unix)) or nil
end

Tablet.Apps[APP] = {
    list = function(_, xPlayer)
        local rows = MySQL.query.await(
            'SELECT `id`, `workshop`, `plate`, `type`, `state`, `steps`, `price`, `deposit`, `billed_amount`, `custody`, `pickup`, `rush`, `mechanic`, UNIX_TIMESTAMP(`created_at`) AS `created_unix` FROM `te_mechanic_orders` WHERE `customer` = ? ORDER BY `id` DESC LIMIT 40',
            { xPlayer.identifier }) or {}

        local shops = workshops()
        local models = {}
        for _, vehicle in ipairs(#rows > 0 and ownedVehicles(xPlayer.identifier) or {}) do
            if vehicle.model ~= '' then models[trim(vehicle.plate)] = vehicle.model end
        end
        local jobs, unknown, asked = {}, {}, {}
        for _, row in ipairs(rows) do
            local shop, plate = shops[row.workshop], trim(row.plate)
            if row.mechanic and shop and not shop.private then jobs[row.workshop] = true end
            if not models[plate] and not asked[plate] then
                asked[plate] = true
                unknown[#unknown + 1] = row.plate
            end
        end
        for plate, model in pairs(modelsByPlate(unknown)) do models[plate] = model end
        local names = staffNames(jobs, {})

        local list = {}
        for i, row in ipairs(rows) do
            local shop = shops[row.workshop]
            local private = not shop or shop.private == true
            list[i] = {
                id = row.id,
                plate = row.plate,
                model = models[trim(row.plate)],
                shop = not private and shop.label or TE.locale('workshop_private'),
                route = not private and shop.coords and row.workshop or nil,
                type = row.type,
                state = row.state,
                rush = flag(row.rush),
                custody = flag(row.custody),
                pickup = flag(row.pickup),
                price = tonumber(row.price) or 0,
                deposit = tonumber(row.deposit) or 0,
                billed = tonumber(row.billed_amount) or 0,
                payment = row.state == 'billed' and 'paid' or nil,
                -- a private workshop keeps its people to itself; the page then only says that somebody has the order
                mechanic = row.mechanic and not private and (names[row.mechanic] or onlineName(row.mechanic, names)) or nil,
                assigned = row.mechanic ~= nil,
                -- Milliseconds since the epoch (UTC); the page shows the player's zone.
                created = row.created_unix and math.floor(tonumber(row.created_unix) * 1000) or nil,
                steps = steps(row.steps),
            }
        end
        return { ok = true, data = { orders = list, staff = worksAt(xPlayer, shops), boss = isBoss(xPlayer, shops),
            keepsDeposit = mechanic('DepositKeptOnCancel') == true } }
    end,

    -- The customer cancels his own order; te_mechanic decides and says why not.
    cancel = function(src, _, a)
        local id = math.tointeger(tonumber(a.id))
        if not id or GetResourceState('te_mechanic') ~= 'started' then return { ok = false, reason = 'error' } end
        local ok, done, why = pcall(function() return exports.te_mechanic:CancelOwnOrder(src, id) end)
        if not ok or done ~= true then return { ok = false, reason = 'refused', text = ok and type(why) == 'string' and why or nil } end
        return { ok = true }
    end,

    export = function(src, xPlayer, a)
        local job = xPlayer.job and xPlayer.job.name
        local shops = workshops()
        local shop = job and shops[job]
        if not shop or not isBoss(xPlayer, shops) then return { ok = false, reason = 'error' } end
        if not Social.Rate(src, 'workshop:export', 250) then return { ok = false, reason = 'busy' } end

        local days = math.max(1, math.min(EXPORT_DAYS, math.floor(tonumber(a.days) or 30)))
        local rows = MySQL.query.await(([[
            SELECT `id`, `plate`, `customer`, `mechanic`, `type`, `state`, `steps`, `price`, `deposit`, `billed_amount`, `discount`, `rush`,
                   UNIX_TIMESTAMP(`created_at`) AS `created_unix`, UNIX_TIMESTAMP(`updated_at`) AS `updated_unix`
            FROM `te_mechanic_orders` WHERE `workshop` = ? AND `created_at` >= NOW() - INTERVAL ? DAY AND `id` < ? ORDER BY `id` DESC LIMIT %d
        ]]):format(EXPORT_MAX + 1), { job, days, math.floor(tonumber(a.before) or 2147483647) }) or {}

        local more = #rows > EXPORT_MAX
        local plates, seen = {}, {}
        for i = 1, math.min(#rows, EXPORT_MAX) do
            local plate = rows[i].plate
            if not seen[plate] then
                seen[plate] = true
                plates[#plates + 1] = plate
            end
        end

        local names = staffNames({ [job] = true }, {})
        local models = modelsByPlate(plates)

        local list = {}
        for i = 1, math.min(#rows, EXPORT_MAX) do
            local row = rows[i]
            list[i] = {
                id = row.id,
                plate = row.plate,
                model = models[trim(row.plate)],
                customer = onlineName(row.customer, names) or nil,
                mechanic = row.mechanic and names[row.mechanic] or nil,
                type = row.type,
                state = row.state,
                rush = flag(row.rush),
                discount = flag(row.discount),
                price = tonumber(row.price) or 0,
                deposit = tonumber(row.deposit) or 0,
                billed = tonumber(row.billed_amount) or 0,
                -- ISO in UTC with Z, so the file says which zone it is in.
                created = iso(row.created_unix),
                updated = iso(row.updated_unix),
                steps = steps(row.steps),
            }
        end
        return { ok = true, data = { workshop = shop.label or xPlayer.job.label or job, days = days, orders = list, more = more } }
    end,

    route = function(_, _, a)
        local shop = type(a.workshop) == 'string' and workshops()[a.workshop]
        if not shop or shop.private or not shop.coords then return { ok = false, reason = 'error' } end
        return { ok = true, x = shop.coords.x, y = shop.coords.y }
    end,
}
