-- Job of the own character, so only the police sees the trackings. The server decides; it only sends
-- trackings to officers on duty anyway. Everything through te_bridge.

FW = {}

function FW.IsPolice()
    local job = TE.getJob()
    return job ~= nil and Orders.IsPoliceJob(job.name)
end

local kinds = { info = 'info', success = 'success', error = 'error', warn = 'warning' }

--- Message to the own player (te_bridge area `notify`).
function Notify(text, kind, title)
    TE.notify(text, kinds[kind] or 'info', title or L('title'))
end

--- Tells the player the reason of a server answer, if it carries one.
function NotifyReason(answer)
    if not answer then return Notify(L('failed'), 'error') end
    if answer.ok then return end
    if not answer.reason then return Notify(L('failed'), 'error') end

    Notify(L(answer.reason), answer.soft and 'info' or 'error')
end

function LoadModel(model)
    return TE.requestModel(model, 5000)
end

function PlayAnim(dict, clip, flag)
    if not TE.requestAnimDict(dict, 2000) then return false end

    TaskPlayAnim(PlayerPedId(), dict, clip, 8.0, -8.0, -1, flag or 1, 0, false, false, false)
    RemoveAnimDict(dict)
    return true
end

--- Copies a text to the clipboard of the player (through the NUI of this resource).
function CopyToClipboard(text)
    SendNUIMessage({ action = 'copy', text = text })
end

