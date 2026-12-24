-- Job of the own character, to mark the police at full alarm (the server decides), messages, progress bars.

FW = {}

-- The job of the own character from the cache of TE (imports/lib.lua of te_bridge, fed by te_bridge:jobChanged).
local function job()
    return TE.getJob()
end

function FW.IsPolice()
    local j = job()
    if not j then return false end
    for _, name in ipairs(Config.Dispatch.jobs) do
        if name == j.name then return true end
    end
    return false
end

--- Message to the player (te_bridge area notify).
function Notify(text, kind, title)
    exports.te_bridge:notify({
        title    = title or TE.locale('title'),
        text     = text,
        kind     = kind == 'warn' and 'warning' or kind,
        duration = 6000,
    })
end

--- Tells the player the reason of a server answer, if it carries one.
function NotifyReason(answer)
    if not answer then return Notify(TE.locale('failed'), 'error') end
    if answer.ok then return end
    if not answer.reason then return Notify(TE.locale('failed'), 'error') end

    Notify(answer.error or TE.locale(answer.reason, table.unpack(answer.args or {})), answer.soft and 'info' or 'error')
end


function PlayAnim(dict, clip, flag)
    RequestAnimDict(dict)
    local waited = 0
    while not HasAnimDictLoaded(dict) and waited < 2000 do
        Wait(50)
        waited = waited + 50
    end
    if not HasAnimDictLoaded(dict) then return false end

    TaskPlayAnim(PlayerPedId(), dict, clip, 8.0, -8.0, -1, flag or 1, 0, false, false, false)
    RemoveAnimDict(dict)
    return true
end

--- Progress bar (te_bridge area progress). true when it ran through.
function Progress(ms, label, anim)
    return exports.te_bridge:progress({
        duration  = ms,
        label     = label,
        canCancel = true,
        disable   = { move = true, car = true, combat = true },
        anim      = anim,
    })
end
