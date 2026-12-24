--- Chat in the HUD look. It answers to the client events of the cfx resource 'chat', so scripts that talk to that
--- chat need no change. The server half is server/chat.lua; messages to the UI are in web/NUI-CONTRACT.md,
--- section 9.
---
--- No loop: the key is a key mapping, everything else comes as an event.

local cfg = Config.Chat or {}
local ENABLED = cfg.enabled ~= false
local L = TE.locale

local FOREIGN = {}
for _, name in ipairs(cfg.foreign or {}) do FOREIGN[name] = true end
FOREIGN[GetCurrentResourceName()] = nil

local isOpen = false
local keyBound = false
local paused = false

-- Kept here even while the UI is not ready or the chat is off, so a late start of the UI or of the chat
-- still gets the suggestions and templates other resources sent at their start.
local suggestions = {}
local templates = {}
local clientCommands = {}
local serverCommands = {}

-- ---------------------------------------------------------------------------
-- Cleaning: whatever comes from other resources goes to the UI only as plain data (JSON cannot carry
-- functions, and the UI should not have to guess types).
-- ---------------------------------------------------------------------------

local function text(value)
    local kind = type(value)
    if kind == 'string' then return value end
    if kind == 'number' or kind == 'boolean' then return tostring(value) end
    return nil
end

local function colour(value)
    if type(value) == 'table' then
        local r = tonumber(value[1] or value.r)
        local g = tonumber(value[2] or value.g)
        local b = tonumber(value[3] or value.b)
        if r and g and b then return { r, g, b } end
    elseif type(value) == 'string' then
        local hex = value:match('^#(%x%x%x%x%x%x)$')
        if hex then
            return { tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16) }
        end
    end
    return nil
end

local function cleanMessage(message)
    if type(message) == 'string' then message = { args = { message } } end
    if type(message) ~= 'table' then return nil end

    local args = {}
    if type(message.args) == 'table' then
        for i = 1, #message.args do
            args[i] = text(message.args[i]) or ''
        end
    end

    local params
    if type(message.params) == 'table' then
        params = {}
        for key, value in pairs(message.params) do
            if type(key) == 'string' then params[key] = text(value) end
        end
    end

    return {
        args       = args,
        color      = colour(message.color),
        template   = type(message.template) == 'string' and message.template or nil,
        templateId = type(message.templateId) == 'string' and message.templateId or nil,
        multiline  = message.multiline == true,
        params     = params,
        tag        = text(message.tag),
        tagColor   = colour(message.tagColor),
    }
end

local function cleanSuggestion(entry)
    if type(entry) ~= 'table' or type(entry.name) ~= 'string' or entry.name == '' then return nil end
    local name = entry.name:sub(1, 1) == '/' and entry.name or '/' .. entry.name
    local params = {}
    if type(entry.params) == 'table' then
        for i = 1, #entry.params do
            local p = entry.params[i]
            if type(p) == 'table' and text(p.name) then
                params[#params + 1] = { name = text(p.name), help = text(p.help) or '' }
            end
        end
    end
    return { name = name, help = text(entry.help) or '', params = params }
end

-- ---------------------------------------------------------------------------
-- To the UI
-- ---------------------------------------------------------------------------

local function send(op, fields)
    fields = fields or {}
    fields.action = 'chat'
    fields.op = op
    Hud.send(fields)
end

local function commandList()
    local seen, list = {}, {}
    for _, names in ipairs({ clientCommands, serverCommands }) do
        for i = 1, #names do
            local name = '/' .. names[i]
            if not seen[name] then
                seen[name] = true
                list[#list + 1] = name
            end
        end
    end
    return list
end

--- Everything the UI keeps, in one message: after 'ready' and whenever the chat switches on.
local function sync()
    if not Hud.ready then return end
    local list = {}
    for _, entry in pairs(suggestions) do list[#list + 1] = entry end
    SendNUIMessage({
        action      = 'chat',
        op          = 'sync',
        config      = Hud.chatConfig(),
        suggestions = list,
        templates   = templates,
        commands    = commandList(),
        hidden      = paused or Hud.cinema,
    })
end

function Hud.chatConfig()
    return {
        on          = Hud.chatActive == true,
        maxLength   = tonumber(cfg.maxLength) or 256,
        maxMessages = tonumber(cfg.maxMessages) or 100,
        fadeSeconds = tonumber(cfg.fadeSeconds) or 10,
        timestamps  = cfg.timestamps == true,
    }
end

-- ---------------------------------------------------------------------------
-- Messages and suggestions
-- ---------------------------------------------------------------------------

local function addMessage(message)
    if not Hud.chatActive then return end
    local clean = cleanMessage(message)
    if clean then send('message', { message = clean }) end
end

local function addSuggestions(list)
    if type(list) ~= 'table' then return end
    local added = {}
    for i = 1, #list do
        local entry = cleanSuggestion(list[i])
        if entry then
            suggestions[entry.name] = entry
            added[#added + 1] = entry
        end
    end
    if #added > 0 and Hud.chatActive and Hud.ready then send('suggest', { list = added }) end
end

local function removeSuggestion(name)
    if type(name) ~= 'string' then return end
    if name:sub(1, 1) ~= '/' then name = '/' .. name end
    suggestions[name] = nil
    if Hud.chatActive and Hud.ready then send('unsuggest', { name = name }) end
end

--- What other scripts sent before this resource (re)started; te_bridge keeps it since the join. An entry of our own
--- buffer is at least as new.
local function recallSuggestions()
    for _, raw in ipairs(TE.chatSuggestions()) do
        local entry = cleanSuggestion(raw)
        if entry and not suggestions[entry.name] then suggestions[entry.name] = entry end
    end
end

local function readClientCommands()
    local list = {}
    -- Commands that exist only for a key binding (te_bridge TE.keybind) and '+name'/'-name' of any key mapping:
    -- nobody types them.
    local keyOnly = TE.keyCommands()
    for _, command in ipairs(GetRegisteredCommands() or {}) do
        local name = command.name
        if type(name) == 'string' and not name:find('^[%+%-]') and not keyOnly[name:lower()] then
            list[#list + 1] = name
        end
    end
    clientCommands = list
end

local commandsPending = false

local function refreshCommands()
    if commandsPending then return end
    commandsPending = true
    -- One refresh for a burst of resource starts (a server start brings dozens).
    SetTimeout(1000, function()
        commandsPending = false
        if not Hud.chatActive then return end
        readClientCommands()
        if Hud.ready then send('commands', { list = commandList() }) end
    end)
end

-- ---------------------------------------------------------------------------
-- Input
-- ---------------------------------------------------------------------------

local function closeChat(fromUi)
    if not isOpen then return end
    isOpen = false
    Hud.focus('chat', false)
    if not fromUi and Hud.ready then SendNUIMessage({ action = 'chat', op = 'close' }) end
end

local function openChat()
    if not Hud.chatActive or isOpen or not Hud.ready then return false end
    -- A menu, dialog or the settings window keeps the keyboard.
    if Hud.hasFocus() or IsPauseMenuActive() then return false end
    isOpen = true
    Hud.focus('chat', true, false, false)
    SendNUIMessage({ action = 'chat', op = 'open' })
    return true
end

local function bindKey()
    if keyBound then return end
    keyBound = true
    -- Never translated and never renamed: FiveM keeps each player's own key under this name.
    TE.keybind('techat', { description = L('chat_key'), key = cfg.key or 'T', press = openChat })
end

local function trimToLength(value, max)
    local ok, cut = pcall(utf8.offset, value, max + 1)
    if ok and cut then return value:sub(1, cut - 1) end
    return value
end

-- ---------------------------------------------------------------------------
-- On / off
-- ---------------------------------------------------------------------------

local function foreignChat()
    if cfg.enabled == true then return nil end
    for name in pairs(FOREIGN) do
        local state = GetResourceState(name)
        if state == 'started' or state == 'starting' then return name end
    end
    return nil
end

local function setActive(on)
    if Hud.chatActive == on then return end
    Hud.chatActive = on

    if on then
        -- GTA's own text chat would open on the same key.
        SetTextChatEnabled(false)
        bindKey()
        readClientCommands()
        recallSuggestions()
        TriggerServerEvent('te_hud:chat:init')
    else
        closeChat(false)
    end

    Hud.sendDisabled()
    sync()
end

-- ---------------------------------------------------------------------------
-- Exports (also while the chat is off, then they do nothing)
-- ---------------------------------------------------------------------------

exports('addMessage', addMessage)
exports('addSuggestion', function(name, help, params)
    -- As the event, so te_bridge keeps it as well. Not while another chat runs: that one would show it.
    if Hud.chatActive then return TriggerEvent('chat:addSuggestion', name, help, params) end
    addSuggestions({ { name = name, help = help, params = params } })
end)
exports('removeSuggestion', function(name)
    if Hud.chatActive then return TriggerEvent('chat:removeSuggestion', name) end
    removeSuggestion(name)
end)
exports('clearChat', function() if Hud.chatActive then send('clear') end end)
exports('isChatOpen', function() return isOpen end)
exports('isChatActive', function() return Hud.chatActive == true end)

if not ENABLED then
    Hud.chatActive = false
    return
end

-- ---------------------------------------------------------------------------
-- The events of the cfx chat. RegisterNetEvent also covers TriggerEvent from other client resources.
-- ---------------------------------------------------------------------------

RegisterNetEvent('chat:addMessage', addMessage)

-- The older form: author, colour, text.
RegisterNetEvent('chatMessage', function(author, color, message)
    local name = text(author)
    local args = (name and name ~= '') and { name, text(message) or '' } or { text(message) or '' }
    addMessage({ args = args, color = color, multiline = true })
end)

RegisterNetEvent('chat:addTemplate', function(id, html)
    if type(id) ~= 'string' or type(html) ~= 'string' then return end
    templates[id] = html
    if Hud.chatActive and Hud.ready then send('template', { id = id, html = html }) end
end)

RegisterNetEvent('chat:addSuggestion', function(name, help, params)
    addSuggestions({ { name = name, help = help, params = params } })
end)

RegisterNetEvent('chat:addSuggestions', addSuggestions)
RegisterNetEvent('chat:removeSuggestion', removeSuggestion)

RegisterNetEvent('chat:clear', function()
    if Hud.chatActive then send('clear') end
end)

Hud.onServer('te_hud:chat:commands', function(list)
    if type(list) ~= 'table' then return end
    local clean = {}
    for i = 1, #list do
        if type(list[i]) == 'string' then clean[#clean + 1] = list[i] end
    end
    serverCommands = clean
    if Hud.chatActive and Hud.ready then send('commands', { list = commandList() }) end
end)

-- ---------------------------------------------------------------------------
-- Callbacks of the UI
-- ---------------------------------------------------------------------------

RegisterNUICallback('chatSend', function(body, cb)
    closeChat(true)
    cb({ ok = true })

    local message = type(body) == 'table' and body.text
    if not Hud.chatActive or type(message) ~= 'string' then return end
    message = message:gsub('%c', ' '):match('^%s*(.-)%s*$')
    if message == '' then return end
    message = trimToLength(message, tonumber(cfg.maxLength) or 256)

    if message:sub(1, 1) == '/' then
        -- The client runs its own commands; unknown ones go on to the server (server/chat.lua, fallback).
        ExecuteCommand(message:sub(2))
    else
        -- Same event and arguments as the cfx chat; the server takes the name from the connection, not from here.
        TriggerServerEvent('_chat:messageEntered', GetPlayerName(PlayerId()), { 255, 255, 255 }, message, 'all')
    end
end)

RegisterNUICallback('chatClose', function(_, cb)
    closeChat(true)
    cb({ ok = true })
end)

-- ---------------------------------------------------------------------------
-- Signals of the HUD and other resources
-- ---------------------------------------------------------------------------

Hud.on('ready', function()
    -- A reload of the UI forgets an open input.
    if isOpen then
        isOpen = false
        Hud.focus('chat', false)
    end
    sync()
end)

local function sendHidden()
    if Hud.chatActive and Hud.ready then send('hidden', { on = paused or Hud.cinema }) end
end

Hud.on('visible', function()
    local now = Hud.flagged('paused')
    if now == paused then return end
    paused = now
    if paused then closeChat(false) end
    sendHidden()
end)

Hud.on('cinema', sendHidden)

local function recheck()
    setActive(foreignChat() == nil)
end

AddEventHandler('onClientResourceStart', function(resource)
    if FOREIGN[resource] then recheck() end
    refreshCommands()
end)

AddEventHandler('onClientResourceStop', function(resource)
    -- While stopping, the state still says 'started'; one tick later it is right.
    if FOREIGN[resource] then SetTimeout(0, recheck) end
    if resource ~= GetCurrentResourceName() then refreshCommands() end
end)

recheck()
