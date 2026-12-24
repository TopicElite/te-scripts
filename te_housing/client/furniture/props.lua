-- Furnishing on the client: spawns the placed pieces of a house while the player is there and
-- clears them away again when they leave.
--
-- Outside this depends on the plot (client/agency/plot.lua reports 'inside', 'near' or nil),
-- inside on entering and leaving the house (client/house/house.lua). Only then does the data come
-- from the server, and only for that one area. The objects are local: no other client and not the
-- server know about them, every client spawns its own.
--
-- Spawning happens in small steps (Config.Props.perTick per tickMs), one model after the other,
-- and every model is released again right after spawning.

Props = {}

local OUTSIDE, INSIDE = 0, 1
local UNLOAD_AFTER = 4000

local cfg = Config.Props

-- "houseid:area" -> { houseId, area, items = { [id] = item }, token }
-- item = { id, model, x, y, z, rx, ry, rz, entity }
local scenes = {}

-- What still has to be spawned, in order of arrival: { scene, item }
local queue = {}
local working = false

-- Models that do not exist in this game, reported once and skipped from then on.
local broken = {}

local function sceneKey(houseId, area)
    return houseId .. ':' .. area
end

-- ------------------------------------------------------------------------ Lamps

-- model name -> kind of lamp from the catalogue ('floor', 'table', ...), built on first use.
local lampTypes

local function lampType(model)
    if not lampTypes then
        lampTypes = {}

        for _, category in ipairs(Config.Catalog or {}) do
            for _, entry in ipairs(category.items or {}) do
                if entry.light then lampTypes[entry.model] = entry.light end
            end
        end
    end

    return lampTypes[model]
end

-- All spawned lamps that should shine right now, and the nearest of them: only those are drawn.
local lamps = {}
local nearest = {}
local shining = false

--- Where the bulb sits: as high up the model as the kind of lamp says.
local function bulb(item, profile)
    local low, high = GetModelDimensions(joaat(item.model))
    local z = low.z + (high.z - low.z) * profile.at

    return GetOffsetFromEntityInWorldCoords(item.entity, (low.x + high.x) / 2, (low.y + high.y) / 2, z)
end

local function isNight()
    local hour = GetClockHours()

    return hour >= Config.Lights.nightFrom or hour < Config.Lights.nightTo
end

-- Two loops: one picks the nearest lamps twice a second, the other draws them every frame. Both
-- only run while there are lamps.
local function shine()
    if shining then return end
    shining = true

    local L = Config.Lights

    CreateThread(function()
        while next(lamps) do
            local here = GetEntityCoords(PlayerPedId())
            local night = isNight()
            local found = {}

            for item, lamp in pairs(lamps) do
                -- Outside only at night: during the day the light would not be visible anyway.
                if lamp.inside or night then
                    local dist = #(here - lamp.at)
                    if dist <= L.reach then found[#found + 1] = { lamp = lamp, dist = dist } end
                end
            end

            table.sort(found, function(a, b) return a.dist < b.dist end)

            local list = {}
            for i = 1, math.min(#found, L.max) do list[i] = found[i].lamp end

            nearest = list
            Wait(500)
        end

        nearest = {}
        shining = false
    end)

    CreateThread(function()
        local r, g, b = L.color[1], L.color[2], L.color[3]

        while shining do
            local list = nearest

            for i = 1, #list do
                local lamp = list[i]
                DrawLightWithRange(lamp.at.x, lamp.at.y, lamp.at.z, r, g, b, lamp.range, lamp.intensity)
            end

            Wait(#list > 0 and 0 or 250)
        end
    end)
end

--- Switches the light of a spawned lamp according to item.lit.
local function setLight(scene, item)
    local profile = Config.Lights.types[lampType(item.model) or '']

    if not profile or not item.lit or not item.entity then
        lamps[item] = nil
        return
    end

    lamps[item] = {
        at = bulb(item, profile), range = profile.range + 0.0, intensity = profile.intensity + 0.0,
        inside = scene.area == INSIDE,
    }

    shine()
end

-- -------------------------------------------------------------------------- Eye

-- Plants in the house carry a target eye: water while they live, replace when not. Lamps carry the
-- switch. What the lines show is read anew from item.stage or item.lit by the target script every
-- time the player looks at it.
local function addEye(scene, item)
    local houseId, id = scene.houseId, item.id

    if lampType(item.model) then
        local function switch(on)
            return function() return (item.lit == true) ~= on and HasHouseKey(GetHouseOwner(houseId)) end
        end

        local function toggle() TriggerServerEvent('te_housing:props:light', houseId, id) end

        item.eye = {
            { name = 'te_housing_lamp_on_' .. id, icon = 'fa-solid fa-lightbulb', label = Lang.props.light_on,
                distance = 2.5, canInteract = switch(true), onSelect = toggle },
            { name = 'te_housing_lamp_off_' .. id, icon = 'fa-regular fa-lightbulb', label = Lang.props.light_off,
                distance = 2.5, canInteract = switch(false), onSelect = toggle },
        }

        return exports.te_bridge:addTargetEntity(item.entity, item.eye)
    end

    local function stage(wanted)
        return function() return item.stage == wanted and HasHouseKey(GetHouseOwner(houseId)) end
    end

    item.eye = {
        { name = 'te_housing_plant_water_' .. id, icon = 'fa-solid fa-droplet', label = Lang.upkeep.marker_water,
            distance = 2.0, canInteract = stage('thirsty'), onSelect = function() WaterPlant(houseId, id) end },
        { name = 'te_housing_plant_wilted_' .. id, icon = 'fa-solid fa-droplet', label = Lang.upkeep.marker_wilted,
            distance = 2.0, canInteract = stage('wilted'), onSelect = function() WaterPlant(houseId, id) end },
        { name = 'te_housing_plant_dead_' .. id, icon = 'fa-solid fa-seedling', label = Lang.upkeep.marker_dead,
            distance = 2.0, canInteract = stage('dead'), onSelect = function() ReplacePlant(houseId, id) end },
    }

    exports.te_bridge:addTargetEntity(item.entity, item.eye)
end

local function remove(item)
    lamps[item] = nil

    if item.entity and DoesEntityExist(item.entity) then
        if item.eye then exports.te_bridge:removeTargetEntity(item.entity) end

        DeleteEntity(item.entity)
    end

    item.entity, item.eye = nil, nil
end

local function loadModel(hash)
    if HasModelLoaded(hash) then return true end

    RequestModel(hash)

    local deadline = GetGameTimer() + cfg.modelWaitMs

    while not HasModelLoaded(hash) do
        if GetGameTimer() > deadline then return false end
        Wait(20)
    end

    return true
end

local function build(scene, item)
    local hash = joaat(item.model)

    if broken[hash] then return end

    if not IsModelInCdimage(hash) or not loadModel(hash) then
        broken[hash] = true
        print(('[%s] prop model %s is not available, skipped'):format(RES, item.model))
        return
    end

    -- While waiting, the scene may have been cleared or the piece moved.
    if scenes[sceneKey(scene.houseId, scene.area)] ~= scene or scene.items[item.id] ~= item then
        SetModelAsNoLongerNeeded(hash)
        return
    end

    remove(item)

    local entity = CreateObjectNoOffset(hash, item.x, item.y, item.z, false, false, false)

    SetModelAsNoLongerNeeded(hash)

    if entity == 0 then return end

    SetEntityRotation(entity, item.rx, item.ry, item.rz, 2, true)
    FreezeEntityPosition(entity, true)
    SetEntityInvincible(entity, true)

    item.entity = entity

    if item.stage or lampType(item.model) then addEye(scene, item) end
    setLight(scene, item)
end

local function work()
    if working then return end
    working = true

    CreateThread(function()
        while #queue > 0 do
            for _ = 1, cfg.perTick do
                local job = table.remove(queue, 1)
                if not job then break end

                build(job[1], job[2])
            end

            Wait(cfg.tickMs)
        end

        working = false
    end)
end

local function enqueue(scene, item)
    queue[#queue + 1] = { scene, item }
    work()
end

local function read(row)
    return {
        id = row[1], model = row[2],
        x = row[3] + 0.0, y = row[4] + 0.0, z = row[5] + 0.0,
        rx = row[6] + 0.0, ry = row[7] + 0.0, rz = row[8] + 0.0,
        -- Only for plants in the house: 'fresh', 'thirsty', 'wilted' or 'dead'.
        stage = row[9] or nil,
        -- Only for lamps: is it lit?
        lit = row[10] == true,
    }
end

--- Fetches what stands in an area and spawns it. A second call for the same area does nothing.
local function open(houseId, area)
    local key = sceneKey(houseId, area)
    if scenes[key] then return end

    local scene = { houseId = houseId, area = area, items = {} }
    scenes[key] = scene

    local rows = TE.callback.await('props:watch', houseId, area)

    -- Closed again in the meantime, or the server refused.
    if scenes[key] ~= scene then return end

    if type(rows) ~= 'table' then
        scenes[key] = nil
        return
    end

    scene.ready = true

    for i = 1, #rows do
        local item = read(rows[i])

        -- What already arrived as a change during the request is newer.
        if not scene.items[item.id] then
            scene.items[item.id] = item
            enqueue(scene, item)
        end
    end
end

local function close(houseId, area)
    local key = sceneKey(houseId, area)
    local scene = scenes[key]
    if not scene then return end

    scenes[key] = nil

    for _, item in pairs(scene.items) do remove(item) end

    TriggerServerEvent('te_housing:props:unwatch', houseId, area)
end

--- The spawned object of a piece, or nil. For the build mode.
function Props.Entity(houseId, area, id)
    local scene = scenes[sceneKey(houseId, area)]
    local item = scene and scene.items[id]

    return item and item.entity or nil
end

--- All pieces of an open area: { [id] = item }, or nil.
function Props.Items(houseId, area)
    local scene = scenes[sceneKey(houseId, area)]

    return scene and scene.items or nil
end

-- ---------------------------------------------------------------------- Changes

RegisterNetEvent('te_housing:props:set', function(houseId, area, row)
    local scene = scenes[sceneKey(tostring(houseId), area)]
    if not scene or type(row) ~= 'table' then return end

    local item = read(row)
    local old = scene.items[item.id]

    -- Only moved: the same object to the new spot, without spawning it again.
    if old and old.model == item.model and old.entity and DoesEntityExist(old.entity) then
        old.x, old.y, old.z = item.x, item.y, item.z
        old.rx, old.ry, old.rz = item.rx, item.ry, item.rz
        old.stage, old.lit = item.stage, item.lit

        SetEntityCoordsNoOffset(old.entity, item.x, item.y, item.z, false, false, false)
        SetEntityRotation(old.entity, item.rx, item.ry, item.rz, 2, true)
        -- The bulb moves along, and the switch may have changed.
        setLight(scene, old)
        return
    end

    if old then remove(old) end

    scene.items[item.id] = item
    enqueue(scene, item)
end)

RegisterNetEvent('te_housing:props:gone', function(houseId, area, id)
    local scene = scenes[sceneKey(tostring(houseId), area)]
    local item = scene and scene.items[id]
    if not item then return end

    scene.items[id] = nil
    remove(item)
end)

-- ---------------------------------------------------------------------- Outside

-- houseId -> last reported state of the plot
local presence = {}

-- houseId -> time from which the scene is cleared. Whoever walks along the border should not
-- clear and respawn it with every step.
local leaving = {}

local watching = false

local function speed()
    local ped = PlayerPedId()
    local vehicle = GetVehiclePedIsIn(ped, false)

    return GetEntitySpeed(vehicle ~= 0 and vehicle or ped)
end

-- Only runs while a plot is nearby or one is waiting to be cleared.
local function watch()
    if watching then return end
    watching = true

    CreateThread(function()
        while next(presence) or next(leaving) do
            local now = GetGameTimer()

            for houseId, state in pairs(presence) do
                if not scenes[sceneKey(houseId, OUTSIDE)] and (state == 'inside' or speed() <= cfg.maxSpeed) then
                    CreateThread(function() open(houseId, OUTSIDE) end)
                end
            end

            for houseId, at in pairs(leaving) do
                if now >= at then
                    leaving[houseId] = nil
                    close(houseId, OUTSIDE)
                end
            end

            Wait(500)
        end

        watching = false
    end)
end

-- houseId -> true: houses at whose front door the player is standing right now. The cameras hang
-- there, even when the house has no plot.
local atDoor = {}

local function setPresence(houseId)
    local state = PlotPresence(houseId) or (atDoor[houseId] and 'near' or nil)

    presence[houseId] = state

    if state then
        leaving[houseId] = nil
    elseif scenes[sceneKey(houseId, OUTSIDE)] then
        -- Gone into the house instead of walking away: then right away, otherwise after a delay.
        leaving[houseId] = GetGameTimer() + (InsideHouse and 0 or UNLOAD_AFTER)
    end

    watch()
end

AddEventHandler('te_housing:plot:presence', function(houseId)
    setPresence(houseId)
end)

-- At which assigned houses is the player standing in front of the door? The search has two stages:
-- every five seconds the houses in a wide radius, and only for those, once a second, the distance
-- to the entrance. Whoever stands at no house computes almost nothing this way.
CreateThread(function()
    local reach = Config.Camera.radius + Config.Plot.margin
    local WIDE = 400.0

    -- { houseId, x, y, z } of the houses in the wide radius
    local around = {}
    local nextWide = 0

    while true do
        Wait(1000)

        local coords = not InsideHouse and GetEntityCoords(PlayerPedId()) or nil
        local now = GetGameTimer()

        if now >= nextWide then
            nextWide = now + 5000
            around = {}

            if coords then
                for houseId in pairs(OwnedHouses) do
                    local enter = AllHouses[houseId] and AllHouses[houseId].enter

                    if enter then
                        local dx, dy = coords.x - enter.x, coords.y - enter.y

                        if dx * dx + dy * dy <= WIDE * WIDE then
                            around[#around + 1] = { houseId, vec3(enter.x, enter.y, enter.z) }
                        end
                    end
                end
            end
        end

        local seen = {}

        for i = 1, #around do
            local houseId, enter = around[i][1], around[i][2]

            if coords and #(coords - enter) <= reach then
                seen[houseId] = true

                if not atDoor[houseId] then
                    atDoor[houseId] = true
                    setPresence(houseId)
                end
            end
        end

        for houseId in pairs(atDoor) do
            if not seen[houseId] then
                atDoor[houseId] = nil
                setPresence(houseId)
            end
        end

    end
end)

-- ----------------------------------------------------------------------- Inside

local insideOf = nil

--- Called by client/house/house.lua as soon as the player stands in the house.
function Props.EnterInside(houseId)
    if insideOf == houseId then return end
    if insideOf then close(insideOf, INSIDE) end

    insideOf = houseId
    CreateThread(function() open(houseId, INSIDE) end)
end

--- Called by client/house/house.lua on leaving, whatever the reason.
function Props.LeaveInside()
    if not insideOf then return end

    close(insideOf, INSIDE)
    insideOf = nil
end

-- ----------------------------------------------------------------------- Garage

local garageOf = nil

--- Called when te_garage has brought the player into a house garage.
function Props.EnterGarage(houseId, area)
    if garageOf and garageOf.houseId == houseId and garageOf.area == area then return end
    Props.LeaveGarage()

    garageOf = { houseId = houseId, area = area }
    CreateThread(function() open(houseId, area) end)
end

function Props.LeaveGarage()
    if not garageOf then return end

    close(garageOf.houseId, garageOf.area)
    garageOf = nil
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    for _, scene in pairs(scenes) do
        for _, item in pairs(scene.items) do remove(item) end
    end
end)
