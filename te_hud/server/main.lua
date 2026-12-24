--- Server side: send messages to players and show txAdmin events. The display itself is on the client
--- (client/core/exports.lua).

local L = TE.locale

-- Log levels follow the te_bridge rule: warn only when an admin has to act (te_bridge prints it to the console),
-- info goes to the log script only. Without te_bridge a warning still reaches the console.
local function log(level, event, message)
    local ok = pcall(function() exports.te_bridge:log(event, level, nil, { message = message }) end)
    if not ok and (level == 'warn' or level == 'error') then print(('^3[te_hud] %s^7'):format(message)) end
end

for _, key in ipairs(Config.DateProblems or {}) do
    log('warn', 'DatePattern', ("Config.%s is neither a preset nor a usable pattern, 'auto' applies (see "
        .. 'config/config.default.lua)'):format(key))
end

--- exports.te_hud:Notify(src, title, message, kind, timeout)
local function notify(src, title, message, kind, timeout)
    src = tonumber(src)
    if not src then return false end
    TriggerClientEvent('te_hud:notify', src, { title = title, text = message, kind = kind, duration = timeout })
    return true
end

--- exports.te_hud:Announce(src or -1, title, message, timeout)
local function announce(src, title, message, timeout)
    src = tonumber(src)
    if not src then return false end
    TriggerClientEvent('te_hud:announce', src, title, message, timeout)
    return true
end

exports('Notify', notify)
exports('Announce', announce)

-- ---------------------------------------------------------------------------
-- txAdmin: a restart and an announcement go to everybody as an announcement, a direct message to the one
-- player. The events are server local (AddEventHandler without RegisterNetEvent), no client can trigger them.
-- ---------------------------------------------------------------------------

local tx = Config.TxAdmin

if tx.restart.enabled then
    AddEventHandler('txAdmin:events:scheduledRestart', function(data)
        if type(data) ~= 'table' or not data.translatedMessage then return end
        announce(-1, L('tx_restart'), data.translatedMessage, tx.restart.duration)
    end)
end

if tx.announcement.enabled then
    AddEventHandler('txAdmin:events:announcement', function(data)
        if type(data) ~= 'table' or not data.message then return end
        announce(-1, L('tx_announcement', data.author or 'txAdmin'), data.message, tx.announcement.duration)
    end)
end

if tx.directMessage.enabled then
    AddEventHandler('txAdmin:events:playerDirectMessage', function(data)
        if type(data) ~= 'table' or not data.message or not data.target then return end
        notify(data.target, L('tx_direct', data.author or 'txAdmin'), data.message, 'info', tx.directMessage.duration)
    end)
end

-- ---------------------------------------------------------------------------
-- Another HUD next to te_hud (Config.ForeignHuds): both would switch the minimap and make it flicker. The client
-- (client/modules/minimap.lua) then leaves the minimap alone; here only the warning for the operator.
-- ---------------------------------------------------------------------------

local foreignHuds = {}
for _, name in ipairs(Config.ForeignHuds or {}) do foreignHuds[name] = true end
local warned = {}

local function warnForeignHud(name)
    if warned[name] then return end
    warned[name] = true
    log('warn', 'ForeignHud', ('%s is running as well: te_hud leaves the minimap to it (ForeignHuds in the config).'
        .. ' Two HUDs draw over each other - run only one of them.'):format(name))
end

CreateThread(function()
    for name in pairs(foreignHuds) do
        local state = GetResourceState(name)
        if state == 'started' or state == 'starting' then warnForeignHud(name) end
    end
end)

AddEventHandler('onResourceStart', function(resource)
    if foreignHuds[resource] then warnForeignHud(resource) end
end)
