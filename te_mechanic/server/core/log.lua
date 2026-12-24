Log = {}

local LEVELS = { off = math.huge, debug = 1, info = 2, warn = 3, error = 4 }
local NAMES = { 'debug', 'info', 'warn', 'error' }

local PREFIX = '[te_mechanic]'

local cfg = Config.Log or {}
local reported = false

local function send(event, level, actor, data)
    local ok, err = pcall(function() exports.te_bridge:log(event, NAMES[level], actor, data) end)
    if ok then return true end

    if not reported then
        reported = true
        print(('%s no log script reachable (te_bridge area log), messages only in the console: %s'):format(PREFIX, tostring(err)))
    end

    return false
end

local function write(level, event, actor, data)
    if send(event, level, actor, data) then return end
    if level >= LEVELS.warn then print(('%s %s %s'):format(PREFIX, NAMES[level]:upper(), data.message)) end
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

    write(level, 'ServerLog', nil, {
        message = message,
        order   = tonumber(message:match('#(%d+)')),
    })
end

function Log.debug(message, ...) emit(LEVELS.debug, message, ...) end
function Log.info(message, ...)  emit(LEVELS.info,  message, ...) end
function Log.warn(message, ...)  emit(LEVELS.warn,  message, ...) end
function Log.error(message, ...) emit(LEVELS.error, message, ...) end

local EVENTS = {
    ['Admin tuning']             = 'AdminTuning',
    ['Vehicle scrapped']         = 'VehicleScrapped',
    ['New order']                = 'OrderCreated',
    ['Order declined']           = 'OrderDeclined',
    ['Order cancelled']          = 'OrderCancelled',
    ['Invoice']                  = 'OrderBilled',
    ['Custody ended']            = 'CustodyEnded',
    ['Released for pickup']      = 'PickupReleased',
    ['Vehicle handed over']      = 'VehicleHandedOver',
    ['Picked up']                = 'VehiclePickedUp',
}

local KEYS = {
    Services = 'services', Workshop = 'workshop', Mechanic = 'mechanic', Customer = 'customer',
    Vehicle = 'plate', Total = 'total', Amount = 'amount', Billed = 'billed', Route = 'route', By = 'by',
}

-- Order and billing events. They go to the log area of te_bridge like every other line; whichever log
-- script runs there (Discord, Loki, ...) decides where they end up. Only te_bridge talks HTTP.
function Log.webhook(title, description, fields)
    local data = { title = title, description = description, order = tonumber(tostring(description or ''):match('^#(%d+)')) }

    for _, field in ipairs(fields or {}) do
        local key = KEYS[field.name] or field.name
        local value = field.value
        if key ~= 'plate' and type(value) == 'string' and value:match('^%-?%d+%.?%d*$') then value = tonumber(value) end
        data[key] = value
    end

    send(EVENTS[title] or 'Webhook', LEVELS.info, nil, data)
end

local clientCfg = cfg.client or {}
local clientMaxLines = clientCfg.maxLines or 60
local clientWindowMs = clientCfg.windowMs or 10000
local clientMaxLen   = clientCfg.maxLength or 300

local budget = {}

if clientCfg.enabled then
    RegisterNetEvent('te_mechanic:clientLog', function(level, text)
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

        -- The client names the level; a modified client must not reach the warn/error channels (console, Discord).
        local lvl = LEVELS[level]
        if not lvl or lvl == LEVELS.off then lvl = LEVELS.debug end
        if lvl > LEVELS.info then lvl = LEVELS.info end

        local message = text:gsub('[\r\n]+', ' '):sub(1, clientMaxLen)
        write(lvl, 'ClientLog', src, {
            message = message,
            order   = tonumber(message:match('#(%d+)')),
        })
    end)

    AddEventHandler('playerDropped', function()
        budget[source] = nil
    end)
end
