-- Areas and species in the form client and server compute with. Only reads the
-- config and attaches precomputed values.

Zones = {}          -- list in the order of the config
ZoneById = {}
NoGo = {}
SpeciesByModel = {} -- model hash -> species

for _, zone in ipairs(Config.Zones) do
    local center, reach = Geo.Center(zone.points)

    local entry = {
        id      = zone.id,
        label   = zone.label,
        points  = zone.points,
        animals = zone.animals or {},
        respawn = zone.respawn or 240,
        blip    = zone.blip ~= false,
        center  = center,
        reach   = reach,
        bounds  = Geo.Bounds(zone.points),
    }

    Zones[#Zones + 1] = entry
    ZoneById[zone.id] = entry
end

for _, zone in ipairs(Config.NoGoZones or {}) do
    NoGo[#NoGo + 1] = { id = zone.id, label = zone.label, points = zone.points }
end

for id, species in pairs(Config.Animals) do
    species.id = id
    species.hashes = {}

    for i, model in ipairs(species.models) do
        local hash = joaat(model)
        species.hashes[i] = hash
        SpeciesByModel[hash] = species
    end
end

--- Does the point lie in a closed area? Returns its name.
function InNoGo(x, y)
    for _, zone in ipairs(NoGo) do
        if Geo.Inside(zone.points, x, y) then return zone.label end
    end

    return nil
end

--- The hunting area the point lies in, or nil.
function ZoneAt(x, y)
    for _, zone in ipairs(Zones) do
        local b = zone.bounds
        if x >= b.minX and x <= b.maxX and y >= b.minY and y <= b.maxY and Geo.Inside(zone.points, x, y) then
            return zone
        end
    end

    return nil
end

--- The closest hunting area to the point and the distance to its edge.
function NearestZone(x, y)
    local best, bestDistance = nil, math.huge

    for _, zone in ipairs(Zones) do
        local d = Geo.Distance(zone.points, x, y)
        if d < bestDistance then best, bestDistance = zone, d end
    end

    return best, bestDistance
end
