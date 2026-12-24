--- Connection to the UI: start, focus, edit mode, loaded state.

-- ---------------------------------------------------------------------------
-- Messages
-- ---------------------------------------------------------------------------

-- Notifications that come before 'ready' (resource start, welcome message right after logging in) would get
-- lost otherwise. State values do not need this, 'Hud.full' sends them.
local MAX_QUEUE = 32
local queue = {}

--- A message to the UI (everything except 'state' and 'veh').
function Hud.send(message)
    if Hud.ready then
        SendNUIMessage(message)
    elseif #queue < MAX_QUEUE then
        queue[#queue + 1] = message
    end
end

-- ---------------------------------------------------------------------------
-- Focus
-- ---------------------------------------------------------------------------
-- Several places can need the focus: edit mode ('edit') and the surfaces from client/surfaces ('surface').
-- Each registers and unregisters with its name; the focus stays as long as ONE holds it. Nobody calls
-- SetNuiFocus directly - otherwise closing one window would take the mouse away from the other.

local focusOwners = {}

local function applyFocus()
    local any, cursor, keep = false, false, true

    for _, owner in pairs(focusOwners) do
        any = true
        if owner.cursor then cursor = true end
        -- Game input only keeps running if ALL holders want that: an input window must not become "leaky"
        -- because of a radial menu.
        if not owner.keep then keep = false end
    end

    -- Before 'ready' the window is only queued: the player would hold a cursor over nothing. 'ready' calls this again.
    if any and Hud.ready then
        SetNuiFocus(true, cursor)
        SetNuiFocusKeepInput(keep)
    else
        SetNuiFocus(false, false)
        SetNuiFocusKeepInput(false)
    end
end

---@param owner string      'edit' | 'surface' | ...
---@param hasFocus boolean  false releases the focus of this owner
---@param hasCursor boolean? show the mouse cursor
---@param keepInput boolean? keep game input running (menu, radial)
function Hud.focus(owner, hasFocus, hasCursor, keepInput)
    if hasFocus then
        focusOwners[owner] = { cursor = hasCursor and true or false, keep = keepInput and true or false }
    else
        focusOwners[owner] = nil
    end
    applyFocus()
end

--- Does this owner (without one: any owner) hold the focus right now?
function Hud.hasFocus(owner)
    if owner then return focusOwners[owner] ~= nil end
    return next(focusOwners) ~= nil
end

-- ---------------------------------------------------------------------------
-- Edit mode
-- ---------------------------------------------------------------------------

local editing = false

function Hud.isEditing()
    return editing
end

--- Open the settings window and moving. Returns false when that is not possible right now.
function Hud.openEdit()
    if editing then return true end
    if not Hud.loaded or not Hud.ready then return false end
    if IsPauseMenuActive() then return false end
    -- An open menu or input window takes precedence.
    if Hud.hasFocus() then return false end
    -- In cinema mode the HUD is off; moving what you cannot see does not work.
    if Hud.cinema then Hud.setCinema(false) end

    editing = true
    Hud.focus('edit', true, true, false)
    SendNUIMessage({ action = 'edit', open = true })
    if Hud.refreshPresets then Hud.refreshPresets() end
    return true
end

--- Close. 'fromUi' = the UI closed itself and needs no message any more.
function Hud.closeEdit(fromUi)
    if not editing then return end
    editing = false

    Hud.focus('edit', false)
    -- Preview without saving (minimap shape tried, then Escape).
    Hud.revertSettings()

    if not fromUi and Hud.ready then
        SendNUIMessage({ action = 'edit', open = false })
    end
end

-- Command and export (core/exports.lua) and the radial menu (HUD > settings). While the window is open the UI
-- has the focus and closes itself (closeEdit).
-- legacy: the older key settings of Config.Commands
TE.command('hudmenu', { legacy = Config.Commands.settings }, function()
    if editing then
        Hud.closeEdit(false)
    else
        Hud.openEdit()
    end
end)

-- ---------------------------------------------------------------------------
-- Callbacks (NUI-CONTRACT.md, sections 1 and 5)
-- ---------------------------------------------------------------------------

-- Whether te_mechanic offers the vehicle inspection. te_mechanic sets the value on start from
-- Config.Inspection.enabled (server/vehicle/inspection.lua). Through GlobalState instead of an export, so neither
-- resource depends on the other and the start order does not matter. If the value is missing (te_mechanic is
-- not running), the inspection counts as off.
local INSPECTION_BAG = 'te_mechanic:inspection'

-- Config.Disabled as a list for the UI (JSON has no set). 'inspection' is no display, it hides the inspection in
-- the speedometer and in the settings.
local function disabledList(inspection)
    local list = {}
    for name, off in pairs(Config.Disabled or {}) do
        if off == true then list[#list + 1] = name end
    end
    if inspection == nil then inspection = GlobalState[INSPECTION_BAG] end
    if inspection ~= true then list[#list + 1] = 'inspection' end
    -- The chat display only exists while te_hud runs the chat (client/chat/chat.lua).
    if not Hud.chatActive then list[#list + 1] = 'chat' end
    return list
end

--- Send the list again after a change outside of the config (chat switched on or off).
function Hud.sendDisabled()
    Hud.send({ action = 'disabled', list = disabledList() })
end

if TE.onUiTheme then
    TE.onUiTheme(function(theme) Hud.send({ action = 'te:theme', theme = theme }) end)
end

AddStateBagChangeHandler(INSPECTION_BAG, 'global', function(_, _, value)
    Hud.send({ action = 'disabled', list = disabledList(value == true) })
end)

RegisterNUICallback('ready', function(_, cb)
    -- Also after a reload of the UI: it then knows nothing of an open edit mode any more.
    if editing then
        editing = false
        Hud.focus('edit', false)
        Hud.revertSettings()
    end

    cb({
        ok = true,
        -- Look of the UI from te_bridge (panel > its Config.ui); missing before te_bridge 1.2.0 = TE UI defaults.
        theme = TE.uiTheme and TE.uiTheme() or nil,
        layout = Hud.getLayout(),
        -- Server presets and default (client/core/presets.lua); a later change comes as the message 'presets'.
        presets = Hud.presets,
        config = {
            currency   = Config.Currency,
            locale     = Config.Locale,
            datePattern = Config.DatePattern,
            timePattern = Config.TimePattern,
            serverName = Config.ServerName,
            disabled   = disabledList(),
            discord    = Config.Discord,
            teamspeak  = Config.TeamSpeak,
            logo       = Config.Logo,
            fadeLogo   = Config.FadeLogo,
            speedUnit  = Hud.settings.speedUnit,
            chat       = Hud.chatConfig and Hud.chatConfig() or false,
        },
    })

    Hud.ready = true
    Hud.full()
    Hud.emit('ready')

    for i = 1, #queue do
        SendNUIMessage(queue[i])
    end
    queue = {}
    if Hud.hasFocus() then applyFocus() end
end)

RegisterNUICallback('saveLayout', function(body, cb)
    local ok = true

    if type(body) == 'table' then
        if body.layout ~= nil then
            ok = Hud.saveLayout(body.layout)
        end
        if type(body.settings) == 'table' then
            Hud.applySettings(body.settings, true)
        end
    else
        ok = false
    end

    cb({ ok = ok })
end)

RegisterNUICallback('closeEdit', function(_, cb)
    Hud.closeEdit(true)
    cb({ ok = true })
end)

RegisterNUICallback('settings', function(body, cb)
    if type(body) == 'table' and type(body.settings) == 'table' then
        Hud.applySettings(body.settings, false)
    end
    cb({ ok = true })
end)

-- ---------------------------------------------------------------------------
-- Loaded state
-- ---------------------------------------------------------------------------

--- Character loaded or logged out. `job` is the job table of te_bridge (getPlayerJob), core/modules/account.lua
--- reads its start value from it.
function Hud.setLoaded(loaded, job)
    loaded = loaded and true or false
    if loaded == Hud.loaded then return end

    Hud.loaded = loaded
    Hud.playerJob = loaded and job or nil

    if not loaded then
        Hud.closeEdit(false)
        if Hud.cinema then Hud.setCinema(false) end
        Hud.flag('paused', false)
    end

    Hud.flag('loaded', loaded)
    Hud.refreshModules()
    Hud.emit('loaded', loaded)
end

AddEventHandler('te_bridge:playerLoaded', function(job)
    Hud.setLoaded(true, job)
end)

AddEventHandler('te_bridge:playerUnloaded', function()
    Hud.setLoaded(false)
end)

-- Pause menu: checked twice a second, the HUD hides while it is open.
CreateThread(function()
    local paused = false
    while true do
        Wait(500)
        local now = IsPauseMenuActive()
        if now ~= paused then
            paused = now
            Hud.flag('paused', now)
            if now then Hud.closeEdit(false) end
        end
    end
end)

--- Start of the resource with a player already loaded (ensure while the server runs). Called at the end of
--- core/exports.lua once every module is registered.
function Hud.boot()
    if not TE.isLoaded() then return end

    Hud.flag('paused', IsPauseMenuActive())
    Hud.setLoaded(true, TE.getJob())
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if next(focusOwners) then
        SetNuiFocus(false, false)
        SetNuiFocusKeepInput(false)
    end
end)
