Tuning = {}

-- The blueprint of a tuned vehicle.
--
-- Taken over from te_tuner, including the column names: 'rgb_enabled' and
-- 'xenon_enabled' have long held JSON there and not just yes/no - the names
-- stayed so old rows remain readable. Same here.
--
-- Shared, because both sides need the same shape: the server checks and
-- stores, the client builds from it what is visible on the vehicle.

--- The installations a catalog service can set. The value is the column
--- that carries the yes/no.
Tuning.Feature = {
    CONTROLUNIT = 'controlunit',
    ANTILAG     = 'antilag',
    ESP         = 'esp',
    NOS         = 'nos',
    NEON        = 'rgb',
    RGB         = 'rgb_control',
    STANCER     = 'stancer',

    -- Not an installation, only a colour: xenon has no yes/no column of
    -- its own, the whole state lives in 'xenon_state'.
    XENON       = 'xenon',
}

--- Brings a value into its bounds.
---
--- 'fallback' is the NEUTRAL value, not the minimum. Without it a missing
--- field fell to the minimum: tyre width and size to 0.1 (a tenth of the
--- stock shape) and the height to -0.2. A row with incomplete JSON would
--- turn the vehicle into a low-loader with toy wheels.
local function clamp(value, min, max, fallback)
    value = tonumber(value)
    if not value then value = fallback or min end

    return math.max(min, math.min(max, value + 0.0))
end

local function limit(name)
    return (Config.Tuning.limits or {})[name] or { min = 0, max = 0 }
end

function Tuning.color(raw)
    if type(raw) ~= 'table' then return { r = 255, g = 255, b = 255 } end

    -- A missing channel is 255 and not 0: a half-arrived white should not
    -- turn black.
    return {
        r = math.floor(clamp(raw.r, 0, 255, 255)),
        g = math.floor(clamp(raw.g, 0, 255, 255)),
        b = math.floor(clamp(raw.b, 0, 255, 255)),
    }
end

--- A neon colour at full brightness.
---
--- Neon knows no brightness: the tube glows with whatever RGB arrives, and a
--- darker red is simply a weaker light for GTA. The colour field in the
--- vehicle menu delivers brightness too (the vertical axis), and clicking
--- anywhere below the top edge gave a neon that "glows weaker". So the
--- brightest channel is pulled up here: hue and saturation stay, brightness
--- is always full.
---
--- Black cannot be pulled up (no hue) and would be "off" on the tube anyway
--- - it becomes white, as a grey does. Off is a switch, not a colour.
function Tuning.neonColor(raw)
    local color = Tuning.color(raw)
    local brightest = math.max(color.r, color.g, color.b)

    if brightest <= 0 then return { r = 255, g = 255, b = 255 } end
    if brightest >= 255 then return color end

    local factor = 255 / brightest

    return {
        r = math.min(255, math.floor(color.r * factor + 0.5)),
        g = math.min(255, math.floor(color.g * factor + 0.5)),
        b = math.min(255, math.floor(color.b * factor + 0.5)),
    }
end

--- The underglow: on/off, colour, and which of the four tubes light up.
function Tuning.neonState(raw)
    local zones = type(raw) == 'table' and type(raw.zones) == 'table' and raw.zones or {}

    return {
        enabled = type(raw) == 'table' and raw.enabled == true,
        color = Tuning.neonColor(type(raw) == 'table' and raw.color or nil),
        zones = {
            left  = zones.left  ~= false,
            right = zones.right ~= false,
            front = zones.front ~= false,
            rear  = zones.rear  ~= false,
        },
    }
end

--- 255 is GTA's factory colour, 0-12 are the xenon colours. Nothing in
--- between exists.
--- Xenon has no yes/no column of its own - the whole state lives here.
---
--- 'installed' says whether the workshop installed it; 'enabled' whether the
--- driver has it on. Separating both is needed: if the driver could set
--- 'enabled' freely, the client would install the mod itself
--- (ToggleVehicleMod 22) and three paid catalog services would be done with
--- one click in the vehicle menu.
---
--- Old rows do not know 'installed'. There: switched on means installed -
--- otherwise everyone who already has xenon would lose it on migration.
function Tuning.xenonState(raw)
    local source = type(raw) == 'table' and raw or {}
    local index = math.floor(clamp(source.color or 255, 0, 255))

    if index > 12 and index ~= 255 then index = 255 end

    local installed = source.installed
    if installed == nil then installed = source.enabled == true end

    return {
        installed = installed == true,
        enabled = installed == true and source.enabled == true,
        color = index,
    }
end

local function patternConfig()
    return Config.Tuning.neonPatterns or {}
end

--- Which slots exist for custom patterns: '5' to '8' as in te_tuner.
function Tuning.neonPatternSlots()
    local settings = patternConfig()
    local first = settings.firstSlot or 5
    local slots = {}

    for index = 0, (settings.slots or 4) - 1 do
        slots[#slots + 1] = tostring(first + index)
    end

    return slots
end

local function isPatternSlot(key)
    for _, slot in ipairs(Tuning.neonPatternSlots()) do
        if slot == key then return true end
    end
    return false
end

local function wholeMs(value, bounds)
    local number = tonumber(value)
    local changed = number == nil or number % 1 ~= 0
        or number < bounds.min or number > bounds.max

    return math.floor(clamp(value, bounds.min, bounds.max, bounds.default)), changed
end

--- A custom neon pattern, in te_tuner's format:
---
---   { label, steps = { { color = {r,g,b}, zones = {left,right,front,rear},
---                        durationMs, pauseMs }, ... } }
---
--- Also returns how much was cut off or pulled into bounds - the server
--- writes that to the log. A pattern without a single valid step is none
--- (nil).
function Tuning.neonPattern(raw, slot)
    if type(raw) ~= 'table' or type(raw.steps) ~= 'table' then return nil, 1 end

    local settings = patternConfig()
    local maxSteps = settings.maxSteps or 24
    local durations = settings.durationMs or { min = 50, max = 5000, default = 400 }
    local pauses = settings.pauseMs or { min = 0, max = 5000, default = 0 }

    local steps, adjusted = {}, 0

    for index, step in ipairs(raw.steps) do
        if index > maxSteps then
            adjusted = adjusted + 1
        elseif type(step) ~= 'table' then
            adjusted = adjusted + 1
        else
            local zones = type(step.zones) == 'table' and step.zones or {}
            local duration, durationChanged = wholeMs(step.durationMs, durations)
            local pause, pauseChanged = wholeMs(step.pauseMs, pauses)

            if durationChanged then adjusted = adjusted + 1 end
            if pauseChanged and step.pauseMs ~= nil then adjusted = adjusted + 1 end

            steps[#steps + 1] = {
                color = Tuning.neonColor(step.color),
                zones = {
                    left  = zones.left  == true,
                    right = zones.right == true,
                    front = zones.front == true,
                    rear  = zones.rear  == true,
                },
                durationMs = duration,
                pauseMs = pause,
            }
        end
    end

    if #steps == 0 then return nil, adjusted + 1 end

    local label = L('tuning.pattern_default', tostring(slot or ''))
    if type(raw.label) == 'string' then
        local trimmed = raw.label:gsub('^%s*(.-)%s*$', '%1')
        if trimmed ~= '' and #trimmed <= 24 then label = trimmed end
    end

    return { label = label, steps = steps }, adjusted
end

--- All custom patterns of a vehicle. Only the slots from the config, only
--- valid patterns - an empty slot is simply missing.
---
--- Second return value: how much was dropped or shortened (for the log).
function Tuning.neonPatterns(raw)
    if type(raw) ~= 'table' then return nil, 0 end

    local kept, adjusted = {}, 0

    for key, entry in pairs(raw) do
        local slot = tostring(key)

        if isPatternSlot(slot) then
            local pattern, changed = Tuning.neonPattern(entry, slot)
            adjusted = adjusted + (changed or 0)
            if pattern then kept[slot] = pattern end
        else
            adjusted = adjusted + 1
        end
    end

    return next(kept) and kept or nil, adjusted
end

--- The stored neon colour slots and the custom patterns. Always exactly as
--- many colour slots as the config says - a missing one would be a gap
--- without a button in the UI.
function Tuning.neonProfiles(raw)
    local count = Config.Tuning.neonProfiles or 4
    local source = type(raw) == 'table' and raw or {}
    local profiles = type(source.profiles) == 'table' and source.profiles or {}

    local result = { active = math.floor(clamp(source.active, 1, count)), profiles = {} }

    -- te_tuner puts the self-built patterns (5-8) into the SAME column,
    -- under 'custom_presets'. They are offered here again since the
    -- pattern editor in the vehicle menu - in the same format, so old
    -- patterns keep working. Checked instead of passed through: the field
    -- comes from the client and ends up in the database and the state bag.
    result.custom_presets = Tuning.neonPatterns(source.custom_presets)

    for index = 1, count do
        local key = tostring(index)
        local entry = profiles[key] or profiles[index]
        local label = L('tuning.color_default', index)

        if type(entry) == 'table' and type(entry.label) == 'string' then
            local trimmed = entry.label:gsub('^%s*(.-)%s*$', '%1')
            -- The old 'Muster n' (German for 'pattern n', the placeholder of
            -- earlier versions, still in saved data) is not a name anyone chose
            -- and would only confuse next to the real patterns.
            if trimmed ~= '' and not trimmed:match('^Muster %d+$') then label = trimmed end
        end

        result.profiles[key] = {
            label = label,
            color = Tuning.neonColor(type(entry) == 'table' and entry.color or nil),
        }
    end

    return result
end

--- Is this a xenon colour that exists? 255 (factory) or an index from the
--- game's colour list (Config.ColorPresets.xenon). Unlike xenonState
--- nothing is bent into shape here: the server wants to know whether a
--- client sent something that does not exist.
function Tuning.isXenonColor(value)
    if type(value) ~= 'number' or value % 1 ~= 0 then return false end
    if value == 255 then return true end

    for _, entry in ipairs((Config.ColorPresets or {}).xenon or {}) do
        if entry.index == value then return true end
    end

    return false
end

--- Which sliders a suspension service unlocks.
---
--- Three services share the 'stancer' column: stance kit, lift and tyre
--- profile. If all three set the same yes/no, buying only the tyre profile
--- would give the full suspension editor, and removing the suspension would
--- take all three away at once.
---
--- What each service unlocks is stated on the service itself
--- ('tuning.unlocks'). The unlocks live IN the profile and therefore need no
--- new column.
Tuning.StancerPart = {
    OFFSETS = 'offsets',   -- track width front and rear
    CAMBER  = 'camber',    -- camber front and rear
    HEIGHT  = 'height',    -- height
    WHEELS  = 'wheels',    -- tyre width and size
}

--- Which slider in the editor belongs to which unlock.
Tuning.StancerFields = {
    offsetfront = Tuning.StancerPart.OFFSETS,
    offsetrear  = Tuning.StancerPart.OFFSETS,
    camberfront = Tuning.StancerPart.CAMBER,
    camberrear  = Tuning.StancerPart.CAMBER,
    height      = Tuning.StancerPart.HEIGHT,
    wheelwidth  = Tuning.StancerPart.WHEELS,
    wheelsize   = Tuning.StancerPart.WHEELS,
}

local function unlockedSet(raw)
    local result = {}

    for _, part in pairs(Tuning.StancerPart) do
        if type(raw) == 'table' and raw[part] == true then result[part] = true end
    end

    return result
end

--- Is anything still unlocked on this profile?
function Tuning.hasStancerParts(profile)
    if type(profile) ~= 'table' then return false end

    return next(profile.unlocked or {}) ~= nil
end

--- May this slider be adjusted?
function Tuning.stancerAllows(profile, field)
    local part = Tuning.StancerFields[field]
    if not part then return false end

    return type(profile) == 'table'
        and type(profile.unlocked) == 'table'
        and profile.unlocked[part] == true
end

local STOCK_WHEELS = { min = 0.2, max = 2.0 }

function Tuning.wheelLimits(stock)
    stock = type(stock) == 'table' and stock or {}

    local function around(name, value)
        local bounds = limit(name)
        local base = tonumber(value)
        if not base or base < STOCK_WHEELS.min or base > STOCK_WHEELS.max then return bounds end

        return {
            min = math.floor(math.min(bounds.min, bounds.min * base) * 100 + 1e-6) / 100,
            max = math.ceil(math.max(bounds.max, bounds.max * base) * 100 - 1e-6) / 100,
        }
    end

    return {
        wheelWidth = around('wheelWidth', stock.wheelwidth),
        wheelSize = around('wheelSize', stock.wheelsize),
    }
end

--- The suspension. No entry means: kit installed, nothing adjusted.
--- Brings a suspension profile into shape.
---
--- 'keep = true' means: do NOT clamp to the config bounds, only build the
--- structure and defaults. That is the mode for STORED profiles; only what
--- newly comes in from the client is clamped.
---
--- WHY: 'sanitize' runs when loading ('fromRow') and on EVERY write
--- ('TuningStore.set'). If it clamped there, an unrelated operation (changing
--- neon, installing NOS) would silently rewrite a stored suspension to the
--- current bounds - and once bounds are tightened, stored profiles would be
--- overwritten irrecoverably. The sliders would then show the editor state
--- while the database holds the clamped one.
---
--- The check still happens, just at the right place: the editor input
--- ('te_mechanic:tuningSet') clamps what the client sends. A stored value is
--- not touched just because it is read.
function Tuning.stancerProfile(raw, keep)
    if type(raw) ~= 'table' then return nil end

    local offset = limit('wheelOffset')
    local rotation = limit('wheelRotation')
    local wheels = Tuning.wheelLimits(raw.stock)

    -- In keep mode the value stays; if it is missing, the default
    -- applies. Clamping only happens outside this mode.
    local function number(value, bounds, fallback)
        if not keep then return clamp(value, bounds.min, bounds.max, fallback) end

        local n = tonumber(value)
        if not n then return fallback + 0.0 end
        return n + 0.0
    end

    local function axle(source, key, bounds)
        local entry = type(source) == 'table' and source or {}
        -- Neutral is 0: no offset, no camber.
        return number(entry[key], bounds, 0.0)
    end

    return {
        wheeloffsetfront = {
            ['0'] = axle(raw.wheeloffsetfront, '0', offset),
            ['1'] = axle(raw.wheeloffsetfront, '1', offset),
        },
        wheeloffsetrear = {
            ['2'] = axle(raw.wheeloffsetrear, '2', offset),
            ['3'] = axle(raw.wheeloffsetrear, '3', offset),
        },
        wheelrotationfront = { ['0'] = axle(raw.wheelrotationfront, '0', rotation) },
        wheelrotationrear  = { ['2'] = axle(raw.wheelrotationrear, '2', rotation) },
        -- The third value is the stock shape: 1.0 for width and size, 0.0
        -- for height. If the field is missing, the vehicle stays as it is.
        wheelwidth = number(raw.wheelwidth, wheels.wheelWidth, 1.0),
        wheelsize  = number(raw.wheelsize, wheels.wheelSize, 1.0),
        height     = number(raw.height, limit('height'), 0.0),

        -- Old rows do not know 'unlocked'. There: whoever has a suspension
        -- has all of it - otherwise everyone with a stance kit would lose
        -- the sliders.
        unlocked = raw.unlocked == nil
            and { offsets = true, camber = true, height = true, wheels = true }
            or unlockedSet(raw.unlocked),
    }
end

--- The backfires. The order of the clamps matters: a maximum must never slip
--- below its minimum, otherwise the random range flips.
function Tuning.burstConfig(raw)
    local source = type(raw) == 'table' and raw or {}
    local base = Config.Tuning.burst

    local pops = limit('burstPops')
    local delay = limit('burstDelayMs')
    local jitter = limit('burstJitter')
    local rpm = limit('burstRpm')

    local minPops = math.floor(clamp(source.MinPops or base.MinPops, pops.min, pops.max))
    local maxPops = math.floor(clamp(source.MaxPops or base.MaxPops, minPops, pops.max))

    local minDelay = math.floor(clamp(source.MinDelayMs or base.MinDelayMs, delay.min, delay.max))
    local maxDelay = math.floor(clamp(source.MaxDelayMs or base.MaxDelayMs, minDelay, delay.max))

    local minJitter = clamp(source.ScaleJitterMin or base.ScaleJitterMin, jitter.min, jitter.max)
    local maxJitter = clamp(source.ScaleJitterMax or base.ScaleJitterMax, minJitter, jitter.max)

    local minRpm = clamp(source.MinRPM or base.MinRPM, rpm.min, rpm.max)
    local maxRpm = clamp(source.MaxRPM or base.MaxRPM, minRpm, rpm.max)

    local function round(value)
        return tonumber(('%.2f'):format(value))
    end

    return {
        MinPops = minPops,
        MaxPops = maxPops,
        MinDelayMs = minDelay,
        MaxDelayMs = maxDelay,
        ScaleJitterMin = round(minJitter),
        ScaleJitterMax = round(maxJitter),
        MinRPM = round(minRpm),
        MaxRPM = round(maxRpm),
    }
end

-- How far a point may lie from the vehicle centre at most (metres). A flame
-- point twenty metres next to the car is not a setting, it is a mistake or
-- a joke.
local MAX_POINT_OFFSET = 8.0
Tuning.MAX_POINT_OFFSET = MAX_POINT_OFFSET

local function offsetEntry(raw)
    if type(raw) ~= 'table' then return nil end

    local x, y, z = tonumber(raw.x), tonumber(raw.y), tonumber(raw.z)
    if not x or not y or not z then return nil end

    local function bound(value)
        return math.max(-MAX_POINT_OFFSET, math.min(MAX_POINT_OFFSET, value + 0.0))
    end

    local function angle(value)
        return math.max(-180.0, math.min(180.0, (tonumber(value) or 0.0) + 0.0))
    end

    return {
        x = bound(x), y = bound(y), z = bound(z),
        rotX = angle(raw.rotX),
        rotY = angle(raw.rotY),
    }
end

-- How many flame points an exhaust profile has at most.
--
-- 'offsets' comes from the client and ends up in the database AND in a
-- state bag every client nearby has to replicate. Without an upper bound
-- someone sends a list with ten thousand points and keeps everyone in
-- sight busy.
local MAX_EXHAUST_POINTS = 16
Tuning.MAX_EXHAUST_POINTS = MAX_EXHAUST_POINTS

--- The exhaust profile: which mod slot, and where the tailpipes sit.
function Tuning.exhaustProfile(raw)
    if type(raw) ~= 'table' then return nil end

    -- -1 is the STOCK exhaust, which most vehicles have.
    --
    -- The range must start at -1, not 0: the index is compared when applying
    -- (client/vehicle/effects.lua, flamePoints). If a missing mod were stored
    -- as 0, the profile would be skipped (0 is not -1) and the flames would
    -- come out at the bones again - stored points including pitch and
    -- rotation would have no effect.
    local modIndex = tonumber(raw.exhaust_mod_index)
    if not modIndex or modIndex < -1 or modIndex > 64 then return nil end

    local offsets = {}
    for _, entry in ipairs(raw.offsets or {}) do
        local clean = offsetEntry(entry)
        if clean then offsets[#offsets + 1] = clean end

        if #offsets >= MAX_EXHAUST_POINTS then break end
    end

    if #offsets == 0 then return nil end

    return { exhaust_mod_index = math.floor(modIndex), offsets = offsets }
end

-- How many purge points a vehicle has at most. Same reasoning as for the
-- exhaust: the list comes from the client and ends up in the state bag.
local MAX_PURGE_POINTS = 8
Tuning.MAX_PURGE_POINTS = MAX_PURGE_POINTS

--- The purge points as a list.
---
--- Old rows (and the first editor) only know ONE point as a single object
--- { x, y, z, rotX, rotY }. It becomes a list with one entry here - the
--- column is JSON, no migration is needed.
function Tuning.purgeOffsets(raw)
    if type(raw) ~= 'table' then return nil end

    -- A single point has x/y/z directly, a list has entries.
    local list = raw.x ~= nil and { raw } or raw

    local offsets = {}
    for _, entry in ipairs(list) do
        local clean = offsetEntry(entry)
        if clean then offsets[#offsets + 1] = clean end

        if #offsets >= MAX_PURGE_POINTS then break end
    end

    if #offsets == 0 then return nil end

    return offsets
end

--- The first purge point. Stays for everything that still works with a
--- single point - the editor reads 'purge_offset' as an object.
function Tuning.purgeOffset(raw)
    local offsets = Tuning.purgeOffsets(raw)
    return offsets and offsets[1] or nil
end

--- An empty vehicle: nothing installed, everything stock.
function Tuning.empty()
    return {
        controlunit = false,
        antilag = false,
        antilag_enabled = false,
        esp = false,
        nos = false,
        nos_level = 0.0,
        burst_config = Tuning.burstConfig(nil),
        rgb = false,
        rgb_control = false,
        rgb_state = Tuning.neonState(nil),
        rgb_profiles = Tuning.neonProfiles(nil),
        xenon_state = Tuning.xenonState(nil),
        exhaust_profile = nil,
        purge_offset = nil,
        purge_offsets = nil,
        stancer = false,
        stancer_profile = nil,
    }
end

--- Brings everything that comes from the database or a client into the
--- shape both sides rely on.
function Tuning.sanitize(raw)
    local data = type(raw) == 'table' and raw or {}
    local stancer = data.stancer == true
    local purges = Tuning.purgeOffsets(data.purge_offsets)
        or Tuning.purgeOffsets(data.purge_offset)

    return {
        controlunit = data.controlunit == true,
        antilag = data.antilag == true,
        antilag_enabled = data.antilag_enabled == true,
        esp = data.esp == true,
        nos = data.nos == true,
        nos_level = clamp(data.nos_level, 0.0, 100.0),
        burst_config = Tuning.burstConfig(data.burst_config),
        rgb = data.rgb == true,
        rgb_control = data.rgb_control == true,
        rgb_state = Tuning.neonState(data.rgb_state),
        rgb_profiles = Tuning.neonProfiles(data.rgb_profiles),
        xenon_state = Tuning.xenonState(data.xenon_state),
        exhaust_profile = Tuning.exhaustProfile(data.exhaust_profile),
        -- 'purge_offsets' is the list and counts. 'purge_offset' is only its
        -- first point, so the editor still gets an object. Without a list
        -- (old row, editor save) it comes from the single point - see
        -- TuningStore.set.
        purge_offsets = purges,
        purge_offset = purges and purges[1] or nil,
        stancer = stancer,
        -- KEEP, do not clamp.
        --
        -- 'sanitize' runs when loading from the database ('fromRow') and on
        -- EVERY write ('TuningStore.set'). Clamping here would change a
        -- stored suspension just because someone changes neon - see the
        -- explanation at 'Tuning.stancerProfile'.
        --
        -- The client is still checked: 'te_mechanic:tuningSet' calls
        -- 'Tuning.stancerProfile' without this flag and so clamps everything
        -- that newly comes in.
        stancer_profile = stancer and Tuning.stancerProfile(data.stancer_profile, true) or nil,
    }
end

--- RGB control is installed and has its control unit.
function Tuning.hasRgb(data)
    return type(data) == 'table' and data.rgb == true and data.rgb_control == true
        and data.controlunit == true
end

function Tuning.rgbDormant(data)
    return type(data) == 'table' and data.rgb == true and data.rgb_control == true
        and data.controlunit ~= true
end

--- Is this point in this workshop's premises?
---
--- Used for the editors via the eye (client/vehicle/editor.lua): a tuner
--- sets suspension, exhaust, purge and backfires in HIS workshop, not
--- somewhere on the street. A workshop has no area of its own in the config
--- - so the distance to the counter, the catalog points and the stations
--- counts. The server checks the same when saving.
function Tuning.atWorkshop(workshopId, coords)
    local workshop = Config.Workshops and Config.Workshops[workshopId]
    if not workshop or not coords then return false end

    local reach = Config.Tuning.editorReach or 30.0

    local function near(point)
        return point ~= nil and #(vector3(point.x, point.y, point.z) - coords) <= reach
    end

    if near(workshop.counter) then return true end

    for _, point in ipairs(workshop.catalog or {}) do
        if near(point) then return true end
    end

    for _, station in ipairs(workshop.stations or {}) do
        if near(station.coords) then return true end
    end

    return false
end
