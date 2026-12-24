-- The plot of an object: a polygon around the house that the agent draws - when
-- creating it in the creator or later on an existing house.
--
-- It is stored on the object in the catalog (column plot) as JSON:
--
--   { points = { { x, y, z }, ... }, minZ = ..., maxZ = ... }
--
-- The height follows from the points: as low as the lowest minus Config.Plot.below,
-- as high as the highest plus Config.Plot.above. The math is in shared/geometry.lua.

Plot = {}

local RES = GetCurrentResourceName()

local function finite(value)
    return type(value) == 'number' and value == value and value > -100000 and value < 100000
end

--- Checks what a client sent as a plot and brings it into shape.
--- anchor is the entrance of the house. Returns: the plot, or nil and the text
--- for the player.
function Plot.Validate(raw, anchor)
    local cfg = Config.Plot
    local L = Lang.plot

    if type(raw) ~= 'table' then return nil, L.invalid end

    local count = #raw
    if count < cfg.minPoints then return nil, L.too_few:format(cfg.minPoints) end
    if count > cfg.maxPoints then return nil, L.too_many:format(cfg.maxPoints) end

    local points = {}
    local low, high = math.huge, -math.huge

    for i = 1, count do
        local p = raw[i]
        if type(p) ~= 'table' or not finite(p.x) or not finite(p.y) or not finite(p.z) then
            return nil, L.invalid
        end

        if anchor then
            local dx, dy = p.x - anchor.x, p.y - anchor.y
            if math.sqrt(dx * dx + dy * dy) > cfg.maxReach then
                return nil, L.too_far:format(cfg.maxReach)
            end
        end

        points[i] = { x = p.x + 0.0, y = p.y + 0.0, z = p.z + 0.0 }

        if p.z < low then low = p.z end
        if p.z > high then high = p.z end
    end

    if Geometry.SelfCrossing(points) then return nil, L.crossing end

    local area = Geometry.Area(points)
    if area < cfg.minArea then return nil, L.too_small end
    if area > cfg.maxArea then return nil, L.too_big:format(cfg.maxArea) end

    return { points = points, minZ = low - cfg.below, maxZ = high + cfg.above }
end

--- Is the spot inside the plot of this house? margin widens it by that many meters.
function Plot.Contains(houseId, x, y, z, margin)
    local catalog = AllHouses[houseId]
    local plot = catalog and catalog.plot
    if not plot then return false end

    if z < plot.minZ or z > plot.maxZ then return false end

    if margin and margin > 0 then
        return Geometry.Distance(plot.points, x, y) <= margin
    end

    return Geometry.Inside(plot.points, x, y)
end

--- Writes the plot of an existing object (plot = nil removes it).
local function store(houseId, plot)
    local fields = { plot = plot and json.encode(plot) or Housing.NULL }
    local statement = Housing.CatalogUpdate(houseId, fields)

    if not statement or DB.Update(statement.query, statement.values) <= 0 then return false end

    Housing.ApplyCatalog(houseId, fields)
    Housing.SyncCatalog()

    return true
end

--- The agent has to stand at the house: the plot is drawn while walking, and whoever
--- sends points from the other end of the map has not walked them.
local function atHouse(src, catalog)
    if not catalog.enter then return false end

    return Security.DistanceCheck(src, vec3(catalog.enter.x, catalog.enter.y, catalog.enter.z),
        Config.Plot.maxReach + 50.0)
end

RegisterNetEvent('te_housing:plot:save', function(houseId, raw)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:plot', 2000, src) then return end

    if not Housing.MayManage(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    local catalog = AllHouses[houseId]
    if not catalog then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if not atHouse(src, catalog) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    local plot, why = Plot.Validate(raw, catalog.enter)
    if not plot then
        return Notify({ target = src, description = why, type = 'error' })
    end

    local had = catalog.plot ~= nil

    if not store(houseId, plot) then
        Log.Error(RES, 'could not store the plot of house %s', houseId)
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    local area = math.floor(Geometry.Area(plot.points) + 0.5)

    -- What stands outside after redrawing goes back into the house's storage.
    -- Cameras hang at the door, not on the plot, and stay.
    local stored = Props.StoreArea(houseId, 0, function(item)
        return Props.IsCamera(item.model) or Plot.Contains(houseId, item.x, item.y, item.z)
    end)

    Notify({ target = src, description = Lang.plot.saved:format(houseId, #plot.points, area), type = 'success' })

    if stored > 0 then
        Notify({ target = src, description = Lang.plot.props_stored:format(stored), type = 'info' })
    end

    Audit.Log('PlotSet', src, houseId,
        'Process', had and 'redrawn' or 'created',
        'Corners', #plot.points,
        'Area', area .. ' m²',
        'Stored', stored > 0 and (stored .. ' pieces') or nil)
end)

RegisterNetEvent('te_housing:plot:clear', function(houseId)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:plot', 2000, src) then return end

    if not Housing.MayManage(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    local catalog = AllHouses[houseId]
    if not catalog or not catalog.plot then return end

    if not store(houseId, nil) then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    local stored = Props.StoreArea(houseId, 0, function(item) return Props.IsCamera(item.model) end)

    Notify({ target = src, description = Lang.plot.cleared:format(houseId), type = 'info' })

    if stored > 0 then
        Notify({ target = src, description = Lang.plot.props_stored:format(stored), type = 'info' })
    end

    Audit.Log('PlotCleared', src, houseId, 'Stored', stored > 0 and (stored .. ' pieces') or nil)
end)
