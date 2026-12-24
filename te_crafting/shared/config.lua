-- Settings: config/config.default.lua + optional config/config.lua, merged by te_bridge (export loadConfig).
-- Without te_bridge (not started yet) the defaults apply. The catalog maps are replaced as a whole, so an operator
-- who lists own workbenches does not keep the defaults' entries.

local FOLDER = 'config/'
local WHOLE = { 'catalog.categories', 'catalog.recipes', 'catalog.workbenches', 'jobTypes.jobs' }

local function defaults()
    local resource = GetCurrentResourceName()
    local source = LoadResourceFile(resource, FOLDER .. 'config.default.lua')
    local chunk = source and load(source, ('@%s/%sconfig.default.lua'):format(resource, FOLDER), 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

local ok, loaded = pcall(function()
    return exports.te_bridge:loadConfig(GetCurrentResourceName(), FOLDER, WHOLE)
end)
Config = (ok and type(loaded) == 'table') and loaded or defaults()
Config.locale = TE.setLocale(Config.locale)
Config.range = type(Config.range) == 'table' and Config.range or {}
Config.range.open = tonumber(Config.range.open) or 3.0
Config.range.work = math.max(Config.range.open, tonumber(Config.range.work) or 15.0)
TE.setCommands(type(Config.commands) == 'table' and Config.commands or {})
