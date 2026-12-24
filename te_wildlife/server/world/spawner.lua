-- Keeps the areas populated while players are near.
--
-- The server knows no ground. So a player nearby (the "seeker") searches the spot for a new
-- animal: the ground is loaded on their side, they find walkable spots
-- away from roads, water and buildings. The server checks the answer and creates
-- the animals itself.

Spawner = {}

local TAG = 'te_wildlife:spawner'
local REQUEST_MS = 10000      -- how long a search waits for its answer
local RETURN_EVERY = 10       -- seconds between two return orders per animal

local nextRequest = 0
local pending = {}        -- id -> { host, zone, species = { ... }, expires }
local lastNear = {}       -- area -> os.time() of the last player in range
local lastMissLog = {}    -- area -> os.time() of the last "no spot found" message
local MISS_LOG_EVERY = 60
local missUntil = {}
local MISS_COOLDOWN = 15
local SEARCH_MARGIN = 30.0

local function players()
    local out = {}

    for _, src in ipairs(GetPlayers()) do
        src = tonumber(src)
        local ped = GetPlayerPed(src)
        if ped and ped ~= 0 then
            out[#out + 1] = { src = src, coords = GetEntityCoords(ped) }
        end
    end

    return out
end

local function pendingFor(zoneId)
    local count, now = {}, GetGameTimer()

    for id, request in pairs(pending) do
        if request.expires < now then
            pending[id] = nil
        elseif request.zone == zoneId then
            for _, speciesId in ipairs(request.species) do
                count[speciesId] = (count[speciesId] or 0) + 1
            end
        end
    end

    return count
end

--- Which species are missing in an area, at most Config.Spawning.batch pieces.
local function missing(zone)
    local waiting = pendingFor(zone.id)
    local list = {}

    for speciesId, wanted in pairs(zone.animals) do
        local species = Config.Animals[speciesId]

        if species and species.enabled then
            local open = wanted
                - Animals.CountAlive(zone.id, speciesId)
                - Animals.Blocked(zone.id, speciesId)
                - (waiting[speciesId] or 0)

            for _ = 1, open do list[#list + 1] = speciesId end
        end
    end

    -- Shuffled, so with a small batch not always the same species comes first.
    for i = #list, 2, -1 do
        local j = math.random(i)
        list[i], list[j] = list[j], list[i]
    end

    while #list > Config.Spawning.batch do table.remove(list) end
    return list
end

local function requestSpawn(zone, host, species)
    nextRequest = nextRequest + 1
    pending[nextRequest] = {
        host    = host,
        zone    = zone.id,
        species = species,
        expires = GetGameTimer() + REQUEST_MS,
    }

    TriggerClientEvent('te_wildlife:spawn:find', host, nextRequest, zone.id, #species)
end

local function farFromPlayers(coords, list, minimum)
    for _, player in ipairs(list) do
        if #(player.coords.xy - coords.xy) < minimum then return false end
    end

    return true
end

local function create(zone, speciesId, spot)
    local species = Config.Animals[speciesId]
    local model = species.hashes[math.random(#species.hashes)]

    local ped = CreatePed(28, model, spot.x, spot.y, spot.z, spot.h or math.random(0, 359) + 0.0, true, true)

    local tries = 0
    while not DoesEntityExist(ped) and tries < 50 do
        Wait(10)
        tries = tries + 1
    end

    if not DoesEntityExist(ped) then
        Log.Debug(TAG, '%s in %s did not come up, model %s may not be streamed', speciesId, zone.id, species.models[1])
        return
    end

    -- Keep it, even if no player is near for a moment: the spawner clears up.
    SetEntityOrphanMode(ped, 2)

    Animals.Register(ped, speciesId, zone.id, { x = spot.x, y = spot.y, z = spot.z })
    Log.Debug(TAG, 'spawned %s in %s at %.1f %.1f %.1f', speciesId, zone.id, spot.x, spot.y, spot.z)
end

RegisterNetEvent('te_wildlife:spawn:found', function(requestId, spots)
    local src = source
    local request = pending[requestId]
    if not request or request.host ~= src then return end
    pending[requestId] = nil

    local zone = ZoneById[request.zone]
    if not zone or type(spots) ~= 'table' then return end

    -- Search without a hit: reasons into the console, at most once a minute per area.
    if type(spots.misses) == 'table' and #spots == 0 then
        local now = os.time()
        missUntil[zone.id] = now + MISS_COOLDOWN
        if now - (lastMissLog[zone.id] or 0) >= MISS_LOG_EVERY then
            lastMissLog[zone.id] = now

            local parts = {}
            for reason, count in pairs(spots.misses) do
                parts[#parts + 1] = ('%s %d'):format(tostring(reason), tonumber(count) or 0)
            end
            table.sort(parts)

            Log.Debug(TAG, 'no spot found in %s by player %d (%s)', zone.id, src, table.concat(parts, ', '))
        end
        return
    end

    local hostPed = GetPlayerPed(src)
    if not hostPed or hostPed == 0 then return end
    local hostCoords = GetEntityCoords(hostPed)
    local everyone = players()
    local minimum = Config.Spawning.minPlayerDistance * 0.75

    local used = 0
    for _, spot in ipairs(spots) do
        if used >= #request.species then break end

        local x, y, z = tonumber(spot.x), tonumber(spot.y), tonumber(spot.z)

        -- the ground is only known to the client: a height far from the seeker cannot be it (NaN fails here too)
        if x and y and z and math.abs(z - hostCoords.z) <= 200.0 then
            local coords = vec3(x, y, z)

            if Geo.Inside(zone.points, x, y)
                and not InNoGo(x, y)
                and #(hostCoords.xy - coords.xy) <= Config.Spawning.searchRadius + 30.0
                and farFromPlayers(coords, everyone, minimum)
            then
                used = used + 1
                create(zone, request.species[used], { x = x, y = y, z = z, h = tonumber(spot.h) })
            end
        end
    end
end)

--- Bring living animals that left their area back, or remove them.
local function watchStrays(record, everyone, now)
    local zone = ZoneById[record.zone]
    local coords = GetEntityCoords(record.entity)

    if zone and Geo.Inside(zone.points, coords.x, coords.y) and not InNoGo(coords.x, coords.y) then
        record.outsideSince = nil
        return
    end

    record.outsideSince = record.outsideSince or now

    if now - record.outsideSince > Config.Spawning.straySeconds and farFromPlayers(coords, everyone, 100.0) then
        Animals.Remove(record, 'strayed', true)
        return
    end

    if zone and now - (record.lastReturn or 0) >= RETURN_EVERY then
        record.lastReturn = now

        local owner = NetworkGetEntityOwner(record.entity)
        if owner and owner > 0 then
            TriggerClientEvent('te_wildlife:animal:return', owner, record.netId, zone.center.x, zone.center.y)
        end
    end
end

local function tick()
    local now = os.time()
    local everyone = players()

    -- Animals: detect death, let carcasses expire, catch strays. Over a copy,
    -- because Deaths.Handle may wait for the database and new animals arrive meanwhile.
    local snapshot = {}
    for entity, record in pairs(Animals.All()) do snapshot[entity] = record end

    for entity, record in pairs(snapshot) do
        if not DoesEntityExist(entity) then
            Animals.Forget(entity)
        elseif record.alive then
            if Deaths.IsDead(record) then
                record.deadSeenAt = record.deadSeenAt or now
                if now - record.deadSeenAt >= 3 then Deaths.Handle(record) end
            else
                watchStrays(record, everyone, now)
            end
        elseif now >= record.expires and not (record.lock and record.lock.expires > GetGameTimer()) then
            Animals.Remove(record, 'expired', false)
        end
    end

    -- Areas: populate or put to sleep.
    for _, zone in ipairs(Zones) do
        local host, hostDistance

        for _, player in ipairs(everyone) do
            local distance = Geo.Distance(zone.points, player.coords.x, player.coords.y)
            if distance <= Config.Spawning.activationRange and (not hostDistance or distance < hostDistance) then
                host, hostDistance = player.src, distance
            end
        end

        if host then
            lastNear[zone.id] = now

            if hostDistance <= Config.Spawning.searchRadius - SEARCH_MARGIN and now >= (missUntil[zone.id] or 0) then
                local list = missing(zone)
                if #list > 0 then requestSpawn(zone, host, list) end
            end
        elseif lastNear[zone.id] and now - lastNear[zone.id] > Config.Spawning.despawnAfter then
            lastNear[zone.id] = nil

            for _, record in pairs(Animals.All()) do
                if record.alive and record.zone == zone.id then
                    Animals.Remove(record, 'idle', false)
                end
            end
        end
    end
end

--- State per area for the status command.
function Spawner.Status()
    local out = {}

    for _, zone in ipairs(Zones) do
        local alive, dead = 0, 0
        for _, record in pairs(Animals.All()) do
            if record.zone == zone.id then
                if record.alive then alive = alive + 1 else dead = dead + 1 end
            end
        end

        local wanted = 0
        for speciesId, count in pairs(zone.animals) do
            if Config.Animals[speciesId] and Config.Animals[speciesId].enabled then wanted = wanted + count end
        end

        out[#out + 1] = {
            id = zone.id, label = zone.label, alive = alive, dead = dead, wanted = wanted,
            active = lastNear[zone.id] ~= nil,
        }
    end

    return out
end

CreateThread(function()
    -- Name species whose model is switched off once, so it does not get lost.
    for id, species in pairs(Config.Animals) do
        if not species.enabled then Log.Debug(TAG, 'species %s is disabled and will not spawn', id) end
    end

    while true do
        local ok, err = pcall(tick)
        if not ok then Log.Error(TAG, 'tick failed: %s', tostring(err)) end

        Wait(Config.Spawning.tick * 1000)
    end
end)
