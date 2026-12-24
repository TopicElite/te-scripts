Economy = {}

local VEHICLE_PREFIX = 'dealership.vehicle.'
local DEFAULT_VALUE = 'workshop.vehicle_value.default'
local SERVICE_KEYS = { inspection = 'workshop.inspection' }
local HASH_SPACE = 4294967296

local SCALARS = {
    { key = 'workshop.min_service_price', label = 'Minimum price per service', unit = 'usd', path = { 'minServicePrice' } },
    { key = 'workshop.deposit.percent', label = 'Deposit in percent (mode percent)', unit = 'pct', min = 0, max = 100, path = { 'deposit', 'percent' } },
    { key = 'workshop.deposit.amount', label = 'Fixed deposit (mode fixed)', unit = 'usd', path = { 'deposit', 'amount' } },
    { key = 'workshop.deposit.min', label = 'Deposit at least (0 = off)', unit = 'usd', path = { 'deposit', 'min' } },
    { key = 'workshop.deposit.max', label = 'Deposit at most (0 = off)', unit = 'usd', path = { 'deposit', 'max' } },
    { key = 'workshop.deposit.min_order', label = 'Deposit only from order value', unit = 'usd', path = { 'deposit', 'minOrder' } },
    { key = 'workshop.surcharge.fallback', label = 'Surcharge for roadside repair', unit = 'pct', min = 0, path = { 'surcharge', 'fallback' } },
    { key = 'workshop.surcharge.rush', label = 'Rush surcharge', unit = 'pct', min = 0, path = { 'surcharge', 'rush' } },
    { key = 'workshop.discount.regular', label = 'Regular customer discount', unit = 'pct', min = 0, max = 100, path = { 'discount', 'regular' } },
    { key = 'workshop.workshop_share', label = 'Share of every payment for the workshop account', unit = 'pct', min = 0, max = 100, path = { 'workshopShare' } },
    { key = 'workshop.towing', label = 'Towing fee', unit = 'usd', path = { 'towingFee' }, standalone = true },
}

local resource = GetCurrentResourceName()
local bindings = {}
local seeds = {}
local missing = {}
local vehicles = {}
local defaultValue = nil
local revision = nil
local reported = nil

local function serviceKey(serviceId)
    return SERVICE_KEYS[serviceId] or ('workshop.service.' .. serviceId)
end

local function partKey(item, tier)
    return tier and ('workshop.part.%s.%s'):format(item, tier) or ('workshop.part.' .. item)
end

local function bind(entry, target, field)
    entry.target, entry.field = target, field
    bindings[#bindings + 1] = entry
    seeds[#seeds + 1] = {
        key = entry.key, category = entry.category or 'workshop', label = entry.label,
        value = entry.value, unit = entry.unit or 'usd', min = entry.min, max = entry.max,
    }
end

local function collect()
    bind({ key = DEFAULT_VALUE, category = 'vehicle', label = 'Vehicle value without dealership price (workshop)',
        value = Config.Pricing.referenceValue })

    for _, scalar in ipairs(SCALARS) do
        local target = Config.Pricing
        for i = 1, #scalar.path - 1 do target = target[scalar.path[i]] end
        local field = scalar.path[#scalar.path]

        bind({ key = scalar.key, label = scalar.label, unit = scalar.unit, min = scalar.min,
            max = scalar.max, value = target[field] }, target, field)
    end

    local labels, ids = {}, {}
    for _, services in pairs(Config.Services) do
        for serviceId, service in pairs(services) do
            ids[#ids + 1] = serviceId
            labels[service.label] = (labels[service.label] or 0) + 1
        end
    end
    table.sort(ids)

    for _, serviceId in ipairs(ids) do
        local service = Pricing.findService(serviceId)
        local label = service.label
        if labels[label] > 1 then label = ('%s (%s)'):format(label, serviceId) end

        bind({ key = serviceKey(serviceId), label = 'Workshop: ' .. label,
            value = service.price or 0 }, service, 'price')
    end

    local items = {}
    for item in pairs(Config.Parts) do items[#items + 1] = item end
    table.sort(items)

    for _, item in ipairs(items) do
        local part = Config.Parts[item]
        bind({ key = partKey(item), label = 'Part value: ' .. part.label, value = part.buyPrice },
            part, 'buyPrice')

        for _, entry in ipairs(part.tiers or {}) do
            bind({ key = partKey(item, entry.tier), label = 'Part value: ' .. entry.label,
                value = entry.buyPrice or part.buyPrice }, entry, 'buyPrice')
        end
    end
end

local function economyRunning()
    return GetResourceState('te_economy') == 'started'
end

-- te_economy can stop between two refreshes; an export into a stopped resource would only fail inside the pcall.
local function read(key)
    if not economyRunning() then return nil end
    local ok, value = pcall(function() return exports.te_economy:Price(key) end)
    value = ok and tonumber(value) or nil
    if value and value >= 0 then return value end
    return nil
end

local function readVehicles()
    local map, count = {}, 0
    if not economyRunning() then return map, count end
    local ok, list = pcall(function() return exports.te_economy:Prices(VEHICLE_PREFIX) end)
    if not ok or type(list) ~= 'table' then return map, count end

    for key, value in pairs(list) do
        value = tonumber(value)
        if type(key) == 'string' and value and value > 0 then
            map[joaat(key:sub(#VEHICLE_PREFIX + 1)) % HASH_SPACE] = value
            count = count + 1
        end
    end

    return map, count
end

local function report(count)
    local list = {}
    for key in pairs(missing) do list[#list + 1] = key end
    table.sort(list)

    local text = table.concat(list, ', ')
    if text == reported then return end
    reported = text

    if #list == 0 then
        Log.debug('Catalog: all %d values present, %d vehicle values from the dealership (revision %s)',
            #bindings, count, tostring(revision))
    else
        local shown = table.concat(list, ', ', 1, math.min(#list, 15))
        if #list > 15 then shown = shown .. ', …' end

        Log.warn('Catalog: %d of %d values missing, affected services are locked: %s',
            #list, #bindings, shown)
    end
end

function Economy.refresh()
    -- te_economy is optional: without it the config prices stand and nothing is locked.
    if not economyRunning() then
        missing, vehicles, defaultValue = {}, {}, nil
        if reported ~= false then
            reported = false
            Log.debug('te_economy is not running: prices come from the settings')
        end
        return
    end

    local now = {}

    for _, binding in ipairs(bindings) do
        local value = read(binding.key)
        if value == nil then
            now[binding.key] = true
        elseif binding.target then
            binding.target[binding.field] = value
        else
            defaultValue = value
        end
    end

    if now[DEFAULT_VALUE] then defaultValue = nil end

    local count
    vehicles, count = readVehicles()
    missing = now
    revision = GlobalState.economyRev
    report(count)
end

function Economy.seed()
    if not economyRunning() then return false end
    local ok, err = pcall(function() return exports.te_economy:Seed(resource, seeds) end)
    if not ok then
        Log.warn('Seeds to te_economy did not go through: %s', tostring(err))
    end
    return ok
end

function Economy.ready()
    if missing[DEFAULT_VALUE] then return false end

    for _, scalar in ipairs(SCALARS) do
        if not scalar.standalone and missing[scalar.key] then return false end
    end
    return true
end

function Economy.servicePriced(serviceId, service)
    service = service or Pricing.findService(serviceId)
    if not service or missing[serviceKey(serviceId)] then return false end
    if not Economy.ready() then return false end

    for item in pairs(service.parts or {}) do
        if missing[partKey(item)] then return false end
    end

    local consumes = service.consumes
    if consumes and consumes.item and missing[partKey(consumes.item, consumes.tier)] then
        return false
    end

    return true
end

function Economy.allPriced(serviceIds)
    for _, serviceId in ipairs(serviceIds or {}) do
        if not Economy.servicePriced(serviceId) then return false end
    end
    return true
end

function Economy.vehicleValue(model)
    model = tonumber(model)
    if model then
        local value = vehicles[math.floor(model) % HASH_SPACE]
        if value then return value end
    end
    return defaultValue
end

function Economy.towingFee()
    if missing['workshop.towing'] then return nil end
    return Config.Pricing.towingFee
end

collect()

AddStateBagChangeHandler('economyRev', 'global', function(_, _, value)
    if value ~= revision then SetTimeout(250, Economy.refresh) end
end)

AddEventHandler('onResourceStart', function(started)
    if started ~= 'te_economy' then return end

    SetTimeout(1000, function()
        Economy.seed()
        Economy.refresh()
    end)
end)

CreateThread(function()
    Economy.seed()
    Economy.refresh()

    Wait(2000)
    Economy.refresh()

    -- Safety net only: a price change arrives through the `economyRev` state bag handler and a
    -- te_economy start through onResourceStart (both above). This catches a missed one, so minutes
    -- are enough; a refresh reads every price through a te_economy export.
    while true do
        Wait(300000)
        if next(missing) or GlobalState.economyRev ~= revision then Economy.refresh() end
    end
end)
