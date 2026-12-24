TuningEffects = {}

-- What you hear and see of the tuning: backfires from the exhaust, NOS,
-- purge.
--
-- Everything comes from the base game: 'core'/'veh_backfire' as particles,
-- the '*_exhaust_pops' as sounds from the Tuners DLC, plus the standard
-- bones. No streamed files and no third resource are needed for it.
--
-- Who triggers the effect and who sees it are two different questions: only
-- the driver can trigger it, because only they press the throttle. Everyone
-- should see it, so every bang goes out as a state bag on the vehicle and
-- each machine plays it on its own.

local BAG = 'te_backfire'

local monitor = 0
local bursting = false
local nextBurstAt = 0
local lastThrottle = false

local function config()
    return Config.Tuning or {}
end

local function effects()
    return config().effects or {}
end

local function valid(vehicle)
    return vehicle and vehicle ~= 0 and DoesEntityExist(vehicle)
end

local function tuningOf(vehicle)
    return TuningFx.stateOf(vehicle) or {}
end

-- ── Particles and sound ──────────────────────────────────────────────────

local loaded = {}

local function loadPtfx(asset)
    if loaded[asset] then return true end

    RequestNamedPtfxAsset(asset)

    local deadline = GetGameTimer() + 3000
    while not HasNamedPtfxAssetLoaded(asset) do
        if GetGameTimer() > deadline then return false end
        Wait(0)
    end

    loaded[asset] = true
    return true
end

--- How a point orients its particle, in the three angles the natives expect
--- (degrees, in the vehicle's axis system).
---
--- TWO angles are stored, and their names do not say which axis they rotate
--- around:
---
---   rotX  the pitch: around the lateral axis, i.e. up or down.
---   rotY  the turn to the side: that is a rotation around the VERTICAL axis.
---
--- Passing the second one as the native's second angle does not work: that
--- angle rotates around the LONGITUDINAL axis, which for a flame pointing
--- backwards is the axis of the jet itself. A rotation around its own axis is
--- invisible on a cone, so the "turn" slider would change nothing on the
--- vehicle. It belongs in the third angle.
---
--- The field names stay as they are: they are stored like this in the
--- database and in every saved exhaust profile.
local function ptfxRotation(point)
    return (point.rotX or 0.0) + 0.0, 0.0, (point.rotY or 0.0) + 0.0
end

--- Where the flames come out. First the configured profile, then the model's
--- exhaust bones, and if there are none either, at the back of the vehicle:
--- better in the wrong place than not at all.
local function flamePoints(vehicle, data)
    local profile = data.exhaust_profile

    -- The index MUST match. Checking only for "some exhaust mod installed" let
    -- the flames keep shooting out at the old points after an exhaust change,
    -- often next to the vehicle in mid-air. te_tuner compared the index and
    -- returned nothing on a mismatch.
    local fitted = GetVehicleMod(vehicle, 4)

    if profile and #profile.offsets > 0 then
        if fitted == profile.exhaust_mod_index then return profile.offsets end

        -- Saved profiles may hold 0 instead of the -1 that 'GetVehicleMod'
        -- returns for a vehicle WITHOUT an exhaust mod. Both mean "stock
        -- exhaust"; without this the comparison fails and the whole profile,
        -- position included, is ignored.
        if fitted == -1 and profile.exhaust_mod_index == 0 then
            return profile.offsets
        end

        -- The exhaust differs from the one at configuration time. That is the
        -- only reason a saved profile is ignored here, and in game it looks as
        -- if the editor saved nothing.
        Log.debug('Exhaust profile skipped: configured for mod %d, installed is %d',
            profile.exhaust_mod_index, fitted)
    end

    local points = {}

    for _, bone in ipairs(effects().exhaustBones or {}) do
        local index = GetEntityBoneIndexByName(vehicle, bone)

        if index ~= -1 then
            local world = GetWorldPositionOfEntityBone(vehicle, index)
            local offset = GetOffsetFromEntityGivenWorldCoords(vehicle, world.x, world.y, world.z)

            points[#points + 1] = { x = offset.x, y = offset.y, z = offset.z }
        end
    end

    if #points > 0 then return points end

    local min = GetModelDimensions(GetEntityModel(vehicle))
    return { { x = 0.0, y = min.y, z = min.z + 0.3 } }
end

--- A single bang: a flame at every point, plus a sound from the car.
function TuningEffects.backfire(vehicle, scale, sound)
    if not valid(vehicle) then return end

    local particles = effects().particles or {}
    local list = scale > 0.9 and particles.large or particles.small
    if not list or #list == 0 then return end

    local particle = list[math.random(#list)]
    if not loadPtfx(particle.asset) then return end

    local data = tuningOf(vehicle)
    local size = scale * (effects().particleScale or 0.7)

    for _, point in ipairs(flamePoints(vehicle, data)) do
        local pitch, roll, yaw = ptfxRotation(point)

        UseParticleFxAssetNextCall(particle.asset)
        StartParticleFxNonLoopedOnEntity(particle.name, vehicle,
            point.x + 0.0, point.y + 0.0, point.z + 0.0,
            pitch, roll, yaw,
            size, false, false, false)
    end

    -- A single bang that ends by itself; -1 is enough here. Only something
    -- running in a loop needs its own sound ID (NOS, see below).
    if sound then
        PlaySoundFromEntity(-1, sound, vehicle, 0, false, 0)
    end
end

-- ── Backfires ────────────────────────────────────────────────────────────

local function burstConfig(data)
    return data.burst_config or config().burst
end

local function between(min, max)
    if max <= min then return min end

    return min + math.random() * (max - min)
end

--- A salvo. It stops as soon as the throttle is applied again: a backfire is
--- what happens when LETTING GO.
---
--- 'shape' and 'test' are for the preview in the editor
--- (TuningEffects.testBurst): settings other than the saved ones, and no
--- abort by throttle.
local function startBurst(vehicle, rpm, shape, test)
    shape = shape or burstConfig(tuningOf(vehicle))
    local sounds = effects().sounds or {}

    local function throttle()
        return not test and IsControlPressed(0, 71)
    end

    bursting = true
    nextBurstAt = GetGameTimer() + (effects().cooldownMs or 300)

    local token = monitor
    local pops = math.random(shape.MinPops, shape.MaxPops)
    local base = 0.35 + rpm * 0.6

    CreateThread(function()
        for index = 1, pops do
            if token ~= monitor or not valid(vehicle) then break end
            if throttle() then break end

            local scale = base * between(shape.ScaleJitterMin, shape.ScaleJitterMax)
            local sound = #sounds > 0 and sounds[math.random(#sounds)] or nil

            TuningEffects.backfire(vehicle, scale, sound)

            -- Everyone nearby should hear the same bang. The counter turns two
            -- identical salvos into two events; without it the state bag would
            -- consider the second the same and not report it.
            -- When testing from the editor, often nobody sits at the wheel, and
            -- without control over the vehicle this client may not set the bag.
            -- Then only the tester hears it.
            if not test or NetworkHasControlOfEntity(vehicle) then
                Entity(vehicle).state:set(BAG, {
                    at = GetGameTimer(),
                    scale = scale,
                    sound = sound,
                }, true)
            end

            if index < pops then
                local until_ = GetGameTimer() + math.random(shape.MinDelayMs, shape.MaxDelayMs)

                while GetGameTimer() < until_ do
                    if token ~= monitor or throttle() then
                        bursting = false
                        return
                    end

                    Wait(0)
                end
            end
        end

        bursting = false
    end)
end

--- Is this vehicle backfiring right now? Three conditions, and the third is the
--- reason the ECU exists at all: in te_tuner it was the prerequisite for
--- antilag, and without this link it would be a service that costs money and
--- does nothing.
local function antilagActive(data)
    if not data.antilag or not data.antilag_enabled then return false end
    if config().controlUnitRequired and not data.controlunit then return false end

    return true
end

--- Runs only while the driver sits in a car with antilag switched on. If they
--- get out, the counter has moved on and the loop ends by itself.
local function watchThrottle(vehicle)
    monitor = monitor + 1
    local token = monitor

    lastThrottle, bursting, nextBurstAt = false, false, 0

    CreateThread(function()
        -- The state arrives as a state bag and is sometimes still on its way
        -- when entering. Aborting right away would mean: whoever gets in faster
        -- than the network never gets backfires. So it waits a while instead of
        -- giving up.
        local waitUntil = GetGameTimer() + 10000

        while token == monitor and valid(vehicle) do
            local data = tuningOf(vehicle)

            if not antilagActive(data) then
                if GetGameTimer() > waitUntil then break end

                Wait(500)
            else
                local throttle = IsControlPressed(0, 71)
                local released = lastThrottle and not throttle
                local rpm = GetVehicleCurrentRpm(vehicle)
                local shape = burstConfig(data)

                if not bursting and released
                    and GetGameTimer() >= nextBurstAt
                    and not IsControlPressed(0, 72)
                    and rpm >= shape.MinRPM and rpm <= shape.MaxRPM
                then
                    startBurst(vehicle, rpm)
                end

                lastThrottle = throttle

                -- 50 ms is enough to detect a throttle release. 10 ms would mean a
                -- hundred iterations per second with two natives while any driver
                -- with antilag sits anywhere.
                Wait(50)
            end
        end
    end)
end

-- ── NOS ──────────────────────────────────────────────────────────────────

local NITRO_BAG = 'te_nitro'
local PURGE_BAG = 'te_purge'

local boosting = false
local boostToken = 0

local purging = false
local purgeToken = 0

-- The running flames per vehicle, including sound. They belong to the
-- vehicle, not the driver: bystanders should see them too.
local nitroFx = {}   -- vehicle -> { handles = {...}, sound = id }
local purgeFx = {}   -- vehicle -> { handles = {...} }

-- The client's own fill level per plate.
--
-- Consumption goes to the server SILENTLY during the boost, so the state bag
-- still holds the level from before the boost. Without this cache every new
-- boost would start there again, the display would jump, and refilling would
-- fail on a "full" that is long out of date. This holds what the server last
-- confirmed or what the running boost is consuming. When a new bag arrives,
-- that one applies again (see handler below).
local nosCache = {}

local function nitro()
    return effects().nitro or {}
end

local function plateOf(vehicle)
    return Const.Plate(GetVehicleNumberPlateText(vehicle))
end

local function isDriver(vehicle)
    return GetPedInVehicleSeat(vehicle, -1) == PlayerPedId()
end

local function nosLevel(vehicle, data)
    local cached = nosCache[plateOf(vehicle)]
    if cached then return cached end

    return (data or tuningOf(vehicle)).nos_level or 0.0
end

--- The fill level as this client currently knows it, for anything that wants
--- to display it.
---
--- 'data' is a tuning state that is already at hand. Needed from inside a
--- state bag handler: the new value is not in the bag there yet, and without
--- 'data' the previous level would come back.
function TuningEffects.nosLevel(vehicle, data)
    if not valid(vehicle) then return nil end

    return nosLevel(vehicle, type(data) == 'table' and data or nil)
end

function TuningEffects.isBoosting()
    return boosting
end

local function remember(vehicle, response)
    if type(response) ~= 'table' or tonumber(response.nos_level) == nil then return end

    -- Through the intermediate variable: a vehicle without a plate gives nil,
    -- and 'nosCache[nil] = ...' is a runtime error.
    local key = plateOf(vehicle)
    if key then nosCache[key] = tonumber(response.nos_level) + 0.0 end

    -- The speedometer in te_hud: after refilling and at the end of a boost this
    -- holds the level the server confirmed.
    if key and Condition and Condition.nos then Condition.nos(vehicle, nosCache[key]) end
end

--- Report consumption. Through 'tuningDrain', not 'tuningSet': the server only
--- accepts values there that are LOWER than the stored one. As long as the fill
--- level could also be set through 'tuningSet', any driver could fill the
--- bottle with a single call.
---
--- 'final' at the end of a boost: then the server distributes the level
--- through the state bag so the vehicle menu and other clients are correct.
local function storeLevel(vehicle, level, final)
    if not valid(vehicle) then return nil end

    local plate = plateOf(vehicle)
    local response = TE.callback.await('te_mechanic:tuningDrain', plate, level, final == true)

    if type(response) == 'table' then
        Log.debug('NOS consumption booked: %s %.1f (final=%s, server %.1f)',
            plate, level, tostring(final == true), tonumber(response.nos_level) or -1)

        if CarMenu and CarMenu.syncTuning then CarMenu.syncTuning(response) end
    else
        Log.debug('NOS consumption refused: %s %.1f (final=%s)', plate, level, tostring(final == true))
    end

    return response
end

--- Start looped effects at a list of points. The handles are returned so they
--- can be stopped again; a non-looped effect cannot be cancelled and stacks up
--- on every press.
local function startLooped(vehicle, particle, points, scale)
    local handles = {}

    for _, point in ipairs(points) do
        local pitch, roll, yaw = ptfxRotation(point)

        UseParticleFxAssetNextCall(particle.asset)

        local handle = StartParticleFxLoopedOnEntity(particle.name, vehicle,
            point.x + 0.0, point.y + 0.0, point.z + 0.0,
            pitch, roll, yaw,
            scale + 0.0, false, false, false)

        if handle and handle ~= 0 then handles[#handles + 1] = handle end
    end

    return handles
end

local function stopLooped(handles)
    for _, handle in ipairs(handles or {}) do
        if DoesParticleFxLoopedExist(handle) then StopParticleFxLooped(handle, false) end
    end
end

--- Start flames and sound. Runs on every machine on its own; the state bag
--- only says THAT a boost is running, not what it looks like.
local function startNitroFx(vehicle)
    if nitroFx[vehicle] then return end

    local particle = nitro().ptfx
    if not particle or not particle.asset then return end
    if not loadPtfx(particle.asset) then return end

    local entry = {
        handles = startLooped(vehicle, particle, flamePoints(vehicle, tuningOf(vehicle)),
            particle.scale or 0.6),
    }

    -- With its own sound ID instead of -1: the sound runs in a loop, and
    -- without an ID it cannot be stopped; it would keep hanging on the car
    -- after letting go, for spectators too. te_tuner does it the same way.
    local sound = nitro().sound
    if sound and sound.name then
        entry.sound = GetSoundId()
        PlaySoundFromEntity(entry.sound, sound.name, vehicle, sound.set, false, 0)
    end

    nitroFx[vehicle] = entry
end

local function stopNitroFx(vehicle)
    local entry = nitroFx[vehicle]
    if not entry then return end

    stopLooped(entry.handles)

    if entry.sound then
        StopSound(entry.sound)
        ReleaseSoundId(entry.sound)
    end

    nitroFx[vehicle] = nil
end

local function purgePoints(data)
    local points = data.purge_offsets or Tuning.purgeOffsets(data.purge_offset)
    if points and #points > 0 then return points end

    return { { x = 0.0, y = 1.5, z = 0.0 } }
end

local function startPurgeFx(vehicle)
    if purgeFx[vehicle] then return end

    local particle = effects().purge or {}
    if not particle.asset or not loadPtfx(particle.asset) then return end

    purgeFx[vehicle] = {
        handles = startLooped(vehicle, particle, purgePoints(tuningOf(vehicle)), particle.scale or 0.6),
    }
end

local function stopPurgeFx(vehicle)
    local entry = purgeFx[vehicle]
    if not entry then return end

    stopLooped(entry.handles)
    purgeFx[vehicle] = nil
end

-- If someone else's vehicle disappears while boosting, no 'on = false' comes
-- any more and the entry would stay. And because 'startNitroFx' bails out
-- early when an entry exists, a later recycled entity handle would show no
-- flames. The sound is released along with it.
CreateThread(function()
    while true do
        Wait(5000)

        for vehicle in pairs(nitroFx) do
            if not valid(vehicle) then stopNitroFx(vehicle) end
        end

        for vehicle in pairs(purgeFx) do
            if not valid(vehicle) then stopPurgeFx(vehicle) end
        end
    end
end)

--- Boost while there is something in the bottle and the key is held.
function TuningEffects.boost(on)
    -- Letting go ends it immediately: the loop checks every frame.
    if not on then
        boosting = false
        return
    end

    if boosting then return end

    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if not valid(vehicle) then return end

    -- Only the driver presses the throttle, so only they can ignite.
    if not isDriver(vehicle) then return end

    local data = tuningOf(vehicle)
    if not data.nos then return end

    -- No boost without throttle. Otherwise the effect would still start for a
    -- frame and book a consumption of zero.
    if not IsControlPressed(0, 71) then return end

    local plate = plateOf(vehicle)
    local level = nosLevel(vehicle, data)

    if level <= 0 then
        Log.debug('NOS empty: %s', plate)
        return Notify.warn('nos.empty')
    end

    -- Drift and NOS exclude each other, as in te_tuner.
    if Handling.isDrifting and Handling.isDrifting(vehicle) then Handling.stopDrift(false) end

    boosting = true
    boostToken = boostToken + 1
    local token = boostToken

    CreateThread(function()
        local settings = nitro()
        local drain = settings.drainPerSecond or 12.0
        local power = settings.power or 1.6
        local torque = settings.torque or power
        local syncEvery = settings.syncIntervalMs or 5000

        local nextSync = GetGameTimer() + syncEvery
        local last = GetGameTimer()
        local reason = 'released'

        Log.debug('NOS on: %s, fill level %.1f', plate, level)

        startNitroFx(vehicle)
        Entity(vehicle).state:set(NITRO_BAG, { on = true, at = GetGameTimer() }, true)

        -- ONCE. Inside the loop every 100 ms it would keep the game's boost
        -- state alive even past letting go.
        SetVehicleBoostActive(vehicle, true)

        while true do
            if token ~= boostToken or not boosting then break end

            if not valid(vehicle) or not isDriver(vehicle) then
                reason = 'got out'
                break
            end

            if not IsControlPressed(0, 71) then
                reason = 'no throttle'
                break
            end

            -- Power as in te_tuner through torque and CheatPowerIncrease, not
            -- through the power multiplier: that one carries the wear, and both
            -- natives only work as long as they are set every frame.
            -- 'Handling.restorePower' undoes everything.
            SetVehicleCheatPowerIncrease(vehicle, power + 0.0)
            SetVehicleEngineTorqueMultiplier(vehicle, torque + 0.0)

            local now = GetGameTimer()
            level = math.max(0.0, level - drain * (now - last) / 1000.0)
            last = now
            -- See above: a nil key would abort the run, and then 'boosting'
            -- would stay true: NOS would be blocked for the rest of the session
            -- and the flames would keep running.
            if plate then nosCache[plate] = level end

            -- The speedometer in te_hud. The call runs every frame, but
            -- something only goes out when the whole percentage changes (see
            -- 'Condition.nos').
            if Condition and Condition.nos then Condition.nos(vehicle, level) end

            if level <= 0 then
                reason = 'empty'
                break
            end

            -- Save in between, not only at the end: whoever loses the connection
            -- mid-boost would otherwise get the consumption for free.
            -- In its own thread: the callback takes a ping, and the boost would
            -- stall for that long otherwise.
            if now >= nextSync then
                nextSync = now + syncEvery
                local snapshot = level
                CreateThread(function() storeLevel(vehicle, snapshot, false) end)
            end

            Wait(0)
        end

        if token == boostToken then boosting = false end

        stopNitroFx(vehicle)

        if valid(vehicle) then
            SetVehicleBoostActive(vehicle, false)
            Entity(vehicle).state:set(NITRO_BAG, { on = false, at = GetGameTimer() }, true)
        end

        -- Not to the normal values: that would erase the power loss that wear
        -- set on entering. 'restorePower' then also resets the suspension; the
        -- height was gone after the boost.
        Handling.restorePower(vehicle)
        if TuningFx and TuningFx.reapply then TuningFx.reapply(vehicle) end

        Log.debug('NOS off: %s, fill level %.1f (%s)', plate, level, reason)

        if reason == 'empty' then Notify.warn('nos.empty') end

        -- Once non-silent: afterwards the state bag is correct again, for the
        -- vehicle menu and for every other client.
        remember(vehicle, storeLevel(vehicle, level, true))
    end)
end

--- Purge: blow off NOS without using it. Pure showing off, so it costs nothing
--- from the bottle. Runs while the key is held.
function TuningEffects.purge(on)
    if not on then
        purging = false
        return
    end

    if purging then return end

    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if not valid(vehicle) or not isDriver(vehicle) then return end

    local data = tuningOf(vehicle)
    if not data.nos then return end

    purging = true
    purgeToken = purgeToken + 1
    local token = purgeToken

    CreateThread(function()
        Log.debug('Purge on: %s (%d points)', plateOf(vehicle), #purgePoints(data))

        startPurgeFx(vehicle)
        Entity(vehicle).state:set(PURGE_BAG, { on = true, at = GetGameTimer() }, true)

        while token == purgeToken and purging and valid(vehicle) and isDriver(vehicle) do
            Wait(50)
        end

        if token == purgeToken then purging = false end

        stopPurgeFx(vehicle)

        if valid(vehicle) then
            Entity(vehicle).state:set(PURGE_BAG, { on = false, at = GetGameTimer() }, true)
        end

        Log.debug('Purge off: %s', valid(vehicle) and plateOf(vehicle) or '?')
    end)
end

--- Someone else's car boosts or purges: the bag says on and off, this machine
--- plays it. Just like backfires: only the driver can trigger it, everyone
--- should see it.
local function remoteToggle(bagName, value, start, stop)
    if not config().enabled or type(value) ~= 'table' then return end

    local vehicle = GetEntityFromStateBagName(bagName)
    if not valid(vehicle) then return end

    -- The driver already has the effect from triggering it. ONLY the driver:
    -- "sits in the same car" is not enough, passengers would see nothing.
    if isDriver(vehicle) then return end

    if value.on then start(vehicle) else stop(vehicle) end
end

AddStateBagChangeHandler(NITRO_BAG, nil, function(bagName, _, value)
    remoteToggle(bagName, value, startNitroFx, stopNitroFx)
end)

AddStateBagChangeHandler(PURGE_BAG, nil, function(bagName, _, value)
    remoteToggle(bagName, value, startPurgeFx, stopPurgeFx)
end)

-- ── Hookup ───────────────────────────────────────────────────────────────

-- Someone else's car backfires: the bag says so, this machine plays it.
AddStateBagChangeHandler(BAG, nil, function(bagName, _, value)
    if not config().enabled or type(value) ~= 'table' then return end

    local vehicle = GetEntityFromStateBagName(bagName)
    if not valid(vehicle) then return end

    -- The driver already played the bang when triggering it. A second time
    -- would be an echo.
    if isDriver(vehicle) then return end

    TuningEffects.backfire(vehicle, value.scale or 1.0, value.sound)
end)

TE.onCache('vehicle', function(vehicle)
    -- Got out or switched vehicles: boost and purge end. The loops notice it
    -- themselves as well, but this way there is no detour.
    boosting = false
    purging = false

    if not config().enabled then return end

    -- The counter moves on with every change; an old loop notices that and
    -- ends.
    monitor = monitor + 1

    if vehicle and GetPedInVehicleSeat(vehicle, -1) == PlayerPedId() then
        watchThrottle(vehicle)
    end
end)

-- Antilag can be toggled in the vehicle menu without anyone getting out and
-- back in. Then the loop has to start from here.
--
-- And the own NOS fill level: a new bag carries the server's level
-- (workshop, refill, end of a boost) and applies again from now on.
AddStateBagChangeHandler('te_tuning', nil, function(bagName, _, value)
    if not config().enabled or type(value) ~= 'table' then return end

    local vehicle = GetEntityFromStateBagName(bagName)
    if not valid(vehicle) then return end

    -- For every vehicle, not just the own one: whoever got out while the
    -- workshop refills should see the new level on entering.
    -- 't[nil] = nil' throws in Lua just like setting a value. This handler
    -- runs for EVERY vehicle with a tuning state.
    local key = plateOf(vehicle)
    if key and not (boosting and TE.cache.vehicle == vehicle) then nosCache[key] = nil end

    -- The speedometer in te_hud, with the level from THIS call: it is not in
    -- the bag itself yet. 'client/vehicle/tuning.lua' reports the same level
    -- through 'applyAll', but its handler can run before this one and then
    -- still sees the old fill level in the cache. Only here is it gone.
    -- For other vehicles 'Condition.tuning' bails out by itself.
    if Condition and Condition.tuning then Condition.tuning(vehicle, value) end

    if TE.cache.vehicle ~= vehicle then return end
    if not antilagActive(value) then return end
    if GetPedInVehicleSeat(vehicle, -1) ~= PlayerPedId() then return end

    watchThrottle(vehicle)
end)

-- '+'/'-' means: hold. There is no plain 'nitro' command without a
-- counterpart: it would start a boost that nothing but the throttle ends.
TE.keybind('+tenitro', {
    description = L('keymap.nitro'), key = 'LCONTROL',
    press = function() if config().enabled then TuningEffects.boost(true) end end,
    release = function() TuningEffects.boost(false) end,
})

-- Purge is hold-to-use as well, hence the '+'/'-' command pair.
TE.keybind('+tepurge', {
    description = L('keymap.purge'), key = 'LMENU',
    press = function() if config().enabled then TuningEffects.purge(true) end end,
    release = function() TuningEffects.purge(false) end,
})

-- ── Preview from the editors ─────────────────────────────────────────────
--
-- They deliberately bypass the saved state: in the editor you should see
-- what you have JUST set, not what is in the database.

function TuningEffects.flamesAt(vehicle, points, scale)
    if not valid(vehicle) or type(points) ~= 'table' then return end

    local particles = effects().particles or {}
    local list = particles.large or particles.small
    if not list or #list == 0 then return end

    local particle = list[1]
    if not loadPtfx(particle.asset) then return end

    local size = (scale or 1.0) * (effects().particleScale or 0.7)

    for _, point in ipairs(points) do
        local pitch, roll, yaw = ptfxRotation(point)

        UseParticleFxAssetNextCall(particle.asset)
        StartParticleFxNonLoopedOnEntity(particle.name, vehicle,
            point.x + 0.0, point.y + 0.0, point.z + 0.0,
            pitch, roll, yaw,
            size, false, false, false)
    end

    Log.debug('Exhaust preview: %d point(s), first %.2f/%.2f/%.2f, pitch %.0f°, turn %.0f°',
        #points, points[1] and points[1].x or 0.0, points[1] and points[1].y or 0.0,
        points[1] and points[1].z or 0.0, points[1] and (points[1].rotX or 0.0) or 0.0,
        points[1] and (points[1].rotY or 0.0) or 0.0)

    -- A single bang that ends by itself; -1 is enough here.
    local sounds = effects().sounds or {}
    if #sounds > 0 then
        PlaySoundFromEntity(-1, sounds[math.random(#sounds)], vehicle, 0, false, 0)
    end
end

local previewPurge = { token = 0, handles = nil }

--- Show purge in the editor: as a looped effect that is stopped after one and
--- a half seconds. Takes a single point (current editor) or a list.
function TuningEffects.purgeAt(vehicle, points)
    if not valid(vehicle) then return end

    local list = Tuning.purgeOffsets(points)
    if not list then return end

    local particle = effects().purge or {}
    if not particle.asset or not loadPtfx(particle.asset) then return end

    -- A second click before it expires replaces the running preview instead
    -- of stacking it.
    stopLooped(previewPurge.handles)

    previewPurge.token = previewPurge.token + 1
    local token = previewPurge.token

    previewPurge.handles = startLooped(vehicle, particle, list, particle.scale or 0.6)

    SetTimeout(1500, function()
        if previewPurge.token ~= token then return end

        stopLooped(previewPurge.handles)
        previewPurge.handles = nil
    end)
end

--- A salvo to try out, for the editor ("Test"). 'raw' are the settings as
--- they currently are in the editor; without it the saved state applies.
--- Nobody has to give throttle for it.
function TuningEffects.testBurst(vehicle, raw)
    if not valid(vehicle) or bursting then return false end

    local shape = type(raw) == 'table' and Tuning.burstConfig(raw) or burstConfig(tuningOf(vehicle))

    startBurst(vehicle, (shape.MinRPM + shape.MaxRPM) / 2, shape, true)
    return true
end

-- ── NOS bottle ───────────────────────────────────────────────────────────

--- Refill. The bar runs here, the booking happens on the server: a client that
--- writes its own NOS full is not a client to be trusted with that.
---
--- REFILLING HAPPENS IN THE DRIVER SEAT, and that is not convenience but a
--- server requirement: 'te_mechanic:refillNos' goes through 'drives(source,
--- plate)' (server/vehicle/tuning.lua), and that check requires the player in
--- the driver seat. Whoever gets out to attach the bottle gets 'false' from
--- the server, which is why the line below explicitly takes the vehicle the
--- player SITS in, not the nearest one.
function TuningEffects.refill()
    if not config().enabled then return end

    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if not valid(vehicle) then return Notify.error('general.vehicle_not_found') end

    local data = tuningOf(vehicle)
    if not data.nos then return Notify.error('nos.not_installed') end

    -- The own fill level, not the bag: after a boost the bag can still hold
    -- 100 % and would refuse to refill a half-empty bottle.
    local before = nosLevel(vehicle, data)
    if before >= 100 then return Notify.warn('nos.already_full') end

    local nos = config().nos or {}

    -- NO 'disable = { move = true, ... }' HERE: IT BREAKS THE WHOLE REFILL.
    --
    -- 'Progress.run' aborts as soon as 'disable.move' is set AND the player
    -- sits in a vehicle (client/work/progress.lua), meant as protection for
    -- work done standing: whoever gets in is no longer working. When
    -- refilling, though, the player sits inside from the start, see above.
    -- The bar would abort in the FIRST loop iteration, 'Progress.run' would
    -- return 'false', and the function would bail out silently: no message,
    -- no server call, no booking. The bottle stays in the inventory and the
    -- fill level at zero.
    --
    -- 'car' and 'combat' stay: throttle, brake and steering should be still
    -- during the task, and there is no shooting meanwhile either.
    --
    -- 'face' is left out as well: it hard-sets the ped's heading
    -- ('SetEntityHeading'), and in a seat there is no heading of its own to
    -- set.
    --
    -- The animation comes from the config and is deliberately empty if there
    -- is none: 'Config.Carry.workAnim' is the crouched posture at the vehicle
    -- ('mini@repair'/'fixing_a_player') and looks wrong in a driver seat. A
    -- posture that fits while seated has to be measured in game; until then
    -- only the bar runs, which is better than a wrong movement.
    local done = Progress.run({
        duration = nos.refillTime or 6000,
        label = L('nos.refilling'),
        disable = { car = true, combat = true },
        anim = type(nos.refillAnim) == 'table' and nos.refillAnim or nil,
    })

    -- The cancel gets a message too.
    --
    -- 'Progress.run' returns 'false' when the player cancels, but also when
    -- another bar is already running. Without this message it would be the
    -- silent exit again: the player uses the bottle, nothing happens, and
    -- nobody tells them why.
    if not done then
        Log.debug('NOS refill cancelled: %s', plateOf(vehicle) or '?')
        return Notify.warn('step.cancelled')
    end

    local plate = plateOf(vehicle)
    local result = TE.callback.await('te_mechanic:refillNos', plate)

    -- A refusal with its own reason comes back as a table with 'failed'. It
    -- is truthy and therefore must NOT run into the success branch.
    if type(result) == 'table' and result.failed then
        Log.debug('NOS refill refused: %s (%s)', plate, tostring(result.reason))
        Notify.error(result.reason or 'nos.refill_failed')
    elseif result then
        remember(vehicle, type(result) == 'table' and result or { nos_level = nos.refillTo or 100.0 })
        Log.debug('NOS refilled: %s %.1f -> %.1f', plate, before, nosLevel(vehicle))
        Notify.success('nos.refilled')
    else
        Log.debug('NOS refill failed: %s (%.1f)', plate, before)
        Notify.error('nos.refill_failed')
    end
end

RegisterNetEvent('te_mechanic:useNosBottle', function()
    TuningEffects.refill()
end)
