Log = {}

-- What the client sees, NOBODY else sees.
--
-- Half of what goes wrong in a work step is decided on the player's machine:
-- whether the standing spot was found from the vehicle bones, whether a prop
-- is loaded, why a chain was aborted. At best that ended up in the player's
-- F8 console - which is gone by the time a support case comes in, just like
-- the server console.
--
-- So every line also goes to the server and lands there in its own file
-- (server/core/log.lua). See emit() below for when it is sent.

local PREFIX = '[te_mechanic]'
local LABEL = { debug = 'DEBUG', info = 'INFO', warn = 'WARN', error = 'ERROR' }

-- Brake against our own mistakes: a log line in a loop with Wait(0) would be
-- sixty network events per second. The server has its own budget per player,
-- but the first barrier belongs where the line is created.
local WINDOW_MS = 10000
local MAX_LINES = 60

local windowStart, used = 0, 0

local function budgetLeft()
    local now = GetGameTimer()

    if now - windowStart >= WINDOW_MS then
        windowStart, used = now, 0
    end

    used = used + 1
    return used <= MAX_LINES
end

local function format(fmt, ...)
    if type(fmt) ~= 'string' then fmt = tostring(fmt) end
    if select('#', ...) == 0 then return fmt end

    local ok, result = pcall(string.format, fmt, ...)
    return ok and result or fmt
end

--- The F8 CONSOLE depends on 'Config.Debug', the file does not.
---
--- The client sends its lines to the server even with the debug switch off -
--- they land in the client file there (server/core/log.lua). Tying both to
--- one switch left nothing to look at for support cases in live operation.
---
--- Printing only happens with Debug: the F8 console belongs to the player,
--- and anyone not developing does not want to read another resource's lines
--- there.
---
--- The budget stays the brake - and it ALWAYS applies, not only while
--- developing. The whole path can be switched off with
--- 'Config.Log.client.enabled' on the server.
local function emit(level, fmt, ...)
    local message = format(fmt, ...)

    if Config.Debug then
        print(('%s %s %s'):format(PREFIX, LABEL[level] or '?', message))
    end

    if not budgetLeft() then return end

    TriggerServerEvent('te_mechanic:clientLog', level, message)
end

function Log.debug(fmt, ...) emit('debug', fmt, ...) end
function Log.info(fmt, ...)  emit('info',  fmt, ...) end
function Log.warn(fmt, ...)  emit('warn',  fmt, ...) end
function Log.error(fmt, ...) emit('error', fmt, ...) end
