Cleaning = {}

-- Clean a vehicle without an order.
--
-- Via the target eye on the vehicle, for anyone with a workshop job. No order,
-- no paint booth, no invoice - the quick wipe in between.
--
-- The paid 'vehicle wash' (Config.Services.special) remains alongside and
-- does something else: a walk around the car, in the booth, with a price. Both
-- end at the same point, namely 'Repairs.apply(vehicle, dirt)' - there is
-- exactly ONE place that defines what "clean" means.

local busy = false

local function config()
    return Config.Cleaning or {}
end

local function currentWorkshop()
    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}
    local jobName = playerData.job and playerData.job.name

    if jobName and Config.Workshops[jobName] then return jobName end
    return nil
end

--- Is there anything to do on the vehicle at all?
---
--- GTA counts dirt from 0 to 15. Below half a point there is no visible
--- difference, and eight seconds of wiping a clean car is wasted time.
local function isDirty(vehicle)
    return GetVehicleDirtLevel(vehicle) > 0.5
end

function Cleaning.run(vehicle)
    if busy then return end
    if not config().enabled then return end

    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        return Notify.error('general.vehicle_not_found')
    end

    if not isDirty(vehicle) then
        return Notify.info('cleaning.already_clean')
    end

    busy = true

    local release = Carry.holdStill()
    local anim = config().anim or {}

    local done = Progress.run({
        duration = config().duration or 8000,
        label = L('cleaning.working'),
        disable = { move = true, car = true, combat = true },
        anim = { dict = anim.dict, clip = anim.clip, flag = anim.flag },

        -- Turned towards the vehicle, not the direction he came from.
        face = vehicle,

        -- Cancellable: during the eight seconds nothing is booked and nothing
        -- installed, so there is nothing to undo. Whoever notices they are at
        -- the wrong vehicle should not have to wait - same reasoning as for
        -- the readout.
        cancel = true,
    })

    release()
    busy = false

    if not done then return Notify.info('cleaning.cancelled') end

    -- The vehicle may have been driven away during the eight seconds.
    if not DoesEntityExist(vehicle) then
        return Notify.error('general.vehicle_not_found')
    end

    Repairs.apply(vehicle, 'dirt')
    Log.debug('Vehicle %s cleaned by hand', Const.Plate(GetVehicleNumberPlateText(vehicle)))

    Notify.success('cleaning.done')
end

local function register()
    if not config().enabled then return end
    if not Target.isAvailable() then return end

    Target.addVehicleOptions({
        {
            name = 'te_mechanic_clean_vehicle',
            label = L('cleaning.option'),
            icon = 'fa-solid fa-spray-can-sparkles',
            distance = config().distance or 2.5,
            onSelect = function(data) Cleaning.run(data and data.entity) end,

            -- Only for workshop staff. Whether the car is dirty at all is NOT
            -- checked here: 'canInteract' runs while you look at it, and a
            -- menu entry that disappears when you look slightly away feels
            -- broken. The message comes on click.
            canInteract = currentWorkshop,
        },
    })
end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    CreateThread(function()
        TE.waitForBridge() -- targets, see client/stations/targets.lua
        register()
    end)
end)
