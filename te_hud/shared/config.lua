-- Settings: config/config.default.lua + optional config/config.lua, merged by te_bridge (export loadConfig).
-- Without te_bridge (not started yet) the defaults apply.

local function defaults()
    local source = LoadResourceFile(GetCurrentResourceName(), 'config/config.default.lua')
    local chunk = source and load(source, '@te_hud/config/config.default.lua', 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(GetCurrentResourceName(), 'config/') end)
Config = (ok and type(loaded) == 'table') and loaded or defaults()

-- Disabled as a set, the code asks Config.Disabled[name]
local disabled = {}
for _, name in ipairs(Config.Disabled or {}) do disabled[name] = true end
Config.Disabled = disabled

-- Before the language is shortened: 'en-US' has its own date and time.
local date = type(Config.Date) == 'table' and Config.Date or {}
local datePattern, dateOk = DateTime.resolve('date', date.format, Config.Locale)
local timePattern, timeOk = DateTime.resolve('time', date.time, Config.Locale)
Config.DatePattern, Config.TimePattern = datePattern, timePattern
Config.DateProblems = {}
if not dateOk then Config.DateProblems[#Config.DateProblems + 1] = 'Date.format' end
if not timeOk then Config.DateProblems[#Config.DateProblems + 1] = 'Date.time' end

Config.Locale = TE.setLocale(Config.Locale)
