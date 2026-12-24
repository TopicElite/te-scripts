-- Events of te_carsteal for the log of the server (te_bridge area `log`, e.g. a Discord or Grafana
-- logger of the operator).
--
--   Report.Log('OrderTaken', src, 'vehicle', label, 'plate', plate)
--
--   event   name of the event (te_carsteal.<event> in the log)
--   actor   who did it: a server id, the id of a character that is not online, or nil for the server
--   ...     field name and value in turn; a value nil leaves the field out

Report = {}

local bridge = exports.te_bridge

--- Amount as the windows show it: currency and separators of the UI theme.
function Report.Money(amount) return TE.money(amount) end

function Report.Log(event, actor, ...)
    local data = {}
    local args = table.pack(...)
    for i = 1, args.n, 2 do
        local key, value = args[i], args[i + 1]
        if key ~= nil and value ~= nil then data[tostring(key)] = value end
    end

    if type(actor) == 'string' then
        data.character = actor
        actor = FW.GetSource(actor)
    end

    pcall(function() bridge:log('te_carsteal.' .. event, 'info', actor, data) end)
end
