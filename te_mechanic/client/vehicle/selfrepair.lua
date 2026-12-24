SelfRepair = {}

-- TWO things live in this file, and they are not the same:
--
--   The tiered emergency repair is STRICT: every tier costs a repair kit,
--   each vehicle may use it exactly once, it only holds for a while, it costs
--   engine wear and afterwards the car is speed-limited. The reasons are in
--   Config.Services.repair above 'Config.SelfRepair'.
--
--   The fallback is something else: it ONLY applies when provably no workshop
--   is on duty, costs real money and makes the car drivable without servicing
--   it. It is the safety net for the night, not the convenient shortcut, which
--   is why its conditions live on the server (server/modules/fallback.lua) and
--   not here.
--
-- NOTHING IS DECIDED HERE. Which tier applies, whether a kit is present,
-- whether the vehicle is locked and what it can take afterwards is answered by
-- the server (server/vehicle/wear.lua): a client thread would not survive a
-- reconnect, a resource restart or a despawn, and client-side values can be
-- forged.

local function config()
    return Config.SelfRepair or {}
end

--- What the server last said about a plate.
---
--- Only for the target eye: 'canInteract' runs again and again while aiming and
--- so must not make a server call. The lock is the only condition the client
--- cannot see by itself, so it is remembered and refreshed in the background.
--- It can only be wrong in the harmless direction: the option appears, and the
--- server then says why not.
local locked = {}
local asked = {}

local LOCK_REFRESH = 30000

local function refreshLock(plate)
    -- Without a plate there is nothing to remember, and 'asked[nil] = now' would
    -- be a runtime error in the middle of the target eye's check.
    if not plate then return end

    local now = GetGameTimer()
    if asked[plate] and now - asked[plate] < LOCK_REFRESH then return end

    asked[plate] = now

    CreateThread(function()
        local state = TE.callback.await('te_mechanic:selfRepairState', plate)
        locked[plate] = state ~= nil and state.locked == true
    end)
end

--- The vehicle in reach that the player has a key for.
---
--- It really checks ownership: taking the nearest vehicle within five metres
--- would let anyone repair any stranger's car.
---
--- Searched via the te_garage key, not via the owner in the database: a company
--- car then belongs to everyone on duty, and a borrowed key counts too. The
--- server checks the same again with the server-side export; the client-side
--- one says "yes, anyone may drive" for an unsecured vehicle and is only a
--- prefilter.
---
--- Not 'ESX.Game.GetClosestVehicle': that returns exactly the nearest vehicle.
--- With a stranger's car half a metre closer, the player never found his own.
local function nearestOwnVehicle(anyVehicle)
    local coords = GetEntityCoords(PlayerPedId())
    local reach = config().distance or 2.5

    local best, bestDistance = nil, reach

    for _, vehicle in ipairs(GetGamePool('CVehicle')) do
        local distance = #(coords - GetEntityCoords(vehicle))

        if distance <= bestDistance and (anyVehicle or Garage.hasKey(vehicle)) then
            best, bestDistance = vehicle, distance
        end
    end

    return best
end

--- Is a tyre on this vehicle burst or gone entirely?
---
--- Both count and both block: there is no spare wheel any more, a flat is a
--- case for the workshop. Up to 'maxTyreIndex' and not up to 3: GTA uses 0/1 at
--- the front and 4/5 at the rear, six-wheelers additionally 2/3. A wheel the
--- model does not have reports 'not burst'.
local function tyreBroken(vehicle)
    if config().blockOnBurstTyre == false then return false end

    for index = 0, (config().maxTyreIndex or 5) do
        if IsVehicleTyreBurst(vehicle, index, false) then return true end
    end

    return #Damage.missingWheels(vehicle) > 0
end

--- Roughly whether the attempt is worth it. The server handles the details.
---
--- Same order as there, so the option does not appear where the server would
--- refuse right after.
--- A no comes WITH a reason: 'still intact enough' and 'already too broken' are
--- two different answers, and getting only one of them sends you looking at the
--- wrong end.
local function tierFor(vehicle)
    local worst = math.min(GetVehicleBodyHealth(vehicle), GetVehicleEngineHealth(vehicle))

    if worst >= (config().fromHealth or 900.0) then return nil, 'selfrepair.not_damaged' end
    if worst >= (config().light or {}).threshold then return 'light' end
    if worst >= (config().medium or {}).threshold then return 'medium' end

    return nil, 'selfrepair.too_damaged'
end

--- Does the player carry a repair kit?
local function hasKit()
    for _, item in ipairs(config().items or {}) do
        if Inventory.count(item) > 0 then return true end
    end

    return false
end

local function legacy()
    local value = config().legacy
    return type(value) == 'table' and value.enabled == true
end

function SelfRepair.legacyRepair(vehicle)
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        return Notify.error('selfrepair.legacy_in_vehicle')
    end

    vehicle = (vehicle and vehicle ~= 0 and DoesEntityExist(vehicle))
        and vehicle or nearestOwnVehicle(true)

    if not vehicle then return Notify.error('general.vehicle_not_found') end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)

    local begin = TE.callback.await('te_mechanic:legacyRepairBegin', netId)
    if not begin or not begin.ok then
        return Notify.error(begin and begin.reason or 'general.internal_error')
    end

    local finished = Progress.run({
        duration = begin.duration,
        label = L('selfrepair.legacy_working'),
        disable = { move = true, car = true, combat = true },
        anim = { dict = 'mini@repair', clip = 'fixing_a_ped' },
        face = vehicle,
    })

    if not finished then return end
    if not DoesEntityExist(vehicle) then return Notify.error('general.vehicle_not_found') end

    local result = TE.callback.await('te_mechanic:legacyRepairFinish', netId)
    if not result or not result.ok then
        return Notify.error(result and result.reason or 'general.internal_error')
    end

    VehicleControl.acquire(vehicle, 1500)

    Repairs.apply(vehicle, 'all')
    SetVehicleDirtLevel(vehicle, 0.0)
    SetVehicleEngineHealth(vehicle, 1000.0)
    SetVehicleBodyHealth(vehicle, 1000.0)
    SetVehiclePetrolTankHealth(vehicle, 1000.0)
    SetVehicleUndriveable(vehicle, false)
    Handling.applySpeedLimit(vehicle, 0)

    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))
    if plate then
        locked[plate] = nil
        asked[plate] = nil
    end

    Notify.success('selfrepair.legacy_done')
end

--- Should the target eye offer the option at all?
---
--- Four conditions, all cheap and all answerable on the client: own vehicle,
--- suitable condition, no broken tyre, kit present. The fifth (the lock) comes
--- from the remembered state and is refreshed on the side.
---
--- This is HIDING, not checking. The server decides, twice (before and after
--- the progress bar).
function SelfRepair.canOffer(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end
    if legacy() then return hasKit() end
    if not Garage.hasKey(vehicle) then return false end
    if not tierFor(vehicle) then return false end
    if tyreBroken(vehicle) then return false end
    if not hasKit() then return false end

    -- Without a plate do not offer it at all: the server refuses anyway, and
    -- 'locked[nil] ~= true' would still have shown the option.
    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))
    if not plate then return false end

    refreshLock(plate)

    return locked[plate] ~= true
end

function SelfRepair.attempt(vehicle)
    if legacy() then return SelfRepair.legacyRepair(vehicle) end

    -- Without a vehicle in the call, the attempt comes via '/roadsiderepair'. The
    -- command stays; it is no back door, because from here on it takes the same
    -- path as the target eye and triggers the same checks.
    vehicle = (vehicle and vehicle ~= 0 and DoesEntityExist(vehicle))
        and vehicle or nearestOwnVehicle()

    if not vehicle then return Notify.error('selfrepair.not_yours') end

    -- The refusals the client can see by itself, WITH a reason, instead of the
    -- same 'too badly damaged' for every refusal no matter the cause.
    if tyreBroken(vehicle) then return Notify.error('selfrepair.tyre_broken') end

    local tier, why = tierFor(vehicle)
    if not tier then return Notify.warn(why) end

    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))
    local netId = NetworkGetNetworkIdFromEntity(vehicle)

    -- The read condition travels along but only counts as a fallback: the
    -- server reads engine and body itself and only trusts these numbers when
    -- the natives give it nothing.
    local report = {
        engine = GetVehicleEngineHealth(vehicle),
        body = GetVehicleBodyHealth(vehicle),
    }

    local begin = TE.callback.await('te_mechanic:selfRepairBegin', plate, netId, report)

    if not begin or not begin.ok then
        if begin and begin.reason == 'selfrepair.locked' then locked[plate] = true end
        return Notify.error(begin and begin.reason or 'general.internal_error')
    end

    local finished = Progress.run({
        duration = begin.duration,
        label = L('selfrepair.working'),
        disable = { move = true, car = true, combat = true },
        anim = { dict = Config.Carry.workAnim.dict, clip = Config.Carry.workAnim.clip },
        face = vehicle,
    })

    if not finished then return end
    if not DoesEntityExist(vehicle) then return Notify.error('general.vehicle_not_found') end

    local result = TE.callback.await('te_mechanic:selfRepairFinish', plate, netId, report)

    if not result or not result.ok then
        if result and result.reason == 'selfrepair.locked' then locked[plate] = true end
        return Notify.error(result and result.reason or 'general.internal_error')
    end

    -- 'math.max' and no fixed assignment: the values are TARGET values. Someone
    -- doing a light emergency repair with an engine at 950 must not end up worse
    -- off than before.
    SetVehicleEngineHealth(vehicle, math.max(GetVehicleEngineHealth(vehicle), result.engine))
    SetVehicleBodyHealth(vehicle, math.max(GetVehicleBodyHealth(vehicle), result.body))
    SetVehicleUndriveable(vehicle, false)

    Handling.applySpeedLimit(vehicle, result.speedLimit)

    locked[plate] = true
    asked[plate] = GetGameTimer()

    Notify.success('selfrepair.done')
    Notify.warn('selfrepair.now_locked')
end

-- ── The decay ────────────────────────────────────────────────────────────
--
-- It is decided on the SERVER (server/vehicle/wear.lua) and only applied here:
-- 'SetVehicleEngineHealth' does not exist there.
--
-- 'math.min' is the crux: it resets to the state BEFORE the emergency repair,
-- but never UPWARDS. Otherwise an accident that happens after expiry would be
-- healed away the next time the player gets in.
--
-- The TARGET value also gets a floor ('Config.SelfRepair.decayFloor'). An
-- engine at 0 catches fire and the vehicle explodes; a decay must never lead
-- there. The floor sits on the target and NOT on the result: whoever is worse
-- off at the moment of decay stays worse, otherwise the decay itself would
-- heal the car.

local function applyDecay(vehicle, engine, body)
    local floor = config().decayFloor or 250.0

    local function fallBack(read, write, target)
        if type(target) ~= 'number' then return end
        write(vehicle, math.min(read(vehicle), math.max(floor, target)))
    end

    fallBack(GetVehicleEngineHealth, SetVehicleEngineHealth, engine)
    fallBack(GetVehicleBodyHealth, SetVehicleBodyHealth, body)
end

--- The vehicle the player is currently sitting in, if it carries this plate.
--- For everything the server sends to everyone.
local function ownVehicleWithPlate(plate)
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return nil end
    if not Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate) then return nil end

    return vehicle
end

--- Which message belongs to which decay.
---
--- Two kinds, two causes, four messages. "The emergency repair has come loose"
--- on a car that never had one sends the player down the wrong path, and after
--- an impact he wants to read that it was the impact and not the clock.
local DECAY_MESSAGE = {
    selfrepair = { expired = 'selfrepair.expired', crash = 'selfrepair.crashed' },
    fallback   = { expired = 'fallback.expired',   crash = 'fallback.crashed'   },
}

RegisterNetEvent('te_mechanic:selfRepairDecayed', function(plate, engine, body, reason, kind)
    if type(plate) ~= 'string' then return end

    local vehicle = ownVehicleWithPlate(plate)
    if not vehicle then return end

    applyDecay(vehicle, engine, body)

    -- Update the driving behaviour right away. Engine condition feeds into
    -- 'engineCondition' (client/vehicle/handling.lua), and without this call the
    -- car would drive on as if nothing happened until the player gets out; the
    -- same pattern as after an accident.
    if Handling and Handling.refresh then Handling.refresh(vehicle) end

    local messages = DECAY_MESSAGE[kind] or DECAY_MESSAGE.selfrepair
    Notify.warn(reason == 'crash' and messages.crash or messages.expired)
end)

-- The state when getting in.
--
-- It travels with the answer to 'te_mechanic:vehicleWear' (client/vehicle/
-- handling.lua passes it on as 'te_mechanic:vehicleCondition'). So it costs no
-- second server call, and it survives reconnect, resource restart and despawn:
-- whoever gets back in is told the speed limit and any due decay again.
AddEventHandler('te_mechanic:vehicleCondition', function(plate, response)
    local vehicle = ownVehicleWithPlate(plate)
    if not vehicle then return end

    local state = type(response) == 'table' and response.selfrepair or nil

    -- Locked is what WAS locked. A marker alone is not enough: after a fallback
    -- repair there is one without an emergency repair being locked.
    locked[plate] = state ~= nil and state.locked == true
    asked[plate] = GetGameTimer()

    -- ALWAYS set, even to 0. 'limits.service' in client/vehicle/handling.lua is
    -- not reset anywhere on a vehicle change; without this line the next car
    -- carries over the speed limit of the previous one.
    Handling.applySpeedLimit(vehicle, state and state.speedLimit or 0)

    if state and state.restore then
        applyDecay(vehicle, state.restore.engine, state.restore.body)
    end
end)

-- ── Fallback ────────────────────────────────────────────────────────────
--
-- When nobody is on duty at night, the player can get back to driving without
-- a mechanic. Whether he may, what it costs and whether he is at the right
-- place is decided by the server; only the flow lives here.

-- The fallback's decay must not run in a client thread: it would not survive
-- reconnect, resource restart or despawn, and a fixed target engine value (e.g.
-- 250) is a penalty for light damage and a gift for a wreck.
--
-- So the fallback uses the same server-side marker as the emergency repair
-- (server/modules/fallback.lua sets it via 'Wear.markPatched'), and the decay
-- arrives through the same event above.

function SelfRepair.fallback()
    -- FIRST, even before looking for the vehicle.
    --
    -- If the fallback is switched off (Config.Fallback.enabled = false, the
    -- default), the player should be told so and not "only on your own vehicle",
    -- information about a vehicle that no longer matters. The config is shared, so
    -- this costs no server call; the server still decides.
    if not (Config.Fallback and Config.Fallback.enabled) then
        return Notify.error('fallback.disabled')
    end

    local vehicle = nearestOwnVehicle()
    if not vehicle then return Notify.error('selfrepair.not_yours') end

    local class = GetVehicleClass(vehicle)
    local netId = NetworkGetNetworkIdFromEntity(vehicle)

    local state = TE.callback.await('te_mechanic:fallbackState', netId, class)
    if not state or not state.ok then
        return Notify.error(state and state.reason or 'fallback.unavailable')
    end

    -- Price first, then the work. Whoever does not want to pay $60,000 should
    -- learn that before the progress bar, not after.
    local confirm = Dialog.ask({
        kind    = 'confirm',
        title   = L('fallback.title'),
        text    = L('fallback.explain'),
        lines   = { L('fallback.cost', Money(state.price)) },
        confirm = L('general.confirm'),
        cancel  = L('general.cancel'),
    })

    if not confirm.confirmed then return end

    local done = Progress.run({
        duration = Config.Fallback.duration or 45000,
        label = L('fallback.working'),
        disable = { move = true, car = true, combat = true },
        anim = { dict = Config.Carry.workAnim.dict, clip = Config.Carry.workAnim.clip },
        face = vehicle,
    })

    if not done then return end
    if not DoesEntityExist(vehicle) then return Notify.error('general.vehicle_not_found') end

    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))

    local result = TE.callback.await('te_mechanic:fallbackRepair', plate, netId, class)
    if not result or not result.ok then
        return Notify.error(result and result.reason or 'fallback.unavailable')
    end

    local restores = result.restores or {}
    local health = restores.health or 600.0

    -- Basic function, nothing more: engine and body get a value you can drive
    -- with, not full. Paint, wear and service book stay untouched; that is the
    -- difference to the workshop.
    if restores.engine ~= false then SetVehicleEngineHealth(vehicle, health) end
    if restores.body ~= false then SetVehicleBodyHealth(vehicle, health) end

    if restores.tires ~= false then
        for wheel = 0, (config().maxTyreIndex or 5) do
            if IsVehicleTyreBurst(vehicle, wheel, false) then
                SetVehicleTyreFixed(vehicle, wheel)
            end
        end
    end

    -- No 'startDecay' here: the server already registered the decay when
    -- charging (server/modules/fallback.lua). It comes back via
    -- 'te_mechanic:selfRepairDecayed', even if this client reconnects in between.
    SetVehicleUndriveable(vehicle, false)

    Notify.success('fallback.repaired')
end

Command('roadsiderepair', function() SelfRepair.attempt() end)

-- There is no '/notausgang' command: there is no paid emergency service by
-- default (Config.Fallback.enabled = false), and the command would only have
-- explained that it does not exist. 'SelfRepair.fallback' stays; if someone
-- switches the service back on, the path to it would be missing otherwise,
-- and the server can refuse it at any time anyway.
