Variant = {}

-- A service is not always a yes/no. "Spoiler" is a slot with a dozen shapes
-- behind it, "paint" is a colour. What the customer picks travels through
-- the whole chain as the step's 'value', and this file is the only place that
-- decides what a valid value looks like.
--
-- How many variants a slot really has depends on the vehicle model and can only
-- be answered on the client (GetNumVehicleMods). The server therefore checks
-- shape and range, not the exact upper bound - see Variant.validate.

Variant.Kind = {
    MOD       = 'mod',
    WHEELS    = 'wheels',
    COLOR     = 'color',
    CHAMELEON = 'chameleon',
    TINT      = 'tint',
    LIVERY    = 'livery',
    LAYOUT    = 'layout',

    -- The vehicle extras (roof rack, bull bar, antenna, ...).
    --
    -- They break the pattern of all other choice kinds: there the customer
    -- picks EXACTLY ONE variant, here any number can be on at the same time.
    -- The value is therefore not an index but a mapping extra number ->
    -- on/off, and the UI shows checkboxes instead of a list.
    --
    -- WHICH extras exist only the model knows ('DoesExtraExist'), and that
    -- varies a lot - many vehicles have two or three, some none. The server
    -- therefore only checks shape and range, as everywhere.
    EXTRA     = 'extra',
}

-- GTA knows extras 1 to 14. There is no 0.
Variant.EXTRA_MIN = 1
Variant.EXTRA_MAX = 14

-- Upper bounds the server can enforce without knowing the vehicle.
--
-- The bound is only a bar against nonsense, not a real check: which indices
-- a model really has only the client knows. Chosen too small it costs real
-- parts - the catalog shows rim indices above 100 (measured: 104), and a cap
-- of 60 left the customer with "this workshop does not offer that".
local RANGE = {
    [Variant.Kind.MOD]    = { min = -1, max = 200 },
    [Variant.Kind.WHEELS] = { min = -1, max = 200 },
    [Variant.Kind.TINT]   = { min = 0,  max = 6 },   -- 0 none to 6 green
    [Variant.Kind.LIVERY] = { min = -1, max = 30 },
    [Variant.Kind.LAYOUT] = { min = 0,  max = 15 },
}

--- The choice behind a 'layout' service. So far there is only one, the field
--- 'layout' on the service says which.
local LAYOUTS = {
    neon = function() return Config.NeonLayouts end,

    -- The design of the licence plate - pure looks, NOT the text.
    --
    -- Entries carry their GTA index themselves ('index'), so the list does not
    -- depend on its order: reordering in the config or leaving a design out
    -- changes nothing in the result.
    plate = function() return Config.PlateDesigns end,
}

function Variant.layoutsFor(service)
    local source = service and service.layout and LAYOUTS[service.layout]
    return source and source() or nil
end

-- Covers the ordinary palette (0-159) as well as the chameleon paints, which
-- live at 161-176 and move up by 62 on newer game builds. Which of those a
-- vehicle actually shows is the client's business - a wrong index here only
-- ever means a different colour, never more access.
local MAX_PAINT_INDEX = 255
local MAX_WHEEL_TYPE  = 12

local function isInteger(value)
    return type(value) == 'number' and value % 1 == 0
end

local function inRange(value, min, max)
    return isInteger(value) and value >= min and value <= max
end

local function isChannel(value)
    return inRange(value, 0, 255)
end

local isColorKind = {
    [Variant.Kind.COLOR]     = true,
    [Variant.Kind.CHAMELEON] = true,
}

function Variant.kindOf(service)
    if not service then return nil end
    if service.variants == nil then return nil end
    if service.variants == Variant.Kind.EXTRA then return Variant.Kind.EXTRA end
    if RANGE[service.variants] or isColorKind[service.variants] then
        return service.variants
    end
    return nil
end

--- The extras choice: a mapping number -> on/off.
---
--- The numbers arrive as strings because they go through JSON
--- ('{"3": true}'): Lua tables with number keys become objects with string
--- keys. Both are accepted.
---
--- Empty is valid: "all extras off" is an order like any other.
local function validateExtras(value)
    local extras = value.extras
    if type(extras) ~= 'table' then return false end

    local count = 0

    for key, on in pairs(extras) do
        if type(on) ~= 'boolean' then return false end

        local id = tonumber(key)
        if not inRange(id, Variant.EXTRA_MIN, Variant.EXTRA_MAX) then return false end

        count = count + 1
        if count > Variant.EXTRA_MAX then return false end
    end

    return true
end

function Variant.isColor(kind)
    return isColorKind[kind] == true
end

--- True when the customer picks something, false when the service is a plain
--- toggle (a fixed modIndex, a bridged feature, a repair step).
function Variant.isSelectable(service)
    return Variant.kindOf(service) ~= nil
end

local function finishLabel(finish)
    for _, entry in ipairs(Config.PaintFinishes or {}) do
        if entry.id == finish then return entry.label end
    end
    return nil
end

local function isKnownFinish(finish)
    if finish == nil then return true end
    if type(finish) ~= 'string' then return false end

    for _, entry in ipairs(Config.PaintFinishes or {}) do
        if entry.id == finish then return true end
    end
    return false
end

-- What the slot can do is in Config.ColorTargets - the same table the catalog
-- builds its choice from. Without this check a client could send an RGB for
-- the dashboard, where GTA only knows an index: the order would be accepted
-- and nothing would happen on install.
local function validateColor(service, value)
    local target = Config.ColorTargets[service.target]
    if not target then return false end

    if value.finish ~= nil and not target.finish then return false end
    if not isKnownFinish(value.finish) then return false end

    if value.rgb ~= nil then
        if not target.rgb then return false end

        local rgb = value.rgb
        if type(rgb) ~= 'table' then return false end
        if not isChannel(rgb.r) or not isChannel(rgb.g) or not isChannel(rgb.b) then
            return false
        end
        return true
    end

    if not target.palette and not target.maxIndex then return false end

    return inRange(value.color, 0, target.maxIndex or MAX_PAINT_INDEX)
end

local function validateIndexed(kind, value)
    local range = RANGE[kind]
    if not inRange(value.index, range.min, range.max) then return false end

    if kind == Variant.Kind.WHEELS and value.wheelType ~= nil then
        return inRange(value.wheelType, 0, MAX_WHEEL_TYPE)
    end
    return true
end

--- Checks whatever arrived from the UI. Returns ok plus the value the step
--- should carry - which is nil for services that have nothing to pick, so a
--- step can never gain a value it does not use.
function Variant.validate(service, value)
    local kind = Variant.kindOf(service)
    if not kind then return true, nil end

    if type(value) ~= 'table' then return false, 'catalog.variant_missing' end

    local ok
    if Variant.isColor(kind) then
        ok = validateColor(service, value)
    elseif kind == Variant.Kind.LAYOUT then
        local layouts = Variant.layoutsFor(service)
        ok = layouts ~= nil and inRange(value.index, 0, #layouts - 1)
    elseif kind == Variant.Kind.EXTRA then
        ok = validateExtras(value)
    else
        ok = validateIndexed(kind, value)
    end

    if not ok then return false, 'catalog.variant_invalid' end

    return true, value
end

-- Where the 16 chameleon paints start, by game build (client/vehicle/variants.lua). The two ranges do not overlap.
local CHAMELEON_FIRST = { 161, 223 }

local function chameleonLabel(index)
    for _, first in ipairs(CHAMELEON_FIRST) do
        if index >= first and index < first + 16 then return L('variant.chameleon_' .. (index - first + 1)) end
    end
    return L('variant.chameleon_index', index)
end

--- Short text for the mechanic's step list: he has to fit the part the customer
--- picked, not just "a spoiler".
function Variant.describe(service, value)
    local kind = Variant.kindOf(service)
    if not kind or type(value) ~= 'table' then return nil end

    if Variant.isColor(kind) then
        local finish = value.finish and finishLabel(value.finish) or nil

        if value.rgb then
            local hex = ('#%02X%02X%02X'):format(value.rgb.r, value.rgb.g, value.rgb.b)
            return finish and ('%s, %s'):format(hex, finish) or hex
        end
        if not value.color then return nil end

        return kind == Variant.Kind.CHAMELEON
            and chameleonLabel(value.color)
            or L('variant.color', value.color)
    end

    if value.index == nil then return nil end

    if kind == Variant.Kind.LAYOUT then
        local layouts = Variant.layoutsFor(service) or {}
        local entry = layouts[value.index + 1]
        return entry and entry.label or nil
    end

    if value.index < 0 then return L('variant.stock') end

    return L('variant.index', value.index + 1)
end
