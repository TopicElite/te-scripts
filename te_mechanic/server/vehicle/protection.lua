Protection = {}

-- Wax and sealant, taken over from te_carwax.
--
-- Stored in the same table as te_carwax: 'te_vehicle_protection' (plate -> JSON with the keys
-- 'wax', 'seal_tier' and 'seal_exp'), so both resources see the same protection. Only plates of owned
-- vehicles (te_bridge isPlateTaken) get one.

-- The table is created by Schema.ensure (server/core/schema.lua) at start.

--- true or false whether a player owns a vehicle with this plate (framework table through te_bridge); nil when the
--- database could not say.
local function isOwnedPlate(plate)
    local p = promise.new()
    exports.te_bridge:isPlateTaken(plate, function(taken) p:resolve({ taken = taken }) end)
    return Citizen.Await(p).taken
end

local function config()
    return Config.Protection or {}
end

local function decode(raw)
    if not raw or raw == '' then return {} end

    local ok, data = pcall(json.decode, raw)
    return (ok and type(data) == 'table') and data or {}
end

--- What has expired is gone. Checked on every read, so a car does not seem
--- protected until the nightly cleanup.
local function prune(data, now)
    local changed = false

    if data.wax and data.wax <= now then
        data.wax = nil
        changed = true
    end

    if data.seal_exp and data.seal_exp <= now then
        data.seal_tier, data.seal_exp = nil, nil
        changed = true
    end

    return changed
end

function Protection.read(plate)
    local ok, raw = pcall(MySQL.scalar.await, 'SELECT data FROM te_vehicle_protection WHERE plate = ?', { plate })

    if not ok then
        Log.warn('protection read failed for %s: %s', plate, tostring(raw))
        return {}
    end

    return decode(raw)
end

--- Returns false (and the reason, a locale key, when it is known) when NOTHING was written. Not a detail: wax on a rented or job vehicle would take the
--- item from the stash and the customer would pay, with nothing stored. Only owned vehicles count.
function Protection.write(plate, data)
    local ok, err
    if next(data) then
        local owned = isOwnedPlate(plate)
        if not owned then
            Log.debug('protection write for %s refused - %s', plate,
                owned == false and 'not an owned vehicle' or 'the vehicle table did not answer')
            return false, owned == false and 'order.needs_registration' or nil
        end
        ok, err = pcall(MySQL.update.await,
            'INSERT INTO te_vehicle_protection (plate, data) VALUES (?, ?) ON DUPLICATE KEY UPDATE data = VALUES(data)',
            { plate, json.encode(data) })
    else
        ok, err = pcall(MySQL.update.await, 'DELETE FROM te_vehicle_protection WHERE plate = ?', { plate })
    end

    if not ok then
        Log.warn('protection write failed for %s: %s', plate, tostring(err))
        return false
    end

    return true
end

--- The state belongs to the vehicle, not the player: everyone who gets in
--- must know it without asking the database.
function Protection.applyBags(entity, data)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end

    local state = Entity(entity).state

    state:set('te_wax',       data.wax       or false, true)
    state:set('te_seal_tier', data.seal_tier or false, true)
    state:set('te_seal_exp',  data.seal_exp  or false, true)
end

--- What is currently on the car, in the form the service book shows.
function Protection.status(plate)
    local data = Protection.read(plate)
    local now = os.time()

    if prune(data, now) then Protection.write(plate, data) end

    return {
        wax        = data.wax,
        sealTier   = data.seal_tier,
        sealUntil  = data.seal_exp,
        -- The client has no 'os' and thus no clock it could trust.
        -- It computes its offset from this number.
        serverTime = now,
    }
end

--- The vehicle for a plate, for the state bags. If nobody finds it - because
--- the car is not loaded right now - it is written anyway: the database is
--- the truth, the bags are only the shortcut to it.
local function entityForPlate(plate)
    if type(GetAllVehicles) ~= 'function' then return nil end

    for _, entity in ipairs(GetAllVehicles()) do
        if Const.SamePlate(GetVehicleNumberPlateText(entity), plate) then
            return entity
        end
    end

    return nil
end

--- Records the protection of a finished service. Called from
--- server/order/steps.lua when the step is done - not before: whoever aborts
--- halfway has no wax on the car.
function Protection.grant(plate, service)
    local protection = service and service.protection
    if not protection or not config().enabled then return nil end

    local data = Protection.read(plate)
    local now = os.time()
    prune(data, now)

    local expires = now + (protection.duration or 0)

    if protection.type == 'wax' then
        data.wax = expires
    else
        data.seal_tier = protection.tier
        data.seal_exp = expires
    end

    local written, reason = Protection.write(plate, data)
    if not written then return nil, reason end

    Protection.applyBags(entityForPlate(plate), data)

    return { kind = 'protection', type = protection.type, expires = expires }
end

--- Puts the protection state of a plate on a vehicle. Without a sender - the
--- caller has already checked whether he may.
function Protection.publish(plate, netId)
    if type(plate) ~= 'string' or type(netId) ~= 'number' then return false end

    -- 'not trimmed' and not "== ''": 'Const.Plate' returns nil for an empty
    -- plate, and '#nil' would be a crash.
    local trimmed = Const.Plate(plate)
    if not trimmed or #trimmed > 32 then return false end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return false end

    -- The plate comes from the client. It must belong to the vehicle it names,
    -- otherwise any car could take on the wax of another.
    if not Const.SamePlate(GetVehicleNumberPlateText(entity), trimmed) then return false end

    Protection.applyBags(entity, Protection.read(trimmed))
    return true
end

-- The same names as in te_carwax: whoever still fires these events finds
-- them unchanged.
--
-- The checks came over from te_carwax and belong here: this is a net
-- event, any client can send it with any values. Without them a player could
-- set protection bags on other people's vehicles.
local function guardedSync(from, plate, netId)
    -- Triggered server-side, 'source' is empty or 0. Only a real sender has
    -- to identify itself.
    local src = tonumber(from) or 0
    if type(plate) ~= 'string' then return end

    if src > 0 then
        if not TE.getPlayer(src) then return end

        local entity = NetworkGetEntityFromNetworkId(type(netId) == 'number' and netId or 0)
        if not entity or entity == 0 or not DoesEntityExist(entity) then return end

        -- The bags go onto this entity, so they must be the ones of ITS plate.
        if not Const.SamePlate(GetVehicleNumberPlateText(entity), plate) then
            Log.warn('Protection sync from %d refused: %s is not the plate of netId %s',
                src, tostring(plate), tostring(netId))
            return
        end

        local ped = GetPlayerPed(src)
        if not ped or ped == 0 then return end

        if #(GetEntityCoords(ped) - GetEntityCoords(entity)) > 50.0 then return end
    end

    Protection.publish(plate, netId)
end

RegisterNetEvent('te_carwax:server:syncOnTakeOut', function(plate, netId)
    guardedSync(source, plate, netId)
end)

RegisterNetEvent('te_mechanic:syncProtection', function(plate, netId)
    guardedSync(source, plate, netId)
end)

TE.callback.registerCb('te_mechanic:protection', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb(nil) end

    local trimmed = Const.Plate(plate)

    -- An empty plate only asks for the time. The client needs it once per
    -- session to set its offset - not worth a database query.
    -- 'not trimmed' instead of "== ''": 'Const.Plate' returns nil for the empty
    -- plate the client deliberately sends when it only needs the server time.
    -- Comparing against the empty string would never match, and a database
    -- query with nil as parameter would run instead of the shortcut.
    if not trimmed then return cb({ serverTime = os.time() }) end

    cb(Protection.status(trimmed))
end)

-- Expired entries go once a night, at config().cleanupHour (server time); nil = never.
CreateThread(function()
    local hour = config().cleanupHour
    if not hour then return end
    if not Bootstrap.awaitReady() then return end

    local lastDay
    while true do
        Wait(60000)
        local now = os.date('*t')
        if now.hour == hour and lastDay ~= now.yday then
            lastDay = now.yday
        local ok, rows = pcall(MySQL.query.await, 'SELECT plate, data FROM te_vehicle_protection', {})

        if not ok or type(rows) ~= 'table' then
            return Log.warn('protection cleanup failed: %s', tostring(rows))
        end

        local stamp, cleaned = os.time(), 0

        for _, row in ipairs(rows) do
            local data = decode(row.data)

            if prune(data, stamp) and Protection.write(row.plate, data) then
                cleaned = cleaned + 1
            end
        end

        if cleaned > 0 then Log.debug('%d expired protections cleaned up', cleaned) end
        end
    end
end)
