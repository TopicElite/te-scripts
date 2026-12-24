local RES = GetCurrentResourceName()

local defaults = nil   -- key -> value from the settings, when te_economy does not run

local function defaultPrices()
    if not defaults then
        defaults = {}
        for _, entry in ipairs(Economy.Entries()) do defaults[entry.key] = entry.value end
    end
    return defaults
end

--- Price of a key: from te_economy (an own script, optional) when it runs, else from the settings.
function Economy.Price(key)
    if GetResourceState('te_economy') ~= 'started' then return defaultPrices()[key] end
    local ok, value = pcall(function()
        return exports.te_economy:Price(key)
    end)
    if not ok then
        Log.Error(RES, 'te_economy is not reachable for %s: %s', key, tostring(value))
        return defaultPrices()[key]
    end
    return tonumber(value) or defaultPrices()[key]
end

-- The client asks for the prices of the settings when te_economy does not run.
TE.callback.register('economyDefaults', function()
    return defaultPrices()
end)

function Economy.Entries()
    local list = {}

    local function add(key, category, label, value, unit, min, max)
        if type(value) ~= 'number' then return end
        list[#list + 1] = { key = key, category = category, label = label, value = value, unit = unit, min = min, max = max }
    end

    local keys = Economy.Keys
    add(keys.sell, 'fee', 'House sale: refund in % of the price', Config.SellFee, 'pct', 0, 100)
    add(keys.provision, 'fee', 'House purchase: agent commission in % of the price', Config.ProvisionFee, 'pct', 0, 100)

    for _, row in ipairs(Config.Alarm) do
        if row.stage > 0 then
            add(Economy.AlarmKey(row.stage), 'shop', ('House: alarm system stage %d'):format(row.stage), row.price, 'usd', 0)
        end
    end

    add(keys.warehouseSecond, 'shop', 'House: second stash', Config.Warehouse.second.price, 'usd', 0)
    for _, row in ipairs(Config.Warehouse.types) do
        add(Economy.WarehouseKey(row.interior), 'shop', ('House: stash upgrade per level (%s)'):format(row.interior), row.price, 'usd', 0)
    end

    local upkeep = Config.Upkeep
    add(keys.plant, 'fee', 'Upkeep: replace a dead plant', upkeep.plant.replacePrice, 'usd', 0)
    add(keys.craftsmanMinor, 'fee', 'Upkeep: craftsman, minor defect', upkeep.defects.craftsman.minor, 'usd', 0)
    add(keys.craftsmanMajor, 'fee', 'Upkeep: craftsman, major defect', upkeep.defects.craftsman.major, 'usd', 0)
    for _, pack in ipairs(upkeep.power.packages) do
        add(Economy.PowerKey(pack.days), 'fee', ('Upkeep: power %d days'):format(pack.days), pack.price, 'usd', 0)
    end

    for _, row in ipairs(Config.Garage.halls) do
        add(Economy.GarageKey(row.hall), 'shop', ('House garage: %s'):format(row.label), row.price, 'usd', 0)
    end
    add(Economy.GarageFloorKey(), 'shop', 'House garage: another floor', Config.Garage.floorPrice, 'usd', 0)
    add(Economy.GarageShareKey(), 'fee', 'House garage: share of the office in % of the price', Config.Garage.agencyShare, 'pct', 0, 100)

    for _, category in ipairs(Config.Catalog or {}) do
        for _, item in ipairs(category.items or {}) do
            if not item.reward then
                add(Economy.FurnitureKey(item.model), 'shop', ('Furniture: %s'):format(item.label), item.price, 'usd', 0)
            end
        end
    end

    return list
end

local function seed()
    if GetResourceState('te_economy') ~= 'started' then return end
    local ok, err = pcall(function()
        exports.te_economy:Seed(RES, Economy.Entries())
    end)
    if not ok then Log.Error(RES, 'seeding te_economy failed: %s', tostring(err)) end
end

AddEventHandler('onServerResourceStart', function(resource)
    if resource == 'te_economy' or resource == RES then seed() end
end)
