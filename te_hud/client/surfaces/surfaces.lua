--- Surfaces: te_hud draws what ox_lib would otherwise draw itself.
---
--- Context menu, list menu, input dialog, confirm dialog, skill check and radial menu are shown here. The LOGIC
--- stays in ox_lib: the menus are registered there, the callbacks of the calling scripts ('onSelect',
--- 'onClose', ...) live there, the promise of 'lib.inputDialog' waits there. te_hud only gets what can be seen
--- and reports back what the player did.
---
--- WAY THERE (ox_lib -> te_hud), four exports:
---   exports.te_hud:SurfaceOpen(name, props) -> id
---   exports.te_hud:SurfaceClose(name)
---   exports.te_hud:SurfaceFocus(allowInput, disableCursor)
---   exports.te_hud:SurfaceBlur()
---
--- WAY BACK (te_hud -> ox_lib), one local event:
---   TriggerEvent('te_hud:surface', name, event, value, id)
---
--- The shapes of 'props', 'event' and 'value' are in web/NUI-CONTRACT.md, section 6. This file passes them
--- through unchanged.
---
--- WHY THE FOCUS LIVES HERE: 'SetNuiFocus' acts on the page of the resource that calls it. If ox_lib kept
--- calling it itself, the focus would be on its (empty) page and our windows would get neither mouse nor keys.

-- What exists. An unknown name is a typo in the caller and should show up there, not as an empty window in
-- the game.
local KNOWN = {
    context = true,
    menu = true,
    input = true,
    alert = true,
    skill = true,
    radial = true,
    clipboard = true,
}

-- Events after which the window is closed. te_hud then cleans up itself, the caller does not have to send
-- 'SurfaceClose' again. Everything else ('select' in the context menu, 'confirm' in the list menu, 'click' in
-- the radial) is decided by ox_lib: it knows whether the entry closes the menu.
local TERMINAL = {
    context = { close = true },
    menu = { close = true },
    input = { submit = true, cancel = true },
    alert = { close = true },
    skill = { done = true },
    radial = { close = true },
}

-- The cancel answer per surface. Needed when te_hud is stopped while a window is open: ox_lib then waits with
-- 'Citizen.Await' for an answer that would never come, and would allow no further dialog until its own
-- restart.
local CANCEL = {
    context = { 'close' },
    menu = { 'close' },
    input = { 'cancel' },
    alert = { 'close', 'cancel' },
    skill = { 'done', false },
    radial = { 'close' },
}

---@type table<string, { id: number, owner: string? }>
local open = {}
local counter = 0
local focusOwner = nil

-- Through 'Hud.send' and not directly: a message before the UI's 'ready' would get lost otherwise (ensure
-- while the server is running).
local function hide(name)
    Hud.send({ action = 'surface', name = name, open = false })
end

--- Opens a surface or replaces its content.
---
--- Returns the id that comes back with every answer. The caller compares it, so a late answer to a window that
--- was already replaced triggers nothing.
---@param name string
---@param props table?
---@return number
local function surfaceOpen(name, props)
    if not KNOWN[name] then
        error(('te_hud: unknown surface "%s"'):format(tostring(name)), 2)
    end

    counter = counter + 1

    -- The clipboard is no window: it does not stay open, no answer comes, so nothing is remembered.
    if name ~= 'clipboard' then
        open[name] = { id = counter, owner = GetInvokingResource() }
    end

    Hud.send({
        action = 'surface',
        name = name,
        open = true,
        id = counter,
        props = props or {},
    })

    return counter
end

local function surfaceClose(name)
    if not open[name] then return end

    open[name] = nil
    hide(name)
end

exports('SurfaceOpen', surfaceOpen)
---@param name string
exports('SurfaceClose', surfaceClose)

-- For te_hud itself (radial menu, client/radial/radial.lua): without the detour through an export. The answer
-- comes through 'te_hud:surface' just the same.
Hud.surfaceOpen = surfaceOpen
Hud.surfaceClose = surfaceClose

--- Matches 'lib.setNuiFocus(allowInput, disableCursor)' from ox_lib: 'allowInput' keeps the game controls
--- running (list menu, radial menu), 'disableCursor' does without the mouse cursor (list menu, skill check).
---@param allowInput boolean?
---@param disableCursor boolean?
exports('SurfaceFocus', function(allowInput, disableCursor)
    focusOwner = GetInvokingResource()
    Hud.focus('surface', true, not disableCursor, allowInput == true)
end)

exports('SurfaceBlur', function()
    focusOwner = nil
    Hud.focus('surface', false, false, false)
end)

--- The answer from the UI.
RegisterNUICallback('surface', function(data, cb)
    cb({ ok = true })

    if type(data) ~= 'table' or type(data.name) ~= 'string' then return end

    -- Late answer to a window that is already closed or replaced.
    local entry = open[data.name]
    if not entry or entry.id ~= tonumber(data.id) then return end

    local terminal = TERMINAL[data.name]
    if terminal and terminal[data.event] then
        open[data.name] = nil
        hide(data.name)
    end

    TriggerEvent('te_hud:surface', data.name, data.event, data.value, entry.id)
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        -- We are leaving: cancel for everybody waiting (see CANCEL).
        for name, entry in pairs(open) do
            local cancel = CANCEL[name]
            open[name] = nil
            TriggerEvent('te_hud:surface', name, cancel[1], cancel[2], entry.id)
        end

        Hud.focus('surface', false, false, false)
        return
    end

    -- The caller is leaving: its windows would have nobody left to answer, and the mouse cursor would stay on
    -- screen.
    for name, entry in pairs(open) do
        if entry.owner == resource then
            open[name] = nil
            hide(name)
        end
    end

    if focusOwner == resource then
        focusOwner = nil
        Hud.focus('surface', false, false, false)
    end
end)
