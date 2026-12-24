--- Server half of the chat (client/chat/chat.lua): relays what players type, the same way the cfx resource 'chat'
--- does, so scripts that hook the server event 'chatMessage' keep working. Everything here does nothing while the
--- chat is off or another chat resource runs (Config.Chat.foreign).

local cfg = Config.Chat or {}
local L = TE.locale
local RESOURCE = GetCurrentResourceName()

-- Log levels follow the te_bridge rule: warn only when an admin has to act (te_bridge prints it to the console),
-- info goes to the log script only. Without te_bridge a warning still reaches the console.
local function log(level, event, message)
    local ok = pcall(function() exports.te_bridge:log(event, level, nil, { message = message }) end)
    if not ok and (level == 'warn' or level == 'error') then print(('^3[te_hud] %s^7'):format(message)) end
end

local FOREIGN = {}
for _, name in ipairs(cfg.foreign or {}) do FOREIGN[name] = true end
FOREIGN[RESOURCE] = nil

local active = false
local hooks = {}

-- ---------------------------------------------------------------------------
-- Sending
-- ---------------------------------------------------------------------------

local function hasAce(src, ace) return TE.aceAllowed(src, ace) end

local function colour(value)
    if type(value) == 'string' then
        local hex = value:match('^#(%x%x%x%x%x%x)$')
        if hex then
            return { tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16) }
        end
        return nil
    end
    return type(value) == 'table' and value or nil
end

local function pedCoords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

--- Send a message. route: nil = everybody, a server id or a list of them. ace: only players with this permission.
--- origin/radius: only players within radius metres of origin (a player id); without OneSync there are no
--- coordinates on the server, then the radius is ignored.
local function deliver(message, route, ace, origin, radius)
    local center = (radius or 0) > 0 and origin and pedCoords(origin) or nil
    if route == nil and ace == nil and center == nil then
        TriggerClientEvent('chat:addMessage', -1, message)
        return
    end

    local targets
    if type(route) == 'table' then
        targets = route
    elseif route ~= nil then
        targets = { route }
    else
        targets = GetPlayers()
    end

    for i = 1, #targets do
        local target = tonumber(targets[i])
        local ok = target ~= nil
        if ok and ace then ok = hasAce(target, ace) end
        if ok and center then
            local there = pedCoords(target)
            ok = there ~= nil and #(there - center) <= radius
        end
        if ok then TriggerClientEvent('chat:addMessage', target, message) end
    end
end

--- Hooks (exports.te_hud:registerMessageHook) see every player message before it goes out and may change it,
--- cancel it or route it elsewhere - the same three things the cfx chat offers its hooks.
local function runHooks(src, message)
    local state = { cancelled = false }
    local ref = {
        updateMessage = function(fields)
            if type(fields) ~= 'table' then return end
            for key, value in pairs(fields) do message[key] = value end
        end,
        cancel = function() state.cancelled = true end,
        setRouting = function(target) state.route = target end,
        setSeObject = function(ace) state.ace = type(ace) == 'string' and ace or nil end,
    }
    for i = 1, #hooks do
        local ok, err = pcall(hooks[i].fn, src, message, ref)
        if not ok then log('warn', 'ChatHookFailed', ('chat hook of %s failed: %s'):format(hooks[i].resource, tostring(err))) end
        if state.cancelled then return nil end
    end
    return state
end

--- Tag and colour of the name from Config.Chat.roles, the first entry the player has.
local function roleOf(src)
    for _, role in ipairs(cfg.roles or {}) do
        if type(role) == 'table' and type(role.ace) == 'string' and hasAce(src, role.ace) then
            return role
        end
    end
    return nil
end

local function system(target, text)
    TriggerClientEvent('chat:addMessage', target, { args = { text }, templateId = 'te:system' })
end

-- ---------------------------------------------------------------------------
-- Player messages
-- ---------------------------------------------------------------------------

local lastMessage = {}

local function cleanText(value)
    if type(value) ~= 'string' then return nil end
    value = value:gsub('%c', ' '):match('^%s*(.-)%s*$')
    local max = tonumber(cfg.maxLength) or 256
    local ok, cut = pcall(utf8.offset, value, max + 1)
    if ok and cut then value = value:sub(1, cut - 1) end
    return value
end

--- Spam guard: false (and a hint to the player) when the last message is younger than Config.Chat.cooldown.
local function mayPost(src)
    local now = GetGameTimer()
    local last = lastMessage[src]
    if last and now - last < (tonumber(cfg.cooldown) or 0) then
        system(src, L('chat_cooldown'))
        return false
    end
    lastMessage[src] = now
    return true
end

--- One player line out: the server event chatMessage first (scripts cancel it with CancelEvent), then the hooks.
local function post(src, text, fields, radius)
    local name = GetPlayerName(src)
    if not name then return end

    TriggerEvent('chatMessage', src, name, text)
    if WasEventCanceled() then return end

    local role = roleOf(src)
    local message = { args = { name, text }, multiline = true }
    if role then
        message.tag = role.tag
        message.tagColor = colour(role.color)
        message.color = colour(role.color)
    end
    for key, value in pairs(fields or {}) do message[key] = value end

    local state = runHooks(src, message)
    if not state then return end
    deliver(message, state.route, state.ace, src, radius)
end

RegisterNetEvent('_chat:messageEntered', function(_, _, message)
    local src = source
    if not active then return end
    local text = cleanText(message)
    -- Commands never go out as text: the client runs them with ExecuteCommand.
    if not text or text == '' or text:sub(1, 1) == '/' then return end
    if not mayPost(src) then return end
    post(src, text, nil, tonumber(cfg.radius) or 0)
end)

-- qb-core and qbx_core cancel chatMessage for every text with a leading '/', whether anybody knows the command or not.
-- A cancelled event then says nothing about it, and the player would never get the hint. So after a cancellation: is
-- a bare '/' cancelled as well? No script takes that for a command of its own. Asked once, again when resources change.
local cancelsEverySlash = nil

local function slashAlwaysCancelled(src, name)
    if cancelsEverySlash == nil then
        TriggerEvent('chatMessage', src, name, '/')
        cancelsEverySlash = WasEventCanceled() and true or false
    end
    return cancelsEverySlash
end

-- A command no resource registered. Old scripts read commands from chatMessage and cancel it - so they get it
-- first, as with the cfx chat; CancelEvent keeps the runtime from printing its own "unknown command".
AddEventHandler('__cfx_internal:commandFallback', function(command)
    local src = source
    if not active or type(command) ~= 'string' then return end
    local name = GetPlayerName(src)
    if not name then return end

    TriggerEvent('chatMessage', src, name, '/' .. command)
    local cancelled = WasEventCanceled()
    if cfg.unknownCommands == 'chat' then
        -- A public line: whoever cancels it wants it kept out of the chat (a mistyped /login ...).
        if not cancelled then deliver({ args = { name, '/' .. command }, multiline = true }) end
    elseif not cancelled or slashAlwaysCancelled(src, name) then
        system(src, L('chat_unknown', command:match('^(%S+)') or command))
    end
    CancelEvent()
end)

-- ---------------------------------------------------------------------------
-- Command suggestions: what this player may run (ACE command.<name>), as the cfx chat sends them
-- ---------------------------------------------------------------------------

local initialised = {}
local lastInit = {}

-- the spellings of a restricted command count with the ACE of its English name (te_bridge knows them)
local function commandsFor(src) return TE.allowedCommands(src) end

RegisterNetEvent('te_hud:chat:init', function()
    local src = source
    if not active then return end
    local now = GetGameTimer()
    -- The client asks once per switch-on; more often is somebody hammering the server.
    if lastInit[src] and now - lastInit[src] < 5000 then return end
    lastInit[src] = now
    initialised[src] = true
    TriggerClientEvent('te_hud:chat:commands', src, commandsFor(src))
end)

-- An ACE was given or taken while the player is on the server (te_bridge/server/api/commandhelp.lua).
AddEventHandler('te_bridge:commandRightsChanged', function(src)
    if active and initialised[src] then TriggerClientEvent('te_hud:chat:commands', src, commandsFor(src)) end
end)

local refreshPending = false

local function refreshAll()
    if refreshPending or not active then return end
    refreshPending = true
    SetTimeout(1000, function()
        refreshPending = false
        if not active then return end
        for src in pairs(initialised) do
            TriggerClientEvent('te_hud:chat:commands', src, commandsFor(src))
        end
    end)
end

-- ---------------------------------------------------------------------------
-- Joins and leaves (Config.Chat.joins, off by default; convars chat_showJoins / chat_showQuits as with the cfx chat)
-- ---------------------------------------------------------------------------

if cfg.joins == true then
    AddEventHandler('playerJoining', function()
        local src = source
        if not active or GetConvarInt('chat_showJoins', 1) == 0 then return end
        local name = GetPlayerName(src)
        if name then system(-1, L('chat_joined', name)) end
    end)
end

AddEventHandler('playerDropped', function(reason)
    local src = source
    lastMessage[src], initialised[src], lastInit[src] = nil, nil, nil
    if not active or cfg.joins ~= true or GetConvarInt('chat_showQuits', 1) == 0 then return end
    local name = GetPlayerName(src)
    if name then system(-1, L('chat_left', name, tostring(reason or ''))) end
end)

-- ---------------------------------------------------------------------------
-- /me, /do, /ooc (Config.Chat.rp)
-- ---------------------------------------------------------------------------

local rpRegistered = false

local function registerRp()
    local rp = cfg.rp
    if rpRegistered or type(rp) ~= 'table' or rp.enabled ~= true then return end
    rpRegistered = true

    for _, kind in ipairs({ 'me', 'do', 'ooc' }) do
        local def = rp[kind]
        if type(def) == 'table' then
            TE.command(kind, {
                help = L('chat_' .. kind .. '_help'),
                params = { { name = L('chat_text'), help = L('chat_text_help') } },
            }, function(src, _, _, rest)
                if not active or src == 0 or rest == '' then return end
                local text = cleanText(rest)
                if not text or text == '' or not mayPost(src) then return end
                post(src, text, {
                    templateId = kind == 'ooc' and nil or 'te:action',
                    tag = L('chat_' .. kind .. '_tag'),
                    tagColor = colour(def.color),
                    color = colour(def.color),
                }, tonumber(def.radius) or 0)
            end)
        end
    end
end

-- ---------------------------------------------------------------------------
-- Exports, under the names of the cfx chat
-- ---------------------------------------------------------------------------

--- exports.te_hud:addMessage(target, message): target -1 = everybody, message a table or a string.
exports('addMessage', function(target, message)
    if not active then return end
    if type(message) == 'string' then message = { args = { message } } end
    if type(message) ~= 'table' then return end
    TriggerClientEvent('chat:addMessage', tonumber(target) or -1, message)
end)

--- exports.te_hud:registerMessageHook(function(source, message, hookRef) end)
exports('registerMessageHook', function(fn)
    hooks[#hooks + 1] = { fn = fn, resource = GetInvokingResource() or RESOURCE }
end)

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

local warned = {}

local function recheck()
    if cfg.enabled == false then return end
    local foreign = foreignChat()
    local now = foreign == nil
    if foreign and not warned[foreign] then
        warned[foreign] = true
        log('info', 'ForeignChat', ('%s is running: te_hud leaves the chat to it (Config.Chat.foreign).'):format(foreign))
    end
    if now == active then return end
    active = now
    if active then registerRp() end
end

AddEventHandler('onResourceStart', function(resource)
    cancelsEverySlash = nil
    if FOREIGN[resource] then recheck() end
    refreshAll()
end)

AddEventHandler('onResourceStop', function(resource)
    cancelsEverySlash = nil
    -- Hooks of a stopped resource would point nowhere.
    for i = #hooks, 1, -1 do
        if hooks[i].resource == resource then table.remove(hooks, i) end
    end
    if FOREIGN[resource] then SetTimeout(0, recheck) end
    if resource ~= RESOURCE then refreshAll() end
end)

recheck()
