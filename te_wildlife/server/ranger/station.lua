-- Ranger station (register, species protection, alerts). The register only shows; licenses come from
-- a license script through te_bridge (area licenses).

local STATION_RANGE = 6.0

local function atStation(src)
    return Security.DistanceCheck(src, Config.Ranger.station.coords, STATION_RANGE)
end

local function rights(src)
    return {
        licenses   = false,
        protection = FW.IsRanger(src, 'protection'),
    }
end

local function speciesList()
    local list = {}

    for id, species in pairs(Config.Animals) do
        local entry = Protection.Get(id) or {}
        list[#list + 1] = {
            id        = id,
            label     = species.label,
            protected = Protection.IsProtected(id),
            enabled   = species.enabled == true,
            by        = entry.by,
            at        = entry.at,
        }
    end

    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

local function register(src)
    local list = {}

    for i, person in ipairs(Licenses.Register()) do
        list[i] = { ref = i, name = person.name, licenses = person.licenses }
    end

    return list
end

local function licenseTypes()
    local list = {}
    for id, cfg in pairs(Config.Licenses) do list[#list + 1] = { type = id, label = cfg.label } end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end

local function stationData(src)
    local job = FW.GetJob(src)

    return {
        ok        = true,
        me        = { name = FW.GetName(src), rank = job and job.gradeLabel or '' },
        rights    = rights(src),
        types     = licenseTypes(),
        species   = speciesList(),
        register  = register(src),
        incidents = Alerts.History(),
    }
end

TE.callback.register('te_wildlife:station:open', function(src)
    if not FW.IsRanger(src) then return { ok = false, reason = 'no_ranger' } end
    if not atStation(src) then return { ok = false, reason = 'gut_too_far' } end

    return stationData(src)
end)

TE.callback.register('te_wildlife:station:protect', function(src, speciesId, protected)
    if not FW.IsRanger(src, 'protection') then return { ok = false, reason = 'no_grade' } end
    if not atStation(src) then return { ok = false, reason = 'gut_too_far' } end
    if not Config.Animals[speciesId] then return { ok = false, reason = 'failed' } end

    Protection.Set(src, speciesId, protected == true)

    local label = Config.Animals[speciesId].label
    return {
        ok      = true,
        message = TE.locale(protected and 'protection_on' or 'protection_off', label),
        species = speciesList(),
    }
end)
