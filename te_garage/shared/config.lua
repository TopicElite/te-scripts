-- Settings. config/config.default.lua + optional config/config.lua, merged by te_bridge (export loadConfig).
-- Without te_bridge (not started yet) the defaults apply. The files are plain data: this file turns the points
-- into vectors, sets the language (global L) and fills the labels left empty with the texts from locales/.
-- shared/garages.lua runs after this file and adds Config.Garages (config/garages.lua or the shipped example).

local FOLDER = 'config/'

-- Maps the operator's file replaces as a whole: they are filled with own keys (category numbers, garage ids).
local WHOLE = { 'BlipCategoryLabels', 'GaragePeds.overrides', 'Halls.assign', 'ExistingVehicles.legacyGarages' }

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
                t[key] = vector4(value.x + 0.0, value.y + 0.0, value.z + 0.0, value.w + 0.0)
            elseif isVector and value.w == nil and count == 3 then
                t[key] = vector3(value.x + 0.0, value.y + 0.0, value.z + 0.0)
            else
                vectors(value)
            end
        end
    end
    return t
end

local ok, loaded = pcall(function()
    return exports.te_bridge:loadConfig(GetCurrentResourceName(), FOLDER, WHOLE)
end)
Config = vectors((ok and type(loaded) == 'table' and next(loaded) ~= nil) and loaded or defaults())

Config.Locale = TE.setLocale(Config.Locale)
L = TE.locale

for category, label in pairs(Config.BlipCategoryLabels or {}) do
    if label == '' then Config.BlipCategoryLabels[category] = L('blip_category_garages') end
end

local door = Config.Lockpick and Config.Lockpick.door
if door and door.label == '' then door.label = L('target_lockpick') end
