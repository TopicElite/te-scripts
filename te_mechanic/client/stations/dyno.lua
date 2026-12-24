Dyno = {}

-- The dynamometer.
--
-- It only runs during a measurement and costs nothing while idle. What it
-- delivers is the point: a verifiable number people can argue about.
--
-- It is triggered by the catalogue service 'dyno' (station = 'dyno'). The
-- work step starts it instead of a progress bar, see
-- client/work/steps.lua.

local running = false

-- Only the RPM is measured.
--
-- Speed and gear would always be 0: the vehicle stands on rollers and is
-- frozen, it does not move a metre.
local function sample(vehicle)
    return { rpm = GetVehicleCurrentRpm(vehicle) }
end

--- What the vehicle has on paper.
---
--- Computed, not measured: GTA has no horsepower figure. 'GetVehicleAcceleration'
--- is the drive force including engine stage and turbo, and that is the point -
--- the dyno should show what the upgrade achieved. The handling value
--- 'fInitialDriveForce' stays the same at every stage.
---
--- That stock value counts as well, because force times mass alone puts all
--- cars close together: a hatchback would show half of a supercar. An upgrade
--- still raises the number by exactly its share.
function Dyno.power(vehicle)
    local force = GetVehicleAcceleration(vehicle)
    local stock = GetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fInitialDriveForce')
    local mass = GetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fMass')

    return math.floor(mass * stock * force * Config.Dyno.powerFactor)
end

--- One measurement. Returns the result, or nothing if it did not complete.
---
--- 'duration' comes from the work step so bar and measurement have the same
--- length. Without it, Config.Dyno.runTime applies.
function Dyno.run(vehicle, duration)
    if running then return nil end
    if not Config.Dyno.enabled then return nil end
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    running = true

    local curve = {}
    local length = duration or Config.Dyno.runTime
    local finish = GetGameTimer() + length

    -- The display gets the length so it knows its time axis.
    Page.send({ action = 'dynoStart', duration = length })

    -- The car stands on rollers and is held in place: driving off the dyno
    -- during the measurement would take the rollers along.
    FreezeEntityPosition(vehicle, true)

    -- The engine must run, otherwise there is no RPM to measure. Whether it
    -- was running before is remembered and restored at the end: the dyno
    -- should leave the vehicle as it found it.
    local wasRunning = GetIsVehicleEngineRunning(vehicle)
    if not wasRunning then SetVehicleEngineOn(vehicle, true, true, false) end

    -- The RPM is driven up by the dyno, not by a driver.
    --
    -- Without this it would stay at idle for the whole measurement: nobody
    -- sits in the car, the mechanic stands next to it. The curve was then a
    -- flat line and the test report worthless.
    --
    -- Ramp until 'rampShare' of the run, then hold at the limiter - that
    -- sounds like a dyno run and gives the curve its shape.
    local rampEnd = length * (Config.Dyno.rampShare or 0.75)

    while GetGameTimer() < finish do
        if not DoesEntityExist(vehicle) then break end

        local elapsed = length - (finish - GetGameTimer())
        local target = math.min(1.0, Config.Dyno.idleRpm
            + (1.0 - Config.Dyno.idleRpm) * math.min(1.0, elapsed / rampEnd))

        SetVehicleCurrentRpm(vehicle, target)

        curve[#curve + 1] = sample(vehicle)
        Wait(Config.Dyno.sampleIntervalMs)
    end

    if DoesEntityExist(vehicle) then
        FreezeEntityPosition(vehicle, false)
        if not wasRunning then SetVehicleEngineOn(vehicle, false, true, true) end
    end

    running = false

    if #curve == 0 then
        Page.send({ action = 'dynoClose' })
        return nil
    end

    local horsepower = Dyno.power(vehicle)

    -- The highest RPM reached as the third figure. It comes from the samples,
    -- not from the ramp: what the engine actually turned may be below the
    -- target.
    local peakRpm = 0
    for _, point in ipairs(curve) do
        if point.rpm > peakRpm then peakRpm = point.rpm end
    end

    local result = {
        power = horsepower,
        torque = math.floor(horsepower * 0.78),
        rpm = math.floor(peakRpm * (Config.Dyno.redline or 8000)),
        curve = curve,
    }

    Page.send({ action = 'dynoResult', result = result })

    -- No Page.focus: the display is for reading, not for clicking. The
    -- mechanic should be able to keep working while the curve is shown.
    return result
end

function Dyno.isRunning()
    return running
end

-- No NUI callback for closing: the display closes itself (it has no focus and
-- blocks nothing). A round trip through Lua would be a detour for a state
-- that only concerns the UI.

-- ─────────────────────────────────────────────────────────────────────
-- THE VISIBLE DYNO RIG
--
-- Every 'dyno' station has the roller dyno from the INA pack: base plate,
-- four rollers, console and fan. The rollers spin as soon as a vehicle with a
-- running engine stands on it - during the measurement above as well as for
-- someone who gets in and revs.
--
-- Nothing is synced for this. Every client sees the vehicle and its RPM
-- anyway and spins its own rollers accordingly.
--
-- The numbers are the models' geometry (from ina_mechanic_pack), not
-- settings. Turn off with 'Config.Dyno.rig = false'.
-- ─────────────────────────────────────────────────────────────────────

local RIG = {
    base    = Config.Models.mech_dyno_base,
    roller  = Config.Models.mech_dyno_roller,
    console = Config.Models.mech_dyno_console,
    fan     = Config.Models.mech_dyno_fan,
    blades  = Config.Models.mech_dyno_fan_blades,

    -- The rear rollers are fixed, the front ones move to the vehicle's
    -- wheelbase (between 'frontMin' and 'frontMax').
    rearRollers  = { -1.22, -0.78 },
    rollerZ      = 0.17,
    frontMin     = 0.68,
    frontMax     = 1.72,
    frontDefault = 1.20,

    consoleOffset  = vector3(2.15, 0.3, 0.0),
    consoleHeading = 90.0,
    fanOffset      = vector3(0.0, 4.4, 0.0),
    fanHeading     = 180.0,
    bladesZ        = 0.85,

    -- Inside this rectangle (half width, half length) a vehicle counts as
    -- "on the dyno".
    halfWidth  = 1.3,
    halfLength = 2.4,
}

local rigs = {}
local rigsRunning = false

local function rigModel(model)
    local hash = joaat(model)
    local deadline = GetGameTimer() + 15000

    -- Custom models are not registered immediately at start, see
    -- client/stations/lift.lua.
    while not IsModelValid(hash) do
        if GetGameTimer() > deadline then
            Log.warn('Dyno prop %s never became a valid model - is it in stream/ '
                .. 'and is its .ytyp declared in the fxmanifest?', model)
            return nil
        end
        Wait(250)
    end

    if not TE.requestModel(hash, 10000) then return nil end
    return hash
end

local function rigSpawn(model, coords, heading)
    local hash = rigModel(model)
    if not hash then return nil end

    local object = CreateObjectNoOffset(hash, coords.x, coords.y, coords.z, false, false, false)
    SetEntityHeading(object, heading)
    SetEntityAsMissionEntity(object, true, true)
    SetModelAsNoLongerNeeded(hash)

    return object
end

local function rigAttach(child, parent, x, y, z, rx, ry, rz)
    if not child or not parent then return end
    AttachEntityToEntity(child, parent, 0, x, y, z, rx, ry, rz, false, false, false, false, 2, true)
end

local function rigDelete(rig)
    for _, object in pairs(rig.objects) do
        if DoesEntityExist(object) then
            SetEntityAsMissionEntity(object, true, true)
            DeleteObject(object)
        end
    end
    rig.objects = {}
end

local function buildRig(rig)
    local coords = rig.coords
    local base = rigSpawn(RIG.base, coords, rig.heading)
    if not base then return false end

    FreezeEntityPosition(base, true)
    rig.objects = { base = base }

    local function part(slot, model)
        local object = rigSpawn(model, coords, rig.heading)
        if object then rig.objects[slot] = object end
        return object
    end

    for index = 1, 4 do part('roller' .. index, RIG.roller) end

    local console = part('console', RIG.console)
    rigAttach(console, base, RIG.consoleOffset.x, RIG.consoleOffset.y, RIG.consoleOffset.z,
        0.0, 0.0, RIG.consoleHeading)

    local fan = part('fan', RIG.fan)
    rigAttach(fan, base, RIG.fanOffset.x, RIG.fanOffset.y, RIG.fanOffset.z, 0.0, 0.0, RIG.fanHeading)
    part('blades', RIG.blades)

    rig.rollAngle, rig.fanAngle = 0.0, 0.0
    rig.rollSpeed, rig.fanSpeed = 0.0, 0.0
    rig.front, rig.nextScan = RIG.frontDefault, 0
    rig.posed = false

    return true
end

local function poseRig(rig)
    local objects = rig.objects
    local ys = { RIG.rearRollers[1], RIG.rearRollers[2], rig.front - 0.22, rig.front + 0.22 }

    for index = 1, 4 do
        rigAttach(objects['roller' .. index], objects.base, 0.0, ys[index], RIG.rollerZ,
            rig.rollAngle, 0.0, 0.0)
    end

    rigAttach(objects.blades, objects.fan, 0.0, 0.0, RIG.bladesZ, 0.0, rig.fanAngle, 0.0)
end

local function vehicleOnRig(base)
    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        local offset = GetOffsetFromEntityGivenWorldCoords(base, GetEntityCoords(vehicle))

        if math.abs(offset.x) < RIG.halfWidth and math.abs(offset.y) < RIG.halfLength
            and offset.z > -0.5 and offset.z < 3.0
        then
            return vehicle
        end
    end
end

--- Moves the front rollers to this vehicle's wheelbase. The rear axle sits
--- at -1.0 m, so only the distance forwards is measured.
local function frontFor(vehicle)
    local front = GetEntityBoneIndexByName(vehicle, 'wheel_lf')
    local rear = GetEntityBoneIndexByName(vehicle, 'wheel_lr')
    if front == -1 or rear == -1 then return RIG.frontDefault end

    local wheelbase = #(GetWorldPositionOfEntityBone(vehicle, front)
        - GetWorldPositionOfEntityBone(vehicle, rear))

    return math.max(RIG.frontMin + 0.22, math.min(RIG.frontMax - 0.22, -1.0 + wheelbase))
end

--- One step for a dyno rig. Returns whether anything is spinning.
local function stepRig(rig, dt)
    local base = rig.objects.base
    local now = GetGameTimer()

    if now >= rig.nextScan then
        rig.vehicle = vehicleOnRig(base)
        rig.nextScan = now + 500
    end

    local vehicle = rig.vehicle
    if vehicle and not DoesEntityExist(vehicle) then vehicle, rig.vehicle = nil, nil end

    local target, engineRunning = 0.0, false

    if vehicle and GetIsVehicleEngineRunning(vehicle) then
        engineRunning = true
        target = GetVehicleCurrentRpm(vehicle) * (GetVehicleCurrentGear(vehicle) + 1) * 9.0

        if rig.measured ~= vehicle then
            rig.front = frontFor(vehicle)
            rig.measured = vehicle
        end
    elseif not vehicle then
        rig.measured = nil
    end

    rig.rollSpeed = rig.rollSpeed + (target - rig.rollSpeed) * math.min(dt * 2.0, 1.0)
    if math.abs(rig.rollSpeed) < 0.01 then rig.rollSpeed = 0.0 end

    local fanTarget = engineRunning and 1600.0 or 0.0
    local fanStep = dt * 600.0
    rig.fanSpeed = math.abs(fanTarget - rig.fanSpeed) <= fanStep and fanTarget
        or rig.fanSpeed + (fanTarget > rig.fanSpeed and fanStep or -fanStep)

    local spinning = rig.rollSpeed ~= 0.0 or rig.fanSpeed ~= 0.0

    if spinning or not rig.posed then
        rig.rollAngle = (rig.rollAngle - math.deg(rig.rollSpeed) * dt) % 360.0
        rig.fanAngle = (rig.fanAngle + rig.fanSpeed * dt) % 360.0
        poseRig(rig)
        rig.posed = true
    end

    return spinning or engineRunning
end

local function collectRigs()
    for workshopId, workshop in pairs(Config.Workshops) do
        for index, station in ipairs(workshop.stations or {}) do
            if station.type == Const.Station.DYNO and station.coords then
                rigs[#rigs + 1] = {
                    key = ('%s_%d'):format(workshopId, index),
                    workshop = workshopId,
                    station = station,
                    coords = vector3(station.coords.x, station.coords.y, station.coords.z),
                    heading = station.coords.w or 0.0,
                    objects = {},
                }
            end
        end
    end
end

local function rigLoop()
    local range = Config.Decor and Config.Decor.spawnDistance or 150.0
    local last = GetGameTimer()
    local nextBuild = 0

    while rigsRunning do
        local now = GetGameTimer()
        local dt = math.min((now - last) / 1000.0, 0.25)
        last = now

        local origin = GetEntityCoords(PlayerPedId())
        local busy = false

        for _, rig in ipairs(rigs) do
            local distance = #(origin - rig.coords)
            local base = rig.objects.base

            if (not base or not DoesEntityExist(base)) and distance <= range and now >= nextBuild
                and StationGround.ready(rig.workshop)
            then
                rigDelete(rig)
                -- the measured floor of the station
                local c = rig.station.coords
                rig.coords = vector3(c.x, c.y, c.z)

                -- Pose right away, not on the first spin: until then the
                -- rollers would lie around loose.
                if buildRig(rig) then
                    poseRig(rig)
                    rig.posed = true
                end

                nextBuild = now + 2000
            elseif base and DoesEntityExist(base) and distance < 60.0 then
                if stepRig(rig, dt) and distance < 40.0 then busy = true end
            end
        end

        Wait(busy and 0 or 500)
    end
end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if Config.Dyno.rig == false then return end

    collectRigs()
    if #rigs == 0 then return end

    CreateThread(function()
        while not NetworkIsSessionStarted() or not DoesEntityExist(PlayerPedId()) do
            Wait(500)
        end

        rigsRunning = true
        rigLoop()
    end)
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    rigsRunning = false
    for _, rig in ipairs(rigs) do rigDelete(rig) end
end)
