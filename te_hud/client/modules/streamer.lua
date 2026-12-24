--- Streamer mode: ONE switch for everything that plays music of other players. te_hud keeps the state (KVP,
--- survives reconnects and restarts) and sets every part FIXED on or off by triggering the local client events
--- in Config.StreamerEvents with (on) - its own event te_hud:streamerMode always.
---
--- Use: radial menu -> streamer mode, or the command /streamermode (name: Config.Commands). Exports SetStreamerMode(on),
--- ToggleStreamerMode(), IsStreamerMode().

local KVP = 'te_hud:streamer'

local on = GetResourceKvpInt(KVP) == 1
local applied = nil   -- what went out last (nil = never)

local function apply(force)
    if applied == on and not force then return end
    applied = on
    for _, event in ipairs(Config.StreamerEvents or {}) do TriggerEvent(event, on) end
    TriggerEvent('te_hud:streamerMode', on)
end

local function set(value)
    value = value == true
    if value == on then return on end

    on = value
    SetResourceKvpInt(KVP, on and 1 or 0)
    apply(true)

    Hud.notifyData({
        title = TE.locale('streamer_title'),
        text  = on and TE.locale('streamer_on') or TE.locale('streamer_off'),
        kind  = on and 'success' or 'info',
    })
    return on
end

local function toggle()
    return set(not on)
end

Hud.toggleStreamer = toggle

exports('SetStreamerMode', set)
exports('ToggleStreamerMode', toggle)
exports('IsStreamerMode', function() return on end)

TE.command('streamermode', toggle)

-- Set the stored state after the character loaded, and again when a resource starts (it does not know the
-- state then).
Hud.on('loaded', function(loaded)
    if loaded and on then SetTimeout(3000, function() apply(true) end) end
end)

AddEventHandler('onClientResourceStart', function()
    if on then SetTimeout(2000, function() apply(true) end) end
end)
