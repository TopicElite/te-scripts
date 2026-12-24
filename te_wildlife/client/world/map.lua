-- Hunting areas on the map, and for staff the borders of the areas in the game.

local function zoneBlips()
    local cfg = Config.ZoneBlip

    -- Own category: in the map legend the areas stand under one entry that folds
    -- open. The heading must be registered before the first SetBlipCategory.
    if cfg.category then AddTextEntry('BLIP_CAT_' .. cfg.category, cfg.categoryLabel or 'Jagdgebiete') end

    for _, zone in ipairs(Zones) do
        if zone.blip then
            if (cfg.alpha or 0) > 0 then
                local area = AddBlipForRadius(zone.center.x, zone.center.y, 0.0, zone.reach * 0.8)
                SetBlipColour(area, cfg.colour)
                SetBlipAlpha(area, cfg.alpha)
                SetBlipAsShortRange(area, true)
            end

            local blip = AddBlipForCoord(zone.center.x, zone.center.y, 0.0)
            SetBlipSprite(blip, cfg.sprite)
            SetBlipColour(blip, cfg.colour)
            SetBlipScale(blip, cfg.scale)
            SetBlipAsShortRange(blip, true)
            if cfg.category then SetBlipCategory(blip, cfg.category) end
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(cfg.category and zone.label or ('Jagdgebiet: %s'):format(zone.label))
            EndTextCommandSetBlipName(blip)
        end
    end
end

CreateThread(zoneBlips)

-- /wildlifezones: draw the borders as walls. Green = hunting area, red = closed area.

local drawing = false

local function wall(a, b, z, r, g, bl)
    local top, bottom = z + 25.0, z - 5.0
    DrawPoly(a.x, a.y, bottom, b.x, b.y, bottom, b.x, b.y, top, r, g, bl, 60)
    DrawPoly(b.x, b.y, top, a.x, a.y, top, a.x, a.y, bottom, r, g, bl, 60)
    DrawPoly(b.x, b.y, bottom, a.x, a.y, bottom, a.x, a.y, top, r, g, bl, 60)
    DrawPoly(a.x, a.y, top, b.x, b.y, top, b.x, b.y, bottom, r, g, bl, 60)
    DrawLine(a.x, a.y, top, b.x, b.y, top, r, g, bl, 255)
end

local function outline(points, origin, r, g, b)
    local j = #points
    for i = 1, #points do
        local a, c = points[j], points[i]
        if #(vec2(a.x, a.y) - origin.xy) < 900.0 or #(vec2(c.x, c.y) - origin.xy) < 900.0 then
            wall(a, c, origin.z, r, g, b)
        end
        j = i
    end
end

-- The same borders as a dotted line on the big map, with name and species in the
-- middle of every hunting area. That way you find the areas of a species while testing.
local MAP_SPACING = 120.0
local mapBlips = {}

local function dot(x, y, colour)
    local blip = AddBlipForCoord(x, y, 0.0)
    SetBlipSprite(blip, 1)
    SetBlipScale(blip, 0.35)
    SetBlipColour(blip, colour)
    SetBlipDisplay(blip, 3)
    SetBlipHiddenOnLegend(blip, true)
    mapBlips[#mapBlips + 1] = blip
end

local function mapOutline(points, colour)
    local j = #points
    for i = 1, #points do
        local a, c = points[j], points[i]
        local length = #(vec2(c.x, c.y) - vec2(a.x, a.y))
        local steps = math.max(1, math.floor(length / MAP_SPACING))

        for step = 0, steps - 1 do
            local t = step / steps
            dot(a.x + (c.x - a.x) * t, a.y + (c.y - a.y) * t, colour)
        end
        j = i
    end
end

local function speciesOf(zone)
    local names = {}
    for speciesId in pairs(zone.animals) do
        local species = Config.Animals[speciesId]
        if species and species.enabled then names[#names + 1] = species.label end
    end
    table.sort(names)
    return table.concat(names, ', ')
end

local function showOnMap(on)
    for _, blip in ipairs(mapBlips) do RemoveBlip(blip) end
    mapBlips = {}

    if not on then return end

    for _, zone in ipairs(Zones) do
        mapOutline(zone.points, 2)

        local blip = AddBlipForCoord(zone.center.x, zone.center.y, 0.0)
        SetBlipSprite(blip, 141)
        SetBlipColour(blip, 2)
        SetBlipScale(blip, 0.9)
        SetBlipDisplay(blip, 3)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(('%s (%s)'):format(zone.label, speciesOf(zone)))
        EndTextCommandSetBlipName(blip)
        mapBlips[#mapBlips + 1] = blip
    end

    for _, zone in ipairs(NoGo) do mapOutline(zone.points, 1) end
end

-- Every animal as a dot on the map while /wildlifezones is on. The server sends the
-- positions, because the own client only knows animals nearby.
local ANIMAL_COLOUR = { deer = 5, boar = 47, coyote = 21, mountain_lion = 1, fox = 17 }
local DEAD_COLOUR = 40
local animalBlips = {}

local function clearAnimals()
    for _, blip in pairs(animalBlips) do RemoveBlip(blip) end
    animalBlips = {}
end

RegisterNetEvent('te_wildlife:debug:animals', function(list)
    if not drawing or type(list) ~= 'table' then return end

    local seen = {}
    for _, animal in ipairs(list) do
        local species = Config.Animals[animal.s]
        local key = ('%s:%s'):format(animal.id, animal.alive and 1 or 0)
        seen[key] = true

        local blip = animalBlips[key]
        if blip then
            SetBlipCoords(blip, animal.x, animal.y, 0.0)
        elseif species then
            blip = AddBlipForCoord(animal.x, animal.y, 0.0)
            SetBlipSprite(blip, animal.alive and 141 or 274)
            SetBlipScale(blip, 0.7)
            SetBlipColour(blip, animal.alive and (ANIMAL_COLOUR[animal.s] or 0) or DEAD_COLOUR)
            SetBlipDisplay(blip, 2)
            SetBlipAsShortRange(blip, false)
            BeginTextCommandSetBlipName('STRING')
            AddTextComponentSubstringPlayerName(animal.alive and species.label or TE.locale('debug_killed', species.label))
            EndTextCommandSetBlipName(blip)
            animalBlips[key] = blip
        end
    end

    for key, blip in pairs(animalBlips) do
        if not seen[key] then
            RemoveBlip(blip)
            animalBlips[key] = nil
        end
    end
end)

RegisterNetEvent('te_wildlife:debug:zones', function(on)
    drawing = on == true
    WildlifeDebug = drawing
    showOnMap(drawing)
    if not drawing then clearAnimals() end
    Notify(TE.locale(drawing and 'debug_map_on' or 'debug_map_off'), 'info', 'Wildlife')

    if not drawing then return end

    CreateThread(function()
        while drawing do
            local origin = GetEntityCoords(PlayerPedId())
            for _, zone in ipairs(Zones) do outline(zone.points, origin, 86, 181, 48) end
            for _, zone in ipairs(NoGo) do outline(zone.points, origin, 204, 83, 62) end
            Wait(0)
        end
    end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    showOnMap(false)
    clearAnimals()
end)

-- /wildlifepoint: the own position in the format of the area list into the F8 console.
RegisterNetEvent('te_wildlife:debug:point', function()
    local coords = GetEntityCoords(PlayerPedId())
    local line = ('vec2(%.1f, %.1f),'):format(coords.x, coords.y)
    local zone = ZoneAt(coords.x, coords.y)

    print(('[te_wildlife] %s   -- %s'):format(line, zone and zone.label or TE.locale('debug_no_area')))
    Notify(('%s  %s'):format(line, zone and zone.label or TE.locale('debug_no_area')), 'info', 'Wildlife')
end)
