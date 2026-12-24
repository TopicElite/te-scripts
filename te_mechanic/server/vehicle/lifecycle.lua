local MAX_METERS_PER_REPORT = 50000
local SECONDS_PER_DAY = 86400

local function batteryDrainEnabled()
    return Config.Wear.enabled and Config.Wear.batteryDrainPerDay > 0
end

local function markParked(plate)
    if not batteryDrainEnabled() then return end

    local vehicle = Db.vehicle(plate)
    if not vehicle then return end

    local wear = vehicle.wear or {}
    wear.parked_at = os.time()

    Db.saveWear(plate, wear)
end

--- Books the battery drain while parked.
---
--- Returns the NEW wear state when the battery changed - otherwise nothing.
--- The caller needs it to tell the driver right away; the reason is
--- explained there.
local function drainBattery(plate)
    if not batteryDrainEnabled() then return nil end

    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    local wear = vehicle.wear or {}
    local since = wear.parked_at
    if not since then return nil end

    local days = (os.time() - since) / SECONDS_PER_DAY
    local before = wear.battery or 0
    wear.parked_at = nil

    if days > 0 then
        wear.battery = math.min(100.0,
            before + days * Config.Wear.batteryDrainPerDay)
    end

    Db.saveWear(plate, wear)

    if (wear.battery or 0) > before then return wear end
    return nil
end

-- Who last reported mileage, and when.
--
-- The handler does three database calls (UPDATE, SELECT, UPDATE). Without a
-- throttle and an occupant check any client could flood the database and
-- wear out other people's vehicles. The same pattern is in
-- server/modules/repair.lua.
local lastMileage = {}

-- Short enough for two real reports in a row to get through (leaving one
-- car, entering the next), long enough against flooding: three queries every
-- five seconds per player are harmless.
local MILEAGE_INTERVAL = 5000

AddEventHandler('playerDropped', function()
    lastMileage[source] = nil
end)

RegisterNetEvent('te_mechanic:addMileage', function(plate, meters, vehicleClass, model)
    if type(plate) ~= 'string' or type(meters) ~= 'number' then return end
    if meters ~= meters or meters <= 0 or meters > MAX_METERS_PER_REPORT then return end

    local src = source
    local now = GetGameTimer()

    if lastMileage[src] and now - lastMileage[src] < MILEAGE_INTERVAL then return end

    -- Reports are only allowed for the vehicle the sender sits in - or for one
    -- he was just standing at after getting out.
    if not Permissions.sitsIn(src, plate) and not Permissions.standsAt(src, plate, 12.0) then
        return
    end

    lastMileage[src] = now

    if not Db.addMileage(plate, math.floor(meters)) then return end

    if Config.Wear.enabled then
        Wear.recalculate(plate,
            type(vehicleClass) == 'number' and vehicleClass or nil,
            type(model) == 'number' and model or nil)
    end
end)

--- Everything that follows a spawn - but only once the plate is really on
--- the vehicle.
---
--- true   done
--- false  plate does not match (yet) - retrying is worth it
--- nil    the vehicle no longer exists - retrying is pointless
local function applySpawn(plate, netId, garageId, src)
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    -- Plate and net id must match. Without the check the workshop staff would
    -- get a key for any vehicle in the world as soon as a custody order existed
    -- for the plate.
    if not Const.SamePlate(GetVehicleNumberPlateText(entity), plate) then return false end

    -- The battery drain - and it must reach the driver IMMEDIATELY.
    --
    -- The client fetches its wear state on ENTERING ('takeOver' in
    -- client/vehicle/handling.lua, callback 'te_mechanic:vehicleWear'), and the
    -- garage puts the player in right away on spawn - while 'applySpawn' only
    -- gets through 250 to 750 ms later because it waits for the plate. Writing
    -- only to the database, the driver would read the state BEFORE the drain
    -- and drive off with a battery that is already empty in the database; it
    -- would only show on the next entry.
    --
    -- Same path as after a crash and after an emergency repair
    -- (server/modules/repair.lua, server/vehicle/wear.lua): wear should be
    -- noticeable right away, not only on the next entry.
    local drained = drainBattery(plate)

    if drained and src then
        TriggerClientEvent('te_mechanic:wearChanged', src, plate, drained)
    end

    -- A freshly spawned vehicle carries no state bags yet: they were written
    -- at install, which may be days ago. Setting them here is the cheapest
    -- place - one event per spawn instead of a request from every client that
    -- sees the car.
    if Config.Protection.enabled then Protection.publish(plate, netId) end
    if Config.Tuning.enabled then TuningStore.publishTo(plate, netId) end

    -- Keys are gone after every despawn, the workshop's as well.
    WorkshopKey.spawned(plate, netId, garageId, src)
    return true
end

-- How long to retry until the plate is set on the server.
--
-- The client creates the vehicle, then sets the properties (and with them
-- the plate) and fires 'te_garage:vehicleSpawned' immediately - even before
-- 'SetPedIntoVehicle'. At that moment the server still sees the model's
-- random plate, the check above fails, and with it ALL four things would
-- fail: battery drain, paint protection, tuning state and the workshop key.
--
-- Without a workshop key the key-block thread of the garage locks the engine
-- - the command arrives and something immediately turns it back. Players
-- report that as "engine on/off does not work".
--
-- The plate check stays - it just applies later and repeatedly. The same
-- pattern is in server/vehicle/tuning.lua (requestTuning): two seconds in
-- quarter steps. More does not help; if the plate is still not set by then,
-- something else is broken.
local SPAWN_TRIES = 8
local SPAWN_WAIT = 250

-- How far the car may be from the player who spawned it when it is found by
-- PLATE instead of net id (metres).
local FALLBACK_RANGE = 15.0

--- The vehicle for a plate, when the net id points nowhere.
---
--- The net id alone is not enough. GTA reuses them, every few minutes; spawns
--- with a net id near the top of the range (around 65446 to 65534) sometimes
--- pointed at a different vehicle each time - the same id belonged to another
--- car three minutes later.
---
--- Waiting longer does not help, that was measured: all successful
--- deliveries were through within 750 ms in a 2000 ms window. Whatever does
--- not match after 2000 ms never will - it is simply the wrong vehicle.
---
--- THE SECURITY PROPERTY STAYS. It just stands on two legs instead of one:
--- the plate must match AND the car must be near the player who spawned it.
--- There is still no key for any vehicle in the world - before, the net id
--- protected against that, now the proximity does.
local function netIdByPlate(plate, src)
    if type(GetAllVehicles) ~= 'function' then return nil end

    local ped = src and GetPlayerPed(src)
    if not ped or ped == 0 or not DoesEntityExist(ped) then return nil end

    local origin = GetEntityCoords(ped)

    for _, entity in ipairs(GetAllVehicles()) do
        if Const.SamePlate(GetVehicleNumberPlateText(entity), plate)
            and #(GetEntityCoords(entity) - origin) <= FALLBACK_RANGE
        then
            local id = NetworkGetNetworkIdFromEntity(entity)
            if id and id ~= 0 then return id end
        end
    end

    return nil
end

-- Which net ids are currently being retried: one run per net id, however
-- often the event comes. Nothing is done twice - and even then:
-- 'drainBattery' clears 'parked_at' and would find nothing the second time,
-- and a second key is the same key.
local spawning = {}

RegisterNetEvent('te_mechanic:vehicleSpawned', function(plate, netId, garageId)
    if type(plate) ~= 'string' then return end

    -- Without a usable plate this is the end.
    --
    -- The event is a 'RegisterNetEvent' without a permission check, so a
    -- modified client can fire it with an empty plate as often as it likes.
    -- 'drainBattery(nil)' would run on to 'Db.vehicle(nil)', and '{ nil }' is a
    -- table of LENGTH ZERO in Lua: a placeholder, no value - oxmysql throws, and
    -- there is no 'pcall' around it here.
    local trimmed = Const.Plate(plate)
    if not trimmed then return end

    local src = source

    -- Without a net id the car is looked up by plate near the player; a plate
    -- alone, with no such car, touches no vehicle row.
    if type(netId) ~= 'number' then
        netId = netIdByPlate(trimmed, src)
        if not netId then return end
    end

    if applySpawn(trimmed, netId, garageId, src) ~= false then return end
    if spawning[netId] then return end

    spawning[netId] = true

    CreateThread(function()
        for try = 1, SPAWN_TRIES do
            Wait(SPAWN_WAIT)

            local done = applySpawn(trimmed, netId, garageId, src)
            if done == nil then break end

            if done then
                Log.debug('Spawn %s delivered after %d ms (netId %d): battery, '
                    .. 'paint protection, tuning state and workshop key',
                    trimmed, try * SPAWN_WAIT, netId)
                break
            end

            if try == SPAWN_TRIES then
                -- Last attempt, this time by plate instead of net id. See
                -- 'netIdByPlate': the net id may point at a completely different
                -- vehicle, and no amount of waiting changes that.
                local found = netIdByPlate(trimmed, src)

                if found and found ~= netId
                    and applySpawn(trimmed, found, garageId, src) == true
                then
                    Log.debug('Spawn %s: netId %d pointed at another vehicle, '
                        .. 'found by plate as netId %d',
                        trimmed, netId, found)
                    break
                end

                -- Give up instead of running on silently: whoever cannot move the
                -- vehicle later should find the reason in the log.
                Log.warn('Spawn %s: plate not on the vehicle after %d ms '
                    .. '(netId %d, not found by plate either) - no '
                    .. 'workshop key, paint protection or tuning state',
                    trimmed, SPAWN_TRIES * SPAWN_WAIT, netId)
            end
        end

        spawning[netId] = nil
    end)
end)

RegisterNetEvent('te_mechanic:vehicleParked', function(plate)
    if type(plate) ~= 'string' then return end

    -- Only for a car the sender is standing at. Otherwise anyone could set the
    -- parking timestamp of any vehicle - and whoever resets it regularly never
    -- has an empty battery.
    if not Permissions.standsAt(source, plate, 20.0) then return end

    markParked(plate)
    Log.debug('%s parked', plate)
end)
