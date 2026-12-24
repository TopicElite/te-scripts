Dialog = {}

--- A question to the player that waits for an answer.
---
--- Replaces 'lib.alertDialog' and 'lib.inputDialog' from ox_lib. Of ox_lib,
--- this resource keeps only ox_target and the lift menu.
---
--- WHY BLOCKING, UNLIKE THE REST OF THE RESOURCE.
---
--- The UI is otherwise state-based: the panel opens, Lua remembers the
--- operation, and the callback from the web continues it (see Tow.submit).
--- That is the better design where an operation really ends there.
---
--- These four questions, however, sit IN THE MIDDLE of a flow that continues
--- afterwards - the estimate is followed by two more server requests, the
--- emergency exit by the progress bar. State-based, each of these flows would
--- have to be cut in two halves with the intermediate state parked in a
--- file-local variable: four times the same error-prone rework for a question
--- with two buttons.
---
--- 'Citizen.Await' on a promise is the smaller change: the caller still reads
--- as before, only the display is different.

-- Only ONE question can be open at a time. Two dialogs on top of each other
-- go against the design rule ("at most one notice card on screen") anyway,
-- and the second would have taken the first one's focus with it on close.
local pending = nil

--- Asks and waits.
---
--- Returns what the player answered:
---   { confirmed = true/false, value = <number or nil> }
--- Never 'nil' - the caller only has to look at 'confirmed'.
---
--- spec:
---   kind     'confirm' (two buttons) or 'number' (number field)
---   title    heading
---   text     introductory sentence, optional
---   lines    further lines, optional (table of strings)
---   confirm  label of the main button
---   cancel   label of the cancel button
---   danger   true = main button in red (cannot be undone)
---   field    only for 'number': { label, hint, default, min, max }
function Dialog.ask(spec)
    if type(spec) ~= 'table' then return { confirmed = false } end

    -- A second question while one is open is NOT queued: the player has the
    -- first dialog in front of them and would not know which one the second
    -- answer refers to.
    if pending then return { confirmed = false } end

    local waiting = promise.new()
    pending = waiting

    Page.focus()
    Page.send({ action = 'dialog', dialog = spec })

    return Citizen.Await(waiting)
end

--- Gives the open question up as not confirmed, for the case that its window is gone or never came.
function Dialog.cancel()
    local waiting = pending
    pending = nil
    if waiting then waiting:resolve({ confirmed = false }) end
end

--- The answer from the UI.
---
--- Cancelling goes through here too (ESC, click outside, cancel button) - the
--- UI then reports 'confirmed = false'. Without this path the caller would
--- stay in 'Await' forever and the focus on the mouse.
RegisterNUICallback('dialogAnswer', function(data, cb)
    cb('ok')

    local waiting = pending
    pending = nil

    Page.release()

    if not waiting then return end

    waiting:resolve({
        confirmed = data and data.confirmed == true,
        value     = data and tonumber(data.value) or nil,
    })
end)

--- Otherwise the focus hangs when the resource restarts.
---
--- A dialog open at the moment of the restart would leave the mouse on screen
--- with nothing left that could capture it.
AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if not pending then return end

    Page.release()
    pending = nil
end)
