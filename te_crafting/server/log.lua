-- Log entries through te_bridge (area log): a log script, Discord webhooks of te_bridge, and for warn/error the
-- console. This resource sends nothing itself.

Log = {}

local reported = false

local function write(level, event, actor, data, options)
    data = data or {}
    if level == 'debug' and not Config.debug then return end
    local ok = pcall(function() exports.te_bridge:log(event, level, actor, data, options) end)
    if ok then return end
    if not reported then
        reported = true
        print(('[%s] te_bridge log is not reachable, warnings only in the console'):format(GetCurrentResourceName()))
    end
    if level == 'warn' or level == 'error' or Config.debug then
        print(('[%s] %s %s: %s'):format(GetCurrentResourceName(), level, event, tostring(data.message or '')))
    end
end

function Log.debug(event, actor, data) write('debug', event, actor, data) end
function Log.info(event, actor, data, options) write('info', event, actor, data, options) end
function Log.warn(event, actor, data) write('warn', event, actor, data) end
function Log.error(event, actor, data) write('error', event, actor, data) end

--- A request no honest client sends (unknown recipe, wrong workbench, runs out of range). Logged, never trusted.
function Log.suspicious(src, reason, data)
    data = data or {}
    data.reason = reason
    data.message = ('suspicious request from %s: %s'):format(tostring(src), reason)
    write('warn', 'CraftSuspicious', src, data)
end
