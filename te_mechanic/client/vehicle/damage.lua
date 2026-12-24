Damage = {}

-- ONE thread for everything that watches for damage, including the wheel that
-- flies off. te_misc/wheelbreak used two loops (50 ms speed history, 100 ms
-- crash evaluation) - merged here they cost less than before.

local WHEEL_BREAK_SPEED = 125
local WHEEL_BREAK_CHANCE = 50
local MIN_DAMAGE_DELTA = 75.0

-- The history MUST be longer than the settlement window of the engine
-- transfer (below: 1000 ms). Otherwise an impact at the edge of the window
-- slips through the speed gate: the car is already standing when the window
-- settles, and if the last fast frame has dropped out of the history by then,
-- the gate only sees speed 0.
-- 20 * 100 ms = 2000 ms against 1000 ms, a factor of two in reserve.
local HISTORY_SIZE = 20
local TICK_MS = 100

-- Fallbacks for 'Config.Crash.minSpeed' and 'Config.Crash.impactDelta'.
-- Defined once here so no bare number sits in three places.
local DEFAULT_MIN_SPEED = 20
local DEFAULT_IMPACT_DELTA = 25.0

local EXCLUDED_CLASSES = { [8] = true, [13] = true, [14] = true, [15] = true, [16] = true }

local state = {
    speeds = {},
    lastBody = nil,
    lastVehicle = nil,
    cooldown = 0,
    ticksLeft = 0,
    accumulated = 0.0,
    preCrashSpeed = 0,
    paintDamage = 0.0,

    -- The largest body loss of a SINGLE frame in the current crash window. It
    -- tells a hit from scraping: a grounded car keeps losing a little body
    -- health, an impact takes a lot at once. Needed so a vehicle rammed while
    -- standing does not slip through the speed gate.
    peakDelta = 0.0,

    -- Separate window for the engine transfer. The threshold applies per
    -- SECOND, but this thread runs ten times as often - no single frame on its
    -- own would get over the threshold.
    engineWindow = 0.0,
    engineTicks = 0,
}

local function maxRecentSpeed()
    local highest = 0
    for _, speed in ipairs(state.speeds) do
        if speed > highest then highest = speed end
    end
    return highest
end

local function pushSpeed(speed)
    table.insert(state.speeds, 1, speed)
    if #state.speeds > HISTORY_SIZE then table.remove(state.speeds) end
end

local function resetFor(vehicle)
    state.lastVehicle = vehicle
    state.lastBody = vehicle and GetVehicleBodyHealth(vehicle) or nil
    state.cooldown = 0
    state.ticksLeft = 0
    state.accumulated = 0.0
    state.preCrashSpeed = 0
    state.peakDelta = 0.0
    state.speeds = {}

    -- MUST be reset as well. Otherwise paint damage carries over across all
    -- vehicles of a session: wrecking your own car in the morning reports the
    -- damage on a customer vehicle in the afternoon, and the diagnosis reads
    -- the mechanic's own value.
    state.paintDamage = 0.0

    -- Same reason: the engine transfer's settlement window must not carry
    -- over a vehicle change. Otherwise dent car A, get out with the window half
    -- full, and car B takes the rest as engine damage.
    state.engineWindow = 0.0
    state.engineTicks = 0
end

--- Was that an impact - or is a grounded car just scraping?
---
--- Two signs, and one is enough:
---
---   speed    Fast enough means a crash. Measured over the history and not at
---            the moment of impact, because by then the car may already be
---            standing.
---
---   force    A single frame that costs a lot of body health is always a hit.
---            Scraping on the ground takes a little all the time, never a lot
---            at once.
---
--- The second half is needed because the first only detects a crash you
--- caused yourself. A car rammed while standing has speed 0 - and a heavy
--- vehicle, or one with its front against a wall, does not get over the gate
--- from the push either. Without the force check such a crash would not
--- happen at all: no engine damage, no paint, no wear report.
local function isImpact(delta)
    local crash = Config.Crash or {}

    return maxRecentSpeed() >= (crash.minSpeed or DEFAULT_MIN_SPEED)
        or (delta or 0.0) >= (crash.impactDelta or DEFAULT_IMPACT_DELTA)
end

-- Body damage becomes engine damage.
--
-- On impact GTA damages almost only the body; engine health stays nearly
-- untouched. The car looks dented and drives like new - which takes away the
-- consequences of crashes. So the body loss is transferred, amplified and
-- weighted by vehicle class (Config.Crash, method from an earlier damage
-- script).
--
-- Returns the new body value when it intervened - the caller MUST take it as
-- the new reference value. Otherwise the next pass reads its own reduction as
-- a fresh impact and the car falls apart by itself within seconds.
local function transferToEngine(vehicle, class, delta)
    local crash = Config.Crash

    if not crash or not crash.enabled then return nil end

    -- Only real impacts go to the engine.
    --
    -- A vehicle with extreme suspension settings bottoms out and then touches
    -- the ground constantly - standing, manoeuvring, parking in and out.
    -- Without this gate every such touch turned body damage into engine damage
    -- and the car fell apart while standing (tyres burst even just from
    -- parking).
    --
    -- A tight limit on the wheel offset was the wrong fix: it hit paid-for
    -- suspension setups and not the cause. So the gate lives here, and the
    -- limit may stay wide.
    --
    -- Frames that do not qualify are SKIPPED, the window is not discarded:
    -- otherwise the next scraping frame wipes out the hit that just came
    -- through. The window still closes after its second and settles what
    -- qualified - for a car scraping while standing that is nothing.
    if isImpact(delta) then
        state.engineWindow = state.engineWindow + math.max(0.0, delta)
    end

    state.engineTicks = state.engineTicks + 1

    -- Settle only after a full second.
    if state.engineTicks < math.floor(1000 / TICK_MS) then return nil end

    local window = state.engineWindow

    state.engineWindow = 0.0
    state.engineTicks = 0

    if window <= 0.0 then return nil end

    local weight = (crash.byClass or {})[class] or 0.6
    local damage = window * (crash.factor or 3.0) * weight

    if damage <= (crash.threshold or 10.0) then return nil end

    local engine = GetVehicleEngineHealth(vehicle)
    local body = GetVehicleBodyHealth(vehicle)

    SetVehicleEngineHealth(vehicle,
        math.max(engine - damage, crash.minEngineHealth or 100.0))

    local newBody = math.max(body - damage * (crash.toBody or 0.1),
        crash.minBodyHealth or 100.0)

    SetVehicleBodyHealth(vehicle, newBody)

    -- Make it noticeable right away. 'Handling.apply' only runs when getting
    -- in, before the crash happened - without this call the car drives on with
    -- a half-wrecked engine as before until the driver gets out.
    if Handling and Handling.refresh then Handling.refresh(vehicle) end

    Log.debug('Crash: %.0f body -> %.0f engine damage (class %d, factor %.2f)',
        window, damage, class, weight)

    return newBody
end

local function breakWheel(vehicle)
    BreakOffVehicleWheel(vehicle, math.random(0, 3), true, false, true, false)
    state.cooldown = 5000
end

-- A wheel that came off, detected.
--
-- 'IsVehicleTyreBurst' does not help here: it says something about the TYRE on
-- the wheel - flat or driven on the rim. When the whole wheel is gone there is
-- no tyre left to ask about. 'GetVehicleWheelHealth' is useless as well, the
-- value does not change.
--
-- What changes is the bone: it drops to the map origin. So the distance is
-- measured to the VEHICLE and not against 0,0,0 - if the car happens to stand
-- near the origin, the absolute check would be inverted.
--
-- The tyre indices next to them are those of 'IsVehicleTyreBurst', not of the
-- wheel bones: GTA numbers the two differently, and the rest of the system
-- works in tyre indices.
local WHEEL_BONES = {
    { bone = 'wheel_lf', tyre = 0 },
    { bone = 'wheel_rf', tyre = 1 },
    { bone = 'wheel_lr', tyre = 4 },
    { bone = 'wheel_rr', tyre = 5 },
}

-- No wheel sits further than this from the vehicle centre, not even on a semi truck.
local WHEEL_REACH = 12.0

--- The tyre indices of the wheels that are MISSING. Empty when all are on.
function Damage.missingWheels(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return {} end

    local missing = {}
    local centre = GetEntityCoords(vehicle)

    for _, wheel in ipairs(WHEEL_BONES) do
        local bone = GetEntityBoneIndexByName(vehicle, wheel.bone)

        if bone and bone ~= -1 then
            local at = GetWorldPositionOfEntityBone(vehicle, bone)

            if #(at - centre) > WHEEL_REACH then
                missing[#missing + 1] = wheel.tyre
                Log.debug('Wheel %s missing (bone %.0f m from the vehicle)',
                    wheel.bone, #(at - centre))
            end
        end
    end

    return missing
end

-- Paint damage is kept as a value, not as a visible scratch: GTA cannot draw
-- scratches without per-model textures, and the value is all the diagnosis and
-- the price need.
local function addPaintDamage(amount)
    state.paintDamage = math.min(100.0, state.paintDamage + amount * 0.05)
end

local function evaluateCrash(vehicle)
    local crash = Config.Crash or {}

    -- The same double check as for the engine transfer, only over the crash
    -- window instead of a single frame: 'preCrashSpeed' is the highest speed
    -- in it, 'peakDelta' the hardest single hit.
    --
    -- The wheel break below has its own, much higher gate in
    -- 'WHEEL_BREAK_SPEED' - but paint damage and the wear report to the server
    -- had none. A grounded car touches the ground constantly while standing,
    -- and each touch added paint damage and reported wear: not the impact
    -- itself, but wear that kept running while standing.
    local hit = state.preCrashSpeed >= (crash.minSpeed or DEFAULT_MIN_SPEED)
        or state.peakDelta >= (crash.impactDelta or DEFAULT_IMPACT_DELTA)

    if not hit then
        state.accumulated = 0.0
        state.preCrashSpeed = 0
        state.peakDelta = 0.0
        return
    end

    if state.preCrashSpeed >= WHEEL_BREAK_SPEED
        and state.accumulated >= MIN_DAMAGE_DELTA
        and math.random(100) <= WHEEL_BREAK_CHANCE then
        breakWheel(vehicle)
    end

    addPaintDamage(state.accumulated)

    -- Report from the threshold at which a crash causes wear - not from the
    -- much higher one at which a wheel flies off.
    --
    -- 'MIN_DAMAGE_DELTA' is 75, but measured impacts are 10 to 50. Gated on it,
    -- the engine damage on the vehicle applied every time but the report to
    -- the server never did, so wear in the database never rose.
    local report = (Config.Wear.crash and Config.Wear.crash.fromImpact)
        or MIN_DAMAGE_DELTA

    if state.accumulated >= report then
        TriggerServerEvent('te_mechanic:reportDamage',
            Const.Plate(GetVehicleNumberPlateText(vehicle)),
            { paint = state.paintDamage, impact = state.accumulated })
    end

    state.accumulated = 0.0
    state.preCrashSpeed = 0
    state.peakDelta = 0.0
end

function Damage.paintLevel()
    return state.paintDamage
end

--- The garage changed the body health - that is not a crash.
---
--- When taking a vehicle out, te_garage spawns it UNDAMAGED (body 1000) and
--- puts the player in right away to force network ownership. Only then does
--- it apply the stored damage. By that time 'resetFor' has already remembered
--- lastBody = 1000, and the watcher's next pass read the difference as a fresh
--- impact - 'transferToEngine' turned it into 1.8 times as much ENGINE damage
--- (e.g. spawn body=904 -> "96 body -> 173 engine damage" two seconds later).
--- Cars ended up throttled (GTA limits power below ~500 engine health) and
--- needed the same repair again right after it was done.
---
--- Why not simply a grace window after 'te_garage:vehicleSpawned': the event
--- fires before the health is applied, and 'applyHealthWithRetry' retries over
--- the ownership deadline. A time window covering both would also swallow any
--- real crash in the first seconds. This event instead arrives exactly when
--- the garage has set the value.
---
--- If it arrives for a vehicle other than the watched one, there is nothing to
--- do: 'resetFor' takes the already lowered value as reference when getting
--- in, so phantom damage cannot occur.
AddEventHandler('te_garage:healthRestored', function(data)
    local veh = data and data.vehicle

    if not veh or veh == 0 then return end
    if veh ~= state.lastVehicle then return end
    if not DoesEntityExist(veh) then return end

    local before = state.lastBody
    local now    = GetVehicleBodyHealth(veh)

    state.lastBody     = now
    state.engineWindow = 0.0
    state.engineTicks  = 0
    state.ticksLeft    = 0
    state.accumulated  = 0.0
    state.peakDelta    = 0.0

    -- Only log when something was actually caught. Without this gate every
    -- retry of the garage writes a line, even when nothing changed.
    if before and (before - now) > 1.0 then
        Log.debug('Reference value updated: body %.0f -> %.0f, not a crash '
            .. '(garage, netId %s) - prevented engine damage about %.0f',
            before, now, tostring(data.netId),
            (before - now) * ((Config.Crash or {}).factor or 3.0)
                * (((Config.Crash or {}).byClass or {})[GetVehicleClass(veh)] or 0.6))
    end
end)

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)

        if vehicle == 0 or GetPedInVehicleSeat(vehicle, -1) ~= ped then
            if state.lastVehicle then resetFor(nil) end
            Wait(1000)
            goto continue
        end

        if vehicle ~= state.lastVehicle then resetFor(vehicle) end

        local class = GetVehicleClass(vehicle)
        local body = GetVehicleBodyHealth(vehicle)
        local delta = math.max(0.0, (state.lastBody or body) - body)

        -- The speed history is kept for EVERY class, including those excluded
        -- from the wheel break.
        --
        -- The engine transfer reads it too (transferToEngine) - kept only for
        -- classes that can lose wheels, motorbikes, boats, helicopters and
        -- planes would report speed 0 forever and never get engine damage from
        -- an impact again.
        pushSpeed(math.ceil(GetEntitySpeed(vehicle) * 3.6))

        if not EXCLUDED_CLASSES[class] then
            local collided = HasEntityCollidedWithAnything(vehicle)

            if (collided or delta > 0) and state.ticksLeft == 0 and state.cooldown <= 0 then
                state.ticksLeft = 5
                state.accumulated = 0.0
                state.peakDelta = 0.0
                state.preCrashSpeed = maxRecentSpeed()
            end

            if state.ticksLeft > 0 then
                if delta > 0 then
                    state.accumulated = state.accumulated + delta

                    -- The hardest single hit in the window. 'evaluateCrash'
                    -- uses it to tell an impact from scraping - the sum alone
                    -- cannot, a grounded car reaches it too.
                    if delta > state.peakDelta then state.peakDelta = delta end
                end

                local current = maxRecentSpeed()
                if current > state.preCrashSpeed then state.preCrashSpeed = current end

                state.ticksLeft = state.ticksLeft - 1
                if state.ticksLeft == 0 then evaluateCrash(vehicle) end
            end
        end

        -- The engine transfer applies to EVERY class - a motorbike takes less
        -- than a lorry, which the factor handles, not the exclusion above. The
        -- return value MUST become the new reference value: otherwise the next
        -- pass reads its own reduction as a fresh impact.
        state.lastBody = transferToEngine(vehicle, class, delta) or body

        if state.cooldown > 0 then state.cooldown = state.cooldown - TICK_MS end
        Wait(TICK_MS)

        ::continue::
    end
end)
