-- Points in the world: the drawn marker, the interaction through te_bridge (area target), blips
-- and peds. Everything returns a handle with :Remove().

World = {}

-- All drawn markers. The search runs in two stages so that a server with a few hundred houses costs nothing for a
-- player who is not standing at any of them: every few seconds the markers in the wide radius (around), and only
-- from those twice a second the ones in sight (near). Only near is drawn.
local markers = {}
local around = {}
local near = {}
local nextId = 0
local drawing = false

-- Set as soon as a marker is added or disappears: then the wide radius is determined again right away and not
-- only on the next tick.
local changed = true

local WIDE = 300.0       -- metres around the player for the wide search
local WIDE_EVERY = 4000  -- how often it runs (ms)

-- How the target eye finds a point: an invisible object right at the arrow (target scripts only see where the
-- view hits a surface). It only exists for points in sight (near) and does not block the own player.
local TARGET_MODEL = joaat('prop_cs_cardbox_01')

-- Markers with a standing target object, so that they disappear as soon as the point gets out of sight.
local targeted = {}

-- In build mode no target objects stand: its line of sight would otherwise hit them while placing.
local targetsPaused = false

local function despawnTarget(marker)
    targeted[marker] = nil

    local obj = marker.entity
    marker.entity = nil

    if obj and DoesEntityExist(obj) then
        exports.te_bridge:removeTargetEntity(obj)
        DeleteEntity(obj)
    end
end

local function spawnTarget(marker)
    if marker.entity or marker.spawning or targetsPaused then return end
    marker.spawning = true

    -- A thread of its own: TE.requestModel waits, the search loop should not.
    CreateThread(function()
        -- pcall: TE.requestModel throws when the model does not load
        local ok, loaded = pcall(TE.requestModel, TARGET_MODEL, 5000)
        marker.spawning = nil

        if not ok or not loaded then return end
        if marker.removed or marker.entity or targetsPaused then return end

        -- Middle of the object on the point, the origin of the model is at the bottom.
        local min, max = GetModelDimensions(TARGET_MODEL)
        local c = marker.coords
        local obj = CreateObjectNoOffset(TARGET_MODEL, c.x, c.y,
            c.z + marker.zOffset - (min.z + max.z) / 2, false, false, false)

        SetModelAsNoLongerNeeded(TARGET_MODEL)
        SetEntityAlpha(obj, 0, false)
        FreezeEntityPosition(obj, true)
        SetEntityInvincible(obj, true)
        -- Without collision the view does not hit the object.
        SetEntityCollision(obj, true, true)

        marker.entity = obj
        targeted[marker] = true
        exports.te_bridge:addTargetEntity(obj, marker.options)
    end)
end

--- Removes the target objects (true) or lets them appear again (false).
function World.PauseTargets(paused)
    targetsPaused = paused == true
    if not targetsPaused then return end

    for marker in pairs(targeted) do
        despawnTarget(marker)
    end
end

local function startDrawing()
    if drawing then return end
    drawing = true

    CreateThread(function()
        local nextWide = 0

        while next(markers) do
            local here = GetEntityCoords(PlayerPedId())
            local now = GetGameTimer()

            if changed or now >= nextWide then
                changed = false
                nextWide = now + WIDE_EVERY

                local wide = {}

                for _, marker in pairs(markers) do
                    if #(here - marker.coords) <= marker.distance + WIDE then
                        wide[#wide + 1] = marker
                    end
                end

                around = wide
            end

            local found = {}
            local inSight = {}

            for i = 1, #around do
                local marker = around[i]

                if #(here - marker.coords) <= marker.distance then
                    found[#found + 1] = marker
                    inSight[marker] = true

                    if marker.options then spawnTarget(marker) end
                end
            end

            near = found

            for marker in pairs(targeted) do
                if not inSight[marker] then despawnTarget(marker) end
            end

            -- With nothing far and wide, one look per second is enough.
            Wait(#around > 0 and 500 or 1000)
        end

        around, near = {}, {}
        drawing = false
    end)

    CreateThread(function()
        while drawing do
            if #near == 0 then
                Wait(250)
            else
                local ped = PlayerPedId()
                local vehicle = GetVehiclePedIsIn(ped, false)

                for i = 1, #near do
                    local m = near[i]

                    -- Walking through works: collision with the own player is switched off every frame. The view
                    -- of the target script still hits the object.
                    if m.entity then
                        SetEntityNoCollisionEntity(m.entity, ped, true)
                        SetEntityNoCollisionEntity(ped, m.entity, true)
                        if vehicle ~= 0 then SetEntityNoCollisionEntity(vehicle, m.entity, true) end
                    end

                    DrawMarker(m.type, m.coords.x, m.coords.y, m.coords.z + m.zOffset, 0.0, 0.0, 0.0,
                        0.0, 0.0, 0.0, m.size, m.size, m.height, m.r, m.g, m.b, m.a,
                        m.bob, false, 2, m.rotate, nil, nil, false)
                end

                Wait(0)
            end
        end
    end)
end

--- A point where the player triggers something.
---
---   coords     vec3
---   label      text of the option in the target eye
---   icon       Font Awesome class, optional
---   onSelect   function; without it the point is only drawn
---   more       further options at the same spot, { { label, icon, onSelect, canInteract } }, after the first one
---   zone       true: sphere zone instead of a target object (for points aimed at from the car)
---   radius     radius of that sphere zone. The target script hits it through the spot the player looks at, not
---              through where they stand
---   reach      how far away from that spot the player may stand
---   distance   sight distance of the drawn marker
---   type, size, height, color { r, g, b, a }, zOffset, bob, rotate
function World.Marker(spec)
    nextId = nextId + 1
    local id = nextId

    local color = spec.color or {}

    markers[id] = {
        coords   = vec3(spec.coords.x, spec.coords.y, spec.coords.z),
        distance = spec.distance or 10.0,
        type     = spec.type or 20,
        size     = (spec.size or 0.4) + 0.0,
        height   = (spec.height or 0.4) + 0.0,
        zOffset  = (spec.zOffset or 0.0) + 0.0,
        r = color.r or 255, g = color.g or 255, b = color.b or 255, a = color.a or 200,
        bob      = spec.bob == true,
        rotate   = spec.rotate == true,
    }

    local zone

    if spec.onSelect then
        -- With a menu, a window or a camera picture open nothing here can be used, so nothing is offered either.
        local function free() return not IsMenuOpen and not IsUIOpen end

        local options = { {
            name     = ('te_housing:%d'):format(id),
            canInteract = free,
            label    = spec.label or Lang.common.interact,
            icon     = spec.icon or 'fa-solid fa-house',
            distance = spec.reach or 2.5,
            -- one tick later: the target script gives up its focus with the click, and the handlers first check
            -- whether a UI is still open
            onSelect = function() SetTimeout(0, spec.onSelect) end,
            -- the main thing here leads the list, also before options of other resources at the same spot
            first    = spec.more ~= nil,
        } }
        for i, o in ipairs(spec.more or {}) do
            options[#options + 1] = { name = ('te_housing:%d:%d'):format(id, i), label = o.label, icon = o.icon,
                distance = options[1].distance, canInteract = function() return free() and (not o.canInteract or o.canInteract()) end,
                onSelect = function() SetTimeout(0, o.onSelect) end }
        end

        if spec.zone then
            -- the garage is aimed at from the car: a point with a larger reach
            zone = ('zone:%d'):format(id)
            for _, option in ipairs(options) do option.distance = math.max(option.distance or 2.5, spec.radius or 1.5) end
            exports.te_bridge:addTargetPoint(zone, markers[id].coords, options)
        else
            markers[id].options = options
        end
    end

    changed = true
    startDrawing()

    return {
        Remove = function()
            local marker = markers[id]
            markers[id] = nil
            changed = true

            if marker then
                marker.removed = true
                despawnTarget(marker)
            end

            if zone then
                exports.te_bridge:removeTargetPoint(zone)
                zone = nil
            end
        end,
    }
end

--- Blip on the map. With radius a circle is created instead of a symbol.
---
---   coords, sprite, color, scale, shortRange, label
---   radius, alpha
function World.Blip(spec)
    local blip

    if spec.radius then
        blip = AddBlipForRadius(spec.coords.x, spec.coords.y, spec.coords.z, spec.radius + 0.0)
        SetBlipColour(blip, spec.color or 1)
        SetBlipAlpha(blip, spec.alpha or 128)
    else
        blip = AddBlipForCoord(spec.coords.x, spec.coords.y, spec.coords.z)
        SetBlipSprite(blip, spec.sprite or 1)
        SetBlipColour(blip, spec.color or 0)
        SetBlipScale(blip, (spec.scale or 0.8) + 0.0)
        SetBlipAsShortRange(blip, spec.shortRange ~= false)
        SetBlipDisplay(blip, 4)

        if spec.label then
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(spec.label)
            EndTextCommandSetBlipName(blip)
        end
    end

    return {
        blip = blip,
        Remove = function()
            if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
            blip = nil
        end,
    }
end

-- What still stands when the resource stops.
local peds = {}

--- A standing NPC. Yields until the model is loaded; nil when it does not load.
---
---   model, coords vec4, scenario
function World.Ped(spec)
    local model = type(spec.model) == 'string' and joaat(spec.model) or spec.model
    if not IsModelInCdimage(model) or not IsModelValid(model) then return nil end

    RequestModel(model)

    local waited = 0
    while not HasModelLoaded(model) and waited < 5000 do
        Wait(10)
        waited = waited + 10
    end

    if not HasModelLoaded(model) then return nil end

    local c = spec.coords
    local ped = CreatePed(4, model, c.x, c.y, c.z - 1.0, (c.w or 0.0) + 0.0, false, true)

    SetModelAsNoLongerNeeded(model)
    SetEntityAsMissionEntity(ped, true, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)

    if spec.scenario then
        TaskStartScenarioInPlace(ped, spec.scenario, 0, true)
    end

    peds[ped] = true

    return {
        ped = ped,
        Remove = function()
            peds[ped] = nil
            if DoesEntityExist(ped) then DeleteEntity(ped) end
        end,
    }
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for ped in pairs(peds) do
        if DoesEntityExist(ped) then DeleteEntity(ped) end
    end

    for marker in pairs(targeted) do
        despawnTarget(marker)
    end
end)
