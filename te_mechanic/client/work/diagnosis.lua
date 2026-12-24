Diagnosis = {}

local device = nil

-- Is an estimate currently on screen?
--
-- Needed for the case where the mechanic sends it TO HIMSELF: the estimate
-- window opens while the diagnosis window closes - and closing that one took
-- away the NUI focus the new window had just taken. Result: a window without
-- a mouse.
local offerOpen = false

local function attachDevice()
    if device then return end

    local scanner = Config.Carry.scanner
    local model = joaat(scanner.model)
    if not TE.requestModel(model, 3000) then return end

    local ped = PlayerPedId()
    device = CreateObject(model, GetEntityCoords(ped), true, true, false)

    AttachEntityToEntity(device, ped,
        GetPedBoneIndex(ped, scanner.bone or Config.Carry.defaultBone),
        scanner.pos.x, scanner.pos.y, scanner.pos.z,
        scanner.rot.x, scanner.rot.y, scanner.rot.z,
        true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
end

local function detachDevice()
    if not device then return end
    DeleteEntity(device)
    device = nil
end

function Diagnosis.report(vehicle)
    local windows, doors, tires, headlights = 0, 0, 0, 0

    -- Only the windows the model actually has. Otherwise a coupe gets eight
    -- broken windows on the bill, two of which never existed.
    for _, index in ipairs(Repairs.windows(vehicle)) do
        if not IsVehicleWindowIntact(vehicle, index) then windows = windows + 1 end
    end
    for _, index in ipairs(Repairs.doors(vehicle)) do
        if IsVehicleDoorDamaged(vehicle, index) then doors = doors + 1 end
    end

    -- Tyres via a set and not a counter: a wheel that came off can also be
    -- reported as burst, and then it would be on the bill twice.
    --
    -- Missing wheels must be checked too, not only burst tyres - otherwise the
    -- readout misses exactly the damage te_mechanic itself causes in a crash
    -- (client/vehicle/damage.lua).
    local damaged = {}

    for index = 0, 7 do
        if IsVehicleTyreBurst(vehicle, index, false) then damaged[index] = true end
    end
    for _, index in ipairs(Damage.missingWheels(vehicle)) do
        damaged[index] = true
    end
    for _ in pairs(damaged) do tires = tires + 1 end
    if GetIsLeftVehicleHeadlightDamaged(vehicle) then headlights = headlights + 1 end
    if GetIsRightVehicleHeadlightDamaged(vehicle) then headlights = headlights + 1 end

    return {
        engineHealth = GetVehicleEngineHealth(vehicle),
        bodyHealth   = GetVehicleBodyHealth(vehicle),
        paint        = Damage.paintLevel(),
        windows      = windows,
        doors        = doors,
        tires        = tires,
        headlights   = headlights,
        vehicleClass = GetVehicleClass(vehicle),
        -- The NetId, not the value: what the car is worth is decided by the
        -- server (server/vehicle/valuation.lua). A fixed 50000 here made the
        -- estimate the same for small cars and supercars - and it differed
        -- from the later invoice.
        netId = NetworkGetNetworkIdFromEntity(vehicle),
    }
end

function Diagnosis.run()
    local coords = GetEntityCoords(PlayerPedId())
    local vehicle = ClosestVehicle(coords)

    if not vehicle or vehicle == 0
        or #(coords - GetEntityCoords(vehicle)) > Config.VehicleDistance then
        return Notify.error('general.vehicle_not_found')
    end

    attachDevice()

    local finished = Progress.run({
        duration = 12000,
        label = L('diagnosis.running'),
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'amb@world_human_seat_wall_tablet@female@base', clip = 'base' },
        face = vehicle,

        -- Cancellable: reading out books nothing and fits nothing, so there
        -- is nothing to undo. Twelve seconds without a way out is too long -
        -- whoever notices they are at the wrong vehicle should not have to wait.
        cancel = true,
    })

    detachDevice()

    if not finished then
        Notify.info('diagnosis.cancelled')
        return
    end

    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))
    local response = TE.callback.await('te_mechanic:diagnose', plate, Diagnosis.report(vehicle))

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    -- Reset the flag before a new diagnosis window opens.
    --
    -- 'offerOpen' is a switch, and it is only turned off in two places
    -- ('estimateAnswer', 'estimateClose'). If it got stuck for any reason,
    -- 'diagnosisClose' refused EVERY focus release from then on - and the
    -- player could not get out of the window without reconnecting.
    --
    -- This is the right place for it: whoever opens a new diagnosis has no
    -- estimate open any more. So a stuck switch repairs itself on the next
    -- job.
    offerOpen = false

    local message = {
        action = 'diagnosis',
        plate  = plate,
        faults = response.faults,
        services = response.services,
        total  = response.total,

        -- The towing fee of the continuable towing order
        -- (server/modules/repair.lua). It is already included in 'total'; as
        -- its own field the diagnosis window also shows it as a separate line.
        --
        -- The customer's estimate always listed the fee, but the mechanic's
        -- side did not - so the total in the diagnosis window was exactly the
        -- fee below what was sent a second later.
        towing = response.towing,
    }

    if Nui.inTablet(message) then return end

    Page.focus()
    Page.send(message)
end

--- Send the estimate to a recipient nearby.
---
--- Vehicle class and NetId come from here so the server calculates with the
--- same car the mechanic has in front of him - same reasoning as for
--- 'Diagnosis.createOrder' below.
function Diagnosis.sendEstimate(request)
    if type(request) ~= 'table' then return false end

    local vehicle = Work.vehicleForPlate(request.plate)

    local response = TE.callback.await('te_mechanic:sendEstimate', {
        plate        = request.plate,
        services     = request.services,
        faults       = request.faults,
        target       = tonumber(request.target),
        discount     = tonumber(request.discount) or 0,
        vehicleClass = vehicle and GetVehicleClass(vehicle) or nil,
        netId        = vehicle and NetworkGetNetworkIdFromEntity(vehicle) or nil,
    })

    if not response or not response.ok then
        Notify.error(response and response.reason or 'general.internal_error')
        return false
    end

    local estimate = response.estimate

    -- Staff price beats any discount: the amount IS already the cost price, a
    -- percentage on top would be a loss. Whoever entered one anyway should not
    -- have to guess where it went.
    if estimate.atCost and (tonumber(request.discount) or 0) > 0 then
        Notify.info('estimate.sent_at_cost', estimate.receiver, Money(estimate.total))
        return true
    end

    Notify.success('estimate.sent', estimate.receiver, Money(estimate.total))
    return true
end

--- The customer's answer. 'accepted = false' is not an error but a decision -
--- it is reported to the mechanic, not here.
function Diagnosis.answerEstimate(id, accepted)
    local response = TE.callback.await('te_mechanic:answerEstimate', id, accepted)

    if not response or not response.ok then
        Notify.error(response and response.reason or 'general.internal_error')
        return false
    end

    return true
end

--- The estimate at the recipient: the same numbers the mechanic sent.
RegisterNetEvent('te_mechanic:estimateOffer', function(offer)
    if type(offer) ~= 'table' then return end

    offerOpen = true

    Page.focus()
    Page.send({ action = 'estimate', estimate = offer })
end)

--- Whether the estimate window is currently open. Only the NUI part asks.
function Diagnosis.offerOpen()
    return offerOpen
end

function Diagnosis.closeOffer()
    offerOpen = false
end

function Diagnosis.createOrder(plate, services)
    -- Same car, same numbers as in the estimate.
    local vehicle = Work.vehicleForPlate(plate)

    local response = TE.callback.await('te_mechanic:createRepairOrder', {
        plate = plate,
        services = services,
        vehicleClass = vehicle and GetVehicleClass(vehicle) or nil,
        netId = vehicle and NetworkGetNetworkIdFromEntity(vehicle) or nil,
    })

    if response and response.ok then
        local workshop = Config.Workshops[response.order.workshop]
        Notify.success('order.created', response.order.id, workshop and workshop.label or response.order.workshop)
    else
        Notify.error(response and response.reason or 'general.internal_error')
    end

    return response
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    detachDevice()
end)
