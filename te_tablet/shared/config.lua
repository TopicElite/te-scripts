-- Settings. config.default.lua + optional config.lua, merged by te_bridge (export loadConfig). Without
-- te_bridge (not started yet) the defaults apply.

local function defaults()
    local source = LoadResourceFile(GetCurrentResourceName(), 'config.default.lua')
    local chunk = source and load(source, '@te_tablet/config.default.lua', 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(GetCurrentResourceName(), '') end)
Config = (ok and type(loaded) == 'table') and loaded or defaults()

Config.Locale = TE.setLocale(Config.Locale)

-- positions are plain lists { x, y, z } in the file (the loader has no vector3)
local function vec(value)
    if type(value) ~= 'table' then return value end
    return vector3(tonumber(value[1] or value.x) or 0.0, tonumber(value[2] or value.y) or 0.0, tonumber(value[3] or value.z) or 0.0)
end

Config.Prop.pos, Config.Prop.rot = vec(Config.Prop.pos), vec(Config.Prop.rot)
for _, shop in pairs(Config.Workshops or {}) do
    if shop.coords then shop.coords = vec(shop.coords) end
end
