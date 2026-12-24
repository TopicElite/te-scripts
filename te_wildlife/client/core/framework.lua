-- Job of the own character, for the options of the rangers (the server decides), messages, a helper for
-- spots the player comes near.

FW = {}

-- The job of the own character from the cache of TE (imports/lib.lua of te_bridge, fed by te_bridge:jobChanged).
local function job()
    return TE.getJob()
end

function FW.IsRanger(perm)
    local j = job()
    local cfg = j and Config.Ranger.jobs[j.name]
    if not cfg then return false end
    if not perm then return true end

    local need = cfg.grades and cfg.grades[perm]
    return need ~= nil and need ~= false and (tonumber(j.grade) or 0) >= need
end

--- Message to the player (te_bridge area notify). kind: 'info', 'success', 'warn', 'error'.
function Notify(text, kind, title)
    exports.te_bridge:notify({
        title    = title,
        text     = text,
        kind     = kind == 'warn' and 'warning' or (kind or 'info'),
        duration = 5000,
    })
end

--- Tells the player the reason of a server answer, if it carries one.
function NotifyReason(answer)
    if not answer then return Notify(TE.locale('failed'), 'error') end
    if answer.ok then return end
    if not answer.reason then return Notify(TE.locale('failed'), 'error') end

    Notify(TE.locale(answer.reason, table.unpack(answer.args or {})), 'error')
end


--- Calls onEnter when the player comes within distance of coords and onExit when they leave again.
function NearPoint(coords, distance, onEnter, onExit)
    CreateThread(function()
        -- After `restart te_bridge` this client may start te_wildlife before te_bridge (onEnter adds targets).
        TE.waitForBridge()
        local inside = false
        while true do
            local near = #(GetEntityCoords(PlayerPedId()) - coords) < distance
            if near and not inside then
                inside = true
                onEnter()
            elseif not near and inside then
                inside = false
                onExit()
            end
            Wait(1000)
        end
    end)
end
