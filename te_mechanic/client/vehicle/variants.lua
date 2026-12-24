Variants = {}

-- How many spoilers a car has is a property of the model, not of our config -
-- a Sultan has other parts than a Kamacho. The list is therefore read off the
-- vehicle when the catalog opens, once, and travels to the UI with everything
-- else.
--
-- Colours are deliberately NOT listed with names or hex values here. The game
-- has 160 paint indices and no native that reliably hands out their colour, so
-- any table we wrote down would be guesswork - and a swatch that does not match
-- the result is worse than none. The customer clicks through the indices and
-- sees the real colour on the real vehicle instead. Only free colours, where we
-- know the RGB value, get a swatch in the UI.

-- Seven levels, not six: without 'green' (6) it could not be selected.
local TINT_COUNT = 7

-- Rim categories. Switching the category changes which rims exist, so every one
-- of them has to be asked separately.
local WHEEL_TYPES = {
    [0]  = 'Sport',
    [1]  = 'Muscle',
    [2]  = 'Lowrider',
    [3]  = 'SUV',
    [4]  = 'Offroad',
    [5]  = 'Tuner',
    [6]  = L('variant.wheels_bike'),
    [7]  = 'High End',
    [8]  = "Benny's",
    [9]  = "Benny's Bespoke",
    [10] = 'Openwheel',
    [11] = 'Street',
    [12] = 'Track',
}

-- Motorcycles only get motorcycle rims.
--
-- With a car rim type GTA fits a car wheel at the rear of a motorcycle that
-- sticks out hugely over the tail. Since ticking "rims" preselects the first
-- tile of the first type, offering all types put 'Sport 1' on the bike without
-- a single further click.
local BIKE_WHEEL_TYPE = 6
local BIKE_WHEEL_TYPES = { [BIKE_WHEEL_TYPE] = WHEEL_TYPES[BIKE_WHEEL_TYPE] }

-- Own names for slots the game has none for.
--
-- For slot 14 (horn) and slot 15 (suspension) 'GetModTextLabel' simply
-- returns 'nil' - there is nothing to resolve, and no code change produces
-- names. Only an own table helps.
--
-- NOT to be confused with the other case: for rims (slot 23) a key comes back
-- ('DUB22_WHEEL1') that just cannot be resolved (GetLabelText = 'NULL'). That
-- is an add-on rim without bundled text, and a table of ours does NOT help
-- there - the stock rims do have their names ('Inferno').
--
-- The horn list is the same for every vehicle in GTA, so one table is enough
-- for all.
local NAME_TABLES = {
    [14] = function() return Config.HornNames end,
}

-- Report ONCE per mod slot when the game provides no name.
--
-- Without this limit every catalog build would write a hundred identical
-- lines. One per slot is enough: either the game knows a slot's names or not.
local nameReported = {}

local function labelFor(vehicle, modType, index)
    local labelKey = GetModTextLabel(vehicle, modType, index)
    local text = labelKey and GetLabelText(labelKey) or nil

    if text and text ~= '' and text ~= 'NULL' then return text end

    -- Own table before we give up.
    local lookup = NAME_TABLES[modType]
    local names = lookup and lookup() or nil
    local own = names and names[index]

    if type(own) == 'string' and own ~= '' then return own end

    -- Two different causes, two different fixes - that is why BOTH values are
    -- in the line:
    --
    --   labelKey empty     -> the game has no names for this slot.
    --                         Only an own table helps then.
    --   labelKey set,      -> the key exists but cannot be resolved
    --   text empty/NULL       (missing GXT). That is a different problem
    --                         from a missing table.
    --
    -- Example: the horns (slot 14) showed 'Variant N' throughout, while
    -- spoilers and bonnets got their names.
    if not nameReported[modType] then
        nameReported[modType] = true

        Log.debug('No name for mod slot %s, index %s: GetModTextLabel=[%s] '
            .. 'GetLabelText=[%s], count=%s',
            tostring(modType), tostring(index), tostring(labelKey),
            tostring(text), tostring(GetNumVehicleMods(vehicle, modType)))
    end

    return L('variant.index', index + 1)
end

local function modVariants(vehicle, modType)
    local count = GetNumVehicleMods(vehicle, modType)
    if count <= 0 then return nil end

    local labels = {}
    for index = 0, count - 1 do
        labels[index + 1] = labelFor(vehicle, modType, index)
    end

    return { kind = 'mod', count = count, labels = labels }
end

--- How many rims a category REALLY has.
---
--- GTA lists every rim twice: first the list, then the same list again for
--- "Custom Tires". 'GetNumVehicleMods' counts both halves, which is why
--- browsing went past the same wheels twice.
---
--- Only halved for an even count. The doubling always gives an even number -
--- an odd one would be a vehicle this rule does not fit, and there a list
--- that is too long is better than missing rims.
local function uniqueWheels(count)
    if count <= 0 then return 0 end
    if count % 2 == 1 then return count end

    return count // 2
end

--- Is there lettering on the tyre of this wheel slot?
---
--- CAUTION: 'GetVehicleModVariation' does NOT return a boolean. Measured: once
--- the NUMBER 1, once 'false'. Checked with '== true' the lettering would never
--- be fitted - the same rule applies in client/ui/catalog.lua.
local function tyreLettersOn(vehicle, slot)
    local variation = GetVehicleModVariation(vehicle, slot)
    return variation ~= nil and variation ~= false and variation ~= 0
end

-- Asking a category means switching the vehicle to it. The original type is put
-- back afterwards, so the car looks untouched when the catalog opens.
--
-- The wheel type alone is NOT enough for that.
--
-- Changing the wheel type puts the stock wheel of the new category on the car
-- (which is exactly why Install.applyMod only touches it when it really
-- changes). Setting the old type back does NOT rebuild the customer's rim: what
-- remains is a vehicle visibly on stock rims while 'GetVehicleMod' still
-- reports the old wheel mod unchanged.
--
-- Everything after that then missed. The preview saves a state on deselect
-- that the car no longer shows, and 'SetVehicleMod' with exactly the index the
-- vehicle reports anyway is no change for the game - the wheel is not rebuilt.
-- The customer kept seeing stock rims after deselecting, after "do not
-- install" and after closing the catalog.
--
-- That is why the wheel mod is saved here and REBUILT afterwards, via the
-- detour through 'stock' - the same one Install.apply takes for the tyre
-- lettering. Only that way does the game count the wheel as changed.
local function wheelVariants(vehicle)
    local original = GetVehicleWheelType(vehicle)
    local front = GetVehicleMod(vehicle, 23)
    local rear  = GetVehicleMod(vehicle, 24)

    -- The tyre lettering sits ON the wheel mod and is lost on the rebuild.
    local frontLetters = front >= 0 and tyreLettersOn(vehicle, 23) or false
    local rearLetters  = rear  >= 0 and tyreLettersOn(vehicle, 24) or false

    -- Width and size also depend on the wheel mod (see 'ensureCustomWheels'
    -- in client/vehicle/tuning.lua) - a lowered car would otherwise be back
    -- at stock dimensions after the catalog.
    local width = GetVehicleWheelWidth(vehicle) or 0.0
    local size  = GetVehicleWheelSize(vehicle) or 0.0

    Log.debug('Rims saved: wheel mod %s/%s, wheel type %s, tyre lettering %s/%s, width %s, size %s',
        tostring(front), tostring(rear), tostring(original),
        tostring(frontLetters), tostring(rearLetters),
        tostring(width), tostring(size))

    local groups = {}

    -- A motorcycle without its own motorcycle rims keeps the full selection,
    -- otherwise the "rims" service would disappear entirely for this model.
    local types = WHEEL_TYPES
    if GetVehicleClass(vehicle) == Classes.BIKE_CLASS then
        SetVehicleWheelType(vehicle, BIKE_WHEEL_TYPE)
        if GetNumVehicleMods(vehicle, 23) > 0 then types = BIKE_WHEEL_TYPES end
    end

    for wheelType, label in pairs(types) do
        SetVehicleWheelType(vehicle, wheelType)

        local count = uniqueWheels(GetNumVehicleMods(vehicle, 23))
        if count > 0 then
            -- Pass the names of the individual rims along.
            --
            -- 'labelFor' asks the game for the real name via
            -- 'GetModTextLabel' - the same way the other mod slots go. With
            -- only 'count', the UI could show nothing but numbered tiles.
            --
            -- HERE and not later: 'GetModTextLabel' answers for the wheel type
            -- currently set. After 'SetVehicleWheelType(original)' further
            -- down every other type would get the wrong name.
            --
            -- If the game has no name stored (common with add-on rims),
            -- 'labelFor' falls back to 'Variant N' - so the display is never
            -- worse than before.
            local names = {}
            for index = 0, count - 1 do
                names[index + 1] = labelFor(vehicle, 23, index)
            end

            groups[#groups + 1] = {
                wheelType = wheelType,
                label     = label,
                count     = count,
                labels    = names,
            }
        end
    end

    SetVehicleWheelType(vehicle, original)

    if front >= 0 then
        -- First 'stock', then fix the wheel type, then the wheel: otherwise
        -- the intermediate step pulls the wheel type to that of the stock
        -- wheel (the same way as in Install.apply and in ox_lib).
        SetVehicleMod(vehicle, 23, -1, false)
        SetVehicleWheelType(vehicle, original)
        SetVehicleMod(vehicle, 23, front, frontLetters)
    end

    -- Motorcycles carry their rear wheel in a separate slot.
    if rear >= 0 then
        SetVehicleMod(vehicle, 24, -1, false)
        SetVehicleMod(vehicle, 24, rear, rearLetters)
    end

    -- Only with custom rims: without them width and size have no effect.
    if front >= 0 then
        if width > 0.001 then SetVehicleWheelWidth(vehicle, width) end
        if size > 0.001 then SetVehicleWheelSize(vehicle, size) end
    end

    Log.debug('Rims restored: wheel mod %s/%s, wheel type %s (saved was %s/%s, type %s)',
        tostring(GetVehicleMod(vehicle, 23)), tostring(GetVehicleMod(vehicle, 24)),
        tostring(GetVehicleWheelType(vehicle)),
        tostring(front), tostring(rear), tostring(original))

    if #groups == 0 then return nil end

    table.sort(groups, function(a, b) return a.wheelType < b.wheelType end)
    return { kind = 'wheels', groups = groups }
end

--- The fitted livery. For models without their own liveries only slot 48
--- counts: GetVehicleLivery returned an old number there that had long been
--- removed.
local function liveryIndex(vehicle)
    if GetVehicleLiveryCount(vehicle) > 0 then
        local livery = GetVehicleLivery(vehicle)
        if livery >= 0 then return livery end
    end

    return GetVehicleMod(vehicle, 48)
end

local function liveryVariants(vehicle)
    local count = GetVehicleLiveryCount(vehicle)

    if count <= 0 then
        count = GetNumVehicleMods(vehicle, 48)
        if count <= 0 then return nil end
    end

    local labels = {}
    for index = 0, count - 1 do
        labels[index + 1] = L('variant.livery', index + 1)
    end

    -- "Stock" (no livery) only exists for liveries via mod slot 48 - they can
    -- be removed with -1. The model's built-in ones (GetVehicleLiveryCount)
    -- know no "none". Without this flag a livery could never be removed again
    -- and came back from the database on the next paint job.
    local stock = GetNumVehicleMods(vehicle, 48) > 0

    return { kind = 'livery', count = count, labels = labels, stock = stock }
end

--- The window tint.
---
--- GTA counts like this:
---
---   0 none   1 pure black   2 dark smoke   3 light smoke
---   4 stock   5 limo   6 green
---
--- Make sure the names sit on the right levels: a list like 'none, mirrored,
--- light, medium, dark, black' made 'light' pure black and 'black' the stock
--- glass - the lightest level of all.
---
--- NOT sorted by darkness: the index is the value that lands on the vehicle,
--- and a list whose order is not the indices needs a conversion everywhere
--- else. The names say what you get.
local function tintVariants()
    return {
        kind = 'tint',
        count = TINT_COUNT,
        labels = {
            L('variant.tint_0'),
            L('variant.tint_1'),
            L('variant.tint_2'),
            L('variant.tint_3'),
            L('variant.tint_4'),
            L('variant.tint_5'),
            L('variant.tint_6'),
        },
    }
end

-- What a colour slot accepts at all is in Config.ColorTargets. Otherwise every
-- colour service would get the same selection, even where the game does not
-- know it: a paint finish on tyre smoke, the factory palette on xenon lights.
--
-- 'paletteOnly' and 'rgbOnly' on the service narrow it down further - that is
-- how a slot that can do both becomes the two tiles factory paint and custom
-- colour.
local function colorVariants(service)
    local target = Config.ColorTargets[service.target]
    if not target then return nil end

    local palette = target.palette == true and service.rgbOnly ~= true
    local freeColor = target.rgb == true and service.paletteOnly ~= true

    return {
        kind     = 'color',
        rgb      = freeColor,
        rgbOnly  = freeColor and not palette,
        -- Named standard colours for the slots without a factory palette.
        presets  = target.presets and Config.ColorPresets[target.presets] or nil,
        groups   = palette and Config.PaintColors or nil,
        -- The paint finish also applies to a freely mixed colour. But it only
        -- exists where GTA knows a paint type - primary and secondary paint.
        finishes = target.finish and Config.PaintFinishes or nil,
        -- Light instead of paint: the neon tube knows no brightness, the
        -- colour picker only picks hue and saturation there (see
        -- Tuning.neonColor).
        light    = service.target == 'neon' or nil,
    }
end

-- A fixed selection from the config, not a mod slot of the vehicle: the
-- underglow is the first of these. For the UI it is a plain list - unlike
-- 'mod' there is no "stock" here.
--- The extras that REALLY exist on THIS model.
---
--- 'DoesExtraExist' is the only reliable source for that, and the answer
--- varies a lot: many vehicles have two or three extras, some none at all,
--- and the numbers are not contiguous - a model can have 1, 4 and 9 and
--- nothing in between. A tile for an extra that does not exist would do
--- nothing when clicked and look like a bug.
---
--- 'IsVehicleExtraTurnedOn' returns the current state so the ticks are right
--- on opening.
local function extraVariants(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    local items = {}

    for id = Variant.EXTRA_MIN, Variant.EXTRA_MAX do
        if DoesExtraExist(vehicle, id) then
            items[#items + 1] = {
                id    = id,
                label = L('extras.item', id),
                -- NOT '== true': the native returns the NUMBER 1 when the
                -- extra is on. '1 == true' is false in Lua, so the catalog
                -- would always say "0 of N extras fitted" no matter what was on
                -- the vehicle. Same pattern as 'IsToggleModOn' on the turbo.
                on    = (function()
                    local roh = IsVehicleExtraTurnedOn(vehicle, id)
                    return roh ~= nil and roh ~= false and roh ~= 0
                end)(),
            }
        end
    end

    -- Not a single extra: the catalog then hides the tile instead of offering
    -- an empty selection.
    if #items == 0 then return nil end

    return { kind = 'toggles', items = items }
end

local function layoutVariants(service)
    local layouts = Variant.layoutsFor(service)
    if not layouts then return nil end

    local labels = {}
    for index, entry in ipairs(layouts) do
        labels[index] = entry.label
    end

    return { kind = 'list', count = #layouts, labels = labels }
end

-- Chameleon paints are not part of the ordinary palette: they sit at their own
-- indices, which moved up by 62 with game build 2699. Selling them as "colour
-- 0-159" is what made them come out as plain paint.
-- The 16 names in the game's order, locale keys 'variant.chameleon_1' to '_16'.
local CHAMELEON_PAINTS = {}
for position = 1, 16 do CHAMELEON_PAINTS[position] = L('variant.chameleon_' .. position) end

local CHAMELEON_MIN_BUILD = 2612
local CHAMELEON_SHIFT_BUILD = 2699
local CHAMELEON_FIRST_INDEX = 161
local CHAMELEON_SHIFT = 62

local function chameleonRange()
    local build = GetGameBuildNumber()
    if build < CHAMELEON_MIN_BUILD then return nil end

    local first = CHAMELEON_FIRST_INDEX + (build >= CHAMELEON_SHIFT_BUILD and CHAMELEON_SHIFT or 0)
    return first, first + #CHAMELEON_PAINTS - 1
end

local function chameleonVariants()
    local build = GetGameBuildNumber()
    if build < CHAMELEON_MIN_BUILD then return nil end

    local first = CHAMELEON_FIRST_INDEX + (build >= CHAMELEON_SHIFT_BUILD and CHAMELEON_SHIFT or 0)
    local paints = {}

    for position, label in ipairs(CHAMELEON_PAINTS) do
        paints[position] = { index = first + position - 1, label = label }
    end

    -- 'factoryCount' is what makes taking the paint back OFF possible: the same
    -- service can also set an ordinary index, which is exactly what removing a
    -- chameleon paint means - there is no separate "none" state for it.
    return {
        kind = 'chameleon',
        count = #paints,
        paints = paints,
        groups = Config.PaintColors,
    }
end

--- The chameleon paints as an ADDITIONAL palette group.
---
--- For slots that have no chameleon service of their own but use the same
--- index space - the rim colour is the case. Requested by players who had
--- chameleon paint on their rims.
---
--- As a group and not as its own tile kind: 'Config.PaintColors' is a list of
--- groups with 'label' and 'colors', and this one looks exactly like that. So
--- the UI needs no change at all.
---
--- The index can NOT go into the config: it depends on the game build
--- (CHAMELEON_FIRST_INDEX plus the shift from build 2699) and is only known at
--- runtime. Hence here and not in the colour settings (Config.PaintColors).
---
--- A COPY, not a modification: 'Config.PaintColors' is the shared table of all
--- colour slots. A 'table.insert' on it would append the group everywhere,
--- including primary and secondary paint, and permanently until the next
--- resource start.
local function withChameleonGroup(groups)
    local first = chameleonRange()
    if not first then return groups end

    local paints = {}
    for position, label in ipairs(CHAMELEON_PAINTS) do
        paints[position] = { index = first + position - 1, label = label }
    end

    local copy = {}
    for i, group in ipairs(groups) do copy[i] = group end

    copy[#copy + 1] = { group = 'chameleon', label = L('variant.chameleon'), colors = paints }
    return copy
end

local function collectFor(vehicle, service)
    local kind = Variant.kindOf(service)
    if not kind then return nil end

    if kind == Variant.Kind.COLOR then
        local variants = colorVariants(service)
        local target = Config.ColorTargets[service.target]

        if variants and variants.groups and target and target.chameleon then
            variants.groups = withChameleonGroup(variants.groups)
        end

        return variants
    end
    if kind == Variant.Kind.CHAMELEON then return chameleonVariants() end
    if kind == Variant.Kind.EXTRA  then return extraVariants(vehicle) end
    if kind == Variant.Kind.LAYOUT then return layoutVariants(service) end
    if kind == Variant.Kind.TINT   then return tintVariants() end
    if kind == Variant.Kind.LIVERY then return liveryVariants(vehicle) end
    if kind == Variant.Kind.WHEELS then return wheelVariants(vehicle) end

    return modVariants(vehicle, service.modType)
end

--- Everything the customer can choose from on THIS vehicle, keyed by service.
--- A service missing from the result has nothing to offer on this model - the
--- UI greys it out rather than selling a part that does not exist.
function Variants.collect(vehicle)
    if not vehicle or vehicle == 0 then return {} end

    SetVehicleModKit(vehicle, 0)

    local result = {}

    for _, services in pairs(Config.Services) do
        for serviceId, service in pairs(services) do
            local variants = collectFor(vehicle, service)
            if variants then result[serviceId] = variants end
        end
    end

    return result
end


--- Is this paint index one of the chameleon paints?
function Variants.isChameleonIndex(index)
    local first, last = chameleonRange()
    if not first then return false end

    return index >= first and index <= last
end

--- What IS in the colour slot of this service - regardless of whether it
--- belongs to it.
---
--- The difference from 'fittedColor' below: there it is about "is this service
--- fitted", and a chameleon paint is not fitted for the ordinary paint job
--- (and vice versa). The preview needs the other question: what do I reset to
--- when the customer takes their selection away again?
---
--- ALL NINE targets from Config.ColorTargets, not just the four paint slots.
--- 'fittedColor' only knows primary/secondary/pearlescent/wheel - with that
--- alone, interior, dashboard, tyre smoke, neon and xenon could NOT be reset
--- after a preview: the headlight stayed in the tried colour after the
--- customer clicked the selection away again.
---
--- Also captured is what 'Install.apply' switches on as a side effect: the mod
--- slot for smoke and xenon, the tubes for neon. Without that the reset would
--- give the colour back but leave the light on.
function Variants.captureSlot(vehicle, service)
    if type(service) ~= 'table' then return nil end
    if not Variant.isColor(Variant.kindOf(service)) then return nil end

    local target = service.target

    if target == 'primary' or target == 'secondary' then
        local primary, secondary = GetVehicleColours(vehicle)
        local custom = target == 'primary'
            and GetIsVehiclePrimaryColourCustom(vehicle)
            or GetIsVehicleSecondaryColourCustom(vehicle)

        -- A freely mixed colour is NOT in the palette index. Remembering only
        -- that would mean a tried palette colour permanently overwrites the
        -- customer's custom colour.
        if custom then
            -- Not `a and f() or g()`: that keeps only the first of the three values.
            local r, g, b
            if target == 'primary' then
                r, g, b = GetVehicleCustomPrimaryColour(vehicle)
            else
                r, g, b = GetVehicleCustomSecondaryColour(vehicle)
            end

            return { rgb = { r = r, g = g, b = b } }
        end

        return { color = target == 'primary' and primary or secondary }
    end

    if target == 'pearlescent' or target == 'wheel' then
        local pearlescent, wheelColor = GetVehicleExtraColours(vehicle)
        return { color = target == 'pearlescent' and pearlescent or wheelColor }
    end

    if target == 'interior'  then return { color = GetVehicleInteriorColour(vehicle) } end
    if target == 'dashboard' then return { color = GetVehicleDashboardColour(vehicle) } end

    if target == 'tiresmoke' then
        local r, g, b = GetVehicleTyreSmokeColor(vehicle)
        return { rgb = { r = r, g = g, b = b }, mod = IsToggleModOn(vehicle, 20) }
    end

    if target == 'neon' then
        local r, g, b = GetVehicleNeonLightsColour(vehicle)
        local sides = {}

        for side = 0, 3 do sides[side] = IsVehicleNeonLightEnabled(vehicle, side) end

        return { rgb = { r = r, g = g, b = b }, sides = sides }
    end

    if target == 'xenon' then
        return {
            color = GetVehicleXenonLightsColour(vehicle),
            mod = IsToggleModOn(vehicle, 22),
        }
    end

    return nil
end

local function fittedColor(vehicle, service)
    local primary, secondary = GetVehicleColours(vehicle)
    local pearlescent, wheelColor = GetVehicleExtraColours(vehicle)

    local byTarget = {
        primary     = primary,
        secondary   = secondary,
        pearlescent = pearlescent,
        wheel       = wheelColor,
    }

    local index = byTarget[service.target]
    if not index then return nil end

    -- A chameleon paint sits in the primary slot, so "what is fitted" depends on
    -- which of the two services is asking.
    local isChameleon = Variants.isChameleonIndex(index)

    if service.variants == Variant.Kind.CHAMELEON then
        return isChameleon and { color = index } or nil
    end
    if isChameleon then return nil end

    return { color = index }
end

local function neonSides(vehicle)
    local on = {}

    for side = 0, 3 do
        on[side] = IsVehicleNeonLightEnabled(vehicle, side) == true
    end
    return on
end

local function fittedLayout(vehicle, service)
    local layouts = Variant.layoutsFor(service)
    if not layouts then return nil end

    local on = neonSides(vehicle)

    for position, entry in ipairs(layouts) do
        local wanted = {}
        for _, side in ipairs(entry.sides or {}) do wanted[side] = true end

        local matches = true
        for side = 0, 3 do
            if on[side] ~= (wanted[side] == true) then
                matches = false
                break
            end
        end

        if matches then return { index = position - 1 } end
    end

    return nil
end

--- The current state of the extras, in the same form the customer sends.
---
--- Needed in two places: for the ticks when opening the catalog and for the
--- reset that writes back the state from BEFORE the preview.
local function fittedExtras(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    local extras = {}
    local found = false

    for id = Variant.EXTRA_MIN, Variant.EXTRA_MAX do
        if DoesExtraExist(vehicle, id) then
            -- See 'extraVariants': the number 1 means on, not 'true'. It
            -- matters more here, because this is the RESET - with the wrong
            -- comparison it remembered every enabled extra as "was off" and
            -- switched it off on reset.
            local roh = IsVehicleExtraTurnedOn(vehicle, id)
            extras[tostring(id)] = roh ~= nil and roh ~= false and roh ~= 0
            found = true
        end
    end

    if not found then return nil end

    return { extras = extras }
end

local function fittedFor(vehicle, service)
    local kind = Variant.kindOf(service)
    if not kind then return nil end

    if Variant.isColor(kind) then return fittedColor(vehicle, service) end
    if kind == Variant.Kind.EXTRA  then return fittedExtras(vehicle) end
    if kind == Variant.Kind.LAYOUT then return fittedLayout(vehicle, service) end

    if kind == Variant.Kind.TINT then
        return { index = GetVehicleWindowTint(vehicle) }
    end

    if kind == Variant.Kind.LIVERY then
        local livery = liveryIndex(vehicle)
        return livery >= 0 and { index = livery } or nil
    end

    local index = GetVehicleMod(vehicle, service.modType)
    if index == nil or index < 0 then return nil end

    if kind == Variant.Kind.WHEELS then
        return { index = index, wheelType = GetVehicleWheelType(vehicle) }
    end

    return { index = index }
end

-- Which paint finish is currently on a slot. GTA hands out the paint type, the
-- names for it are in Config.PaintFinishes - several of them share type 0,
-- which does not matter for resetting.
local function currentFinish(paintType)
    for _, entry in ipairs(Config.PaintFinishes or {}) do
        if entry.paintType == paintType then return entry.id end
    end
    return nil
end

local function captureColor(vehicle, service)
    local target = service.target

    if target == 'primary' then
        local paintType = GetVehicleModColor_1(vehicle)
        local finish = currentFinish(paintType)

        if GetIsVehiclePrimaryColourCustom(vehicle) then
            local r, g, b = GetVehicleCustomPrimaryColour(vehicle)
            return { rgb = { r = r, g = g, b = b }, finish = finish }
        end

        local index = GetVehicleColours(vehicle)
        return { color = index, finish = finish }
    end

    if target == 'secondary' then
        local paintType = GetVehicleModColor_2(vehicle)
        local finish = currentFinish(paintType)

        if GetIsVehicleSecondaryColourCustom(vehicle) then
            local r, g, b = GetVehicleCustomSecondaryColour(vehicle)
            return { rgb = { r = r, g = g, b = b }, finish = finish }
        end

        local _, index = GetVehicleColours(vehicle)
        return { color = index, finish = finish }
    end

    if target == 'pearlescent' then
        local pearlescent = GetVehicleExtraColours(vehicle)
        return { color = pearlescent }
    end

    if target == 'wheel' then
        local _, wheelColor = GetVehicleExtraColours(vehicle)
        return { color = wheelColor }
    end

    if target == 'interior'  then return { color = GetVehicleInteriorColour(vehicle) } end
    if target == 'dashboard' then return { color = GetVehicleDashboardColour(vehicle) } end

    if target == 'tiresmoke' then
        local r, g, b = GetVehicleTyreSmokeColor(vehicle)
        return { rgb = { r = r, g = g, b = b } }
    end

    return nil
end

--- What the slot LOOKED like before the preview touched it - in exactly the
--- form Install.apply accepts again. That way a single service can be reset
--- without resetting the whole vehicle: doing that made the wheels flicker
--- briefly and the fuel level jump.
function Variants.captureFor(vehicle, service)
    if not vehicle or vehicle == 0 or not service then return nil end
    if service.bridge or service.repairs then return nil end

    -- The tyre lettering. It has neither 'modType' nor 'variants' and would
    -- fall through here - the preview would have no state to return to, and
    -- the lettering would stay on the tyre after deselecting. The same gap as
    -- with the rims, just on a different toggle.
    --
    -- On stock wheels there is no lettering and nothing to reset: the install
    -- already fails there (see Install.apply).
    if service.tyreLetters ~= nil then
        local front = GetVehicleMod(vehicle, 23)
        local rear  = GetVehicleMod(vehicle, 24)

        if front < 0 and rear < 0 then return nil end

        return {
            letters = (front >= 0 and tyreLettersOn(vehicle, 23))
                or (rear >= 0 and tyreLettersOn(vehicle, 24)),
        }
    end

    local kind = Variant.kindOf(service)

    if Variant.isColor(kind) then return captureColor(vehicle, service) end
    if kind == Variant.Kind.EXTRA  then return fittedExtras(vehicle) end
    if kind == Variant.Kind.LAYOUT then return fittedLayout(vehicle, service) end

    if kind == Variant.Kind.TINT then
        return { index = GetVehicleWindowTint(vehicle) }
    end

    if kind == Variant.Kind.LIVERY then
        return { index = liveryIndex(vehicle) }
    end

    if service.modType == nil then return nil end

    if service.toggle then
        -- As in client/ui/catalog.lua: 'IsToggleModOn' returns the NUMBER 1
        -- for "on", not 'true'. A comparison with '== true' would always be
        -- false - and this value is the RESET. It would remember every enabled
        -- toggle as "was off" and switch it off on reset.
        local roh = IsToggleModOn(vehicle, service.modType)
        return { toggle = roh ~= nil and roh ~= false and roh ~= 0 }
    end

    local index = GetVehicleMod(vehicle, service.modType)

    if kind == Variant.Kind.WHEELS then
        return {
            index = index,
            wheelType = GetVehicleWheelType(vehicle),
            -- The tyre lettering is not a slot of its own but a toggle ON the
            -- wheel mod - and 'SetVehicleMod' sets it to 'off' when the rim is
            -- set again. Without it the reset would return the rim but without
            -- lettering.
            letters = index >= 0 and tyreLettersOn(vehicle, 23) or nil,
        }
    end

    return { index = index }
end

--- What is ALREADY on the vehicle, keyed by service. Without this the catalog
--- sells a chameleon paint to a car that is already wearing one, and offers no
--- way to say "take it off".
function Variants.fitted(vehicle)
    if not vehicle or vehicle == 0 then return {} end

    SetVehicleModKit(vehicle, 0)

    local result = {}

    for _, services in pairs(Config.Services) do
        for serviceId, service in pairs(services) do
            local value = fittedFor(vehicle, service)
            if value then result[serviceId] = value end
        end
    end

    return result
end
