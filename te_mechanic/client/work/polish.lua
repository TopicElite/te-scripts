Polish = {}

-- Applying wax and sealant: once around the vehicle, one application per
-- side. Taken over from te_carwax and fitted into the walk-around the
-- paint booth already does.
--
-- Where the points lie comes from the model dimensions, not from a fixed
-- number: a bus is wider than a small car, and on helicopters the rotors
-- inflate the dimensions so much that a fixed distance ends up beside the
-- fuselage.

local function config()
    return Config.Protection or {}
end

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function offsetFor(vehicle, side)
    local min, max = GetModelDimensions(GetEntityModel(vehicle))
    local pad = config().pointPadding or 0.6

    local class = GetVehicleClass(vehicle)
    local reach = (class == 15 or class == 16)
        and (config().pointMaxOffsetAir or 2.5)
        or (config().pointMaxOffset or 3.5)

    if side == 'front' then return 0.0, clamp(max.y + pad, 0.5, reach), 0.0 end
    if side == 'back'  then return 0.0, clamp(min.y - pad, -reach, -0.5), 0.0 end
    if side == 'left'  then return clamp(min.x - pad, -reach, -0.3), 0.0, 0.0 end
    if side == 'right' then return clamp(max.x + pad, 0.3, reach), 0.0, 0.0 end

    return 0.0, 0.0, 0.0
end

local function coordsOf(vehicle, side)
    local x, y, z = offsetFor(vehicle, side)
    return GetOffsetFromEntityInWorldCoords(vehicle, x, y, z)
end

--- Walk to the point. The step waits, cancels on the back key and gives up
--- when the vehicle drives away - a car that is no longer there cannot be
--- polished.
-- How long the walk-around waits for the mechanic before giving up.
-- Without a time limit the Wait(0) loop kept running until a resource restart
-- when someone started the step and then walked away. The paint booth and the
-- work step have such a limit too.
local WALK_TIMEOUT = 180000

local function walkTo(vehicle, side, label, anchor)
    local reach = config().reachDistance or 0.8
    local tolerance = config().moveTolerance or 1.0
    local deadline = GetGameTimer() + WALK_TIMEOUT

    Hud.hint(label, true)

    while true do
        -- Fetch the ped EVERY round: after death and respawn a handle stored
        -- once points to the old ped, and the distance is never reached.
        local ped = PlayerPedId()

        if IsControlJustPressed(0, 202) or Work.stopped() then break end
        if GetGameTimer() > deadline then break end
        if not DoesEntityExist(vehicle) then break end
        -- If someone gets in, polishing stops. te_carwax cancelled with
        -- 'entered' for this; the check got lost in the move and is back here.
        if TE.cache.vehicle == vehicle then break end
        if #(GetEntityCoords(vehicle) - anchor) > tolerance then break end

        local coords = coordsOf(vehicle, side)
        Hud.target(coords)

        -- Measured horizontally only: depending on the model the vehicle
        -- origin is far above or below head height, and a 3D distance then
        -- fails although you are standing in the right place.
        if #(GetEntityCoords(ped).xy - coords.xy) <= reach then
            Hud.clearTarget()
            return true
        end

        Wait(0)
    end

    Hud.clearTarget()
    return false
end

--- The whole walk-around. Returns whether it was completed - only then does
--- the server record the protection.
function Polish.run(vehicle, step, service)
    local protection = service and service.protection
    if not protection then return false, 'general.internal_error' end

    -- Wiping is done with the RIGHT hand, where the sponge is - with the
    -- values from its own preset, measured for exactly that hand. The gun
    -- stays where the step flow put it: moving it would mean transferring its
    -- calibrated position to the other hand, and mirrored none of it fits.
    if config().offhand then Carry.holdOffhand(config().offhand) end

    local points = config().points or {}
    local anchor = GetEntityCoords(vehicle)
    local ped = PlayerPedId()

    for index, point in ipairs(points) do
        local label = L('polish.go_to', L('polish.point_' .. point.id), index, #points)

        if not walkTo(vehicle, point.side, label, anchor) then
            return false, 'step.cancelled'
        end

        Hud.hint(L('polish.working', L('polish.point_' .. point.id)))

        TaskTurnPedToFaceEntity(ped, vehicle, 800)
        Wait(800)

        -- The same effect as in the paint booth, only in water colour instead
        -- of paint colour. It does not work WITHOUT a colour: the particle is
        -- made for tinting and comes out dark untinted.
        local stop = config().spray ~= false
            and PaintBooth and PaintBooth.loadEffect()
            and PaintBooth.mist(config().sprayColour or { r = 255, g = 255, b = 255 })
            or nil

        local done = Progress.run({
            duration = protection.pointDuration or 5000,
            label = label,
            disable = { move = true, car = true, combat = true },
            anim = config().anim,
        })

        if stop then stop() end

        if not done then return false, 'step.cancelled' end
        if not DoesEntityExist(vehicle) then return false, 'general.vehicle_not_found' end
    end

    return true
end
