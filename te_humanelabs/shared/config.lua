-- Settings: config.default.lua with the operator's config.lua merged in by te_bridge (export loadConfig).
-- Without te_bridge (not started yet) the defaults apply. Coordinate tables { x, y, z, w } become vectors.

local function defaults()
    local source = LoadResourceFile(GetCurrentResourceName(), 'config.default.lua')
    local chunk = source and load(source, '@te_humanelabs/config.default.lua', 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

--- { x, y } / { x, y, z } / { x, y, z, w } (only these keys, all numbers) → vector2/3/4, everywhere in t.
local function vectorize(t)
    for key, value in pairs(t) do
        if type(value) == 'table' then
            local n, ok = 0, true
            for k, v in pairs(value) do
                n = n + 1
                if (k ~= 'x' and k ~= 'y' and k ~= 'z' and k ~= 'w') or type(v) ~= 'number' then ok = false break end
            end
            if ok and value.x and value.y then
                if value.w and value.z and n == 4 then t[key] = vector4(value.x, value.y, value.z, value.w)
                elseif value.z and n == 3 then t[key] = vector3(value.x, value.y, value.z)
                elseif n == 2 then t[key] = vector2(value.x, value.y)
                else vectorize(value) end
            else
                vectorize(value)
            end
        end
    end
    return t
end

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(GetCurrentResourceName(), '') end)
Config = vectorize((ok and type(loaded) == 'table') and loaded or defaults())

Config.Locale = TE.setLocale(Config.Locale)
