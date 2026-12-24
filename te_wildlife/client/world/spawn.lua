-- Find spots for new animals. The server asks a player near the area; that player
-- searches around themselves, where the ground is loaded on their side.
--
-- A spot is fine when it lies in the area and in no closed area, has ground and navmesh,
-- is not in water, not in a building and not on the road, far enough
-- from all players and not right in the own field of view.

local SAFE_FLAGS = 2 | 4 | 8     -- not remote, not in buildings, not in water
local TRIES_PER_SPOT = 14
local SPACING = 15.0             -- distance between two new animals
local MIN_FLATNESS = 0.85        -- ground normal upwards, 0.85 = about a 32 degree slope

local function playerSpots()
    local list = {}
    for _, player in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(player)
        if ped ~= 0 then list[#list + 1] = GetEntityCoords(ped) end
    end
    return list
end

local function farFromAll(x, y, spots, minimum)
    for _, coords in ipairs(spots) do
        local dx, dy = coords.x - x, coords.y - y
        if dx * dx + dy * dy < minimum * minimum then return false end
    end
    return true
end

local function inWater(x, y, z)
    local hasWater, height = GetWaterHeight(x, y, z + 2.0)
    return hasWater and height > z - 0.5
end

--- A spot around origin, or nil and the reason it failed.
local function try(zone, origin, spots, taken)
    local minimum = Config.Spawning.minPlayerDistance
    local reach = Config.Spawning.searchRadius

    -- Only drawn in the section where the search circle and the area overlap.
    -- A point all around the player was almost always outside at the edge of an area
    -- (42 of 42 tries outside in one test).
    local b = zone.bounds
    local minX, maxX = math.max(b.minX, origin.x - reach), math.min(b.maxX, origin.x + reach)
    local minY, maxY = math.max(b.minY, origin.y - reach), math.min(b.maxY, origin.y + reach)
    if minX >= maxX or minY >= maxY then return nil, 'outside' end

    local x = minX + math.random() * (maxX - minX)
    local y = minY + math.random() * (maxY - minY)

    local distance = #(vec2(x, y) - origin.xy)
    if distance > reach or distance < minimum then return nil, 'range' end
    if not Geo.Inside(zone.points, x, y) then return nil, 'outside' end
    if InNoGo(x, y) then return nil, 'nogo' end
    if not farFromAll(x, y, spots, minimum) then return nil, 'players' end

    local found, groundZ = GetGroundZFor_3dCoord(x, y, origin.z + 150.0, false)
    if not found then return nil, 'ground' end

    -- GetSafeCoordForPed finds nothing in large parts of the wilderness (in one
    -- area on every try). Then the ground itself counts, as long as it is flat enough
    -- for an animal to stand on it.
    local safe, point = GetSafeCoordForPed(x, y, groundZ + 1.0, true, SAFE_FLAGS)
    if not safe then
        local hit, z, normal = GetGroundZAndNormalFor_3dCoord(x, y, origin.z + 150.0)
        if not hit then return nil, 'ground' end
        if normal.z < MIN_FLATNESS then return nil, 'slope' end
        point = vec3(x, y, z)
    end

    -- The safe point must not wander far, otherwise it ends up at the edge of a town again.
    if #(vec2(point.x, point.y) - vec2(x, y)) > 25.0 then return nil, 'drift' end
    if not Geo.Inside(zone.points, point.x, point.y) or InNoGo(point.x, point.y) then return nil, 'outside' end
    if not farFromAll(point.x, point.y, spots, minimum) then return nil, 'players' end
    if not farFromAll(point.x, point.y, taken, SPACING) then return nil, 'spacing' end

    if inWater(point.x, point.y, point.z) then return nil, 'water' end
    if IsPointOnRoad(point.x, point.y, point.z, 0) then return nil, 'road' end
    if GetInteriorAtCoords(point.x, point.y, point.z) ~= 0 then return nil, 'interior' end
    if IsSphereVisible(point.x, point.y, point.z + 0.5, 1.5) and #(point - origin) < 120.0 then return nil, 'visible' end

    return { x = point.x, y = point.y, z = point.z, h = math.random(0, 359) + 0.0 }
end

RegisterNetEvent('te_wildlife:spawn:find', function(requestId, zoneId, count)
    local zone = ZoneById[zoneId]
    local result = {}

    if zone then
        local origin = GetEntityCoords(PlayerPedId())
        local spots = playerSpots()
        local taken = {}
        local tries = 0
        local misses = {}

        while #result < count and tries < count * TRIES_PER_SPOT do
            tries = tries + 1

            local spot, miss = try(zone, origin, spots, taken)
            if spot then
                result[#result + 1] = spot
                taken[#taken + 1] = vec3(spot.x, spot.y, spot.z)
            else
                misses[miss] = (misses[miss] or 0) + 1
            end

            if tries % 4 == 0 then Wait(0) end
        end

        -- Without a hit the server gets the reasons, so it can write them into the console.
        if #result == 0 then result.misses = misses end
    end

    TriggerServerEvent('te_wildlife:spawn:found', requestId, result)
end)
