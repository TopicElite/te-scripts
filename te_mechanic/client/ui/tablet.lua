local function currentWorkshop()
    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}
    local jobName = playerData.job and playerData.job.name

    if jobName and Config.Workshops[jobName] then return jobName end
    return nil
end

local function openTablet()
    local workshopId = currentWorkshop()

    if not workshopId then
        return Notify.error('general.no_permission')
    end
    Nui.open(workshopId)
end

-- The work happens at the car, the counter is somewhere else entirely. At the
-- vehicle the mechanic gets its job card, not the whole board.
local function openOrderAtVehicle(data)
    local workshopId = currentWorkshop()
    if not workshopId then return Notify.error('general.no_permission') end

    local vehicle = data and data.entity
    if not vehicle or not DoesEntityExist(vehicle) then
        return Notify.error('general.vehicle_not_found')
    end

    Nui.openOrder(workshopId, Const.Plate(GetVehicleNumberPlateText(vehicle)))
end

Command('tuning', function()
    Catalog.open()
end)

local function registerVehicleTarget()
    if not Target.isAvailable() then return end

    Target.addVehicleOptions({
        {
            name = 'te_mechanic_order_at_vehicle',
            label = L('order.open_at_vehicle'),
            icon = 'fa-solid fa-clipboard-list',
            distance = Config.InteractionDistance,
            onSelect = openOrderAtVehicle,
            canInteract = currentWorkshop,
        },
    })
end

local function catalogOption(name, workshopId, index)
    return {
        name = name,
        label = L('catalog.option'),
        icon = 'fa-solid fa-palette',
        onSelect = function() Catalog.open(workshopId, index) end,
    }
end

local function registerCounterTargets()
    if not Target.isAvailable() then return end

    for id, workshop in pairs(Config.Workshops) do
        local points = Const.CatalogPoints(workshop)

        if workshop.counter then
            local options = {
                {
                    name = 'te_mechanic_counter_' .. id,
                    label = workshop.label,
                    icon = 'fa-solid fa-screwdriver-wrench',
                    onSelect = openTablet,
                    canInteract = currentWorkshop,
                },
            }

            if #points == 0 then
                options[#options + 1] = catalogOption('te_mechanic_catalog_' .. id)
            end

            Target.addSphere('counter_' .. id, vector3(
                workshop.counter.x, workshop.counter.y, workshop.counter.z),
                Config.InteractionDistance, options)
        end

        for index, point in ipairs(points) do
            Target.addSphere(('catalog_%s_%d'):format(id, index),
                vector3(point.x, point.y, point.z), Config.InteractionDistance, {
                    catalogOption(('te_mechanic_catalog_%s_%d'):format(id, index), id, index),
                })
        end
    end
end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    CreateThread(function()
        TE.waitForBridge() -- targets, see client/stations/targets.lua
        registerCounterTargets()
        registerVehicleTarget()
    end)
end)
