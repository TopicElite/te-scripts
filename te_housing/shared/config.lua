-- Settings. config/config.default.lua + optional config/config.lua, merged by te_bridge (export loadConfig).
-- Without te_bridge (not started yet) the defaults apply. The files are plain data; this file turns the points into
-- vectors, keys the interiors by id and adds Config.Shells.find.

local FOLDER = 'config/'

local function defaults()
    local resource = GetCurrentResourceName()
    local source = LoadResourceFile(resource, FOLDER .. 'config.default.lua')
    local chunk = source and load(source, ('@%s/%sconfig.default.lua'):format(resource, FOLDER), 't', {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == 'table' and result or {}
end

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(GetCurrentResourceName(), FOLDER) end)
Config = (ok and type(loaded) == 'table' and next(loaded) ~= nil) and loaded or defaults()

--- { x, y, z[, w] } as vector3/vector4, anything else unchanged.
local function toVector(point)
    if type(point) ~= 'table' or not point.x then return point end
    if point.w then return vector4(point.x + 0.0, point.y + 0.0, point.z + 0.0, point.w + 0.0) end
    return vector3(point.x + 0.0, point.y + 0.0, point.z + 0.0)
end

-- Interiors: a list in the file (a map would lose new names in the merge), by id here as the code reads them.
local interiors = {}
for _, row in ipairs(Config.Interiors or {}) do
    if type(row) == 'table' and row.id then
        local interior = {}
        for key, value in pairs(row) do
            if key ~= 'id' then
                if type(value) == 'table' and value[1] then
                    local list = {}
                    for i, point in ipairs(value) do list[i] = toVector(point) end
                    interior[key] = list
                else
                    interior[key] = toVector(value)
                end
            end
        end
        interiors[row.id] = interior
    end
end
Config.Interiors = interiors

Config.Shells = Config.Shells or { list = {} }

--- The row of a shell, or nil.
function Config.Shells.find(id)
    for _, shell in ipairs(Config.Shells.list or {}) do
        if shell.id == id then return shell end
    end

    return nil
end

-- Shells are optional: a shell whose model is not streamed (its pack is not installed or not started) falls out of
-- every list. Only the client can tell; on the server every shell counts as there. Checked on every call, because
-- the pack may start after this resource.
local isServer = IsDuplicityVersion()

--- true when the game knows the model of the shell (always true on the server).
function Config.Shells.available(shell)
    if isServer then return true end
    return shell ~= nil and IsModelInCdimage(joaat(shell.id))
end

--- The rows of Config.Shells.list whose model exists, in the order of the config.
function Config.Shells.usable()
    local out = {}
    for _, shell in ipairs(Config.Shells.list or {}) do
        if Config.Shells.available(shell) then out[#out + 1] = shell end
    end

    return out
end
