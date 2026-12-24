-- Normalizes garage definitions from other resources.
--
-- Garages come from two sources: fixed from config/garages.lua and at
-- runtime through exports['te_garage']:RegisterGarage (currently te_housing
-- for house garages). For the second source we do not know the shape of the
-- coordinates: across a resource boundary a vector3 can become
-- `{ x = , y = , z = }` depending on the call path, and housing scripts name
-- the heading `w`, `h` or `heading`.
--
-- So everything foreign goes through this file – afterwards a registered
-- garage looks exactly like one from the config, and the rest of the code
-- does not need to know where it came from.

local VALID_TYPES = { car = true, boat = true, air = true }

--- Reads coordinates from vector3/vector4/table. Returns x, y, z, heading.
local function coordParts(v)
    if v == nil then return nil end

    local ok, x, y, z = pcall(function() return v.x, v.y, v.z end)
    if not ok or not tonumber(x) or not tonumber(y) or not tonumber(z) then return nil end

    -- w (vector4), h and heading (housing scripts) mean the same.
    local okH, w = pcall(function() return v.w or v.h or v.heading end)
    return tonumber(x) + 0.0, tonumber(y) + 0.0, tonumber(z) + 0.0,
           (okH and tonumber(w) or 0.0) + 0.0
end

function GarageToVec3(v)
    local x, y, z = coordParts(v)
    if not x then return nil end
    return vector3(x, y, z)
end

function GarageToVec4(v)
    local x, y, z, h = coordParts(v)
    if not x then return nil end
    return vector4(x, y, z, h)
end

--- Checks a foreign definition and converts it to our format.
--- Returns the definition, or nil + reason.
---
--- label, type and at least one spawn point are required – without one a
--- vehicle could be stored but never taken out again.
function GarageNormalizeDef(def)
    if type(def) ~= 'table' then return nil, 'bad_definition' end

    local label = type(def.label) == 'string' and def.label:gsub('[%c]', ''):sub(1, 64) or ''
    if label == '' then return nil, 'bad_label' end

    local vehType = def.type or 'car'
    if not VALID_TYPES[vehType] then return nil, 'bad_type' end

    -- A single point is allowed: a house garage has exactly one.
    --
    -- Only real tables may be indexed. A vector4 throws on rawSpawn[1], and
    -- the uncaught error escapes the RegisterGarage export – the calling
    -- resource then only sees a meaningless
    -- "An error occurred while calling export".
    local rawSpawn = def.spawn
    if rawSpawn ~= nil then
        local isList = type(rawSpawn) == 'table' and rawSpawn[1] ~= nil
        if not isList then rawSpawn = { rawSpawn } end
    end

    local spawn = {}
    for _, s in ipairs(rawSpawn or {}) do
        local v = GarageToVec4(s)
        if v then spawn[#spawn+1] = v end
    end
    if #spawn == 0 then return nil, 'no_spawn' end

    -- Without coords we fall back to the first spawn point: they are only
    -- used for the location display and the waypoint in the "My vehicles"
    -- tab, the spot in front of the garage is enough.
    local coords = GarageToVec3(def.coords) or GarageToVec3(spawn[1])

    -- 'house'   behaves like a private garage: only the caller's own
    --           vehicles are visible.
    -- 'custody' behaves like the impound lot: no ownership filter, so a
    --           workshop can keep a customer vehicle and hand it out again.
    --           Who may use it is still decided solely by the
    --           HasGarageAccess export of the registering resource.
    local kind = (def.kind == 'custody') and 'custody' or 'house'

    -- Should te_garage draw this garage ITSELF?
    --
    -- Not by default, on purpose: te_housing registers many house garages
    -- without knowing about this option. If it applied automatically, every
    -- player would see a blip for every foreign house garage, and the map
    -- becomes useless fastest when it is cluttered.
    --
    -- Whoever wants it asks explicitly:
    --
    --   draw = { marker = true, blip = { sprite = 357, color = 3, scale = 0.5 } }
    --
    -- 'marker' draws the ground marker and the E-key interaction like a
    -- garage from the config. 'blip' is independent of it: a garage can be
    -- on the map without a marker, and vice versa.
    --
    -- IMPORTANT: this only decides about DRAWING. Who may use the garage is
    -- still decided solely by Garage.CanAccess and thus by the
    -- HasGarageAccess export of the registering resource. A blip someone sees
    -- but may not use is not a hole - the server refuses cleanly on open.
    local draw = nil

    if type(def.draw) == 'table' then
        local blip = nil

        if type(def.draw.blip) == 'table' then
            blip = {
                sprite = tonumber(def.draw.blip.sprite) or 357,
                color  = tonumber(def.draw.blip.color) or 3,
                scale  = tonumber(def.draw.blip.scale) or nil,
            }
        end

        -- Without anything to draw the entry is pointless - then it stays
        -- nil and the garage behaves as before.
        if blip or def.draw.marker == true then
            draw = { marker = def.draw.marker == true, blip = blip }
        end
    end

    return {
        draw   = draw,
        label  = label,
        type   = vehType,
        kind   = kind,
        coords = coords,
        spawn  = spawn,
        -- Who may use it? Only the registering resource knows, so we ask
        -- it again on every access (server/utils.lua).
        access = {
            resource = type(def.access) == 'table' and def.access.resource or nil,
            id       = type(def.access) == 'table' and def.access.id or nil,
        },
    }
end
