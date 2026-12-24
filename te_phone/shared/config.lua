-- Settings. config.default.lua + optional config.lua, merged by te_bridge (export loadConfig). Without
-- te_bridge (not started yet) the defaults apply.

local function defaults()
    local source = LoadResourceFile(GetCurrentResourceName(), 'config.default.lua')
    local chunk = source and load(source, '@te_phone/config.default.lua', 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(GetCurrentResourceName(), '') end)
Config = (ok and type(loaded) == 'table') and loaded or defaults()
Config.locale = TE.setLocale(Config.locale)

-- positions are plain lists { x, y, z } in the file (the loader has no vector3)
local function vec(value)
    if type(value) ~= 'table' then return value end
    return vector3(tonumber(value[1] or value.x) or 0.0, tonumber(value[2] or value.y) or 0.0, tonumber(value[3] or value.z) or 0.0)
end

Config.prop.pos, Config.prop.rot = vec(Config.prop.pos), vec(Config.prop.rot)
Config.anim.selfie.offset = vec(Config.anim.selfie.offset)
for i, tower in ipairs(Config.towers or {}) do Config.towers[i] = vec(tower) end
Config.towers = Config.towers or {}
