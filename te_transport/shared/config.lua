-- Settings: config.default.lua with the operator's config.lua merged in, by te_bridge
-- (export loadConfig, the same layout as te_jobs). Without te_bridge (not started yet) the defaults apply.
-- The files are plain data: coordinates are written { x =, y =, z = [, w =] } and become vector3/vector4
-- here, so the rest of the resource gets the vectors it works with.

local FOLDER = ''

local function defaults()
    local resource = GetCurrentResourceName()
    local source = LoadResourceFile(resource, FOLDER .. 'config.default.lua')
    local chunk = source and load(source, ('@%s/%sconfig.default.lua'):format(resource, FOLDER), 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

--- Tables with exactly x, y, z (and w) as numbers become vector3 (vector4); others are walked into.
local function vectors(t)
    for key, value in pairs(t) do
        if type(value) == 'table' then
            local count = 0
            for _ in pairs(value) do count = count + 1 end
            local isVector = type(value.x) == 'number' and type(value.y) == 'number' and type(value.z) == 'number'
            if isVector and type(value.w) == 'number' and count == 4 then
                t[key] = vector4(value.x, value.y, value.z, value.w)
            elseif isVector and value.w == nil and count == 3 then
                t[key] = vector3(value.x, value.y, value.z)
            else
                vectors(value)
            end
        end
    end
    return t
end

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(GetCurrentResourceName(), FOLDER) end)
Config = vectors((ok and type(loaded) == 'table') and loaded or defaults())

-- Highest defined level, worked out from Config.Levels (add [5] = …, [6] = … as you like).
Config.MaxLevel = 0
for lvl in pairs(Config.Levels or {}) do
    if lvl > Config.MaxLevel then Config.MaxLevel = lvl end
end
