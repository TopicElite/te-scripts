-- Events of the heist for a log script (te_bridge area log): contract, breach, alarm, loot, sale.
--
--   Audit.Log('GoodsSold', src, 'pieces', 4, 'earned', 12500)
--
--   event   name of the event (Config.Audit.events switches single events off)
--   actor   who did it: a server id, the character id of someone offline, or nil for the server itself
--   ...     alternately field name and value; a nil value leaves the field out
--
-- Without a log script nothing is written; the console only shows the events in debug mode.

Audit = {}

local bridge = exports.te_bridge

--- Amount as the windows show it: currency and separators of the UI theme.
function Audit.Money(amount) return TE.money(amount) end

--- A point in time as shown in the game (format from the locale).
function Audit.When(timestamp)
    timestamp = tonumber(timestamp)
    if not timestamp then return nil end
    return os.date(TE.locale('date_format') or '%Y-%m-%d %H:%M', timestamp)
end

function Audit.Log(event, actor, ...)
    if Config.Audit and Config.Audit.events and Config.Audit.events[event] == false then return end
    local data = {}
    local n = select('#', ...)
    for i = 1, n, 2 do
        local key, value = select(i, ...)
        if key ~= nil and value ~= nil then data[tostring(key)] = value end
    end
    if type(actor) == 'number' then
        data.character = FW.GetIdentifier(actor)
        data.name = FW.GetName(actor)
    end
    Log.Debug('te_humanelabs:audit', '%s %s', event, json.encode(data))
    bridge:log(event, 'info', actor, data)
end
