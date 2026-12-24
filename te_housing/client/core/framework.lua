-- Client side framework access through te_bridge (own character and job, messages, progress bar).

FW = {}

local bridge = exports.te_bridge

local function normalizeJob(job)
    if not job then return nil end

    return {
        name       = job.name,
        label      = job.label,
        grade      = job.grade,
        gradeName  = job.gradeName,
        gradeLabel = job.gradeLabel,
        onDuty     = job.onDuty,
        isBoss     = job.boss == true,
    }
end

-- The character id of the own player: te_bridge's cache on the client (TE.getCharacterId), else asked from the
-- server once per character (older te_bridge).
local identifier = nil

local function fetchIdentifier()
    identifier = TE.getCharacterId() or TE.callback.await('myIdentifier')
    return identifier
end

AddEventHandler('te_bridge:playerLoaded', function() identifier = nil end)
AddEventHandler('te_bridge:playerUnloaded', function() identifier = nil end)

-- Job and loaded flag come from the cache of TE (imports/lib.lua of te_bridge), fed by te_bridge's events.
function FW.GetPlayerData()
    if not TE.isLoaded() then return nil end
    return {
        identifier = identifier or fetchIdentifier(),
        job        = normalizeJob(TE.getJob()),
    }
end

function FW.GetJob()
    if not TE.isLoaded() then return nil end
    return normalizeJob(TE.getJob())
end

function FW.OnPlayerLoaded(cb)
    AddEventHandler('te_bridge:playerLoaded', function() cb() end)
end

function FW.OnJobChange(cb)
    AddEventHandler('te_bridge:jobChanged', function(job) cb(normalizeJob(job)) end)
end

local KINDS = { info = 'info', success = 'success', error = 'error', warn = 'warning' }

function Notify(data)
    bridge:notify({
        title    = data.title,
        text     = data.description,
        kind     = KINDS[data.type] or 'info',
        duration = data.duration or 5000,
    })
end

--- Progress bar (te_bridge area progress). true when it ran through.
---
---   label, duration
---   disable  { move, car, combat }
---   anim     { dict, clip, flags }
function Progress(opts)
    local anim = opts.anim and {
        dict = opts.anim.dict,
        clip = opts.anim.clip,
        flag = opts.anim.flags or opts.anim.flag or 1,
    } or nil

    return bridge:progress({
        label     = opts.label,
        duration  = opts.duration,
        canCancel = opts.canCancel ~= false,
        disable   = opts.disable,
        anim      = anim,
    }) == true
end

-- Lock against key hammering on commands that ask the server.
local cooldowns = {}

Security = {}

function Security.Cooldown(key, ms)
    local now = GetGameTimer()
    if (cooldowns[key] or 0) > now then return false end

    cooldowns[key] = now + ms
    return true
end
