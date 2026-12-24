Handling = {}

-- Wear effects are set once when entering the vehicle, never in a loop.
-- The only exception is the stutter when pulling away, and even that runs only
-- for the vehicle the player is actually sitting in. See rule 8.5.

local ROLL_INTERVAL = 60000
local STUTTER_COOLDOWN = 8000
local BURST_SPEED = 13.9

local applied = nil
local appliedWear = nil
local speedLimit = nil
local restore = {}

-- Counter against duplicate effect threads.
--
-- The loops below only stop on their next tick (500 or 2500 ms). If the
-- player gets back in within that window, 'Handling.apply' sets 'applied'
-- again; the old loop never sees its exit condition and keeps running. That
-- doubled the failure and stutter chance and the smoke, cumulatively with
-- every quick re-entry. Same pattern as 'monitor' in client/vehicle/effects.lua.
local generation = 0

-- The power loss currently set. Kept because nitrous overrides the multiplier
-- for its boost and must restore it afterwards: resetting to 0.0 would be the
-- NORMAL value and would silently wipe out the wear.
local powerLoss = 0.0

-- Same for torque. Since NOS boosts through torque and
-- 'SetVehicleCheatPowerIncrease' (like te_tuner), this value must also be
-- restored after the boost, to the wear value, not to 1.0.
local torqueFactor = 1.0

-- The active drift mode: { vehicle, original = { field = value } } or nil.
-- Declared up here because the ESP handler (further down) already reads it.
local drift = nil

local function percentOf(wear, part)
    return math.min(100.0, wear and wear[part] or 0.0)
end

-- Reading the current value back would compound on every entry, because the
-- previous multiplication is already in there.
local function scaleHandling(vehicle, field, factor)
    if restore[field] == nil then
        restore[field] = GetVehicleHandlingFloat(vehicle, 'CHandlingData', field)
    end

    SetVehicleHandlingFloat(vehicle, 'CHandlingData', field, restore[field] * factor)
end

--- Set a speed limit, or lift it again with 0.
---
--- Lifting is required: otherwise a vehicle on a spare wheel stays capped at
--- 80 until respawn, even after a full, paid repair.
---
--- 0.0 is NOT the way back (that would be standstill). GTA takes a value above
--- any reachable speed instead.
local NO_SPEED_LIMIT = 500.0

-- Two reasons can limit at the same time: the spare wheel from roadside
-- assistance ('service') and a wheel that is missing entirely ('wheel'). If
-- the last writer won, a spare wheel would lift the stricter limit of a
-- missing wheel. So they are kept apart, and the smallest one applies.
local limits = { service = nil, wheel = nil, engine = nil }

local function pushLimit(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end

    local lowest = nil

    for _, value in pairs(limits) do
        if value and (not lowest or value < lowest) then lowest = value end
    end

    speedLimit = lowest

    SetEntityMaxSpeed(vehicle, speedLimit and (speedLimit / 3.6) or NO_SPEED_LIMIT)
end

function Handling.applySpeedLimit(vehicle, kmh)
    limits.service = (kmh or 0) > 0 and kmh or nil
    pushLimit(vehicle)
end

--- How bad the engine is, between 0 and 1.
---
--- TWO sources, and both count: the wear from the database (what the workshop
--- bills) and GTA's engine health, i.e. acute crash damage.
---
--- Counting wear alone let a car whose engine was half wrecked in a crash keep
--- its full top speed, because nothing was in the database.
---
--- Added and capped at 1: an already worn engine that also takes a crash is
--- worse off than either case alone.
local function engineCondition(vehicle, wear)
    local worn = percentOf(wear, 'engine') / 100
    local hurt = math.max(0.0, (1000.0 - GetVehicleEngineHealth(vehicle)) / 1000.0)

    return math.min(1.0, worn + hurt), math.min(1.0, hurt)
end

--- Relate the share to the threshold ('Config.Wear.effects.effectsFrom').
---
--- Below it the car drives unchanged; above it the effect grows from zero to
--- its full value. Same pattern as 'hardStartFrom' in 'Handling.hardStart'.
---
--- Without this threshold every effect would kick in from the first fraction
--- of a percent. That hurts most at top speed, because the cap sits at the top
--- speed of the STOCK model: a tuned car would drop to stock level at the
--- slightest scratch, and since 0.07 percent engine damage yields no finding,
--- nobody could repair it.
local function overThreshold(value)
    local from = (Config.Wear.effects.effectsFrom or 0) / 100

    if from <= 0 then return value end
    if value <= from then return 0.0 end

    -- Stretch onto the remaining range so a total wreck still has the full
    -- effect and not just three quarters of it.
    return (value - from) / (1.0 - from)
end

local function applyWear(vehicle, wear)
    local effects = Config.Wear.effects
    local combined, hurt = engineCondition(vehicle, wear)
    local engine = overThreshold(combined)
    local brakes = overThreshold(percentOf(wear, 'brakesystem') / 100)
    local tires = overThreshold(percentOf(wear, 'tires') / 100)

    powerLoss = 0.0
    torqueFactor = 1.0

    if engine > 0 then
        powerLoss = -(effects.maxPowerLoss * engine)
        torqueFactor = 1.0 - (effects.maxSpeedLoss / 100 * engine)
        SetVehicleEnginePowerMultiplier(vehicle, powerLoss)
        SetVehicleEngineTorqueMultiplier(vehicle, torqueFactor)

        -- And really cap the top speed.
        --
        -- Power and torque only slow down ACCELERATION; once at the top, the car
        -- keeps its top speed (half engine damage, still full speed). The limit goes
        -- through the same path as the spare wheel so the reasons do not cancel each
        -- other out.
        --
        -- Two rules keep a tuned car from dropping to stock top speed too early:
        --
        --  * The threshold. Wear only caps the top speed from 'maxSpeedFrom'
        --    (default 50 %); below that it only costs power and torque (above).
        --    Acute crash damage still caps from 'effectsFrom': a half-destroyed
        --    engine should not run at full speed.
        --  * The reference value. 'GetVehicleEstimatedMaxSpeed' is the top speed of
        --    the STOCK model, but handling tuning (te_tuner, drift) raises
        --    'fInitialDriveMaxFlatVel' on the vehicle. So the larger of the two
        --    values is used: a reference that is too high only makes the cap milder,
        --    one that is too low throws tuned cars back to stock.
        local acute = overThreshold(hurt)
        local speedFrom = (effects.maxSpeedFrom or 50) / 100
        local worn = combined > speedFrom and (combined - speedFrom) / (1.0 - speedFrom) or 0.0
        local cut = math.max(acute, worn)

        local top = math.max(GetVehicleEstimatedMaxSpeed(vehicle),
            GetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fInitialDriveMaxFlatVel')) * 3.6

        if cut > 0 and top > 0 then
            limits.engine = top * (1.0 - (effects.maxSpeedLoss / 100 * cut))
        else
            limits.engine = nil
        end

        pushLimit(vehicle)
    else
        limits.engine = nil
        pushLimit(vehicle)
    end

    if brakes > 0 then
        scaleHandling(vehicle, 'fBrakeForce', 1.0 - (effects.maxBrakeLoss / 100 * brakes))
    end

    if tires > 0 then
        local grip = 1.0 - (effects.maxGripLoss / 100 * tires)
        scaleHandling(vehicle, 'fTractionCurveMax', grip)
        scaleHandling(vehicle, 'fTractionCurveMin', grip)
    end

    -- And put the suspension back.
    --
    -- 'SetVehicleEnginePowerMultiplier' and 'SetVehicleEngineTorqueMultiplier'
    -- reset GTA's wheel system to the stock model. The hold loop restores the
    -- wheel offsets every frame by itself, but not width, size and height: only
    -- the expensive pass sets those, and it does not run a second time for an
    -- unchanged profile (see 'track'). The result was a car with its wheels
    -- sticking out but sitting at stock height.
    --
    -- te_tuner did the same after every wheel-system reset, there with
    -- 'forceAll'. Marking it is enough here, because our pass compares against
    -- stock, and stock is exactly the state after the reset.
    if TuningFx and TuningFx.reapply then TuningFx.reapply(vehicle) end
end

local function rollStall(vehicle, engine)
    if engine < Config.Wear.states.critical then return end
    if math.random(100) > Config.Wear.effects.stallChancePerMinute then return end

    SetVehicleEngineOn(vehicle, false, true, true)
    Notify.warn('wear.engine_damaged')
end

local function rollBurst(vehicle, tires)
    if tires < Config.Wear.states.critical then return end
    if GetEntitySpeed(vehicle) < BURST_SPEED then return end
    if math.random(100) > Config.Wear.effects.tireBurstChancePerMinute then return end

    local intact = {}

    for index = 0, 5 do
        if not IsVehicleTyreBurst(vehicle, index, false) then intact[#intact + 1] = index end
    end

    if #intact == 0 then return end

    SetVehicleTyreBurst(vehicle, intact[math.random(#intact)], false, 1000.0)
end

local function rollStutter(vehicle, engine)
    if engine < Config.Wear.states.worn then return false end

    local speed = GetEntitySpeed(vehicle)
    if speed < 0.5 or speed > 6.0 then return false end
    if math.random(100) > Config.Wear.effects.stutterChance then return false end

    SetVehicleEngineOn(vehicle, false, true, true)
    Wait(math.random(150, 350))
    SetVehicleEngineOn(vehicle, true, true, false)

    return true
end

local function runEffects(vehicle, wear, token)
    local engine = percentOf(wear, 'engine')
    local tires = percentOf(wear, 'tires')

    -- A fresh vehicle has nothing that could fail. Otherwise the thread would run
    -- every half second while anyone sits in any car, with the inner rolls
    -- bailing out right away (rule 8.1).
    if engine < Config.Wear.states.worn and tires < Config.Wear.states.critical then
        return
    end

    CreateThread(function()
        local nextRoll = GetGameTimer() + ROLL_INTERVAL
        local nextStutter = 0

        while token == generation and applied == vehicle and DoesEntityExist(vehicle) do
            if GetVehiclePedIsIn(PlayerPedId(), false) ~= vehicle then break end

            local now = GetGameTimer()

            if now >= nextRoll then
                nextRoll = now + ROLL_INTERVAL
                rollStall(vehicle, engine)
                rollBurst(vehicle, tires)
            end

            if now >= nextStutter and GetIsVehicleEngineRunning(vehicle) then
                if rollStutter(vehicle, engine) then
                    nextStutter = GetGameTimer() + STUTTER_COOLDOWN
                end
            end

            Wait(500)
        end

        -- Only the current run cleans up. An outdated thread would otherwise
        -- reset the handling of the FRESHLY set vehicle.
        if token == generation then Handling.clear(vehicle) end
    end)
end

--- The ESP module from the catalog, passive part. The drift mode on a key
--- (as in te_tuner) is further down.
---
--- Set once when entering, never in a loop (rule 8.5), and through the same
--- path as wear: 'scaleHandling' remembers the stock value so wear and ESP do
--- not compound each other.
local function applyEsp(vehicle)
    local esp = Config.Tuning.esp
    if not esp or not esp.enabled then return end

    local data = TuningFx and TuningFx.stateOf(vehicle) or nil
    if not data or not data.esp then return end

    scaleHandling(vehicle, 'fTractionCurveLateral', esp.tractionLateral or 1.0)
    scaleHandling(vehicle, 'fLowSpeedTractionLossMult', esp.lowSpeedGrip or 1.0)
end

--- Recalculate the effect without the state in the database having changed.
---
--- Needed after a crash: 'client/vehicle/damage.lua' lowers the engine health,
--- which feeds into 'engineCondition'. Without this call the crash only takes
--- effect on the next entry.
function Handling.refresh(vehicle)
    if not vehicle or vehicle ~= applied then return end

    applyWear(vehicle, appliedWear or {})
end

function Handling.apply(vehicle, wear)
    if not DoesEntityExist(vehicle) then return end

    if applied and applied ~= vehicle then Handling.clear(applied) end

    -- New wear in the middle of a drift (crash): restore the remembered values
    -- first, then recalculate. Otherwise both states would mix.
    if Handling.isDrifting and Handling.isDrifting(vehicle) then Handling.stopDrift(false) end

    applied = vehicle
    appliedWear = wear
    generation = generation + 1

    applyWear(vehicle, wear)
    applyEsp(vehicle)

    if percentOf(wear, 'engine') >= Config.Wear.effects.smokeFromPercent then
        Handling.startSmoke(vehicle, generation)
    end

    Handling.watchWheels(vehicle, generation)
    runEffects(vehicle, wear, generation)
end

--- While a wheel is missing, the car only drives at walking pace.
---
--- Runs as its own loop because a wheel comes off WHILE driving
--- (client/vehicle/damage.lua); on entering everything was still attached.
function Handling.watchWheels(vehicle, token)
    local limit = Config.Wheels and Config.Wheels.missingSpeedLimit or 0
    if limit <= 0 then return end

    token = token or generation

    CreateThread(function()
        while token == generation and applied == vehicle and DoesEntityExist(vehicle) do
            local gone = #Damage.missingWheels(vehicle) > 0
            local wanted = gone and limit or nil

            if wanted ~= limits.wheel then
                limits.wheel = wanted
                pushLimit(vehicle)

                if gone then Notify.warn('wear.wheel_missing') end
            end

            Wait(1000)
        end

        -- Got out or vehicle gone: the reason belongs to this vehicle and must not
        -- stick to the next one.
        limits.wheel = nil
    end)
end

--- Reapply ESP when the tuning state arrives only AFTER entering. Both are
--- server round trips, and whoever gets in faster than the network would
--- otherwise have no ESP until getting out and back in.
AddStateBagChangeHandler('te_tuning', nil, function(bagName, _, value)
    if type(value) ~= 'table' then return end

    local vehicle = GetEntityFromStateBagName(bagName)

    -- Only for the vehicle whose handling we just set. On someone else's car it
    -- has no effect, and for every passing car it would be a handling write for
    -- nothing.
    if vehicle ~= applied then return end

    if value.esp then
        -- Not during a drift: 'applyEsp' would write the lateral traction back to
        -- the ESP value, and drift mode would be half gone as soon as someone touches
        -- the neon.
        if not (drift and drift.vehicle == vehicle) then applyEsp(vehicle) end
    elseif drift and drift.vehicle == vehicle then
        -- ESP removed while drifting: drift off, which restores the remembered
        -- values. The ESP contained in them is dealt with on the next entry.
        Handling.stopDrift(false)
    elseif restore.fTractionCurveLateral ~= nil then
        -- ESP removed while someone sits inside: back to stock. Otherwise the
        -- traction bonus would stay set.
        SetVehicleHandlingFloat(vehicle, 'CHandlingData',
            'fTractionCurveLateral', restore.fTractionCurveLateral)
        SetVehicleHandlingFloat(vehicle, 'CHandlingData',
            'fLowSpeedTractionLossMult', restore.fLowSpeedTractionLossMult)
    end
end)

--- Restore the power loss that wear has set.
---
--- NOS raises torque and 'CheatPowerIncrease' for its boost. Resetting to the
--- normal values afterwards would mean "no loss": a worn engine would drive
--- like new after the first boost until the driver gets out and back in. The
--- power multiplier is reset too, in case an older state still overrides it.
---
--- Then set the suspension again: the power and boost natives reset GTA's
--- wheel system, leaving the car at stock height after the boost.
function Handling.restorePower(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end

    local own = applied == vehicle

    SetVehicleCheatPowerIncrease(vehicle, 1.0)
    SetVehicleEngineTorqueMultiplier(vehicle, own and torqueFactor or 1.0)
    SetVehicleEnginePowerMultiplier(vehicle, own and powerLoss or 0.0)

    -- If drift mode is still running, ITS boost stays.
    --
    -- This function is the single place for "power back", and nitrous calls it
    -- after every boost. Without this line a NOS burst mid-drift would take the
    -- drift boost with it until the next toggle. The config is read directly
    -- here because 'driftConfig' is declared further down.
    if drift and drift.vehicle == vehicle and drift.boost then
        local esp = Config.Tuning and Config.Tuning.esp or {}
        local power = esp.drift and esp.drift.powerMultiplier

        if power then SetVehicleEnginePowerMultiplier(vehicle, power + 0.0) end
    end

    if TuningFx and TuningFx.reapply then TuningFx.reapply(vehicle) end
end

-- ── ESP / drift mode ─────────────────────────────────────────────────────
--
-- Brought back from te_tuner (client/client.lua 'toggledrift'). Toggled by
-- key, only with ESP installed, only in the driver seat, not while NOS boosts.
--
-- The handling values are remembered as they WERE when switching on, i.e.
-- with wear and passive ESP. Exactly those come back when switching off.

-- 'drift' is declared up at 'torqueFactor': the state bag handler further up
-- already reads it, and a 'local' down here would be invisible to it (it
-- would read the always-empty global instead).
local driftToggledAt = 0

local function driftConfig()
    local esp = Config.Tuning and Config.Tuning.esp or {}
    return esp.drift or {}
end

local DRIFT_DEFAULTS = {
    maxSpeedKmh       = 150.0,
    startMaxKmh       = 120.0,
    boostAngleOn      = 12.0,
    boostAngleOff     = 8.0,
    boostAngleMax     = 100.0,
    boostMinKmh       = 15.0,
    boostHoldMs       = 500,
    suspectNearCapMs  = 5000,
}

local function driftValue(settings, key)
    local value = settings[key]
    if value == nil then value = DRIFT_DEFAULTS[key] end
    return value
end

local function slipAngle(vehicle)
    local v = GetEntityVelocity(vehicle)
    local speed = math.sqrt(v.x * v.x + v.y * v.y)
    if speed < 0.5 then return 0.0 end

    local f = GetEntityForwardVector(vehicle)
    local length = math.sqrt(f.x * f.x + f.y * f.y)
    if length < 0.01 then return 0.0 end

    local cos = (v.x * f.x + v.y * f.y) / (speed * length)
    return math.deg(math.acos(math.max(-1.0, math.min(1.0, cos))))
end

local function pushDriftLimit(vehicle)
    if applied == vehicle then
        pushLimit(vehicle)
    elseif DoesEntityExist(vehicle) then
        local cap = limits.drift
        SetEntityMaxSpeed(vehicle, cap and (cap / 3.6) or NO_SPEED_LIMIT)
    end
end

local function setDriftBoost(vehicle, on)
    if not drift or drift.vehicle ~= vehicle or drift.boost == on then return end

    drift.boost = on
    Handling.restorePower(vehicle)
end

function Handling.isDrifting(vehicle)
    if not drift then return false end

    return vehicle == nil or drift.vehicle == vehicle
end

--- End drift mode. 'quiet' skips the message; nobody needs one when getting
--- out.
function Handling.stopDrift(quiet)
    if not drift then return end

    local vehicle = drift.vehicle
    local original = drift.original
    local inertia = drift.inertia
    local stats = drift
    drift = nil

    limits.drift = nil
    pushDriftLimit(vehicle)

    -- The indicator in the te_hud speedometer. Here and not at the message
    -- below: the mode also ends silently (NOS, ESP removed, getting out), and the
    -- indicator must disappear then as well.
    if Condition and Condition.drift then Condition.drift(vehicle, false) end

    if DoesEntityExist(vehicle) then
        for field, value in pairs(original) do
            SetVehicleHandlingFloat(vehicle, 'CHandlingData', field, value)
        end

        -- Inertia is a vector and is not restored through 'original'; the loop
        -- above only knows float fields. Without this line the calmer steering would
        -- stay on the vehicle after switching off until it despawns.
        if inertia then
            SetVehicleHandlingVector(vehicle, 'CHandlingData',
                'vecInertiaMultiplier', inertia)
        end

        SetDriftTyresEnabled(vehicle, false)

        -- 'SetDriftTyresEnabled(false)' resets wheels and suspension to the stock
        -- tyre model. te_tuner then hard-reset the suspension; the set pass does the
        -- same here.
        if TuningFx and TuningFx.reapply then TuningFx.reapply(vehicle) end

        -- Restore the boost, to the WEAR value.
        --
        -- 'Handling.restorePower' exists for exactly this and is already used by
        -- nitrous: it sets 'CheatPowerIncrease' to 1.0 and both multipliers to
        -- 'powerLoss'/'torqueFactor', i.e. the state this engine's wear dictates.
        -- Resetting to the normal values would mean "no loss", and a worn engine
        -- would drive like new after the first drift.
        --
        -- 'drift' is already nil here, so the boost is not reapplied right away
        -- (see the spot in 'restorePower').
        Handling.restorePower(vehicle)
    end

    local settings = driftConfig()
    local duration = math.max(1, GetGameTimer() - stats.startedAt)
    local suspect = stats.nearCapMs >= driftValue(settings, 'suspectNearCapMs')

    local write = suspect and Log.warn or Log.debug

    write(
        'Drift mode off (%s)%s: %s, %.1f s, max %d km/h, boost %d %%, at cap %.1f s',
        quiet and 'automatic' or 'key', suspect and ' SUSPECT' or '',
        stats.plate, duration / 1000, math.floor(stats.maxKmh + 0.5),
        math.floor(stats.boostMs * 100 / duration + 0.5), stats.nearCapMs / 1000)

    if not quiet then Notify.info('drift.off') end
end

--- Pull a value into the driftable window. See 'clamp' in Config.Tuning;
--- if a direction is missing there, it is not limited.
local function clampToWindow(value, limit)
    local max = limit.max

    -- 'maxFactor' is a RELATIVE floor under the absolute cap: the cap only
    -- applies as long as it does not fall below this share of the stock value.
    -- Needed for 'fInitialDriveMaxFlatVel'; the reason is at that entry in
    -- Config.Tuning.
    --
    -- Calculated on 'value' because it is still the unchanged stock value here;
    -- clamping only happens below.
    if max and limit.maxFactor then
        max = math.max(max, value * limit.maxFactor)
    end

    if max and value > max then value = max end
    if limit.min and value < limit.min then value = limit.min end
    return value
end

--- Set up drift mode, in two steps, and the order is the whole point:
---
---   1. Pull every vehicle into the Elegy window ('clamp').
---   2. Calculate the additions on THIS clamped base ('handling').
---
--- Without step 1 the additions hit the add-on's stock values, and outliers
--- produced nonsense, e.g. 'fLowSpeedTractionLossMult' 0.5 - 0.57 = -0.07, or
--- 'fDriveBiasFront' staying at 0.7, i.e. front-wheel drive in drift mode.
--- Clamping is therefore not an extra but the precondition for the additions
--- to mean anything at all.
---
--- Every value we touch is remembered as it was BEFORE the change, including
--- the fields that are only clamped and not raised. 'stopDrift' restores
--- exactly those.
local function startDrift(vehicle)
    local settings = driftConfig()
    local original = {}

    -- Step 1: into the window.
    local basis    = {}
    local checked = 0
    local pulled  = 0

    for field, limit in pairs(settings.clamp or {}) do
        local base = GetVehicleHandlingFloat(vehicle, 'CHandlingData', field)

        if base then
            checked = checked + 1
            original[field] = base

            local value = clampToWindow(base, limit)
            basis[field] = value

            if value ~= base then
                pulled = pulled + 1
                SetVehicleHandlingFloat(vehicle, 'CHandlingData', field, value + 0.0)
            end
        end
    end

    -- Step 2: additions on the clamped base. A field without a limit keeps
    -- calculating on its stock value; that is intended.
    for _, entry in ipairs(settings.handling or {}) do
        local field = entry.field

        if type(field) == 'string' then
            local base = basis[field]

            if base == nil then
                base = GetVehicleHandlingFloat(vehicle, 'CHandlingData', field)
                if original[field] == nil then original[field] = base end
            end

            if base then
                SetVehicleHandlingFloat(vehicle, 'CHandlingData', field,
                    base + (entry.add or 0.0))
            end
        end
    end

    -- Inertia only upwards. A vector, hence separate from the floats.
    local inertia
    local minI = settings.inertiaMin

    if minI then
        local ist = GetVehicleHandlingVector(vehicle, 'CHandlingData', 'vecInertiaMultiplier')

        if ist then
            inertia = ist
            SetVehicleHandlingVector(vehicle, 'CHandlingData', 'vecInertiaMultiplier',
                vector3(math.max(ist.x, minI.x or ist.x),
                        math.max(ist.y, minI.y or ist.y),
                        math.max(ist.z, minI.z or ist.z)))
        end
    end

    -- Drag only upwards.
    if settings.dragMin then
        local drag = GetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fInitialDragCoeff')

        if drag then
            if original.fInitialDragCoeff == nil then original.fInitialDragCoeff = drag end
            if drag < settings.dragMin then
                SetVehicleHandlingFloat(vehicle, 'CHandlingData',
                    'fInitialDragCoeff', settings.dragMin + 0.0)
            end
        end
    end

    SetDriftTyresEnabled(vehicle, true)

    -- The boost, through 'SetVehicleEnginePowerMultiplier', like te_tuner.
    --
    -- 'SetVehicleCheatPowerIncrease' with 1.25 is a different native and far too
    -- weak; te_tuner uses the power multiplier with 150 in 'enableDrift'. The
    -- reasoning is at the value in Config.Tuning.
    --
    -- The same native carries the wear ('powerLoss'), so it is restored only
    -- through 'Handling.restorePower', not to 0.0 as te_tuner does.
    --
    -- It only applies while sliding; the guard below ('setDriftBoost') switches
    -- it. Otherwise the mode would be an accelerator: every car at around
    -- 290 km/h.

    -- And put the suspension back, as when switching off further down.
    -- 'SetDriftTyresEnabled' and the power multiplier throw the wheel system back
    -- to stock; that applies in both directions, not only when ending the mode.
    if TuningFx and TuningFx.reapply then TuningFx.reapply(vehicle) end

    local startKmh = GetEntitySpeed(vehicle) * 3.6

    drift = {
        vehicle   = vehicle,
        original  = original,
        inertia   = inertia,
        boost     = false,
        startedAt = GetGameTimer(),
        plate     = (GetVehicleNumberPlateText(vehicle) or '?'):gsub('^%s+', ''):gsub('%s+$', ''),
        maxKmh    = startKmh,
        boostMs   = 0,
        nearCapMs = 0,
    }

    limits.drift = driftValue(settings, 'maxSpeedKmh')
    pushDriftLimit(vehicle)

    -- With model and number of changes. A bare "drift mode on" cannot tell
    -- whether the car was pulled into the window at all and how far. A stock
    -- vehicle pulls few fields, an add-on with outliers many.
    Log.debug('Drift mode on: %s %s at %d km/h, %d of %d fields pulled into the window',
        GetDisplayNameFromVehicleModel(GetEntityModel(vehicle)) or '?', drift.plate,
        math.floor(startKmh + 0.5), pulled, checked)
    Notify.success('drift.on')

    if Condition and Condition.drift then Condition.drift(vehicle, true) end

    -- Guard: whoever gets out or changes seat gets the car back the way they
    -- took it over.
    local current = drift
    local angleOn  = driftValue(settings, 'boostAngleOn')
    local angleOff = driftValue(settings, 'boostAngleOff')
    local angleMax = driftValue(settings, 'boostAngleMax')
    local minKmh   = driftValue(settings, 'boostMinKmh')
    local holdMs   = driftValue(settings, 'boostHoldMs')
    local nearCap  = limits.drift * 0.9

    CreateThread(function()
        local last = GetGameTimer()
        local slidingAt = 0
        local repushAt = last + 1000

        while drift == current do
            Wait(100)

            if drift ~= current then break end

            local ped = PlayerPedId()

            if not DoesEntityExist(vehicle)
                or GetVehiclePedIsIn(ped, false) ~= vehicle
                or GetPedInVehicleSeat(vehicle, -1) ~= ped
            then
                Handling.stopDrift(true)
                break
            end

            local now = GetGameTimer()
            local dt = now - last
            last = now

            local kmh = GetEntitySpeed(vehicle) * 3.6
            local angle = slipAngle(vehicle)
            local threshold = current.boost and angleOff or angleOn

            if kmh >= minKmh and angle >= threshold and angle <= angleMax then
                slidingAt = now
            end

            setDriftBoost(vehicle, now - slidingAt < (current.boost and holdMs or 1))

            if kmh > current.maxKmh then current.maxKmh = kmh end
            if current.boost then current.boostMs = current.boostMs + dt end
            if kmh >= nearCap then current.nearCapMs = current.nearCapMs + dt end

            if now >= repushAt then
                repushAt = now + 1000
                pushDriftLimit(vehicle)
            end
        end
    end)
end

--- The key. In the editor and with an open UI nothing happens: the orbit
--- camera uses Shift (control 21) to speed up.
function Handling.toggleDrift()
    local settings = driftConfig()
    if not (Config.Tuning and Config.Tuning.enabled) or settings.enabled == false then return end

    if IsNuiFocused() or IsPauseMenuActive() then return end
    if TuneEditor and TuneEditor.isOpen and TuneEditor.isOpen() then return end
    if Orbit and Orbit.isActive and Orbit.isActive() then return end

    local now = GetGameTimer()
    if now - driftToggledAt < (settings.cooldownMs or 600) then return end

    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)

    -- If it is still running, switching off always works, even if something
    -- else no longer fits by now.
    if drift then
        driftToggledAt = now
        return Handling.stopDrift(false)
    end

    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    if GetPedInVehicleSeat(vehicle, -1) ~= ped then return end

    local data = TuningFx and TuningFx.stateOf(vehicle) or nil
    if not data or not data.esp then return end

    if TuningEffects and TuningEffects.isBoosting and TuningEffects.isBoosting() then
        return Notify.error('drift.nos_active')
    end

    if (settings.blockedClasses or {})[GetVehicleClass(vehicle)]
        or GetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fDriveBiasFront') >= 1.0
    then
        return Notify.error('drift.unsupported')
    end

    -- As in te_tuner: only with all wheels on the ground. Toggled in the air,
    -- the car lands with handling it never had.
    if not IsVehicleOnAllWheels(vehicle) then return end

    local kmh = GetEntitySpeed(vehicle) * 3.6
    local startMax = driftValue(settings, 'startMaxKmh')

    if kmh > startMax then
        driftToggledAt = now
        Log.debug('Drift mode refused: %s at %d km/h (limit %d)',
            (GetVehicleNumberPlateText(vehicle) or '?'):gsub('^%s+', ''):gsub('%s+$', ''),
            math.floor(kmh + 0.5), math.floor(startMax))

        return Notify.error('drift.too_fast', math.floor(startMax))
    end

    driftToggledAt = now
    startDrift(vehicle)
end

-- Key-only command (fixed name, never translated).
TE.keybind('tedrift', { description = L('keymap.drift'), key = 'LSHIFT', press = function()
    Handling.toggleDrift()
end })

function Handling.clear(vehicle)
    if applied ~= vehicle then return end

    -- Drift mode first: it remembered the values WITH wear. If it ran after the
    -- reset below, the wear would be back in afterwards.
    if drift and drift.vehicle == vehicle then Handling.stopDrift(true) end

    if DoesEntityExist(vehicle) then
        SetVehicleEnginePowerMultiplier(vehicle, 0.0)
        SetVehicleEngineTorqueMultiplier(vehicle, 1.0)
        SetVehicleCheatPowerIncrease(vehicle, 1.0)

        for field, value in pairs(restore) do
            SetVehicleHandlingFloat(vehicle, 'CHandlingData', field, value)
        end

        -- The speed limit too, not just the variable: the native stays set
        -- otherwise.
        if speedLimit then SetEntityMaxSpeed(vehicle, NO_SPEED_LIMIT) end

        -- Same as in 'applyWear': the three natives above throw the wheel system
        -- back to stock. This is the path when GETTING OUT, where the car otherwise
        -- stood at stock height while the wheels still stuck out.
        if TuningFx and TuningFx.reapply then TuningFx.reapply(vehicle) end
    end

    restore = {}
    powerLoss = 0.0
    torqueFactor = 1.0
    applied, appliedWear, speedLimit = nil, nil, nil
    limits.service, limits.wheel, limits.engine, limits.drift = nil, nil, nil, nil
end

function Handling.startSmoke(vehicle, token)
    token = token or generation

    CreateThread(function()
        while token == generation and applied == vehicle and DoesEntityExist(vehicle) do
            local position = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, 2.2, 0.4)
            UseParticleFxAssetNextCall('core')
            StartParticleFxNonLoopedAtCoord('exp_grd_bzgas_smoke',
                position.x, position.y, position.z, 0.0, 0.0, 0.0, 0.6, false, false, false)
            Wait(2500)
        end
    end)
end

-- Starting a worn engine can take a few attempts. Runs only during the start
-- itself, not while driving.
function Handling.hardStart(vehicle, wear)
    local effects = Config.Wear.effects
    local from = effects.hardStartFrom or 0
    local worst = math.max(percentOf(wear, 'engine'), percentOf(wear, 'battery'))

    -- Below the threshold it always starts.
    if worst < from then return true end

    -- Above it the chance rises from zero to 'hardStartChance' instead of
    -- already being a fifth of it at slight wear.
    local span = math.max(1, 100 - from)
    local chance = effects.hardStartChance * ((worst - from) / span)

    if math.random(100) > chance then return true end

    SetVehicleEngineOn(vehicle, false, true, true)
    Notify.warn('wear.wont_start')

    CreateThread(function()
        for _ = 1, math.random(2, 4) do
            Wait(math.random(700, 1400))
            SetVehicleEngineOn(vehicle, false, true, true)
        end
        SetVehicleEngineOn(vehicle, true, false, false)
    end)

    return false
end

-- The state changed while driving: a crash took parts with it
-- (server/modules/repair.lua).
--
-- 'Handling.apply' otherwise only runs on entering, before the crash
-- happened. Without this path the car would drive on as if nothing happened
-- until the player gets out.
--
-- A repeated 'apply' does not compound: 'scaleHandling' remembers the
-- original value the first time and always calculates from there.
RegisterNetEvent('te_mechanic:wearChanged', function(plate, wear)
    if type(plate) ~= 'string' or type(wear) ~= 'table' then return end

    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)

    if vehicle == 0 or vehicle ~= applied then return end
    if not Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate) then return end

    Handling.apply(vehicle, wear)

    -- And update the display at the wheel, otherwise it keeps showing the state
    -- from before the crash.
    if Condition and Condition.updateWear then Condition.updateWear(wear) end
end)

local function remind(response)
    local due = response.due

    if due and #due > 0 then
        local labels = {}
        for _, entry in ipairs(due) do labels[#labels + 1] = entry.label end

        Notify.warn('wear.service_due', table.concat(labels, ', '))
    end

    local inspection = response.inspection
    if not inspection then return end
    if not Config.Inspection.remindOnEnter then return end

    if inspection.none then
        Notify.warn('inspection.none')
    elseif inspection.expired then
        Notify.warn('inspection.expired')
    elseif inspection.expiringSoon then
        -- Formatted here from Unix seconds, so the date is in the player's zone.
        local stamp = inspection.expiresAt and TE.date(inspection.expiresAt, true, Config.Locale)
        Notify.info('inspection.valid_until', stamp or inspection.until_)
    end
end

--- Fetch and apply the vehicle's state.
---
--- 'silent' skips the reminders: they belong to entering, not to a resource
--- restart.
local function takeOver(vehicle, silent, reason)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end

    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))
    local response = TE.callback.await('te_mechanic:vehicleWear', plate)

    if not response or not response.ok or not response.wear then
        -- With plate and reason, so the log shows whether the state arrived on
        -- entering at all.
        Log.debug('Take over state (%s): %s - no wear found',
            reason or 'enter', tostring(plate))
        return
    end

    Handling.apply(vehicle, response.wear)

    -- Starting belongs to entering. Otherwise the second fetch after retrieving
    -- from the garage would roll a second time.
    if reason ~= 'retrieve' then Handling.hardStart(vehicle, response.wear) end
    if not silent then remind(response) end

    Log.debug('Take over state (%s): %s - wear found, engine %.1f %%, '
        .. 'engine health %.0f, cap %s', reason or 'enter', tostring(plate),
        tonumber(response.wear.engine) or 0.0, GetVehicleEngineHealth(vehicle),
        speedLimit and ('%.0f km/h'):format(speedLimit) or 'none')

    -- Passed on instead of discarded.
    --
    -- This response carries the vehicle's complete state. The display at the
    -- wheel (client/vehicle/condition.lua) hooks in here, and OTHER resources can
    -- do the same without te_mechanic having to know them.
    TriggerEvent('te_mechanic:vehicleCondition', plate, response)
end

AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkPlayerEnteredVehicle' then return end
    if args[1] ~= PlayerId() then return end

    takeOver(args[2])
end)

-- A resource restart is not entering a vehicle.
--
-- Everything here hangs on the 'CEventNetworkPlayerEnteredVehicle' event,
-- which is long over when the resource restarts while driving. Until the next
-- exit there was neither the display at the wheel nor the wear handling: the
-- car drove like new and nobody saw why. On a development server that
-- restarts constantly this is the normal case, not the exception.
AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    CreateThread(function()
        -- A short pause: the server callback needs an established connection, which
        -- does not exist yet in the frame the resource starts.
        Wait(2000)

        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)

        -- Only in the driver seat: a passenger does not get the handling set and
        -- does not need the display.
        if vehicle == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then return end

        takeOver(vehicle, true, 'restart')
    end)
end)

-- Fetch the state once more after retrieving from the garage.
--
-- te_garage puts the player in the driver seat right after this event, and
-- entering triggers 'takeOver' while the garage is still applying health and
-- tuning (applyHealthWithRetry, props). The handling would then be calculated
-- from an intermediate state, giving a different speed than after getting in
-- a second time.
--
-- Signature (te_garage/client/spawn.lua): { plate, netId, vehicle, garageId }.
-- The event can arrive twice (control obtained later); a second 'takeOver'
-- only calculates the same again, 'scaleHandling' does not compound.
local RESPAWN_TAKEOVER_DELAY = 2500

AddEventHandler('te_garage:vehicleSpawned', function(data)
    if type(data) ~= 'table' then return end

    CreateThread(function()
        Wait(RESPAWN_TAKEOVER_DELAY)

        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)

        -- Only in the driver seat of THIS vehicle. Whoever already got out or drives
        -- another one gets nothing set.
        if vehicle == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then return end

        if data.vehicle and data.vehicle ~= 0 and data.vehicle ~= vehicle then
            if not (type(data.plate) == 'string'
                and Const.SamePlate(GetVehicleNumberPlateText(vehicle), data.plate))
            then
                return
            end
        end

        takeOver(vehicle, true, 'retrieve')
    end)
end)
