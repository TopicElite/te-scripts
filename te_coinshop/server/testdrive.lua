-- Test drive in an own routing bucket without traffic: the client spawns the vehicle, the server ends it
-- after the time, when the player leaves or disconnects, and puts the player back.
-- The server finds the vehicle itself in the bucket of the drive and never takes a network id from the client: it
-- deletes this vehicle, so a named one could be anybody's.

TestDrive = {}

local active = {}
local usedBuckets = {}

local function freeBucket()
    local from, to = Config.testDrive.buckets[1], Config.testDrive.buckets[2]
    for b = from, to do
        if not usedBuckets[b] then return b end
    end
end

local POLL_MS = 500
local SEARCH_MS = 20000   -- fade, model download and spawn of a slow client

local function sameModel(entity, model)
    return GetEntityModel(entity) & 0xFFFFFFFF == joaat(model) & 0xFFFFFFFF
end

--- Is this (still) the vehicle of the drive? Handles are reused, so it is asked again before deleting.
local function isTestVehicle(entity, s)
    return entity ~= nil and DoesEntityExist(entity) and GetEntityType(entity) == 2 and sameModel(entity, s.model)
        and GetEntityRoutingBucket(entity) == s.bucket
end

local function findVehicle(src, s)
    for _, entity in ipairs(GetAllVehicles()) do
        if isTestVehicle(entity, s) and NetworkGetFirstEntityOwner(entity) == src then return entity end
    end
end

local function removeVehicle(src, s)
    local entity = s.vehicle or findVehicle(src, s)
    if isTestVehicle(entity, s) then DeleteEntity(entity) end
end

--- Remembers the vehicle once the client spawned it: after a disconnect its creator can no longer be asked.
local function watch(src, s)
    CreateThread(function()
        local deadline = GetGameTimer() + SEARCH_MS
        while active[src] == s and not s.vehicle and GetGameTimer() < deadline do
            s.vehicle = findVehicle(src, s)
            Wait(POLL_MS)
        end
    end)
end

local function finish(src, reason)
    local s = active[src]
    if not s then return end
    active[src] = nil
    usedBuckets[s.bucket] = nil
    removeVehicle(src, s)
    if GetPlayerName(src) then
        SetPlayerRoutingBucket(src, s.prevBucket)
        TriggerClientEvent('te_coinshop:testdriveEnd', src, s.back, reason)
    end
end

function TestDrive.Start(src, id)
    if not Config.testDrive.enabled then return { ok = false, error = 'disabled' } end
    if active[src] then return { ok = false, error = 'busy' } end
    local item = Catalog.byId[tonumber(id)]
    if not item or not item.testdrive then return { ok = false, error = 'notestdrive' } end
    local ped = GetPlayerPed(src)
    if GetVehiclePedIsIn(ped, false) ~= 0 then return { ok = false, error = 'invehicle' } end
    local bucket = freeBucket()
    if not bucket then return { ok = false, error = 'full' } end

    usedBuckets[bucket] = true
    local c = GetEntityCoords(ped)
    active[src] = {
        bucket = bucket,
        prevBucket = GetPlayerRoutingBucket(src),
        back = { x = c.x, y = c.y, z = c.z, h = GetEntityHeading(ped) },
        model = item.model,
    }
    SetRoutingBucketPopulationEnabled(bucket, false)
    SetPlayerRoutingBucket(src, bucket)

    local token = {}
    active[src].token = token
    watch(src, active[src])
    SetTimeout((Config.testDrive.seconds + 10) * 1000, function()
        if active[src] and active[src].token == token then finish(src, 'time') end
    end)

    return { ok = true, model = item.model, label = item.label, seconds = Config.testDrive.seconds, coords = Config.testDrive.coords, plate = Config.testDrive.plate, radius = Config.testDrive.radius, paint = Bridge.Paint() }
end

RegisterNetEvent('te_coinshop:testdriveStop', function(reason)
    finish(source, type(reason) == 'string' and reason or 'stop')
end)

AddEventHandler('playerDropped', function()
    local src = source
    local s = active[src]
    if not s then return end
    active[src] = nil
    usedBuckets[s.bucket] = nil
    removeVehicle(src, s)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(active) do finish(src, 'stop') end
end)
