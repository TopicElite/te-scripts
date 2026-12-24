Stations = {}

-- The lift state lives here and nowhere else. A client may ask for a height,
-- but only the server writes it - otherwise two mechanics on the same platform
-- would each see their own version of it.

local BAG = Const.StateBag.LIFT

local function liftState()
    return GlobalState[BAG] or {}
end

local function writeLift(key, entry)
    local state = liftState()
    state[key] = entry
    GlobalState[BAG] = state
end

--- Does the lift still carry its vehicle? Net id, model and plate are not enough: the same car taken out of a garage
--- again can inherit the number, but it does not have the marker of the lift. And a car that left is not on it.
local function isLoaded(key, entry)
    local vehicle = entry.netId and NetworkGetEntityFromNetworkId(entry.netId) or nil

    return Const.LiftHolds(entry, vehicle)
        and Entity(vehicle).state[BAG] == key
        and Const.LiftNear(entry.base, vehicle)
end

--- Empties a lift; the marker goes only from THE vehicle that was really on it, not from a car that inherited the net
--- id or stands on another lift by now.
local function clearLift(key, entry)
    local vehicle = entry.netId and NetworkGetEntityFromNetworkId(entry.netId) or nil

    if Const.LiftHolds(entry, vehicle) and Entity(vehicle).state[BAG] == key then
        Entity(vehicle).state:set(BAG, nil, true)
    end

    writeLift(key, nil)
end

--- The entry of a lift that still carries its vehicle. One whose vehicle is gone is emptied on the way.
local function loadedLift(key)
    local entry = liftState()[key]
    if not entry then return nil end
    if isLoaded(key, entry) then return entry end

    Log.debug('Lift %s emptied: %s is not on it any more', key, tostring(entry.plate))
    clearLift(key, entry)
    return nil
end

local function stationOf(workshopId, index)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return nil end

    local station = workshop.stations and workshop.stations[index]
    if not station or station.type ~= Const.Station.LIFT then return nil end

    return station
end

local function operator(source, index)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, nil, 'general.internal_error' end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then
        return nil, nil, 'general.no_permission'
    end

    if not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return nil, nil, 'general.not_on_duty'
    end

    local station = stationOf(workshopId, index)
    if not station then return nil, nil, 'lift.not_found' end

    return workshopId, station
end

-- Walking the player list instead of asking the vehicle: the seat natives are
-- client-side only, and a vehicle occupied by anyone but a player is not a case
-- that reaches a workshop lift.
local function isOccupied(vehicle)
    for _, playerId in ipairs(GetPlayers()) do
        local ped = GetPlayerPed(playerId)

        if ped and ped ~= 0 and GetVehiclePedIsIn(ped) == vehicle then
            return true
        end
    end

    return false
end

-- Does this station accept this vehicle?
--
-- The rule lives in 'Classes.stationAcceptsReported' (shared/classes.lua) -
-- there and ONLY there, otherwise client and server drift apart. Instead of
-- the GTA class the server only knows 'GetVehicleType', i.e. 'bike'/'quadbike'
-- instead of class 8; whether a two-wheeler may also go on a car lift is
-- therefore decided by the client alone - only it sees from class 18 whether
-- an emergency motorbike is in front of it. What remains here is the one
-- direction the server can check: no car goes on the bike lift.
--
-- 'claimedClass' is the class the client sends when picking up. It only
-- steps in where 'GetVehicleType' knows nothing - why that is acceptable is
-- explained at 'Classes.stationAcceptsReported'. The reason was an add-on
-- motorbike listed server-side as 'automobile'.
local function acceptsVehicle(station, index, vehicle, claimedClass)
    local vehicleType = GetVehicleType(vehicle)

    if Classes.stationAcceptsReported(station, vehicleType, claimedClass) then
        -- If only the class tipped the scale, that belongs in the log:
        -- otherwise nothing records a misconfigured add-on.
        if not Classes.stationAcceptsType(station, vehicleType) then
            Log.debug('Station %s accepts vehicle based on the client class: '
                .. 'class %s, server type "%s"',
                tostring(index), tostring(claimedClass), tostring(vehicleType))
        end

        return true
    end

    -- With the VALUES that decided it. "This lift is not built for this vehicle
    -- type" says neither what the lift accepts nor what the server takes the
    -- vehicle for - exactly the two facts needed to diagnose a rejection. The
    -- client class goes along too: if the two differ, that is the cause.
    local allowedList = {}
    for _, allowed in ipairs(type(station.classes) == 'table' and station.classes or {}) do
        allowedList[#allowedList + 1] = ('%s (%s)'):format(
            tostring(allowed), Classes.serverType(allowed))
    end

    -- The model hash belongs here: if the server type differs from the client
    -- class, the fault is in the vehicle itself (wrong type in its
    -- 'vehicles.meta'), and without the model you cannot tell which add-on it
    -- is.
    Log.debug('Station %s rejects vehicle: client class %s, server type "%s", '
        .. 'lift accepts %s, model %s',
        tostring(index), tostring(claimedClass), tostring(vehicleType),
        #allowedList > 0 and table.concat(allowedList, ', ') or tostring(station.classes),
        tostring(GetEntityModel(vehicle)))

    return false
end

local function nearStation(entity, station)
    local coords = GetEntityCoords(entity)
    local target = vector3(station.coords.x, station.coords.y, station.coords.z)

    return #(coords - target) <= Config.VehicleDistance
end

function Stations.place(source, index, netId, claimedClass)
    local workshopId, station, reason = operator(source, index)
    if not workshopId then return false, reason end

    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        return false, 'general.vehicle_not_found'
    end

    if isOccupied(vehicle) then return false, 'lift.leave_vehicle' end

    if not nearStation(vehicle, station) then return false, 'general.too_far_away' end

    if not acceptsVehicle(station, index, vehicle, claimedClass) then
        return false, 'lift.wrong_class'
    end

    local key = Const.LiftKey(workshopId, index)
    if loadedLift(key) then return false, 'lift.occupied' end

    -- The vehicle is put ON the lift, so the ground position is the STATION,
    -- not wherever the car happened to be parked. Taking its own position would
    -- raise it next to the platform instead of on it.
    --
    -- Recorded once and shared: if every client measured it for itself, one
    -- joining while the platform is already up would take the raised position
    -- for the ground and lift the car twice.
    local station4 = station.coords

    -- A vehicle's origin sits around axle height, not under its wheels. Placing
    -- it at the station's Z would sink it into the platform up to the middle of
    -- the doors. The difference is measured on the car itself, standing on the
    -- ground right in front of the lift, which needs no per-model table.
    local originHeight = GetEntityCoords(vehicle).z - station4.z

    -- Both ends are marked: the lift knows what it carries, and a client that
    -- only sees the vehicle knows where it belongs.
    --
    -- 'model' and 'plate' are the SECOND FEATURE next to the net id.
    --
    -- GTA reuses net ids, here every few minutes (the same id can belong to two
    -- vehicles within three minutes). 'DoesEntityExist' says yes to a recycled
    -- handle. If the lift only remembered the number, scrapping a car on the
    -- lift would make it pull the next car that inherited the number up to
    -- itself via 'SetEntityCoordsNoOffset' - typically a frequently spawned
    -- service vehicle.
    writeLift(key, {
        height  = 0.0,
        netId   = netId,
        model   = GetEntityModel(vehicle),
        plate   = Const.Plate(GetVehicleNumberPlateText(vehicle)),
        base    = { x = station4.x, y = station4.y, z = station4.z + originHeight },
        heading = station4.w or 0.0,
    })
    Entity(vehicle).state:set(BAG, key, true)

    return true
end

function Stations.setHeight(source, index, height)
    local workshopId, station, reason = operator(source, index)
    if not workshopId then return false, reason end

    if type(height) ~= 'number' or height ~= height then
        return false, 'general.internal_error'
    end

    local key = Const.LiftKey(workshopId, index)
    local entry = loadedLift(key)
    if not entry then return false, 'lift.no_vehicle' end

    -- Per kind: the scissor lift only reaches 1.5 m (shared/liftkinds.lua).
    entry.height = math.max(0.0, math.min(LiftKinds.maxHeight(station), height))
    writeLift(key, entry)

    return true, entry.height
end

function Stations.release(source, index)
    local workshopId, _, reason = operator(source, index)
    if not workshopId then return false, reason end

    local key = Const.LiftKey(workshopId, index)
    local entry = liftState()[key]
    if not entry then return false, 'lift.no_vehicle' end

    clearLift(key, entry)
    return true
end

--- Releases a lift without anyone standing next to it.
---
--- 'Stations.release' goes through the operator: it checks who the player
--- is, whether he is on duty and whether he stands at this station. That does
--- not fit scrapping - the vehicle is deleted while the order runs, and the
--- lift simply has to become free.
---
--- Without this it would stay occupied with the net id of a deleted vehicle,
--- and the sweeper below could not free it while the number was already
--- reassigned.
function Stations.releaseVehicle(netId)
    if type(netId) ~= 'number' then return false end

    local state = liftState()

    for key, entry in pairs(state) do
        if entry.netId == netId then
            clearLift(key, entry)
            Log.debug('Lift %s released: vehicle (netId %d) no longer exists',
                key, netId)

            return true
        end
    end

    return false
end

--- Frees a lift whose vehicle is gone. Without this a despawned car
--- would block the platform until the next restart.
function Stations.sweep()
    local keys = {}
    for key in pairs(liftState()) do keys[#keys + 1] = key end

    for _, key in ipairs(keys) do loadedLift(key) end
end

function Stations.clear()
    GlobalState[BAG] = {}
end

-- 'vehicleClass' comes from the client, because only it has
-- 'GetVehicleClass'. It is checked and classified in 'acceptsVehicle' - here
-- it is only passed on.
TE.callback.registerCb('te_mechanic:liftPlace', function(source, cb, index, netId, vehicleClass)
    if type(index) ~= 'number' or type(netId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Stations.place(source, index, netId, vehicleClass)
    cb({ ok = ok, reason = reason })
end)

TE.callback.registerCb('te_mechanic:liftHeight', function(source, cb, index, height)
    if type(index) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, result = Stations.setHeight(source, index, height)
    cb(ok and { ok = true, height = result } or { ok = false, reason = result })
end)

TE.callback.registerCb('te_mechanic:liftRelease', function(source, cb, index)
    if type(index) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Stations.release(source, index)
    cb({ ok = ok, reason = reason })
end)
