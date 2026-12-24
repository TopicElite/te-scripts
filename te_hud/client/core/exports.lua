--- Public interface: exports and events (list in README.md).
---
--- Notify(title, message, kind, timeout), Announce(title, message, timeout) and HelpNotify(message, key)
--- keep the signatures of common HUD scripts, so old calls only need the resource name changed.

local floor = math.floor

-- ---------------------------------------------------------------------------
-- Texts
-- ---------------------------------------------------------------------------

-- Key placeholders found in old help texts ("Press ~INPUT_CONTEXT~").
-- Unknown ones are dropped without replacement, like the colour codes.
local INPUTS = {
    INPUT_CONTEXT       = 'E',
    INPUT_PICKUP        = 'E',
    INPUT_TALK          = 'E',
    INPUT_ENTER         = 'F',
    INPUT_VEH_EXIT      = 'F',
    INPUT_DETONATE      = 'G',
    INPUT_FRONTEND_ACCEPT = 'ENTER',
    INPUT_FRONTEND_CANCEL = 'ESC',
    INPUT_FRONTEND_RRIGHT = 'BACK',
    INPUT_FRONTEND_RDOWN  = 'ENTER',
    INPUT_FRONTEND_PAUSE_ALTERNATE = 'ESC',
    INPUT_CELLPHONE_CANCEL = 'BACK',
    INPUT_CELLPHONE_SELECT = 'ENTER',
    INPUT_SPRINT          = 'SHIFT',
    INPUT_JUMP            = 'SPACE',
    INPUT_DUCK            = 'CTRL',
    INPUT_COVER           = 'Q',
    INPUT_RELOAD          = 'R',
    INPUT_ATTACK          = 'LMB',
    INPUT_AIM             = 'RMB',
    INPUT_VEH_HORN        = 'E',
    INPUT_VEH_HEADLIGHT   = 'H',
    INPUT_VEH_DUCK        = 'X',
    INPUT_MULTIPLAYER_INFO = 'Z',
    INPUT_REPLAY_SCREENSHOT = 'U',
    INPUT_SELECT_CHARACTER_MICHAEL = 'F5',
    INPUT_CELLPHONE_UP    = 'UP',
    INPUT_CELLPHONE_DOWN  = 'DOWN',
    INPUT_CELLPHONE_LEFT  = 'LEFT',
    INPUT_CELLPHONE_RIGHT = 'RIGHT',
    INPUT_MOVE_UP_ONLY    = 'W',
    INPUT_MOVE_DOWN_ONLY  = 'S',
    INPUT_MOVE_LEFT_ONLY  = 'A',
    INPUT_MOVE_RIGHT_ONLY = 'D',
}

--- The key behind a placeholder: fixed names from INPUTS, plus the form ~INPUT_<8 hex>~ that frameworks build
--- for their own key mappings (it carries the key the player really chose).
local function inputKey(code)
    if INPUTS[code] then return INPUTS[code] end

    local hash = code:match('^INPUT_(%x%x%x%x%x%x%x%x)$')
    if not hash then return nil end

    local label = GetControlInstructionalButton(0, tonumber(hash, 16) | 0x80000000, true)
    if type(label) ~= 'string' or label:sub(1, 2) ~= 't_' then return nil end

    return label:sub(3)
end

--- Remove GTA format codes (~r~, ~s~, ~h~, ~HUD_COLOUR_RED~ ...). The UI shows text, no game markup. '~n~'
--- becomes a line break, a key in the middle of a sentence becomes '[E]' (the UI draws it as a key cap).
local function clean(text)
    if text == nil then return '' end
    text = tostring(text)

    -- By far most texts have no codes; then no gsub.
    if not text:find('~', 1, true) then return text end

    text = text:gsub('~n~', '\n')
    text = text:gsub('~([%w_]+)~', function(code)
        local key = code:find('^INPUT_') and inputKey(code)
        return key and ('[' .. key .. ']') or ''
    end)
    text = text:gsub('  +', ' ')
    return text
end

local KINDS = {
    success = 'success',
    error   = 'error',
    warning = 'warning',
    warn    = 'warning',
    info    = 'info',
    inform  = 'info',
    primary = 'info',
}

local function kindOf(value)
    if type(value) ~= 'string' then return 'info' end
    return KINDS[value:lower()] or 'info'
end

local function durationOf(value, fallback)
    value = tonumber(value)
    if not value or value <= 0 then return fallback end
    return floor(value)
end

local function playSound(which)
    local sound = Config.Sound[which]
    if sound and sound.enabled then
        PlaySoundFrontend(-1, sound.name, sound.set, true)
    end
end

-- ---------------------------------------------------------------------------
-- Notifications
-- ---------------------------------------------------------------------------

--- Notification with all fields of the contract (section 4):
--- { id?, title?, text, kind?, duration?, sound? }
--- 'sound = false' suppresses the sound for this one notification.
local function notifyData(data)
    if type(data) ~= 'table' then return false end

    local kind = kindOf(data.kind or data.type)
    local text = clean(data.text or data.description or data.message)
    local title = clean(data.title)

    if title == '' then title = TE.locale('notify_title_' .. kind) end
    if text == '' then return false end

    -- The sound comes from the game, not from the UI. So the field 'sound' is not passed on (otherwise it might
    -- play twice).
    if data.sound ~= false then playSound('notify') end

    Hud.send({
        action   = 'notify',
        id       = data.id ~= nil and tostring(data.id) or nil,
        title    = title,
        text     = text,
        kind     = kind,
        duration = durationOf(data.duration, Config.NotifyDuration),
    })
    return true
end

Hud.notifyData = notifyData

--- Old HUD: Notify(title, message, type, timeout)
local function notify(title, message, kind, timeout)
    -- Some callers pass only one text; that is then the message, not the title.
    if message == nil or message == '' then
        title, message = nil, title
    end

    return notifyData({ title = title, text = message, kind = kind, duration = timeout })
end

--- Old HUD: Announce(title, message, timeout)
local function announce(title, message, timeout)
    local text = clean(message)
    title = clean(title)
    if text == '' and title == '' then return false end

    playSound('announce')

    Hud.send({
        action   = 'announce',
        title    = title,
        text     = text,
        duration = durationOf(timeout, Config.AnnounceDuration),
    })
    return true
end

--- Advert (server export AdAll, e.g. from a social media app):
--- { from, title, text, logo?, round?, bg?, titleColor?, labelColor? }
--- The UI shows one after the other; each player sets how long in the HUD menu. Colours are "#rrggbb" or
--- "R, G, B" from the panel.
local function advert(data)
    if type(data) ~= 'table' or Hud.adsOn == false then return false end
    local text = clean(data.text)
    if text == '' then return false end

    Hud.send({
        action     = 'ad',
        from       = clean(data.from),
        title      = clean(data.title),
        text       = text,
        logo       = tostring(data.logo or ''),
        bg         = tostring(data.bg or ''),
        titleColor = tostring(data.titleColor or ''),
        labelColor = tostring(data.labelColor or ''),
        round      = data.round == true,
    })
    return true
end

local function removeNotify(id)
    if id == nil then return end
    Hud.send({ action = 'notifyRemove', id = tostring(id) })
end

-- ---------------------------------------------------------------------------
-- Help text / TextUI
-- ---------------------------------------------------------------------------
-- There is ONE place for it. Old scripts call 'HelpNotify' every frame while the player stands at a spot: so
-- the call itself must cost almost nothing (two comparisons, one timestamp); it only sends the first time and
-- when the text changed. When the calls stop, a short watcher hides the text after ~250 ms.

local HELP_MS = Config.Intervals.help

local help = {
    shown    = false,
    rawText  = nil,    -- as passed, for the cheap comparison
    rawKey   = nil,
    auto     = false,  -- disappears by itself (HelpNotify)
    last     = 0,
    watching = false,
}

local function textShow(text, key)
    help.shown, help.rawText, help.rawKey = true, text, key

    -- "~INPUT_CONTEXT~ open door": the key in front becomes the key field.
    if key == nil and type(text) == 'string' then
        local code, rest = text:match('^%s*~(INPUT_[%w_]+)~%s*(.*)$')
        local found = code and inputKey(code)
        if found then text, key = rest, found end
    end

    Hud.send({
        action = 'textui',
        text   = clean(text),
        key    = key ~= nil and tostring(key) or nil,
    })
end

local function textHide()
    if not help.shown then return end
    help.shown, help.rawText, help.rawKey, help.auto = false, nil, nil, false
    Hud.send({ action = 'textui', show = false })
end

local function watchHelp()
    if help.watching then return end
    help.watching = true

    CreateThread(function()
        while help.shown and help.auto do
            Wait(100)
            if help.auto and GetGameTimer() - help.last > HELP_MS then
                textHide()
            end
        end
        help.watching = false
    end)
end

--- Old HUD: HelpNotify(message, key) - can be called every frame.
local function helpNotify(message, key)
    help.last = GetGameTimer()
    help.auto = true

    if not help.shown or help.rawText ~= message or help.rawKey ~= key then
        textShow(message, key)
    end
    watchHelp()
end

--- Stays until HideHelpNotify / HideTextUI.
local function showText(message, key)
    help.auto = false
    if help.shown and help.rawText == message and help.rawKey == key then return end

    -- many scripts have no key field and write the key into the text
    -- ("[E] open garage"); without this it would show twice, as a key cap and in the sentence.
    if key == nil and type(message) == 'string' then
        local found, rest = message:match('^%s*%[([%w]+)%]%s*[-:]?%s*(.+)$')
        if found and #found <= 6 then
            textShow(rest, found)
            help.rawText, help.rawKey = message, nil
            return
        end
    end

    textShow(message, key)
end

-- ---------------------------------------------------------------------------
-- Progress (display only)
-- ---------------------------------------------------------------------------
-- Nothing is blocked, cancelled or reported back here. The progress bar
-- WITH logic (animation, cancel, return value) belongs to the surfaces.

local function progress(data)
    if type(data) ~= 'table' then return false end

    Hud.send({
        action    = 'progress',
        label     = clean(data.label),
        duration  = durationOf(data.duration, 1000),
        canCancel = data.canCancel and true or false,
        style     = data.style == 'circle' and 'circle' or 'bar',
    })
    return true
end

local function stopProgress()
    Hud.send({ action = 'progress', show = false })
end

-- ---------------------------------------------------------------------------
-- Countdown
-- ---------------------------------------------------------------------------
-- A countdown for actions that take longer (capturing an area, crafting). The caller sends the remaining time
-- whenever it changes other than once per second (start, pause, sync with the server); the UI counts down in
-- between by itself.
--
--   exports.te_hud:Timer({ label = 'Capture area', remaining = 600,
--                          paused = false, warn = 'BACK INTO THE CIRCLE!' })
--   exports.te_hud:Timer(false)   -- gone
--
-- Several at once: every countdown has an id; without one it is the name of the calling resource. Whoever
-- needs more than one passes 'id' and removes it again with Timer(false, id). Timer(false) without an id
-- removes the default countdown of the resource. When the resource stops, all its countdowns disappear.

local timerOwner = {}   -- id -> resource

local function timer(data, id)
    local owner = GetInvokingResource() or GetCurrentResourceName()

    if type(data) ~= 'table' then
        id = id ~= nil and tostring(id) or owner
        if timerOwner[id] == nil then return true end
        timerOwner[id] = nil
        Hud.send({ action = 'timer', id = id, show = false })
        return true
    end

    id = data.id ~= nil and tostring(data.id) or owner

    local remaining = tonumber(data.remaining) or 0
    if remaining < 0 then remaining = 0 end

    timerOwner[id] = owner
    Hud.send({
        action    = 'timer',
        id        = id,
        label     = clean(data.label),
        remaining = remaining,
        paused    = data.paused and true or false,
        warn      = data.warn and clean(data.warn) or false,
    })
    return true
end

-- ---------------------------------------------------------------------------
-- Visibility
-- ---------------------------------------------------------------------------

--- Old HUD: HideHud(true) hides, HideHud(false) shows again.
local function hideHud(hide)
    Hud.flag('hidden', hide ~= false)
end

-- ---------------------------------------------------------------------------
-- Data of other resources: mech and ext
-- ---------------------------------------------------------------------------
-- For every entry, the resource that set it is remembered. When it stops, its display disappears - otherwise
-- the state of the last vehicle would stay after a restart of te_mechanic.

Hud.set('mech', false)
Hud.set('ext', {})

local mechOwner = nil
local ext       = {}   -- id -> module
local extOwner  = {}   -- id -> resource

--- Merge fields into 'mech'; SetMech(false) clears.
local function setMech(fields)
    if type(fields) ~= 'table' then
        mechOwner = nil
        Hud.set('mech', false)
        return true
    end

    mechOwner = GetInvokingResource()
    Hud.patch('mech', fields)
    return true
end

local EXT_FIELDS = { 'label', 'kind', 'icon', 'color', 'value', 'text', 'visible' }

local function pushExt()
    -- A new table on the outside; the entries themselves are replaced on every change, never modified (see
    -- Hud.set).
    local copy = {}
    for id, module in pairs(ext) do copy[id] = module end
    Hud.set('ext', copy)
end

local function writeExt(id, fields, base)
    local module = {}
    if base then
        for k, v in pairs(base) do module[k] = v end
    end
    for i = 1, #EXT_FIELDS do
        local key = EXT_FIELDS[i]
        if fields[key] ~= nil then module[key] = fields[key] end
    end
    if module.visible == nil then module.visible = true end

    ext[id] = module
    pushExt()
end

local function registerModule(id, def)
    if id == nil or type(def) ~= 'table' then return false end
    id = tostring(id)

    extOwner[id] = GetInvokingResource()
    writeExt(id, def, nil)
    return true
end

local function setModule(id, fields)
    if id == nil or type(fields) ~= 'table' then return false end
    id = tostring(id)
    if not ext[id] then return false end

    writeExt(id, fields, ext[id])
    return true
end

local function removeModule(id)
    if id == nil then return false end
    id = tostring(id)
    if not ext[id] then return false end

    ext[id], extOwner[id] = nil, nil
    pushExt()
    return true
end

AddEventHandler('onClientResourceStop', function(resource)
    for id, owner in pairs(timerOwner) do
        if owner == resource then
            timerOwner[id] = nil
            Hud.send({ action = 'timer', id = id, show = false })
        end
    end

    if mechOwner == resource then
        mechOwner = nil
        Hud.set('mech', false)
    end

    local changed = false
    for id, owner in pairs(extOwner) do
        if owner == resource then
            ext[id], extOwner[id] = nil, nil
            changed = true
        end
    end
    if changed then pushExt() end
end)

-- ---------------------------------------------------------------------------
-- Exports
-- ---------------------------------------------------------------------------

Hud.showProgress = function(data) return progress(data) end
Hud.hideProgress = stopProgress

exports('NotifyData', notifyData)
exports('Notify', notify)
exports('RemoveNotify', removeNotify)
exports('AnnounceData', function(data)
    if type(data) ~= 'table' then return false end
    return announce(data.title, data.text, data.duration)
end)
exports('Announce', announce)
exports('HelpNotify', helpNotify)
exports('ShowTextUI', showText)
exports('HideTextUI', textHide)
exports('Progress', progress)
exports('StopProgress', stopProgress)
exports('Timer', timer)
exports('Ad', advert)
Hud.onServer('te_hud:ad', advert)

exports('SetStatus', function(name, percent) return Hud.setStatus(name, percent) end)
exports('SetVeh', function(fields) return Hud.setVeh(fields) end)
exports('SetMech', setMech)

exports('RegisterModule', registerModule)
exports('SetModule', setModule)
exports('RemoveModule', removeModule)

exports('HideHud', hideHud)
exports('IsHudHidden', function() return Hud.hidden or Hud.cinema end)
exports('GetPostal', function() return Hud.getPostal() end)
exports('OpenSettings', function() return Hud.openEdit() end)
exports('ToggleCinema', function(on) return Hud.setCinema(on) end)

-- ---------------------------------------------------------------------------
-- Events (net events, so the server can send them; TriggerEvent works locally as well)
-- ---------------------------------------------------------------------------

--- te_hud:notify - a table { id, title, text, kind, duration }
RegisterNetEvent('te_hud:notify', function(data)
    notifyData(data)
end)

--- te_hud:announce - (title, text, duration) or a table with these fields
RegisterNetEvent('te_hud:announce', function(title, text, duration)
    if type(title) == 'table' then
        title, text, duration = title.title, title.text, title.duration
    end
    announce(title, text, duration)
end)

-- ---------------------------------------------------------------------------
-- Start
-- ---------------------------------------------------------------------------
-- This file loads last (fxmanifest.lua): every module is registered now. When the player was loaded
-- already at the start of the resource it starts here, else core/nui.lua waits for te_bridge:playerLoaded.

Hud.boot()
