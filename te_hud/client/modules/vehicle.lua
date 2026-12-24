--- Vehicle: the 'veh' object in the state (slow) and the fast 'veh' message for speed, rpm and gear.
---
--- Three levels, from cheap to expensive:
---   1. Getting in and out: only events (game event + te_bridge vehicle cache), no loop.
---      Always runs, because the minimap ('only in a vehicle') needs it as well.
---   2. Vehicle data (fuel, lights, indicators ...): tick in the slow loop, only while sitting in a vehicle.
---   3. Speed/rpm/gear: own loop at ~66 ms, as the driver and - if the player switched it on in the HUD
---      menu - as a passenger.

local floor, ceil = math.floor, math.ceil

local FAST_MS = Config.Intervals.fast

local KMH, MPH, KNOTS = 3.6, 2.236936, 1.943844
local FEET = 3.28084

-- GetVehicleClass -> type as in the contract. Everything else is 'car'.
local CLASS_TYPE = { [8] = 'bike', [13] = 'bicycle', [14] = 'boat', [15] = 'heli', [16] = 'plane' }

local veh      = false   -- entity or false
local vtype    = 'car'
local driver   = false
local factor   = KMH     -- m/s -> display unit
local maxSpeed = 200
local engineOn = false

-- Fields that other resources contribute (export 'SetVeh'): only the respective script knows cruise control
-- and seatbelt. They override the own values and expire when getting out.
local extras = {}

local fastRunning = false
local resend      = false   -- UI reloaded: send the fast values once more

local vehicle

Hud.set('veh', false)

local function isOn(value)
    -- Depending on the runtime, BOOL outputs come as a number or as a boolean.
    return value == true or value == 1
end

local function setUnit()
    if vtype == 'boat' or vtype == 'plane' or vtype == 'heli' then
        factor = KNOTS
    elseif Hud.settings.speedUnit == 'mph' then
        factor = MPH
    else
        factor = KMH
    end

    -- End of the speedometer scale. Cars and motorbikes have a fixed end (Config.SpeedoMax, 300 km/h), so every
    -- speedometer looks the same and speeds are recognised by the needle position. Everything else gets the
    -- estimated top speed plus a quarter of headroom, rounded to full 20. Whoever knows better sets 'maxSpeed'
    -- through SetVeh.
    if vtype == 'car' or vtype == 'bike' then
        local top = Config.SpeedoMax or 300
        if factor ~= KMH then top = ceil(top * factor / KMH / 10.0) * 10 end
        maxSpeed = top
    else
        local estimate = GetVehicleEstimatedMaxSpeed(veh) * factor * 1.25
        maxSpeed = ceil(estimate / 20.0) * 20
        if maxSpeed < 40 then maxSpeed = 40 end
    end
end

local function snapshot()
    local _, lightsOn, highBeams = GetVehicleLightsState(veh)
    local indicators = GetVehicleIndicatorLights(veh)   -- 0 off, 1 left, 2 right, 3 both
    local fuel = Entity(veh).state.fuel or GetVehicleFuelLevel(veh)

    engineOn = GetIsVehicleEngineRunning(veh) and true or false

    fuel = floor(fuel + 0.5)
    if fuel < 0 then fuel = 0 elseif fuel > 100 then fuel = 100 end

    local data = {
        type          = vtype,
        driver        = driver,
        fuel          = fuel,
        engineOn      = engineOn,
        engineDamaged = GetVehicleEngineHealth(veh) < Config.EngineDamagedBelow,
        lights        = isOn(highBeams) and 2 or isOn(lightsOn) and 1 or 0,
        locked        = GetVehicleDoorLockStatus(veh) >= 2,
        cruise        = false,
        -- belt stays nil until a seatbelt script sets it -> no symbol
        indL          = indicators == 1 or indicators == 3,
        indR          = indicators == 2 or indicators == 3,
        maxSpeed      = maxSpeed,
    }

    for key, value in pairs(extras) do
        data[key] = value
    end

    return data
end

--- The fast loop. It runs while live() holds and ends by itself; it sends directly (not through Hud.set) and only
--- on a change.
local function live()
    return veh and vehicle.active and (driver or Hud.settings.speedoPassenger ~= false)
end

local function ensureFast()
    if fastRunning or not live() then return end
    fastRunning = true

    CreateThread(function()
        -- One table for all messages: creating a new one 15 times per second would be work for the garbage
        -- collector.
        local message = { action = 'veh' }
        local lastS, lastR, lastG, lastAlt

        while live() do
            if Hud.shown() and Hud.ready then
                local entity = veh

                if resend then
                    resend = false
                    lastS = nil
                end

                local s = floor(GetEntitySpeed(entity) * factor + 0.5)
                local r, g, alt = 0, nil, nil

                if engineOn and vtype ~= 'bicycle' then
                    r = floor(GetVehicleCurrentRpm(entity) * 100.0 + 0.5) / 100.0
                end

                if vtype == 'car' or vtype == 'bike' then
                    g = GetVehicleCurrentGear(entity)   -- 0 = reverse gear
                elseif vtype == 'plane' or vtype == 'heli' then
                    -- rounded to 10 feet, otherwise the last digit flickers
                    alt = floor(GetEntityCoords(entity).z * FEET / 10.0 + 0.5) * 10
                end

                if s ~= lastS or r ~= lastR or g ~= lastG or alt ~= lastAlt then
                    lastS, lastR, lastG, lastAlt = s, r, g, alt
                    message.s, message.r, message.g, message.alt = s, r, g, alt
                    SendNUIMessage(message)
                end

                Wait(FAST_MS)
            else
                -- pause menu, HideHud, cinema mode: nothing to show.
                Wait(500)
            end
        end

        fastRunning = false
    end)
end

local function publish()
    if veh and vehicle.active then
        Hud.set('veh', snapshot())
        Hud.idle('vehicle', false)
        ensureFast()
    else
        Hud.set('veh', false)
        Hud.idle('vehicle', true)
    end
end

--- Sync the state with the game. Called by the events; calling it several times in a row is harmless.
local function refresh()
    if not Hud.loaded then return end

    local ped = PlayerPedId()
    local now = GetVehiclePedIsIn(ped, false)
    if now == 0 then now = false end

    if now ~= veh then
        -- Only discard when getting out, not when getting in: a seatbelt script may already have reported its
        -- 'belt = false' before this event arrives here.
        if veh then extras = {} end

        veh = now
        if veh then
            vtype = CLASS_TYPE[GetVehicleClass(veh)] or 'car'
            setUnit()
        end

        Hud.inVehicle = veh and true or false
        Hud.emit('vehicle', Hud.inVehicle, veh)
    end

    driver = veh and GetPedInVehicleSeat(veh, -1) == ped or false
    publish()
end

vehicle = Hud.module({
    id    = 'vehicle',
    keys  = { 'veh' },
    every = Config.Intervals.slow,
    idle  = true,

    start  = publish,
    stop   = publish,
    update = publish,

    tick = function(ped)
        -- Catches what no event reports (vehicle deleted, moved by a script, seat changed).
        if GetVehiclePedIsIn(ped, false) ~= veh then
            return refresh()
        end

        driver = GetPedInVehicleSeat(veh, -1) == ped
        Hud.set('veh', snapshot())
        ensureFast()
    end,
})

-- The game event comes at once when sitting down; the vehicle cache of te_bridge (TE.onCache, checked every
-- 100 ms) also reports getting out and changing seats. Both end in `refresh`, which asks the game itself and does
-- nothing when nothing changed for the own player. The game event handler runs for EVERY game event, so it
-- compares the name first and nothing else.
AddEventHandler('gameEventTriggered', function(name)
    if name ~= 'CEventNetworkPlayerEnteredVehicle' then return end
    refresh()
end)

TE.onCache('vehicle', function() refresh() end)
TE.onCache('seat', function() refresh() end)

Hud.on('loaded', function(loaded)
    if loaded then
        refresh()
    else
        veh, driver, extras = false, false, {}
        Hud.inVehicle = false
        Hud.emit('vehicle', false, false)
        publish()
    end
end)

Hud.on('settings', function(new, old)
    if veh and new.speedUnit ~= old.speedUnit then
        setUnit()
        publish()
    elseif veh and new.speedoPassenger ~= old.speedoPassenger then
        ensureFast()
    end
end)

Hud.on('ready', function()
    resend = true
end)

--- Merge fields into the veh object (export 'SetVeh'), e.g. { cruise = true } from cruise control or
--- { belt = false } from the seatbelt script.
function Hud.setVeh(fields)
    if type(fields) ~= 'table' then return false end

    for key, value in pairs(fields) do
        if type(key) == 'string' then
            extras[key] = value
        end
    end

    if veh and vehicle.active then
        Hud.set('veh', snapshot())
    end
    return true
end
