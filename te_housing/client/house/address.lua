local BATCH = 25
local NODE_RANGE = 150.0
local NODE_WAIT = 1500

local function streetAt(x, y, z)
    local street, cross = GetStreetNameAtCoord(x, y, z)
    local name = street ~= 0 and GetStreetNameFromHashKey(street) or ''
    local crossing = cross ~= 0 and GetStreetNameFromHashKey(cross) or ''
    return name, crossing
end

local function loadNodes(x, y)
    if not RequestPathNodesInAreaThisFrame or not AreNodesLoadedForArea then return end

    local x1, y1, x2, y2 = x - NODE_RANGE, y - NODE_RANGE, x + NODE_RANGE, y + NODE_RANGE
    local stop = GetGameTimer() + NODE_WAIT

    while GetGameTimer() < stop do
        RequestPathNodesInAreaThisFrame(x1, y1, x2, y2)
        if AreNodesLoadedForArea(x1, y1, x2, y2) then return end
        Wait(0)
    end
end

local function resolve(point)
    local street, cross = streetAt(point.x, point.y, point.z)
    if street ~= '' then return street, cross end

    loadNodes(point.x, point.y)
    return streetAt(point.x, point.y, point.z)
end

RegisterNetEvent('te_housing:address:resolve', function(token, list)
    if type(list) ~= 'table' then return end

    CreateThread(function()
        local results = {}

        for i, point in ipairs(list) do
            if i > BATCH then break end

            local x, y, z = tonumber(point.x), tonumber(point.y), tonumber(point.z)
            if type(point.id) == 'string' and x and y and z then
                local street, cross = resolve({ x = x + 0.0, y = y + 0.0, z = z + 0.0 })
                if street ~= '' then results[point.id] = { street, cross } end
            end

            Wait(0)
        end

        TriggerServerEvent('te_housing:address:resolved', token, results)
    end)
end)
