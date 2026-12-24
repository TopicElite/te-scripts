-- Alerts to the jobs of Config.Ranger.jobs: as a blip in the game (blips) and as a call to the own
-- agency through te_bridge (area dispatch, agencyId).

Alerts = {}

local history = {}
local nextId = 0
local throttled = {}

local function throttle(key, seconds)
    local now = os.time()
    if (throttled[key] or 0) > now then return false end

    throttled[key] = now + seconds
    return true
end

local function areaLabel(coords)
    local zone = ZoneAt(coords.x, coords.y)
    if zone then return zone.label end

    local nearest, distance = NearestZone(coords.x, coords.y)
    if nearest and distance < 600.0 then return TE.locale('alert_near', nearest.label) end

    return TE.locale('alert_unknown_area')
end

local function scatter(coords, range)
    local angle = math.random() * math.pi * 2
    local distance = range[1] + math.random() * (range[2] - range[1])

    return vec3(coords.x + math.cos(angle) * distance, coords.y + math.sin(angle) * distance, coords.z)
end

local function push(entry)
    nextId = nextId + 1
    entry.id = nextId
    entry.at = os.time()

    table.insert(history, 1, entry)
    while #history > Config.Alerts.history do table.remove(history) end

    for _, src in ipairs(FW.GetRangers(function(cfg) return cfg.blips end)) do
        TriggerClientEvent('te_wildlife:alert', src, entry)
    end
end

local function dispatch(entry, cfg)
    local sent = {}

    for _, job in pairs(Config.Ranger.jobs) do
        if job.dispatch and job.agencyId and not sent[job.agencyId] then
            sent[job.agencyId] = true

            -- te_bridge area dispatch: a dispatch script, else a message to the jobs of this agency
            local jobs = {}
            for name, other in pairs(Config.Ranger.jobs) do
                if other.agencyId == job.agencyId then jobs[#jobs + 1] = name end
            end
            exports.te_bridge:dispatch({
                agency   = job.agencyId,
                title    = entry.title,
                text     = entry.text,
                priority = cfg.priority,
                location = entry.area,
                coords   = entry.coords,
                kind     = 'wildlife_' .. entry.kind,
                fields   = { { label = TE.locale('field_species'), value = entry.species } },
                jobs     = jobs,
            })
        end
    end
end

--- Poaching. key limits the alerts per shooter.
function Alerts.Poaching(coords, species, reason, key)
    local cfg = Config.Alerts.poaching
    if not cfg.enabled then return end
    if key and not throttle('poaching:' .. key, cfg.throttle) then return end

    local spot = scatter(coords, cfg.offset)

    push({
        kind     = 'poaching',
        title    = TE.locale('alert_poaching'),
        text     = reason,
        species  = species.label,
        area     = areaLabel(coords),
        coords   = { x = spot.x, y = spot.y, z = spot.z },
        radius   = cfg.radius,
        colour   = cfg.colour,
        blipTime = cfg.blipTime,
    })

    dispatch(history[1], cfg)
end

function Alerts.Roadkill(coords, species, zoneId)
    local cfg = Config.Alerts.roadkill
    if not cfg.enabled then return end
    if not throttle('roadkill:' .. (zoneId or 'none'), cfg.throttle) then return end

    push({
        kind     = 'roadkill',
        title    = TE.locale('alert_roadkill'),
        text     = TE.locale('reason_roadkill', species.label),
        species  = species.label,
        area     = areaLabel(coords),
        coords   = { x = coords.x, y = coords.y, z = coords.z },
        colour   = cfg.colour,
        blipTime = cfg.blipTime,
    })

    dispatch(history[1], cfg)
end

function Alerts.History()
    return history
end
