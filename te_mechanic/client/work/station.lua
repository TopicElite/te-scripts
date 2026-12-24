Station = {}

-- Where a work step takes place.
--
-- What sets this folder apart from client/stations/: that one is about the
-- props and the mechanics of the lift, this one only about whether a step is
-- in the right place.
--
-- A workshop may have several stations of the same kind - two lifts, two
-- paint booths. So the question is never "the" station but the nearest one:
-- taking the first from the list sends the mechanic across the hall to a
-- booth although he is standing next to the other.

local function coordsOf(station)
    return vector3(station.coords.x, station.coords.y, station.coords.z)
end

--- All stations of this kind - specifically those that accept this vehicle.
---
--- The class filter matters since motorbikes may only use the motorbike lift:
--- without it the guide still pointed them to the nearest lift - usually a car
--- lift that rejects them. Without a vehicle (or for stations without a class
--- list) everything stays as before.
local function allOfType(workshopId, stationType, vehicle)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return {} end

    local class = vehicle and DoesEntityExist(vehicle)
        and GetVehicleClass(vehicle) or nil

    local found = {}

    for _, station in ipairs(workshop.stations or {}) do
        if station.type == stationType
            and (class == nil or Classes.stationAccepts(station, class))
        then
            found[#found + 1] = coordsOf(station)
        end
    end

    return found
end

--- How close the vehicle has to be to this station kind.
---
--- Usually Config.VehicleDistance - on the lift or in the booth a car stands
--- to the metre. The spot for helicopters and planes is a radius
--- (Config.Aircraft.radius, overridable per station with 'radius'): you land
--- there, you do not manoeuvre.
local function reachFor(workshopId, stationType, coords)
    if stationType ~= Const.Station.AIRCRAFT then return Config.VehicleDistance end

    local workshop = Config.Workshops[workshopId]

    for _, station in ipairs(workshop and workshop.stations or {}) do
        if station.type == stationType and station.radius
            and #(coordsOf(station) - coords) < 0.01
        then
            return station.radius
        end
    end

    return Config.Aircraft.radius
end

--- Does this business have a station of this kind at all?
---
--- Without this check a work step waited three minutes for a lift that does
--- not exist in this business.
function Station.exists(workshopId, stationType, vehicle)
    return #allOfType(workshopId, stationType, vehicle) > 0
end

local function nearest(workshopId, stationType, origin, vehicle)
    local closest, closestDistance = nil, math.huge

    for _, coords in ipairs(allOfType(workshopId, stationType, vehicle)) do
        local distance = #(origin - coords)
        if distance < closestDistance then
            closest, closestDistance = coords, distance
        end
    end

    return closest, closestDistance
end

--- Is the vehicle meant at this station kind, or the mechanic?
--- Currently every station is a spot for a vehicle; the switch remains for a
--- workplace where only the mechanic stands.
local function isVehicleSpot(stationType)
    local spot = Config.Stations[stationType]
    return not spot or spot.vehicleSpot ~= false
end

local function originFor(stationType, vehicle)
    if isVehicleSpot(stationType) and vehicle and DoesEntityExist(vehicle) then
        return GetEntityCoords(vehicle), Config.VehicleDistance
    end

    return GetEntityCoords(PlayerPedId()), Config.InteractionDistance
end

--- The nearest station of this kind, measured from where it is needed.
function Station.coords(workshopId, stationType, vehicle)
    if not stationType then return nil end

    local origin = GetEntityCoords(PlayerPedId())

    if vehicle and DoesEntityExist(vehicle) then
        origin = originFor(stationType, vehicle)
    end

    return (nearest(workshopId, stationType, origin, vehicle))
end

--- Is everything in the right place? A workshop without this station kind can
--- never fulfil the step.
function Station.reached(workshopId, stationType, vehicle)
    if not stationType then return true end
    if #allOfType(workshopId, stationType, vehicle) == 0 then return false end

    local origin, reach = originFor(stationType, vehicle)
    local coords, distance = nearest(workshopId, stationType, origin, vehicle)

    if coords and stationType == Const.Station.AIRCRAFT then
        reach = reachFor(workshopId, stationType, coords)
    end

    return distance <= reach
end

--- Where the work happens: at a vehicle spot the vehicle, at a pure workplace
--- the workplace itself - the car does not stand next to it there.
function Station.workspot(workshopId, stationType, vehicle)
    if stationType and not isVehicleSpot(stationType) then
        return Station.coords(workshopId, stationType, vehicle)
            or GetEntityCoords(vehicle)
    end

    return GetEntityCoords(vehicle)
end

--- Which station a step needs. A vehicle that cannot go on a lift does not get
--- one: a boat, a helicopter or a plane fit on no lift ever built, so for them
--- the requirement falls away entirely and the work happens where the thing
--- stands.
---
--- Helicopters and planes go their own way: EVERY step takes place at the
--- workshop's fixed spot, whether it otherwise requires the lift, the booth or
--- nothing at all (Config.Aircraft). Without such a spot in this business the
--- work happens where the aircraft stands.
function Station.forStep(step, vehicle, workshopId)
    local aircraft = Config.Aircraft and Config.Aircraft.classes
    if aircraft and aircraft[GetVehicleClass(vehicle)] then
        if workshopId and Station.exists(workshopId, Const.Station.AIRCRAFT) then
            return Const.Station.AIRCRAFT
        end

        return nil
    end

    if step.station ~= Const.Station.LIFT then return step.station end

    local skip = Config.Lift.skipClasses
    if skip and skip[GetVehicleClass(vehicle)] then return nil end

    return step.station
end
