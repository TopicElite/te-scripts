-- Settings. config/config.default.lua + optional config/config.lua, merged by te_bridge (export loadConfig).
-- Without te_bridge (not started yet) the defaults apply. The files are plain data: this file turns the points
-- into vectors and the model references '@<key>' into the model names of Config.Models.

local FOLDER = 'config/'

-- Maps the operator's file replaces as a whole: they are filled with own keys (workshop ids, vehicle models).
local WHOLE = { 'Workshops', 'Pricing.vehicleValues', 'LegacyItems' }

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
Config = (ok and type(loaded) == 'table' and next(loaded) ~= nil) and loaded or defaults()
-- Short language code (te_bridge lib): de-DE → de.
Config.Locale = TE.languageCode(Config.Locale)

local models = Config.Models or {}

--- Points { x, y, z[, w] } (only these keys, all numbers) become vector3/vector4, '@<key>' the model
--- Config.Models[key]; everything else is walked into.
local function prepare(t)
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
                prepare(value)
            end
        elseif type(value) == 'string' and value:sub(1, 1) == '@' and t ~= models then
            local model = models[value:sub(2)]
            if model then
                t[key] = model
            else
                print(('^3[te_mechanic] config: unknown model %s, Config.Models has no key %s^0'):format(value, value:sub(2)))
            end
        end
    end
    return t
end

--- A workshop with `anchor = { x, y, z, w }` writes its points relative to it: `{ right = , forward = , up = ,
--- turn = }` (metres to the right of and ahead of the anchor heading, height above the anchor, heading relative to
--- it). Moving or turning the anchor moves the whole workshop, which is what a correction in game needs. Global for
--- the tests.
function WorkshopAnchor(workshop)
    local anchor = type(workshop) == 'table' and workshop.anchor
    if type(anchor) ~= 'table' or type(anchor.x) ~= 'number' or type(anchor.y) ~= 'number' then return workshop end

    local heading = anchor.w or 0.0
    local angle = math.rad(heading)
    -- GTA headings turn anticlockwise from north: ahead is (-sin, cos), right is (cos, sin)
    local fx, fy = -math.sin(angle), math.cos(angle)
    local rx, ry = math.cos(angle), math.sin(angle)

    local function walk(t)
        for key, value in pairs(t) do
            if type(value) == 'table' and value ~= anchor then
                if type(value.right) == 'number' or type(value.forward) == 'number' then
                    local right, forward = value.right or 0.0, value.forward or 0.0
                    local point = {
                        x = anchor.x + right * rx + forward * fx,
                        y = anchor.y + right * ry + forward * fy,
                        z = (anchor.z or 0.0) + (value.up or 0.0),
                    }
                    if type(value.turn) == 'number' then point.w = (heading + value.turn) % 360.0 end
                    t[key] = point
                else
                    walk(value)
                end
            end
        end
    end

    walk(workshop)
    return workshop
end

for _, workshop in pairs(Config.Workshops or {}) do WorkshopAnchor(workshop) end

prepare(Config)
