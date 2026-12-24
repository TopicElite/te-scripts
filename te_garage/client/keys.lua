-- Client-side key logic.
--
-- Engine block: if the player sits in a vehicle without a key, we keep the
-- engine switched off. Getting in still works (no locking wanted here), but
-- driving off does not.
--
-- A single tick thread does this, active only while the player sits in a
-- vehicle. State bag reads are cheap.

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------
-- Cache our own key IDs.
--
-- In a locked vehicle the engine block checks every frame whether we have a
-- key. Without a cache that builds a new table from PlayerJob() every time –
-- for values that only change on a job change.
local myKeyIds = nil

local function getMyKeyIds()
    if myKeyIds then return myKeyIds end
    local pd = { job = PlayerJob(), identifier = TE.getCharacterId() }
    local job = pd.job and pd.job.name or nil

    -- Do NOT cache without an identifier.
    --
    -- If the resource starts before the player data is loaded, a key list
    -- from identifier=nil/job=nil would be created here – and stay. The
    -- player would then count as keyless at his OWN vehicles. Only the
    -- player-loaded event healed that; if it never fires (reconnect paths,
    -- start order), it stayed for good.
    if not pd.identifier then
        return Keys.PlayerKeyIds(nil, job)
    end

    myKeyIds = Keys.PlayerKeyIds(pd.identifier, job)
    return myKeyIds
end

-- client/api.lua needs the list too (export HasKeys). Rebuilding it on EVERY
-- call would be expensive: other resources like to call such things every
-- frame or per target entity.
GarageMyKeyIds = getMyKeyIds

-- Job changed or character reloaded: the job key is no longer right.
-- Rebuild on the next access.
AddEventHandler('te_bridge:jobChanged', function() myKeyIds = nil end)
AddEventHandler('te_bridge:playerLoaded', function() myKeyIds = nil end)

local function vehHasKeysSet(veh)
    -- Only vehicles with a key state are "managed" (by us).
    -- Foreign vehicles (free spawns, other resources) are left alone.
    return type(Entity(veh).state.keys) == 'table'
end

local function playerHasKey(veh)
    local k = Entity(veh).state.keys
    if type(k) ~= 'table' then return true end  -- no keys set → no block
    return Keys.TableHasAny(k, getMyKeyIds())
end

-----------------------------------------------------------------------
-- Engine block thread
-----------------------------------------------------------------------
--- Fully lifts the engine block on a vehicle.
---
--- `SetVehicleUndriveable(false)` alone is not enough: when blocking we also
--- set the fourth argument of SetVehicleEngineOn (disableAutoStart). That
--- sticks to the vehicle and prevents starting for every later driver too –
--- that is why the owner could not start his car after a break-in attempt.
---
--- The engine state stays as it is: we only want to lift the block, not
--- start unasked.
local function clearEngineBlock(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end
    SetVehicleUndriveable(veh, false)
    SetVehicleEngineOn(veh, GetIsVehicleEngineRunning(veh), true, false)
end

-- Hint text in the vehicle. Goes through the shared TextUI in
-- client/utils.lua, so it does not switch off the garage display from
-- client/main.lua and vice versa.
local function showKeyText(msg) GarageShowText('keys', msg) end
local function hideKeyText()    GarageHideText('keys')      end

-- Runs only while sitting in a vehicle. Getting in and out is reported by
-- GarageOnVehicleChange (client/utils.lua), so nothing wakes up on foot.
do
    -- Hint only ONCE per vehicle, not every second.
    --
    -- Notifications go only through te_garage:notify, not the native GTA
    -- help box. A notify every 3 seconds would be spam though, so we
    -- remember the vehicle and only report again for the next one.
    local hintedVeh  = nil
    -- Since when the driver sits here without a key. Whoever takes a car out for somebody else (a workshop its
    -- customer's) gets the key a moment later from the other resource: the engine waits, the message does too.
    local keylessVeh, keylessSince = nil, 0
    local KEY_WAIT = 2500
    -- Vehicle WE are blocking right now – remembered as NetId, not as entity
    -- handle. GTA reuses handles: if the vehicle is deleted (store, impound,
    -- despawn) while we hold it here, the same handle soon points to a
    -- foreign vehicle – and clearEngineBlock would lift another script's
    -- engine block there. DoesEntityExist happily reports `true` in that
    -- case and does not help.
    local blockedNetId = nil
    local blockedVeh   = nil   -- fallback, see below
    local clearedVeh = nil   -- vehicle on which we already lifted the block

    --- Gets the blocked vehicle back for unblocking.
    ---
    --- Preferably through the NetId, because an entity handle can be
    --- recycled. If that does not work – netId 0 (not networked) or entity
    --- not in scope right now – then through the remembered handle: not
    --- lifting the block at all is the worse error. It would otherwise stick
    --- to the vehicle for good (SetVehicleUndriveable plus disableAutoStart),
    --- and the next driver could not start the engine.
    ---
    --- The time window is small here: at most 500 ms between blocking and
    --- unblocking.
    local function blockedEntity()
        if blockedNetId and blockedNetId ~= 0
            and NetworkDoesEntityExistWithNetworkId(blockedNetId) then
            local veh = NetworkGetEntityFromNetworkId(blockedNetId)
            if veh and veh ~= 0 and DoesEntityExist(veh) then return veh end
        end
        if blockedVeh and blockedVeh ~= 0 and DoesEntityExist(blockedVeh) then
            return blockedVeh
        end
        return nil
    end

    --- One pass in the vehicle. Returns the wait until the next one.
    local function vehicleTick()
        local sleep = 500
        local ped = PlayerPedId()

        if not IsPedInAnyVehicle(ped, false) then
            -- Still getting in or already getting out. Do nothing until
            -- seated or fully outside, cleanup comes afterwards.
            hideKeyText()
            return 100
        end

        local veh = GetVehiclePedIsIn(ped, false)

        if veh ~= 0 and DoesEntityExist(veh) and vehHasKeysSet(veh) then
            if GetPedInVehicleSeat(veh, -1) == ped and not playerHasKey(veh) then
                -- Engine off, hard
                SetVehicleEngineOn(veh, false, true, true)
                SetVehicleUndriveable(veh, true)
                blockedNetId = NetworkGetNetworkIdFromEntity(veh)
                blockedVeh   = veh
                clearedVeh = nil

                -- Checking every frame while someone sits at the wheel
                -- without a key cost two state bag reads (each deserializes
                -- the key table again), Keys.TableHasAny and two vehicle
                -- natives per frame – for an engine that is long off. Both
                -- states are sticky; a quarter-second tick achieves the same.
                sleep = 250

                if keylessVeh ~= veh then keylessVeh, keylessSince = veh, GetGameTimer() end
                if GetGameTimer() - keylessSince < KEY_WAIT then return sleep end

                if hintedVeh ~= veh then
                    hintedVeh = veh
                    TriggerEvent('te_garage:notify', 'no_key', 'error')
                end

                -- Whoever sits at the wheel without a key should see that
                -- there is a way – otherwise he never looks for it.
                local hw = (Config.Lockpick or {}).enabled and (Config.Lockpick or {}).hotwire
                if hw then
                    showKeyText(L('text_hotwire', hw.key or 'H'))
                end
            else
                -- Has a key (or is a passenger): lift the block, but only
                -- once per vehicle – not on every pass.
                hideKeyText()
                if clearedVeh ~= veh then
                    clearedVeh = veh
                    clearEngineBlock(veh)
                end
                blockedNetId, blockedVeh = nil, nil
                hintedVeh, keylessVeh = nil, nil
            end
        else
            hideKeyText()
        end

        return sleep
    end

    --- After getting out.
    local function onExit()
        -- Got out: lift our own block, otherwise the next driver cannot
        -- start the engine.
        hideKeyText()
        if blockedNetId or blockedVeh then
            local prev = blockedEntity()
            if prev then clearEngineBlock(prev) end
            blockedNetId, blockedVeh = nil, nil
        end
        hintedVeh, keylessVeh = nil, nil
        clearedVeh = nil
    end

    local running = false

    local function start()
        if running then return end
        running = true

        CreateThread(function()
            -- When getting in, the change is reported during the animation,
            -- while IsPedInAnyVehicle is still false. So GetVehiclePedIsIn
            -- counts too, which is what the change is detected by.
            while GetVehiclePedIsIn(PlayerPedId(), false) ~= 0
                or IsPedInAnyVehicle(PlayerPedId(), false) do
                Wait(vehicleTick())
            end
            onExit()
            running = false
        end)
    end

    -- Not lib.onCache: it did not reliably reach te_garage, see
    -- GarageOnVehicleChange. A resource start in the middle of a drive is
    -- reported there in the first pass.
    GarageOnVehicleChange(function(veh)
        if veh then start() end
    end)
end

-----------------------------------------------------------------------
-- Find the nearest player (for /givekey & /removekey)
-----------------------------------------------------------------------
local function findClosestPlayer(maxDist)
    maxDist = maxDist or 3.0
    local me = PlayerPedId()
    local myCoords = GetEntityCoords(me)
    local closestSrc, closestDist = nil, maxDist + 0.01

    for _, pid in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(pid)
        if ped ~= me and DoesEntityExist(ped) then
            local d = #(GetEntityCoords(ped) - myCoords)
            if d < closestDist then
                closestDist = d
                closestSrc  = GetPlayerServerId(pid)
            end
        end
    end
    return closestSrc, closestDist
end

local function findNearbyVehicle(maxDist)
    maxDist = maxDist or 4.0
    local ped = PlayerPedId()
    -- If I sit in one: take that.
    if IsPedInAnyVehicle(ped, false) then
        return GetVehiclePedIsIn(ped, false)
    end
    -- Otherwise: nearest vehicle in range
    local pc = GetEntityCoords(ped)
    local closest, closestDist = 0, maxDist + 0.01
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if DoesEntityExist(veh) then
            local d = #(GetEntityCoords(veh) - pc)
            if d < closestDist then
                closestDist = d
                closest = veh
            end
        end
    end
    return closest ~= 0 and closest or nil
end

-----------------------------------------------------------------------
-- /givekey – nearest player gets a personal key
-----------------------------------------------------------------------
TE.command('givekey', { help = L('chat_givekey') }, function()
    local veh = findNearbyVehicle()
    if not veh then
        return TriggerEvent('te_garage:notify', 'no_vehicle', 'error')
    end
    if not vehHasKeysSet(veh) then
        return TriggerEvent('te_garage:notify', 'unmanaged_vehicle', 'error')
    end
    local target = findClosestPlayer(3.0)
    if not target then
        return TriggerEvent('te_garage:notify', 'no_target', 'error')
    end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    TriggerServerEvent('te_garage:keys:give', netId, target)
end)

-----------------------------------------------------------------------
-- /removekey – take the key away from the nearest player
-----------------------------------------------------------------------
TE.command('removekey', { help = L('chat_removekey') }, function()
    local veh = findNearbyVehicle()
    if not veh then
        return TriggerEvent('te_garage:notify', 'no_vehicle', 'error')
    end
    if not vehHasKeysSet(veh) then
        return TriggerEvent('te_garage:notify', 'unmanaged_vehicle', 'error')
    end
    local target = findClosestPlayer(3.0)
    if not target then
        return TriggerEvent('te_garage:notify', 'no_target', 'error')
    end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    TriggerServerEvent('te_garage:keys:remove', netId, target)
end)

-----------------------------------------------------------------------
-- Exports for other resources (client side)
-----------------------------------------------------------------------
exports('HasKeyForVehicle', function(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    return playerHasKey(veh)
end)

-----------------------------------------------------------------------
-- LOCK / UNLOCK
--
-- Key mapping M: players can change the key in the FiveM settings without
-- us changing the config. TE.keybind (a +/- pair with a key mapping on a
-- fixed name) is the clean way.
--
-- Flow:
--   1. Client presses M -> finds the nearest managed vehicle (3m or inside)
--   2. Triggers a server event with the netId
--   3. Server checks the key, sets state bag "locked", broadcasts an effect event
--   4. State bag change handler on all clients sets SetVehicleDoorsLocked
--   5. Effect event plays animation/sound/indicators only for the initiator
-----------------------------------------------------------------------

--- Aborts a running break-in attempt and gets in normally.
---
--- Whoever walks up to a locked car and wants to get in starts a ped task
--- that smashes the window after a short rattle. If the vehicle is unlocked
--- exactly at that moment, the task still continues – the window is broken
--- although the door has long been open.
---
--- So: abort the task and let the ped get in cleanly again.
local function resumeEntryWithoutSmashing(veh)
    local ped = PlayerPedId()
    if GetVehiclePedIsTryingToEnter(ped) ~= veh then return end

    -- If someone sits inside, this is no break-in but a carjacking.
    -- We stay out of that.
    if not IsVehicleSeatFree(veh, -1) then return end

    local seat = GetSeatPedIsTryingToEnter(ped)

    CreateThread(function()
        ClearPedTasks(ped)
        Wait(0)   -- one frame, otherwise the old task overwrites the new one
        if DoesEntityExist(veh) then
            TaskEnterVehicle(ped, veh, 20000, seat, 2.0, 1, 0)
        end
    end)
end

-- How long to wait for an entity that is not streamed yet before the lock
-- value is dropped.
local LOCK_ENTITY_TIMEOUT = 5000

-- State bag listener: lock value changed -> doors accordingly
--
-- The bag can arrive before this client has streamed the entity – when
-- taking out that is the normal case for all bystanders. Bailing out here
-- means SetVehicleDoorsLocked is never set, and this client's copy keeps the
-- old lock state: the driver sees an open car, the passenger stands in front
-- of a locked one and does not even start the enter animation. So we wait
-- for the entity instead of dropping the change.
--- How many wait threads may run at once.
---
--- After a server restart server/keys.lua restores the lock state for every
--- spawned vehicle: the changes arrive by the dozen at once, and none of the
--- vehicles is streamed yet. One polling thread per change would mean
--- hundreds of threads all polling together.
local LOCK_WAIT_MAX = 20
local lockWaiters = 0

-- ── Recheck: did the write really stick? ────────────────────────────
--
-- 'SetVehicleDoorsLocked' acts on the LOCAL copy of the vehicle, and GTA
-- syncs the door lock state from the network owner. Whoever misses the
-- change keeps the old value - and if he is the owner, that old value wins
-- for everyone else.
--
-- Written only once, a lost change would stay lost forever. For a thief that is a trap without exit:
-- after a successful lockpick the "pick lock" option disappears as soon as
-- the server set 'locked = false' (canInteract checks 'state.locked ~=
-- true'), and locking/unlocking with M requires a key a lockpick
-- deliberately does not give. Both are intended; the wrong local lock state
-- is not.
--
-- The target comes FRESH from the state bag on every pass. So this checker
-- can never work against a newer value, and there is no bookkeeping needed
-- about whether the wish changed in between.
local LOCK_VERIFY_MS   = 2000
local LOCK_VERIFY_TICK = 250

-- At most one checker per vehicle.
local lockVerify = {}

local function lockStatusFor(wanted)
    return wanted and 2 or 1
end

local function verifyLock(veh, netId)
    if lockVerify[netId] then return end
    lockVerify[netId] = true

    CreateThread(function()
        local deadline   = GetGameTimer() + LOCK_VERIFY_MS
        local corrections = 0

        while GetGameTimer() < deadline do
            Wait(LOCK_VERIFY_TICK)

            if not DoesEntityExist(veh) or not vehHasKeysSet(veh) then break end

            local target = lockStatusFor(Entity(veh).state.locked == true)
            local actual = GetVehicleDoorLockStatus(veh)

            -- Only the two states we set ourselves. A 3 or 4 means another
            -- script is up to something - we stay out of it, even if it is
            -- "not equal".
            if (actual == 1 or actual == 2) and actual ~= target then
                corrections = corrections + 1
                SetVehicleDoorsLocked(veh, target)
                if target == 1 then resumeEntryWithoutSmashing(veh) end
            end
        end

        lockVerify[netId] = nil

        -- Only report if there was something to report.
        if corrections > 0 then
            GarageDbg(('Lock state corrected | netId=%s | %d correction(s) in %d ms')
                :format(tostring(netId), corrections, LOCK_VERIFY_MS))
        end
    end)
end

--- Last applied value per NetId, so two changes in quick succession cannot
--- land in the wrong order: if both threads wait for the same not yet
--- streamed entity, they wake up in the same tick, and the older could write
--- last.
local lockLatest = {}

--- Is the vehicle there AND recognizable as ours?
---
--- Both must hold, not only the first. server/spawn.lua sets `keys` and
--- `locked` as TWO separate state bags, and the order in which they reach
--- the client is not guaranteed. If `locked` comes first, `state.keys` is
--- not a table yet - dropping the value then would mean: this client never
--- sets SetVehicleDoorsLocked and sees an open car that is locked for
--- everyone else.
local function lockReady(netId)
    if not NetworkDoesEntityExistWithNetworkId(netId) then return nil end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    if not vehHasKeysSet(veh) then return nil end
    return veh
end

-- ── Catch-up: no lock state is silently dropped ─────────────────────
--
-- Two places would otherwise drop the value: the cap of 20 simultaneous wait
-- threads and the expiry of LOCK_ENTITY_TIMEOUT. In both cases the vehicle
-- would stay in the old state on this client forever (see 'verifyLock'
-- above).
--
-- Instead of dropping, these netIds land here. ONE shared thread processes
-- them every half second and ends as soon as nothing is pending. That is the
-- reason for the cap - after a server restart server/keys.lua restores the
-- lock state for every spawned vehicle, which would mean hundreds of
-- threads polling at once. One that works through a list costs the same
-- regardless of its length.
local LOCK_CATCHUP_TICK   = 500
local LOCK_CATCHUP_MAX_MS = 60000

local lockCatchup    = {}
local catchupRunning = false

-- Forward declaration: the worker uses 'applyLock', and the registrar needs
-- the worker.
local queueCatchup

local function applyLock(veh, netId, wanted)
    SetVehicleDoorsLocked(veh, lockStatusFor(wanted))
    if not wanted then resumeEntryWithoutSmashing(veh) end
    verifyLock(veh, netId)
end

queueCatchup = function(netId)
    if lockCatchup[netId] then return end
    lockCatchup[netId] = GetGameTimer()

    if catchupRunning then return end
    catchupRunning = true

    CreateThread(function()
        while true do
            Wait(LOCK_CATCHUP_TICK)

            for id, since in pairs(lockCatchup) do
                local wanted = lockLatest[id]

                if wanted == nil
                    or (GetGameTimer() - since) > LOCK_CATCHUP_MAX_MS
                then
                    -- Either someone else applied it, or the vehicle is not
                    -- coming any more. One minute is plenty; whatever is
                    -- still pending then is gone, not slow.
                    lockCatchup[id] = nil
                    lockLatest[id]  = nil
                else
                    local veh = lockReady(id)
                    if veh then
                        applyLock(veh, id, wanted)
                        lockCatchup[id] = nil
                        lockLatest[id]  = nil
                    end
                end
            end

            if next(lockCatchup) == nil then
                catchupRunning = false
                return
            end
        end
    end)
end

AddStateBagChangeHandler('locked', nil, function(bagName, _, value)
    local netId = tonumber(bagName:gsub('entity:', ''), 10)
    if not netId then return end

    lockLatest[netId] = value

    local function apply(veh)
        -- Only vehicles WE manage.
        --
        -- The handler does not filter on the bag (second parameter nil) and
        -- thus fires on every 'locked' change on the whole server – 'locked'
        -- is a common key other resources use too. Without this check
        -- te_garage set SetVehicleDoorsLocked on foreign vehicles and
        -- bypassed their lock logic.
        if not vehHasKeysSet(veh) then return end

        -- Only the most recent value counts.
        local latest = lockLatest[netId]
        if latest == nil then return end

        SetVehicleDoorsLocked(veh, latest and 2 or 1)
        if not latest then resumeEntryWithoutSmashing(veh) end

        verifyLock(veh, netId)
    end

    local function ready() return lockReady(netId) end

    -- Already there: apply right away, without a thread.
    local immediate = ready()
    if immediate then
        apply(immediate)
        lockLatest[netId] = nil
        return
    end

    -- Not streamed yet. When taking out that is the normal case for all
    -- bystanders, so we wait – but not an unlimited number of times.
    if lockWaiters >= LOCK_WAIT_MAX then
        -- The marker STAYS and goes into the catch-up. Deleting it here would
        -- leave the lock state for this vehicle on this client wrong for good.
        queueCatchup(netId)
        return
    end
    lockWaiters = lockWaiters + 1

    CreateThread(function()
        -- Waits for BOTH: streamed entity and set keys state.
        local deadline = GetGameTimer() + LOCK_ENTITY_TIMEOUT
        local veh = ready()
        while not veh and GetGameTimer() < deadline do
            Wait(100)
            veh = ready()
        end

        lockWaiters = lockWaiters - 1

        if veh then
            apply(veh)
            lockLatest[netId] = nil
        else
            -- Five seconds were not enough. Do not give up here either,
            -- hand it to the shared catch-up.
            queueCatchup(netId)
        end
    end)
end)

-- Effect when locking/unlocking. The server broadcasts to ALL clients, each
-- plays it locally on its copy of the vehicle – so we need no ownership and
-- see the effect on other people's cars too.
--
-- Indicators run through SetVehicleIndicatorLights (real hazard lights),
-- not SetVehicleLights. The latter only switches the headlights, which
-- looked like "lights on/off" instead of blinking.
--   SetVehicleLights: 0 = automatic, 1 = forced off, 2 = forced on
RegisterNetEvent('te_garage:keys:lockEffect', function(netId, locked)
    if not NetworkDoesEntityExistWithNetworkId(netId) then return end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return end

    local cfg = Config.LockEffects or {}

    if cfg.doorSound ~= false then
        -- Locked = solid lock clack, unlocked = lighter unlock sound
        if locked then
            PlayVehicleDoorCloseSound(veh, 0)
        else
            PlayVehicleDoorOpenSound(veh, 0)
        end
    end

    -- Key fob beep. One when locking, two when unlocking – so you hear what
    -- happened without looking.
    --
    -- Deliberately its own sound instead of the horn: on emergency vehicles
    -- the horn carries the siren, and siren scripts also hook into the horn
    -- state. So locking/unlocking occasionally turned the siren on.
    -- PlaySoundFromEntity behaves the same on every vehicle and never
    -- touches the siren.
    --
    -- isNetwork = false: the effect event goes to all clients anyway, each
    -- plays the sound locally. With true it would play twice.
    -- Both effect threads run across several Wait() calls (beep sequence up
    -- to ~300 ms, blinking up to ~640 ms). Holding an entity handle across
    -- that is not safe: if the vehicle is deleted in that time – locking and
    -- storing right away is exactly that case – GTA hands the handle number
    -- on, and the threads would write indicators and light override to a
    -- foreign vehicle. DoesEntityExist still reports `true` then.
    --
    -- So resolve again through the NetId after every Wait.
    local function stillOurs()
        if not NetworkDoesEntityExistWithNetworkId(netId) then return nil end
        local v = NetworkGetEntityFromNetworkId(netId)
        if not v or v == 0 or not DoesEntityExist(v) then return nil end
        return v
    end

    if cfg.fobSound ~= false then
        CreateThread(function()
            local beeps = cfg.fobBeeps or {}
            local n = locked and (beeps.lock or 1) or (beeps.unlock or 2)
            local name = cfg.fobSoundName or 'Remote_Control_Fob'
            local set  = cfg.fobSoundSet  or 'PI_Menu_Sounds'

            for i = 1, n do
                local v = stillOurs()
                if not v then return end
                PlaySoundFromEntity(-1, name, v, set, false, 0)
                if i < n then Wait(cfg.fobGapMs or 140) end
            end
        end)
    end

    CreateThread(function()
        local cycles = math.max(1, cfg.blinkCount or 2)
        if not locked then cycles = 1 end
        local ms = cfg.blinkMs or 160

        -- Headlight mode: the effect deliberately ends on 0 (automatic),
        -- and that stays so.
        --
        -- "Restore the previous mode" does not work and must not come back:
        --
        --   * GET_VEHICLE_LIGHTS_STATE returns THREE values in the CFX Lua
        --     runtime (retval, lightsOn, highbeamsOn). A
        --     `local lightsOn, highBeams = ...` reads the return value as
        --     light state – the high beam value never arrives.
        --   * And even read correctly the approach fails: `lightsOn` only
        --     says whether the light is ON, not whether it is FORCED. At
        --     night it is on in automatic mode too. The logic would have
        --     nailed every vehicle from automatic to "forced on" when
        --     locking, and the driver could not switch his lights off. There
        --     is no getter for the override mode.
        --
        -- Automatic is the safe end state: never "forced off", and the driver
        -- can switch himself at any time.

        for _ = 1, cycles do
            local v = stillOurs()
            if not v then return end
            SetVehicleIndicatorLights(v, 0, true)   -- right
            SetVehicleIndicatorLights(v, 1, true)   -- left
            if cfg.lights ~= false then SetVehicleLights(v, 2) end
            Wait(ms)

            v = stillOurs()
            if not v then return end
            SetVehicleIndicatorLights(v, 0, false)
            SetVehicleIndicatorLights(v, 1, false)
            if cfg.lights ~= false then SetVehicleLights(v, 1) end
            Wait(ms)
        end

        local v = stillOurs()
        if not v then return end
        -- Never leave it on "forced off", otherwise the driver could not
        -- switch his headlights on.
        if cfg.lights ~= false then SetVehicleLights(v, 0) end
        SetVehicleIndicatorLights(v, 0, false)
        SetVehicleIndicatorLights(v, 1, false)
    end)
end)

-- Local animation only for the initiator
local function playKeyFobAnim()
    local ped = PlayerPedId()
    local dict = 'anim@mp_player_intmenu@key_fob@'
    local name = 'fob_click_fp'
    RequestAnimDict(dict)
    local tries = 0
    while not HasAnimDictLoaded(dict) and tries < 20 do
        Wait(50); tries = tries + 1
    end
    if HasAnimDictLoaded(dict) then
        TaskPlayAnim(ped, dict, name, 8.0, 8.0, 800, 48, 1, false, false, false)
    end
end

local lockCooldown = 0
local function toggleLockNearest()
    -- Cooldown against spam (anim + server RPC)
    if GetGameTimer() - lockCooldown < 500 then return end
    lockCooldown = GetGameTimer()

    local veh = findNearbyVehicle(5.0)
    if not veh then
        return TriggerEvent('te_garage:notify', 'no_vehicle', 'error')
    end
    if not vehHasKeysSet(veh) then
        return TriggerEvent('te_garage:notify', 'unmanaged_vehicle', 'error')
    end
    if not playerHasKey(veh) then
        return TriggerEvent('te_garage:notify', 'no_key', 'error')
    end

    playKeyFobAnim()

    local netId = NetworkGetNetworkIdFromEntity(veh)
    TriggerServerEvent('te_garage:keys:toggleLock', netId)
end

TE.keybind('+garage_togglelock', {
    description = L('keymap_togglelock'), key = 'M',
    press = toggleLockNearest, release = function() end,
})

-----------------------------------------------------------------------

-----------------------------------------------------------------------
-- CRACKING: door lock (target) and hotwiring (key)
--
-- Two stages, because one is useless without the other:
--   1. pick the lock, from outside the vehicle via target -> doors open
--   2. hotwire, in the driver seat via key                -> engine runs
--
-- Flow per stage, so the client decides nothing it may not:
--   client asks -> server checks (distance, item, state, cooldown)
--   -> minigame at the player -> result back -> server checks AGAIN
--      and executes.
--
-- The second check matters: otherwise one could ask, walk away and then
-- report "done".
-----------------------------------------------------------------------

local crackBusy = false

local function runMinigame(cfg)
    if cfg.minigame == 'lockpick' and GetResourceState('lockpick') == 'started' then
        return exports['lockpick']:startLockpick(cfg.tries or 3) == true
    end
    -- Fallback: the skill check through te_bridge always works.
    return exports.te_bridge:skillCheck(cfg.skillCheck or { 'easy', 'easy', 'medium' }) == true
end

--- Shared flow for both stages.
--- stage: 'door' | 'hotwire'
-----------------------------------------------------------------------
-- Animation while cracking
--
-- Without it the thief stands motionless at the car and the minigame looks
-- like a menu. For players nearby the animation is the only hint that
-- someone is breaking into a vehicle right now.
--
-- At the door lock a full-body animation, in the vehicle only the upper
-- body (flag 49) – otherwise the ped slides out of the seat.
--
-- `lockMovement` only at the door: there the ped stands freely in the world
-- and otherwise keeps full control during the animation. Whoever taps WASD
-- during the minigame turns in circles in the middle of the animation
-- instead of staying at the window. In the driver seat the question does
-- not arise, the seat holds the ped in place.
-----------------------------------------------------------------------
local CRACK_ANIM = {
    door = {
        dict = 'veh@break_in@0h@p_m_one@',
        clip = 'low_force_entry_ds',
        flag = 1,
        lockMovement = true,
    },
    hotwire = {
        dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
        clip = 'machinic_loop_mechandplayer',
        flag = 49,
    },
}

-- Movement controls blocked during the door animation. The camera stays
-- free on purpose: being able to look around while standing at someone
-- else's car is part of the situation. The ped does not turn with it – it
-- only does so on movement input.
local CRACK_BLOCKED_CONTROLS = {
    30,  -- MoveLeftRight
    31,  -- MoveUpDown
    21,  -- Sprint
    22,  -- Jump
    23,  -- Enter (otherwise you get in in the middle of the minigame)
    75,  -- Exit Vehicle
}

local crackAnimLock = false

--- Turns the ped towards the vehicle.
--- The animation is built for the ped facing the door. If it stands at an
--- angle, it visibly reaches into thin air.
local function faceVehicle(ped, veh)
    if not veh or not DoesEntityExist(veh) then return end

    local p, v = GetEntityCoords(ped), GetEntityCoords(veh)
    local dx, dy = v.x - p.x, v.y - p.y
    -- If the ped stands exactly on the vehicle's centre there is no
    -- direction – better keep the current one than jump to 0.
    if dx == 0.0 and dy == 0.0 then return end

    SetEntityHeading(ped, GetHeadingFromVector_2d(dx, dy))
end

local function startCrackAnim(stage, veh)
    local a = CRACK_ANIM[stage]
    if not a then return end

    RequestAnimDict(a.dict)
    local deadline = GetGameTimer() + 1500
    while not HasAnimDictLoaded(a.dict) and GetGameTimer() < deadline do Wait(10) end
    if not HasAnimDictLoaded(a.dict) then return end

    local ped = PlayerPedId()
    if a.lockMovement then faceVehicle(ped, veh) end

    TaskPlayAnim(ped, a.dict, a.clip, 4.0, -4.0, -1, a.flag, 0.0, false, false, false)

    if not a.lockMovement then return end

    crackAnimLock = true
    CreateThread(function()
        -- Emergency brake: if the minigame breaks away without
        -- stopCrackAnim running (error in a foreign resource, death,
        -- resource restart), the player would otherwise stay unable to move
        -- for good.
        --
        -- 30 s, as long as the server-side token (CRACK_TOKEN_TTL_MS in
        -- server/keys.lua). Once that has expired nothing can come of the
        -- attempt anyway – being frozen longer would only punish an error
        -- that happened elsewhere.
        local hardStop = GetGameTimer() + 30000

        while crackAnimLock and GetGameTimer() < hardStop do
            for _, control in ipairs(CRACK_BLOCKED_CONTROLS) do
                DisableControlAction(0, control, true)
            end
            Wait(0)
        end

        crackAnimLock = false
    end)
end

local function stopCrackAnim(stage)
    local a = CRACK_ANIM[stage]
    if not a then return end

    crackAnimLock = false
    StopAnimTask(PlayerPedId(), a.dict, a.clip, 2.0)
    RemoveAnimDict(a.dict)
end

--- Triggers the alarm. Goes through all clients, so the neighbours hear it
--- too – that is the point.
local function triggerAlarm(netId, stage)
    local cfg = (Config.Lockpick or {}).alarm
    if not cfg or not cfg.enabled then return end

    TriggerServerEvent('te_garage:keys:alarm', netId, stage)
end

--- How long to wait for the answer of 'crackPrepare' before the lock
--- releases by itself.
---
--- Without this `crackBusy` stayed set forever if the callback never came
--- (server lag, error in the handler, resource restart on the server): the
--- player could neither pick a door nor hotwire until his own client
--- restart – without even a message, because the target option still
--- appeared and the click simply did nothing. OpenGarageUI has a timeout
--- for exactly this class of problem.
local CRACK_PREPARE_TIMEOUT_MS = 10000

local function runCrackStage(veh, stage)
    local cfg = (Config.Lockpick or {})[stage]
    if not cfg or crackBusy then return end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    crackBusy = true

    local answered = false
    CreateThread(function()
        Wait(CRACK_PREPARE_TIMEOUT_MS)
        if answered then return end
        answered = true
        crackBusy = false
        TriggerEvent('te_garage:notify', 'ui_timeout', 'error')
    end)

    TE.callback.trigger('te_garage:keys:crackPrepare', function(res)
        -- Late answer after the timeout: drop it. Otherwise the minigame
        -- would start while the player has long moved on.
        if answered then return end
        answered = true

        if not res or not res.ok then
            crackBusy = false
            return TriggerEvent('te_garage:notify', res and res.reason or 'lockpick_failed', 'error')
        end

        startCrackAnim(stage, veh)
        local success = runMinigame(cfg)
        stopCrackAnim(stage)

        crackBusy = false
        TriggerServerEvent('te_garage:keys:crackFinish', netId, stage, success)

        -- The alarm does not depend on success: you got noticed either way.
        triggerAlarm(netId, stage)
    end, netId, stage)
end

-----------------------------------------------------------------------
-- Play the alarm (comes from the server, runs for everyone nearby)
-----------------------------------------------------------------------
local alarmUntil = {}

RegisterNetEvent('te_garage:keys:alarmEffect', function(netId)
    local cfg = (Config.Lockpick or {}).alarm or {}
    if not NetworkDoesEntityExistWithNetworkId(netId) then return end

    local veh = NetworkGetEntityFromNetworkId(netId)
    if veh == 0 or not DoesEntityExist(veh) then return end

    local running = alarmUntil[veh] ~= nil
    alarmUntil[veh] = GetGameTimer() + (cfg.durationMs or 15000)
    if running then return end

    SetVehicleAlarm(veh, true)
    StartVehicleAlarm(veh)

    CreateThread(function()
        -- The alarm stops by itself after a few seconds; we restart it
        -- until the time is up.
        while GetGameTimer() < alarmUntil[veh] do
            if not DoesEntityExist(veh) then
                alarmUntil[veh] = nil
                return
            end
            if not IsVehicleAlarmActivated(veh) then StartVehicleAlarm(veh) end
            Wait(2000)
        end
        alarmUntil[veh] = nil
        if DoesEntityExist(veh) then SetVehicleAlarm(veh, false) end
    end)
end)

-----------------------------------------------------------------------
-- Stage 1: door lock, a target option on every vehicle (te_bridge area `target`)
-----------------------------------------------------------------------
CreateThread(function()
    local cfg = Config.Lockpick or {}
    if not cfg.enabled or not cfg.door then return end

    -- After `restart te_bridge` this client may start te_garage before te_bridge (addTargetVehicles).
    TE.waitForBridge()
    exports.te_bridge:addTargetVehicles('crackDoor', {
        {
            name     = 'te_garage:crackDoor',
            label    = cfg.door.label or L('target_lockpick'),
            icon     = cfg.door.icon or 'fa-solid fa-screwdriver',
            distance = cfg.door.maxDistance or 2.5,

            -- The option only shows when it makes sense: own car, open car
            -- or a foreign script vehicle do not show it at all.
            canInteract = function(entity)
                if not entity or not DoesEntityExist(entity) then return false end
                if IsPedInAnyVehicle(PlayerPedId(), false) then return false end
                if not vehHasKeysSet(entity) then return false end
                if Entity(entity).state.locked ~= true then return false end
                return not playerHasKey(entity)
            end,

            onSelect = function(entity)
                runCrackStage(entity, 'door')
            end,
        }
    })
end)

-----------------------------------------------------------------------
-- Stage 2: hotwiring in the driver seat
-----------------------------------------------------------------------
local function attemptHotwire()
    local cfg = Config.Lockpick or {}
    if not cfg.enabled or not cfg.hotwire then return end

    local ped = PlayerPedId()
    -- Whoever does not sit in a vehicle at all gets no message: `H` is a
    -- global keybind (default key for headlights among others) and is
    -- pressed constantly outside vehicles – a notify for it would only be
    -- spam.
    if not IsPedInAnyVehicle(ped, false) then return end

    local veh = GetVehiclePedIsIn(ped, false)
    if GetPedInVehicleSeat(veh, -1) ~= ped then
        return TriggerEvent('te_garage:notify', 'hotwire_not_driver', 'error')
    end
    if not vehHasKeysSet(veh) then
        return TriggerEvent('te_garage:notify', 'unmanaged_vehicle', 'error')
    end
    if playerHasKey(veh) then
        return TriggerEvent('te_garage:notify', 'lockpick_has_key', 'info')
    end

    runCrackStage(veh, 'hotwire')
end

-- Only with hotwiring switched on: otherwise the key would sit in the FiveM key bindings doing nothing.
CreateThread(function()
    local cfg = Config.Lockpick or {}
    if cfg.enabled and cfg.hotwire then
        TE.keybind('+garage_hotwire', {
            description = L('keymap_hotwire'), key = cfg.hotwire.key or 'H',
            press = attemptHotwire, release = function() end,
        })
    end
end)

-----------------------------------------------------------------------
-- COMPATIBILITY: dmn_carsteal
--
-- dmn_carsteal unlocks the job vehicle after cracking only locally for the
-- thief. If another client is the network owner, its locked state wins
-- again. We report the vehicle to the server, which unlocks it for
-- everyone - the check and the full reasoning are at
-- 'te_garage:carsteal:cracked' in server/keys.lua.
--
-- Event and argument (only the netId) are taken from the source of v1.0.0.
-- Later (escrowed) versions may name the event differently; then nothing
-- ever arrives here and nothing happens.
-----------------------------------------------------------------------
RegisterNetEvent('dmn_carsteal:client:cracked', function(netId)
    netId = tonumber(netId)
    if not netId then return end

    GarageDbg(('dmn_carsteal reported cracked | netId=%s'):format(tostring(netId)))
    TriggerServerEvent('te_garage:carsteal:cracked', netId)
end)
