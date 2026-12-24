Economy = {
    Keys = {
        sell            = 'housing.sell_pct',
        provision       = 'housing.provision_pct',
        warehouseSecond = 'housing.warehouse.second',
        plant           = 'housing.upkeep.plant_replace',
        craftsmanMinor  = 'housing.upkeep.craftsman_minor',
        craftsmanMajor  = 'housing.upkeep.craftsman_major',
    },
}

function Economy.AlarmKey(stage)
    return 'housing.alarm.stage_' .. tostring(stage)
end

function Economy.WarehouseKey(interior)
    return 'housing.warehouse.upgrade_' .. tostring(interior)
end

function Economy.PowerKey(days)
    return ('housing.upkeep.power_%dd'):format(days)
end

function Economy.GarageKey(hall)
    return 'housing.garage.' .. tostring(hall)
end

function Economy.GarageFloorKey()
    return 'housing.garage.floor'
end

function Economy.GarageShareKey()
    return 'housing.garage.agency_pct'
end

function Economy.FurnitureKey(model)
    return 'housing.furniture.' .. tostring(model)
end
