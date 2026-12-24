-- File settings: config/config.default.lua with the operator's config/config.lua merged in, by te_bridge (export
-- loadConfig). Without te_bridge (not started yet) the defaults apply. The live part (Config.settings) is only the
-- start value: server/settings.lua is the one place that decides which settings count.

local FOLDER = 'config/'

local function defaults()
    local resource = GetCurrentResourceName()
    local source = LoadResourceFile(resource, FOLDER .. 'config.default.lua')
    local chunk = source and load(source, ('@%s/%sconfig.default.lua'):format(resource, FOLDER), 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

-- Maps the operator fills with keys of their own; te_bridge replaces lists as a whole anyway.
local WHOLE = { 'settings.business.jobs', 'settings.reasons', 'settings.invoices.recallGrade' }

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(GetCurrentResourceName(), FOLDER, WHOLE) end)
Config = (ok and type(loaded) == 'table') and loaded or defaults()
Config.locale = TE.setLocale(Config.locale)
TE.setCommands(Config.commands)

