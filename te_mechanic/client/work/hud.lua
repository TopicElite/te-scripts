Hud = {}

-- While a step is running the mechanic always sees two things: which job he is
-- on, and what the next handgrip is. Before this, a started step showed nothing
-- at all once the tablet had closed.
--
-- Drawn by our own NUI layer, not by ox_lib: the panel is always mounted and
-- never takes focus, so nothing here may call Page.focus - the mechanic has to
-- keep walking, looking around and pressing keys while it is on screen.
--
-- This now only applies to the hint card (order, step, hint text) - it is
-- workshop-specific and stays here. The key chip at the bottom centre
-- ('Hud.key') goes to the shared text UI, and the progress bar to the
-- central HUD (client/work/progress.lua).
--
-- The marker thread only runs while a target is set - no target, no thread, so
-- an idle player pays nothing for this.

local state = {
    task   = nil,
    hint   = nil,
    cancel = false,
}

-- Whether a key chip of OURS is currently shown. That area belongs to all
-- resources - without this flag 'Hud.clearKey' would also remove someone
-- else's hint.
local keyShown = false

local target = nil
local drawing = false

-- The waiting step checks four times per second whether anything changed and
-- reports the same text again each time. Unchecked, that would be one NUI
-- message every 250 ms for a display that does not move.
local last = nil

local function push()
    local signature = ('%s|%s|%s|%s|%s'):format(
        state.task and state.task.label or '',
        state.task and state.task.order or '',
        state.task and state.task.plate or '',
        state.hint or '',
        tostring(state.cancel))

    if signature == last then return end
    last = signature

    Page.send({
        action = 'hud',
        hud = {
            task   = state.task,
            hint   = state.hint,
            cancel = state.cancel,
        },
    })
end

local function startDrawing()
    if drawing then return end
    drawing = true

    CreateThread(function()
        while target do
            DrawMarker(Config.Marker.type,
                target.x, target.y, target.z + Config.Marker.offsetZ,
                0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                Config.Marker.size.x, Config.Marker.size.y, Config.Marker.size.z,
                Config.Marker.color.r, Config.Marker.color.g, Config.Marker.color.b,
                Config.Marker.color.a, false, false, 2, Config.Marker.rotate, nil, nil, false)
            Wait(0)
        end

        drawing = false
    end)
end

--- Starts the on-screen task for a step and keeps it there until Hud.finish.
function Hud.start(step, order)
    state.task = {
        label = step.label,
        order = order and order.id or nil,
        plate = order and order.plate or nil,
    }
    state.hint = nil
    state.cancel = false
    push()
end

--- What to do right now. Shown under the step name. 'cancel' says whether the
--- mechanic may walk away from it, which the panel shows as its own key chip.
function Hud.hint(text, cancel)
    if not state.task then return end

    state.hint = text
    state.cancel = cancel == true
    push()
end

--- Where to go. Drawn until cleared or replaced.
function Hud.target(coords)
    target = coords
    if coords then startDrawing() end
end

function Hud.clearTarget()
    target = nil
end

--- A standing request: something is missing and the mechanic is being asked to
--- fix it. Works before a step is running too - the lift and the tool cart are
--- both asked for while the tablet is closed and no task is on screen yet.
---
--- Every prompt can be walked away from, so the cancel key is part of it and no
--- longer has to be written into each locale string.
function Hud.prompt(text, coords)
    state.hint = text
    state.cancel = true
    push()

    Hud.target(coords)
end

function Hud.clearPrompt()
    state.hint = nil
    state.cancel = false
    push()

    Hud.clearTarget()
end

--- A key the mechanic may press right now, shown as its own chip. Used by
--- things that are not a step at all, like putting the tool cart down.
---
--- Drawn by the shared text UI (te_bridge 'showTextUI'), which takes a single
--- string: key and label are combined here.
function Hud.key(key, label)
    keyShown = true
    -- another key than E: a hint without a claim, so the points of the workshop stay usable meanwhile
    TE.prompt.show('key', ('[%s] %s'):format(key, label), { passive = true })
end

function Hud.clearKey()
    if not keyShown then return end

    keyShown = false
    TE.prompt.hide('key')
end

function Hud.finish()
    state.task = nil
    state.hint = nil
    state.cancel = false
    target = nil
    push()
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    Hud.finish()

    -- Guarded: when te_hud is stopped it takes this resource down with it and
    -- then no longer answers.
    pcall(Hud.clearKey)
end)

--- Is a work step running right now? For the watchdog (client/work/watchdog.lua).
function Hud.isActive()
    return state.task ~= nil
end
