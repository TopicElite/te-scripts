Garage = Garage or {}

local LEVELS = { debug = 1, info = 2, warn = 3, error = 4 }
local NAMES = { 'debug', 'info', 'warn', 'error' }

local cfg = Config.Log or {}
local resource = GetCurrentResourceName()
local reported = false

local function send(event, level, actor, data)
    local ok, err = pcall(function() exports.te_bridge:log(event, NAMES[level], actor, data) end)
    if ok then return true end

    if not reported then
        reported = true
        print(('[%s] no log script reachable (te_bridge area log), messages only in the console: %s'):format(resource, tostring(err)))
    end

    return false
end

local function write(level, event, actor, data)
    if send(event, level, actor, data) then return end
    if level >= LEVELS.warn then print(('[%s] %s'):format(resource, data.message)) end
end

local function format(fmt, ...)
    if type(fmt) ~= 'string' then fmt = tostring(fmt) end
    if select('#', ...) == 0 then return (fmt:gsub('[\r\n]+', ' ')) end

    local ok, result = pcall(string.format, fmt, ...)
    if not ok then return (fmt:gsub('[\r\n]+', ' ')) end
    return (result:gsub('[\r\n]+', ' '))
end

local function emit(level, fmt, ...)
    local message = format(fmt, ...)
    local who = message:match('player=.-%(([%w:]+)%)')
    local actor = tonumber(who) or (who and who:find('^char') and who) or nil

    write(level, 'ServerLog', actor, {
        message = message,
        plate   = message:match('plate=%[([^%]]*)%]'),
        garage  = message:match('garage=([%w_%-]+)'),
    })
end

Garage.Logger = {}

function Garage.Logger.Debug(fmt, ...) emit(LEVELS.debug, fmt, ...) end
function Garage.Logger.Info(fmt, ...)  emit(LEVELS.info,  fmt, ...) end
function Garage.Logger.Warn(fmt, ...)  emit(LEVELS.warn,  fmt, ...) end
function Garage.Logger.Error(fmt, ...) emit(LEVELS.error, fmt, ...) end

local clientCfg = cfg.client or {}
local clientMaxLines  = clientCfg.maxLines or 40
local clientWindowMs  = clientCfg.windowMs or 10000
local clientMaxLength = clientCfg.maxLength or 300
local budget = {}

if clientCfg.enabled then
    RegisterNetEvent('te_garage:clientLog', function(text)
        local src = source
        if type(text) ~= 'string' or text == '' then return end

        local now = GetGameTimer()
        local b = budget[src]
        if not b or now - b.start >= clientWindowMs then
            b = { start = now, used = 0, warned = false }
            budget[src] = b
        end

        b.used = b.used + 1
        if b.used > clientMaxLines then
            if not b.warned then
                b.warned = true
                write(LEVELS.debug, 'ClientLogBudget', src, {
                    message  = ('[client] %s (%s) over log budget (%d/%ds), dropping the rest')
                        :format(GetPlayerName(src) or '?', tostring(src), clientMaxLines, clientWindowMs // 1000),
                    limit    = clientMaxLines,
                    windowMs = clientWindowMs,
                })
            end
            return
        end

        local message = text:gsub('[\r\n]+', ' '):sub(1, clientMaxLength)
        write(LEVELS.debug, 'ClientLog', src, {
            message = message,
            plate   = message:match('plate=%[([^%]]*)%]'),
        })
    end)

    AddEventHandler('playerDropped', function()
        budget[source] = nil
    end)
end
