-- Wax and sealant: checks, item and storage. Framework, inventory and plates only through te_bridge.

local bridge   = exports.te_bridge
local busy     = {}
local started  = {}   -- [src] = { service, net, readyAt }: when the round around the vehicle can be over
local lastCall = {}

Config.Locale = TE.setLocale(Config.Locale)

local function rateLimit(src, key, ms)
    local k   = src .. ':' .. key
    local now = GetGameTimer()
    if lastCall[k] and now - lastCall[k] < ms then return false end
    lastCall[k] = now
    return true
end

local function dropCleanup(src)
    busy[src] = nil
    started[src] = nil
    local prefix = tostring(src) .. ':'
    for k in pairs(lastCall) do
        if k:sub(1, #prefix) == prefix then lastCall[k] = nil end
    end
end

-- GetVehicleClass only exists on the client. The client sends the class, the server checks it
-- against GetVehicleType.
local CLASS_TO_TYPE = {
    [0]  = 'automobile', [1]  = 'automobile', [2]  = 'automobile', [3]  = 'automobile',
    [4]  = 'automobile', [5]  = 'automobile', [6]  = 'automobile', [7]  = 'automobile',
    [8]  = 'bike',
    [9]  = 'automobile', [10] = 'automobile', [11] = 'automobile', [12] = 'automobile',
    [13] = 'bike',
    [14] = 'boat',
    [15] = 'heli',
    [16] = 'plane',
    [17] = 'automobile', [18] = 'automobile', [19] = 'automobile', [20] = 'automobile',
    [21] = 'train',
}

local function validateClass(veh, claimedClass)
    if type(claimedClass) ~= 'number' then return nil end
    local c = math.floor(claimedClass)
    local expected = CLASS_TO_TYPE[c]
    if not expected then return nil end
    if expected ~= GetVehicleType(veh) then return nil end
    return c
end

local function contains(list, value)
    for _, v in ipairs(list or {}) do
        if v == value then return true end
    end
    return false
end

local function hasJobForClass(player, vehicleClass)
    if not player or not vehicleClass then return false end
    return contains(Config.JobsByClass[vehicleClass], player.getJob().name)
end

local function hasJobForService(player, svcCfg)
    if not svcCfg.jobs then return true end
    return contains(svcCfg.jobs, player.getJob().name)
end

CreateThread(function()
    local sql = LoadResourceFile(GetCurrentResourceName(), 'sql/install.sql')
    if sql and sql ~= '' then TESchema.new():runStatements({ sql }) end
end)

local function decode(raw)
    if not raw or raw == '' then return {} end
    local ok, data = pcall(json.decode, raw)
    return (ok and type(data) == 'table') and data or {}
end

local function getVehicleData(plate)
    local ok, raw = pcall(MySQL.scalar.await, 'SELECT data FROM te_vehicle_protection WHERE plate = ?', { plate })
    if not ok then
        print(('[te_carwax] reading the protection of %s failed: %s'):format(plate, tostring(raw)))
        return {}
    end
    return decode(raw)
end

local function saveVehicleData(plate, data)
    local ok, err
    if next(data) then
        ok, err = pcall(MySQL.update.await,
            'INSERT INTO te_vehicle_protection (plate, data) VALUES (?, ?) ON DUPLICATE KEY UPDATE data = VALUES(data)',
            { plate, json.encode(data) })
    else
        ok, err = pcall(MySQL.update.await, 'DELETE FROM te_vehicle_protection WHERE plate = ?', { plate })
    end
    if not ok then
        print(('[te_carwax] saving the protection of %s failed: %s'):format(plate, tostring(err)))
        return false
    end
    return true
end

--- Whether a player owns a vehicle with this plate (framework table through te_bridge): nil, or 'notOwned', or 'busy'
--- when the database could not say (te_bridge then answers nil, not false).
local function plateProblem(plate)
    local p = promise.new()
    bridge:isPlateTaken(plate, function(taken) p:resolve({ taken = taken }) end)
    local taken = Citizen.Await(p).taken
    if taken == true then return nil end
    return taken == false and 'notOwned' or 'busy'
end

local function applyStateBags(veh, data)
    Entity(veh).state:set('te_wax',       data.wax       or false, true)
    Entity(veh).state:set('te_seal_tier', data.seal_tier or false, true)
    Entity(veh).state:set('te_seal_exp',  data.seal_exp  or false, true)
end

local function getServiceCfg(id)
    for _, s in ipairs(Config.Services) do
        if s.id == id then return s end
    end
end

local function plateFromVeh(veh)
    return GetVehicleNumberPlateText(veh):match('^%s*(.-)%s*$')
end

--- The inventory slot that holds the item of the service (metadata.tier == service id), nil if none.
local function findServiceItem(src, svcCfg)
    for _, item in ipairs(bridge:getInventory(src) or {}) do
        if item.name == svcCfg.item and type(item.metadata) == 'table' and item.metadata.tier == svcCfg.id then
            return item
        end
    end
    return nil
end

-- Garage scripts send this after taking a vehicle out; the bags follow the stored state.
RegisterNetEvent('te_carwax:server:syncOnTakeOut', function(plate, vehicleNetId)
    local src = source
    if type(plate) ~= 'string' or type(vehicleNetId) ~= 'number' then return end

    local trimPlate = plate:match('^%s*(.-)%s*$')
    if trimPlate == '' or #trimPlate > 16 then return end

    if src > 0 then
        if not rateLimit(src, 'op_updateNet', 1000) then return end
        if not TE.getPlayer(src) then return end
        local veh = NetworkGetEntityFromNetworkId(vehicleNetId)
        if not DoesEntityExist(veh) then return end
        if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh)) > 50.0 then return end
    end

    -- The protection belongs to the plate the vehicle really has; a garage may set it a moment after spawning.
    local veh = NetworkGetEntityFromNetworkId(vehicleNetId)
    for _ = 1, 10 do
        if not DoesEntityExist(veh) then return end
        if plateFromVeh(veh) == trimPlate then break end
        Wait(200)
    end
    if not DoesEntityExist(veh) or plateFromVeh(veh) ~= trimPlate then return end

    local data = getVehicleData(trimPlate)
    if next(data) and DoesEntityExist(veh) then applyStateBags(veh, data) end
end)

TE.callback.register('te_carwax:server:getProtection', function(src, vehicleNetId)
    if type(vehicleNetId) ~= 'number' then return {} end
    if not rateLimit(src, 'getProtection', Config.RateLimitStatusMs) then return {} end
    if not TE.getPlayer(src) then return {} end

    local veh = NetworkGetEntityFromNetworkId(vehicleNetId)
    if not DoesEntityExist(veh) then return {} end

    local plate = plateFromVeh(veh)
    local data  = getVehicleData(plate)
    local now   = os.time()

    if data.wax      and data.wax      <= now then data.wax = nil end
    if data.seal_exp and data.seal_exp <= now then data.seal_tier = nil; data.seal_exp = nil end

    applyStateBags(veh, data)

    return {
        wax         = data.wax,
        seal_tier   = data.seal_tier,
        seal_exp    = data.seal_exp,
        serverTime  = now,
        wax_active  = data.wax ~= nil,
        seal_active = data.seal_tier ~= nil,
    }
end)

--- Common checks of canApply and applyService: (player, service, vehicle) or (nil, reason).
local function checkRequest(src, vehicleNetId, serviceId, vehicleClass)
    if type(vehicleNetId) ~= 'number' or type(serviceId) ~= 'string' then return nil, 'invalid' end

    local player = TE.getPlayer(src)
    if not player then return nil, 'player' end

    local svcCfg = getServiceCfg(serviceId)
    if not svcCfg or not svcCfg.item then return nil, 'service' end

    local veh = NetworkGetEntityFromNetworkId(vehicleNetId)
    if not DoesEntityExist(veh) then return nil, 'vehicle' end

    local class = validateClass(veh, vehicleClass)
    if not class then return nil, 'noJob' end
    if not hasJobForClass(player, class) or not hasJobForService(player, svcCfg) then return nil, 'noJob' end

    if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(veh))
       > Config.MaxDistance + Config.VehicleDistanceTolerance then
        return nil, 'distance'
    end
    return player, svcCfg, veh
end

TE.callback.register('te_carwax:server:canApply', function(src, vehicleNetId, serviceId, vehicleClass)
    if not rateLimit(src, 'canApply', 1000) then return false, 'busy' end
    local player, svcCfg, veh = checkRequest(src, vehicleNetId, serviceId, vehicleClass)
    if not player then return false, svcCfg end
    if not findServiceItem(src, svcCfg) then return false, 'noItem' end
    -- before the round around the vehicle, not after it
    local problem = plateProblem(plateFromVeh(veh))
    if problem then return false, problem end
    -- The bars alone, with a tenth of air; walking from point to point comes on top.
    local work = #Config.WaxPoints * svcCfg.pointDuration
    started[src] = { service = serviceId, net = vehicleNetId, readyAt = GetGameTimer() + work * 0.9 }
    return true
end)

TE.callback.register('te_carwax:server:applyService', function(src, vehicleNetId, serviceId, vehicleClass)
    if busy[src] then return { success = false, reason = 'busy' } end
    if not rateLimit(src, 'applyService', Config.RateLimitApplyMs) then
        return { success = false, reason = 'busy' }
    end
    busy[src] = true

    local ok, result = pcall(function()
        local player, svcCfg, veh = checkRequest(src, vehicleNetId, serviceId, vehicleClass)
        if not player then return { success = false, reason = svcCfg } end

        local job = started[src]
        started[src] = nil
        if not job or job.service ~= serviceId or job.net ~= vehicleNetId or GetGameTimer() < job.readyAt then
            return { success = false, reason = 'invalid' }
        end

        local plate = plateFromVeh(veh)
        local problem = plateProblem(plate)
        if problem then return { success = false, reason = problem } end

        local slot = findServiceItem(src, svcCfg)
        if not slot then return { success = false, reason = 'noItem' } end

        -- The slot was found by its metadata, so it is unique; no metadata filter on removing (some
        -- inventories compare every field and fail when the item carries more, like label or image).
        if not bridge:removeItem(src, svcCfg.item, 1, nil, slot.slot) then
            print(('[te_carwax] removing the item failed: src=%s item=%s slot=%s tier=%s'):format(
                src, svcCfg.item, tostring(slot.slot), tostring(svcCfg.id)))
            return { success = false, reason = 'noItem' }
        end

        local data = getVehicleData(plate)
        local expiresAt = os.time() + svcCfg.duration
        if svcCfg.type == 'wax' then
            data.wax = expiresAt
        else
            data.seal_tier = svcCfg.tier
            data.seal_exp  = expiresAt
        end

        if not saveVehicleData(plate, data) then
            bridge:addItem(src, svcCfg.item, 1, slot.metadata)
            return { success = false, reason = 'invalid' }
        end
        applyStateBags(veh, data)

        if Config.Debug then
            print(('[te_carwax] %s applied "%s" to %s (expires %s, item %s tier %s)'):format(
                player.identifier, serviceId, plate, os.date('%Y-%m-%d', expiresAt), svcCfg.item, svcCfg.id))
        end

        return {
            success    = true,
            service    = svcCfg,
            expiresAt  = expiresAt,
            item       = svcCfg.item,
        }
    end)

    busy[src] = nil
    if not ok then
        print('[te_carwax] applyService failed: ' .. tostring(result))
        return { success = false, reason = 'invalid' }
    end
    return result
end)

local function cleanupRow(row, now)
    local data = decode(row.data)
    local changed = false
    if data.wax      and data.wax      <= now then data.wax = nil; changed = true end
    if data.seal_exp and data.seal_exp <= now then data.seal_tier = nil; data.seal_exp = nil; changed = true end
    if not changed then return false end
    return saveVehicleData(row.plate, data)
end

local function cleanup()
    local ok, rows = pcall(MySQL.query.await, 'SELECT plate, data FROM te_vehicle_protection', {})
    if not ok then
        print(('[te_carwax] cleanup failed: %s'):format(tostring(rows)))
        return
    end
    local now, updated = os.time(), 0
    for _, row in ipairs(rows or {}) do
        if cleanupRow(row, now) then updated = updated + 1 end
    end
    if updated > 0 and Config.Debug then print(('[te_carwax] %d expired entries removed'):format(updated)) end
end

-- Once a day at Config.CleanupHour (server time).
CreateThread(function()
    local lastDay
    while true do
        local now = os.date('*t')
        if now.hour == Config.CleanupHour and lastDay ~= now.yday then
            lastDay = now.yday
            cleanup()
        end
        Wait(60000)
    end
end)

AddEventHandler('playerDropped', function()
    dropCleanup(source)
end)
