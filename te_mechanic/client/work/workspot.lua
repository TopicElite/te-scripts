WorkSpot = {}

-- Where on the vehicle the work happens - derived, not configured.
--
-- Which service sits in which zone is mapped in Config.Work. This file
-- converts a zone into a standing spot, and that depends on the actual
-- vehicle:
--
--   zone -> spot on the vehicle   via the vehicle bone, otherwise via the
--                                 vehicle hull
--   spot -> standing spot         stepped out of the hull to the matching side
--
-- So no coordinate list per model is needed: a Sultan's exhaust sits
-- somewhere else than a Sandking's, and both vehicles say where themselves.

local function config()
    return Config.Work or {}
end

--- The vehicle hull in model coordinates.
---
--- GetModelDimensions returns the two corners of the bounding box. They give
--- the four edges that stepOut below steps out past.
local function hull(vehicle)
    local min, max = GetModelDimensions(GetEntityModel(vehicle))

    -- A model that is not loaded returns two zero vectors. Every standing spot
    -- would then be the vehicle centre, silently the old rule - better return
    -- nothing and let the caller decide.
    if max.y - min.y < 0.5 then return nil end

    local box = {
        left  = min.x, right = max.x,
        rear  = min.y, front = max.y,
        floor = min.z,
    }

    -- Helicopters and planes: rotor and wings belong to the box, but the work
    -- happens at the fuselage. Without this limit the standing spots were
    -- several metres off (Config.Aircraft.workHull).
    local aircraft = Config.Aircraft
    local limit = aircraft and aircraft.workHull

    if limit and aircraft.classes and aircraft.classes[GetVehicleClass(vehicle)] then
        if limit.halfWidth then
            box.left  = math.max(box.left, -limit.halfWidth)
            box.right = math.min(box.right, limit.halfWidth)
        end

        if limit.halfLength then
            box.rear  = math.max(box.rear, -limit.halfLength)
            box.front = math.min(box.front, limit.halfLength)
        end
    end

    return box
end

--- The spot on the vehicle, in vehicle coordinates.
---
--- The bone first: it is right on every model. If it is missing - and many
--- models have neither 'petrolcap' nor 'roof' - the fraction from the config
--- applies, scaled to this vehicle's hull.
--- The third return value says WHERE the spot comes from - the bone name or
--- 'hull'. Only for the log; nothing is computed with it.
local function localSpot(vehicle, zone, box)
    for _, name in ipairs(zone.bones or {}) do
        local bone = GetEntityBoneIndexByName(vehicle, name)

        if bone and bone ~= -1 then
            local world = GetWorldPositionOfEntityBone(vehicle, bone)
            local offset = GetOffsetFromEntityGivenWorldCoords(vehicle, world.x, world.y, world.z)

            return offset.x, offset.y, name
        end
    end

    local at = zone.at or { 0.0, 0.0 }
    local fx, fy = at[1] or 0.0, at[2] or 0.0

    -- Fraction of the hull: -1 is the left edge, 1 the right. The box centre is
    -- not necessarily at 0, so this interpolates from edge to edge instead of
    -- multiplying by half the width.
    local x = fx < 0 and (box.left * -fx) or (box.right * fx)
    local y = fy < 0 and (box.rear * -fy) or (box.front * fy)

    return x, y, 'hull'
end

--- Out of the hull: the point where a person can stand.
---
--- A bone like 'engine' sits in the engine bay, 'seat_dside_f' inside the
--- vehicle. A marker there would be inside the bodywork and the mechanic
--- would walk into it. So the spot is pushed out to the matching edge.
local function stepOut(vehicle, box, out, x, y)
    local gap = config().standoff or 0.7

    if out == 'center' then return x, y end

    if out == 'front' then return x, box.front + gap end
    if out == 'rear'  then return x, box.rear  - gap end
    if out == 'left'  then return box.left  - gap, y end
    if out == 'right' then return box.right + gap, y end

    -- 'end': out at the front or the rear, depending on where the part sits.
    --
    -- For the engine. Fixed to 'front', this zone sent the mechanic to the
    -- wrong end of a rear-engined car - the 'engine' bone knows better, on a
    -- 911 layout it sits at the back. So the point decides, not the table.
    if out == 'end' then
        if y >= (box.front + box.rear) / 2 then
            return x, box.front + gap
        end
        return x, box.rear - gap
    end

    -- 'nearest': the side the mechanic is standing on right now. Walking round
    -- the whole car for a scratch on the driver's side because a table picked
    -- the right side is rightly seen as a bug.
    local here = GetEntityCoords(PlayerPedId())
    local mine = GetOffsetFromEntityGivenWorldCoords(vehicle, here.x, here.y, here.z)

    if mine and mine.x >= 0.0 then
        return box.right + gap, y
    end

    return box.left - gap, y
end

--- Zones that depend on the vehicle's STATE, not on the service.
---
--- The tables below map a service to a fixed spot, and for almost everything
--- that is right: an exhaust sits at the back whatever the car looks like.
--- For doors and windows it is not - only the damage says which one is meant.
---
--- Mapping both to the driver's side ('cabin' and 'flank') made EVERY door and
--- window repair happen there, so it looked as if only the driver's door was
--- ever fixed.
---
--- This picks the same unit that 'Repairs.apply' repairs afterwards: the first
--- damaged one. So standing spot and work match, even when an order fixes
--- three doors in a row.
local DOOR_ZONES   = { [0] = 'door_fl', [1] = 'door_fr', [2] = 'door_rl', [3] = 'door_rr' }
local WINDOW_ZONES = { [0] = 'door_fl', [1] = 'door_fr', [2] = 'door_rl', [3] = 'door_rr' }

local DYNAMIC = {
    door = function(vehicle)
        for index = 0, 3 do
            if IsVehicleDoorDamaged(vehicle, index) then return DOOR_ZONES[index] end
        end
        return nil
    end,

    window = function(vehicle)
        -- First the four side windows, then front and rear windscreen.
        --
        -- In THIS order and not by index: 'IsVehicleWindowIntact' also reports
        -- every window the model does not have as broken, and 4/5 (extra side
        -- windows) are missing on almost every vehicle. Counting blindly from
        -- 0 to 7 regularly lands on a window that does not exist.
        for index = 0, 3 do
            if not IsVehicleWindowIntact(vehicle, index) then return WINDOW_ZONES[index] end
        end

        -- 6 is the windscreen, 7 the rear window. They have no zone of their
        -- own - the work happens in front of or behind the vehicle.
        if not IsVehicleWindowIntact(vehicle, 6) then return 'front' end
        if not IsVehicleWindowIntact(vehicle, 7) then return 'rear' end

        return nil
    end,
}

--- Which zone a service needs, or nothing.
---
--- Order: vehicle state, then mod slot, then name. The slot says what gets
--- fitted and is the more reliable source - 'engine1' to 'engine4' all share
--- the same one, so every engine stage is placed correctly without four
--- entries in the name table.
---
--- 'vehicle' is optional: without it you get the fixed mapping. The lift's
--- working height, for example, asks without a vehicle, and for it 'at some
--- door' is as good as 'at the rear right one'.
function WorkSpot.zoneFor(service, serviceId, vehicle)
    if type(service) ~= 'table' then return nil end

    local dynamic = type(serviceId) == 'string' and DYNAMIC[serviceId]

    if dynamic and vehicle and vehicle ~= 0 and DoesEntityExist(vehicle) then
        local name = dynamic(vehicle)
        if name then return name, Config.Work.zones[name] end
    end

    local byMod = service.modType and Config.Work.zoneOfModType[service.modType]
    if byMod then return byMod, Config.Work.zones[byMod] end

    -- The name is passed in from outside. The service table does not know its
    -- own key: 'Pricing.findService' returns only the value, not the pair. An
    -- 'id' field on each of the 115 services would duplicate the name and go
    -- wrong at the next rename.
    local byName = type(serviceId) == 'string' and Config.Work.zoneOfService[serviceId]
    if byName then return byName, Config.Work.zones[byName] end

    return nil
end

--- The standing spot for a service on this vehicle, or nothing.
---
--- Nothing means: no spot is known for this service, so the old rule applies
--- (anywhere at the vehicle). That is the fallback for everything that is in
--- neither table - no worse than before, just not more precise.
---
--- Where the PART sits - not where the mechanic stands.
---
--- Used for the facing direction: during the work the mechanic turns towards
--- it (client/work/progress.lua, 'face'). Looking at the vehicle centre would
--- be about 40 degrees off at a wheel - he would stand at the front left wheel
--- and look diagonally at the passenger door.
---
--- At ground level, because only the direction in the plane matters.
function WorkSpot.partForZone(vehicle, name)
    if not config().enabled then return nil end
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    local zone = name and Config.Work.zones[name]
    if not zone then return nil end

    local box = hull(vehicle)
    if not box then return nil end

    local x, y = localSpot(vehicle, zone, box)
    return GetOffsetFromEntityInWorldCoords(vehicle, x, y, box.floor)
end

--- The same, looked up by service.
function WorkSpot.partFor(vehicle, service, serviceId)
    local name = WorkSpot.zoneFor(service, serviceId, vehicle)
    if not name then return nil end

    return WorkSpot.partForZone(vehicle, name)
end

-- ── Measurement: where a standing spot comes from ─────────────────────
--
-- 'forZone' is recomputed EVERY round in 'walkTo' - one line per call would
-- flood the log with repeats. So model plus zone is remembered: one line per
-- vehicle type and zone, carrying everything needed to recompute it.
--
-- Suspect for spots that end up far away on long vehicles: for 'front' and
-- 'end', 'stepOut' jumps to the edge of the MODEL BOX ('box.front +
-- standoff'), regardless of where the bone sits. On a car that is 0.7 m in
-- front of the grille, on a long vehicle metres in front of the part. Bones
-- and hull live in the model, not in a readable file, so this log line is the
-- way to check.
--
-- 'distance' is measured horizontally from the vehicle centre to the standing
-- spot, i.e. the number the mechanic experiences as "too far away".
local reported = {}

--- The standing spot for a named zone, or nothing.
---
--- Separate entry next to 'forService' because not every caller has a
--- service: the wheel change only knows the wheel index and needs the same
--- conversion.
---
--- @return vector3|nil standing spot
function WorkSpot.forZone(vehicle, name)
    if not config().enabled then return nil end
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    local zone = name and Config.Work.zones[name]
    if not zone then return nil end

    local box = hull(vehicle)
    if not box then return nil end

    local x, y, origin = localSpot(vehicle, zone, box)
    local out = zone.out or 'nearest'

    -- Work under the vehicle only happens when it is raised high enough.
    -- Otherwise the mechanic lies down next to it, and the standing spot is
    -- beside the car instead of underneath.
    if name == 'under' and Lift.isRaised(vehicle, config().underFrom or 0.9) then
        out = 'center'
    end

    local sx, sy = stepOut(vehicle, box, out, x, y)

    -- One line per model and zone, see above.
    local key = ('%s|%s'):format(GetEntityModel(vehicle), name)

    if not reported[key] then
        reported[key] = true

        Log.debug('Standing spot %s / %s: source %s | hull length %.2f '
            .. '(rear %.2f front %.2f) width %.2f | spot x=%.2f y=%.2f '
            .. "| out '%s' -> x=%.2f y=%.2f | distance %.2f m",
            GetDisplayNameFromVehicleModel(GetEntityModel(vehicle)) or '?',
            name, tostring(origin),
            box.front - box.rear, box.rear, box.front, box.right - box.left,
            x, y, out, sx, sy, math.sqrt(sx * sx + sy * sy))
    end

    -- At the vehicle's ground level, not at bone height: the marker belongs on
    -- the ground even when the part is overhead.
    return GetOffsetFromEntityInWorldCoords(vehicle, sx, sy, box.floor)
end

--- A point in front of the middle of a vehicle side: 'front', 'rear', 'left'
--- or 'right'. Stepped out of the hull like every standing spot, at ground
--- level.
---
--- For the paint booth: fixed distances from the vehicle centre, at its
--- height, put the points inside a helicopter's fuselage where the marker
--- could not be seen.
---
--- @return vector3|nil
function WorkSpot.side(vehicle, side)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    local box = hull(vehicle)
    if not box then return nil end

    local x, y = stepOut(vehicle, box, side,
        (box.left + box.right) / 2, (box.rear + box.front) / 2)

    return GetOffsetFromEntityInWorldCoords(vehicle, x, y, box.floor)
end

--- Like 'WorkSpot.side', but reachable.
---
--- A long vehicle fills the paint booth, so the point in front of the end at
--- the wall lay behind the wall and the vehicle had to be driven out, turned
--- and brought back in. If a wall blocks the line from the vehicle end to the
--- point, the corner at that end on the side the mechanic is standing on
--- applies.
---
--- @return vector3|nil
function WorkSpot.reachableSide(vehicle, side)
    local spot = WorkSpot.side(vehicle, side)
    if not spot or (side ~= 'front' and side ~= 'rear') then return spot end

    local box = hull(vehicle)
    if not box then return spot end

    local inward = side == 'front' and -0.5 or 0.5
    local edge = (side == 'front' and box.front or box.rear) + inward
    local middle = (box.left + box.right) / 2

    local from = GetOffsetFromEntityInWorldCoords(vehicle, middle, edge, box.floor + 1.0)
    local probe = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z,
        spot.x, spot.y, spot.z + 1.0, 17, vehicle, 7)
    local _, hit = GetShapeTestResult(probe)

    if hit ~= 1 then return spot end

    local gap = config().standoff or 0.7
    local here = GetEntityCoords(PlayerPedId())
    local mine = GetOffsetFromEntityGivenWorldCoords(vehicle, here.x, here.y, here.z)
    local x = (mine and mine.x >= 0.0) and (box.right + gap) or (box.left - gap)

    return GetOffsetFromEntityInWorldCoords(vehicle, x, edge, box.floor)
end

--- @return vector3|nil standing spot, @return string|nil zone name
function WorkSpot.forService(vehicle, service, serviceId)
    local name = WorkSpot.zoneFor(service, serviceId, vehicle)
    if not name then return nil end

    local spot = WorkSpot.forZone(vehicle, name)
    if not spot then return nil end

    return spot, name
end

--- Is the mechanic at the standing spot?
---
--- Measured HORIZONTALLY. Measured in 3D the lift height would count too:
--- raised to 1.6 m the vehicle is further away than the reach by height alone,
--- so there is nowhere the mechanic could stand close enough, and the wheel
--- change on the lift fails.
function WorkSpot.reached(spot, reach)
    if not spot then return true end

    local here = GetEntityCoords(PlayerPedId())
    local dx, dy = here.x - spot.x, here.y - spot.y

    return (dx * dx + dy * dy) <= (reach or config().reach or 2.0) ^ 2
end

--- Guides the mechanic to the standing spot. Cancelling stays possible, as
--- everywhere else: a spot blocked by a prop must not hold a step forever.
---
--- The spot is recomputed EVERY round, not once up front: the vehicle can
--- turn, the lift can move, and with 'nearest' the side depends on where the
--- mechanic is right now.
function WorkSpot.walkTo(vehicle, service, serviceId, label, timeout)
    local spot = WorkSpot.forService(vehicle, service, serviceId)
    if not spot then return true end

    local deadline = GetGameTimer() + (timeout or 60000)

    Hud.hint(label, true)
    Hud.target(spot)

    while true do
        if GetGameTimer() > deadline then break end
        if IsControlJustPressed(0, 202) or Work.stopped() then break end

        if not DoesEntityExist(vehicle) then break end

        spot = WorkSpot.forService(vehicle, service, serviceId) or spot
        Hud.target(spot)

        if WorkSpot.reached(spot) then
            Hud.clearTarget()
            return true
        end

        Wait(100)
    end

    Hud.clearTarget()
    return false
end
