-- Workbenches in the world (target points or visible objects, blips) and the timer of the running order on the HUD.
-- The list of workbenches comes from the server at start and again with every new catalog (te_crafting:benches).

local bridge = exports.te_bridge
local benches = {}
local blips = {}
local objects = {}      -- [benchId] = entity of a visible workbench
local POINT_PREFIX = 'bench:'
local HUD_ID = 'te_crafting_timer'

local function targetOptions(bench)
    return { {
        name = 'te_crafting_open',
        label = TE.locale('target.open', bench.label),
        icon = Config.targetIcon,
        distance = Config.range.open,
        onSelect = function() Ui.open(bench.id, bench.coords) end,
    } }
end

local function removeObject(id)
    local entity = objects[id]
    if not entity then return end
    pcall(function() bridge:removeTargetEntity(entity) end)
    TE.ground.release(entity)
    if DoesEntityExist(entity) then DeleteEntity(entity) end
    objects[id] = nil
end

local function clearWorld()
    pcall(function() bridge:removeTargetPoints(POINT_PREFIX) end)
    for id in pairs(objects) do removeObject(id) end
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    blips = {}
end

local function addBlip(bench)
    local style = Config.blip or {}
    local own = type(bench.blip) == 'table' and bench.blip or {}
    local blip = AddBlipForCoord(bench.coords.x, bench.coords.y, bench.coords.z)
    SetBlipSprite(blip, own.sprite or style.sprite or 566)
    SetBlipColour(blip, own.colour or style.colour or 5)
    SetBlipScale(blip, (own.scale or style.scale or 0.7) + 0.0)
    SetBlipAsShortRange(blip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(bench.label)
    EndTextCommandSetBlipName(blip)
    blips[#blips + 1] = blip
end

local function build(list)
    clearWorld()
    benches = {}
    for _, bench in ipairs(type(list) == 'table' and list or {}) do
        benches[#benches + 1] = bench
        if bench.blip then addBlip(bench) end
        if not bench.model then
            local c = bench.coords
            bridge:addTargetPoint(POINT_PREFIX .. bench.id, vector3(c.x, c.y, c.z), targetOptions(bench))
        end
    end
end

local function spawnObject(bench)
    local list = benches
    local model = TE.requestModel(bench.model)
    if not model or benches ~= list then return end   -- a new list came while the model loaded
    local c = bench.coords
    -- the origin of a prop may sit anywhere in it: its lowest point goes onto the floor
    local lowest = GetModelDimensions(model)
    local foot = TE.ground.find(c.x, c.y, c.z)
    local entity = CreateObjectNoOffset(model, c.x, c.y, foot - lowest.z, false, false, false)
    SetModelAsNoLongerNeeded(model)
    if not entity or entity == 0 then return end
    SetEntityHeading(entity, (bench.heading or 0.0) + 0.0)
    FreezeEntityPosition(entity, true)
    objects[bench.id] = entity
    TE.ground.stand(entity, { x = c.x, y = c.y, z = c.z, h = bench.heading, foot = foot, root = -lowest.z })
    bridge:addTargetEntity(entity, targetOptions(bench))
end

-- Visible workbenches: placed near the player, removed far away. The wait grows with the distance to the
-- nearest one, so a player far from every workbench costs one check every few seconds.
CreateThread(function()
    while true do
        local wait = 3000
        local pos = GetEntityCoords(PlayerPedId())
        local spawn, keep = Config.objectDistance or 60.0, (Config.objectDistance or 60.0) + 20.0
        for _, bench in ipairs(benches) do
            if bench.model then
                local c = bench.coords
                local distance = #(pos - vector3(c.x, c.y, c.z))
                if distance < spawn and not objects[bench.id] then
                    spawnObject(bench)
                elseif distance > keep and objects[bench.id] then
                    removeObject(bench.id)
                end
                if distance < keep * 2 then wait = 1000 end
            end
        end
        Wait(wait)
    end
end)

-- Ground markers: drawn every frame only while a workbench with a marker is within its view distance; otherwise
-- the loop sleeps a second.
CreateThread(function()
    while true do
        local near = {}
        local pos = GetEntityCoords(PlayerPedId())
        for _, bench in ipairs(benches) do
            local m = bench.marker
            if m then
                local c = bench.coords
                if #(pos - vector3(c.x, c.y, c.z)) <= m.distance then
                    if not bench.grounded then
                        -- kept only once a floor was found: a miss before the collision streamed in is retried
                        bench.groundZ, bench.grounded = TE.ground.find(c.x, c.y, c.z)
                    end
                    near[#near + 1] = bench
                end
            end
        end
        if #near == 0 then
            Wait(1000)
        else
            for _ = 1, 100 do
                for _, bench in ipairs(near) do
                    local m, c = bench.marker, bench.coords
                    DrawMarker(m.type, c.x, c.y, bench.groundZ + 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, m.size, m.size, 0.4,
                        m.colour[1], m.colour[2], m.colour[3], m.colour[4], false, false, 2, false, nil, nil, false)
                end
                Wait(0)
            end
        end
    end
end)

--- The workbenches in use, { { id, label, coords = { x, y, z }, heading, model? } }, for other resources. Read-only.
exports('Benches', function()
    local list = {}
    for i, bench in ipairs(benches) do
        local c = bench.coords
        list[i] = { id = bench.id, label = bench.label, coords = { x = c.x, y = c.y, z = c.z }, heading = bench.heading,
            model = bench.model }
    end
    return list
end)

RegisterNetEvent('te_crafting:benches', function(list)
    Ui.close()
    build(list)
end)

-- ---- timer on the HUD ----

local queue = { orders = {} }
local received = 0
local hudShown = false
local ticking = false

local function clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    local h, m, s = seconds // 3600, (seconds % 3600) // 60, seconds % 60
    if h > 0 then return ('%d:%02d:%02d'):format(h, m, s) end
    return ('%02d:%02d'):format(m, s)
end

local function runningOrder()
    for _, order in ipairs(queue.orders or {}) do
        if order.status == 'running' then return order end
    end
    return nil
end

local function hudText(order)
    if order.paused then return TE.locale('hud.paused', order.label) end
    local left = order.remaining - (GetGameTimer() - received) / 1000
    return TE.locale('hud.running', order.label, order.amount, clock(left))
end

local function updateHud()
    if not Config.hud then return end
    local order = runningOrder()
    if not order then
        if hudShown then pcall(function() bridge:removeHudModule(HUD_ID) end) end
        hudShown = false
        return
    end
    local text = hudText(order)
    local ok, known = pcall(function() return bridge:setHudModule(HUD_ID, { text = text }) end)
    if not hudShown or not ok or known == false then
        pcall(function() bridge:registerHudModule(HUD_ID, { label = TE.locale('hud.label'), kind = 'text', icon = 'wrench', text = text }) end)
    end
    hudShown = true
end

-- Counts down between two server updates, only while an order runs and is not paused.
local function tick()
    if ticking then return end
    ticking = true
    CreateThread(function()
        while true do
            local order = runningOrder()
            if not order or order.paused then break end
            updateHud()
            Wait(1000)
        end
        ticking = false
    end)
end

RegisterNetEvent('te_crafting:queue', function(state)
    queue = type(state) == 'table' and state or { orders = {} }
    received = GetGameTimer()
    updateHud()
    tick()
    Ui.queue(queue)
end)

RegisterNetEvent('te_crafting:adminLine', function(line)
    print(line)
    TE.notify(line, 'info')
end)

AddEventHandler('te_bridge:playerLoaded', function()
    local state = TE.callback.await('queue')
    if state then TriggerEvent('te_crafting:queue', state) end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    clearWorld()
end)

CreateThread(function()
    if not TE.waitForBridge() then return end
    build(TE.callback.await('benches'))
    if TE.isLoaded() then
        local state = TE.callback.await('queue')
        if state then TriggerEvent('te_crafting:queue', state) end
    end
end)
