Persistence = {}

-- Existing tuning comes from the database; only the newly installed step may
-- change its fields. Damage and operating values come from the live client.
--
-- Only the listed keys may change for a step; anything else is reverted.

-- NOTE, KEY NAMES.
--
-- The names below are read off the framework's vehicle properties (ESX
-- 'ESX.Game.GetVehicleProperties'), not guessed. Spellings differ between
-- forks: 'tyreHealth' vs. 'tireHealth', for example.
--
-- A key that does not exist never shows up among the changes and costs
-- nothing. That is why both spellings are listed where forks differ - better
-- one entry too many than another round of debugging.
local IGNORED_KEYS = {
    -- Protected is the IDENTITY of the vehicle - text and model.
    -- 'plateIndex' is NOT on this list: it is only the look of the plate,
    -- and whatever is listed here never shows up among the changes, so no
    -- service could sell it.
    plate = true, model = true,

    -- Change by themselves during operation and are sold by no service.
    -- Without 'oilLevel' an oil change would be rejected just like a
    -- repair.
    fuelLevel = true, dirtLevel = true, oilLevel = true,
    bodyHealth = true, engineHealth = true, tankHealth = true,

    -- te_mechanic's own fields.
    damage = true, wear = true, mileage = true,
}

-- Which property keys a colour service may change. A paint job is allowed to
-- repaint what it was sold for and nothing else - without this, one finished
-- step would open every colour on the vehicle.
-- 'customPrimaryColor' belongs here: a freely mixed colour does NOT live in
-- color1, which stays the palette index. Without the key the check rejects
-- every custom colour and the car is back in its old paint after a spawn.
-- The PAINT TYPE belongs to the colour and not next to it.
--
-- The paint type is not an extra: a primary paint sets it together with the
-- colour ('SetVehicleModColor_1' in client/vehicle/install.lua), and the
-- chameleon paint IS nothing else than a paint type of its own in the same
-- slot. Without 'paintType1' it would be turned back to the old state on
-- save - the customer orders matte, sees matte, and after the next spawn
-- his car has its old gloss again.
--
-- 'paintType2' as well: the second colour sets its paint type the same way
-- ('SetVehicleModColor_2'), and a key the framework does not know never
-- shows up among the changes and costs nothing - the same reasoning as for
-- the double spellings above.
local COLOR_KEYS = {
    -- 'colorPrimary' is the ESX name; 'color1' and 'customPrimaryColor' are
    -- the spellings of other forks. A freely mixed colour lives in the same
    -- field - it then holds a table of three numbers instead of a palette
    -- index.
    -- 'pearlescentColor' belongs here too, although the primary paint does
    -- not want to change the pearlescent: it reads it with
    -- 'GetVehicleExtraColours' from the car and passes it back unchanged to
    -- 'SetVehicleModColor_1' (client/vehicle/install.lua). If the value on the
    -- car differs from the database - e.g. because the car came out of the
    -- garage with another pearlescent - it would count as an uncovered change
    -- on save and be dropped. The car would then look different from right
    -- after the work.
    -- The separate entry 'pearlescent' below stays: it covers the service
    -- that ONLY changes the pearlescent.
    primary     = { 'colorPrimary', 'color1', 'customPrimaryColor', 'paintType1',
                    'pearlescentColor' },
    secondary   = { 'colorSecondary', 'color2', 'customSecondaryColor', 'paintType2' },
    pearlescent = { 'pearlescentColor' },
    wheel       = { 'wheelColor' },
    interior    = { 'interiorColor' },
    dashboard   = { 'dashboardColor' },
    -- Coloured smoke needs the mod switched on as well, so that key belongs to
    -- the service that sold it.
    tiresmoke   = { 'tyreSmokeColor', 'modSmokeEnabled' },
    neon        = { 'neonEnabled', 'neonColor' },
    -- Depending on the framework version xenon lives in three different
    -- fields, and the custom colour in two of them again.
    xenon       = { 'xenonColor', 'headlightColor', 'xenonsCustomColor',
                    'xenonCustomColor', 'xenonCustomColorEnabled' },
}

-- What a REPAIR may change in the vehicle state.
--
-- 'doorStatus' and 'windowStatus' must be allowed here, otherwise every
-- repair writes into the void: the step runs through, the invoice goes
-- out, and nothing is saved - the repaired car is broken again after the
-- next park.
--
-- ALL damage keys, not just the repaired one. That is intended and not a
-- loophole: for doors and headlights 'Repairs.apply' restores the whole
-- vehicle via 'SetVehicleFixed' and afterwards only re-applies what can be
-- re-applied - doors for example not, because GTA knows no "damaged but
-- attached". The car IS then more repaired than paid for. That is how
-- client/vehicle/repairs.lua works, and a check that rejects it rejects its
-- own implementation.
--
-- Both spellings, because they differ between framework versions. A key
-- that does not exist never shows up among the changes.
--
-- The TYRES are separate, because they need a second way in.
--
-- The tyre change carries neither 'restores' nor 'repairs': its work runs
-- through the choreography in client/work/wheels.lua and never reaches
-- 'Install.apply'. For the check here that would mean: the freshly changed
-- tyre is an UNCOVERED change and gets turned back to the stored state -
-- the customer sees intact tyres, parks, spawns the car again, and is back
-- on the burst ones.
--
-- Therefore the tyre keys may also come in through 'Const.TyreServices',
-- and ONLY they: a service that takes a wheel off has no business with the
-- state of doors and windows.
local TYRE_KEYS = {
    -- 'tireHealth' and 'tireBurstState' are the real names here.
    'tireHealth',   'tireBurstState', 'tireBurstCompletely',
    'tyreHealth',   'tyreBurst',      'tyres', 'wheelsHealth',
}

local DAMAGE_KEYS = {
    'windowStatus', 'windowsBroken',
    'doorStatus',   'doorsBroken',
}

for _, key in ipairs(TYRE_KEYS) do
    DAMAGE_KEYS[#DAMAGE_KEYS + 1] = key
end

local VARIANT_KEYS = {
    [Variant.Kind.TINT]   = { 'windowTint' },
    [Variant.Kind.LIVERY] = { 'modLivery', 'livery', 'liveryRoof' },
    -- Rims bring size, width and the custom tyres along: whoever changes
    -- the set changes all five fields at once.
    [Variant.Kind.WHEELS] = { 'wheels', 'wheelSize', 'wheelWidth',
                              'modFrontWheels', 'modBackWheels',
                              'modCustomTiresF', 'modCustomTiresR' },
    -- The underglow only switches which tubes are on. Its colour is sold
    -- by a separate service, which brings its own key.
    [Variant.Kind.LAYOUT] = { 'neonEnabled' },

    -- The vehicle extras. ESX stores them as ONE table ('extras'), not as a
    -- field per extra - so the one key is enough for all. Both spellings,
    -- as everywhere here: a key the framework does not know never shows up
    -- among the changes and costs nothing.
    [Variant.Kind.EXTRA] = { 'extras', 'vehicleExtras' },
}

-- What an install or removal in the tuning state changes along in the
-- vehicle properties.
--
-- Neon and xenon have ONE source: the tuning state (state bag, see
-- client/vehicle/tuning.lua). The properties only mirror what the car
-- currently shows - te_garage reads them that way when parking anyway, and
-- on spawn the tuning state sets them again right away. This is only about
-- a REMOVAL being allowed to take the mirror along: otherwise 'neonEnabled'
-- and 'modXenon' would stay on the old state, and the framework would
-- switch the removed light back on at the next spawn.
local TUNING_KEYS = {
    rgb   = { 'neonEnabled', 'neonColor' },
    xenon = { 'modType_22', 'xenonColor', 'headlightColor', 'xenonsCustomColor',
              'xenonCustomColor', 'xenonCustomColorEnabled' },
}

-- Which property keys a completed step is allowed to touch.
local function allowedKeys(order)
    local allowed = {}

    local function allow(keys)
        for _, key in ipairs(keys) do allowed[key] = true end
    end

    for _, step in ipairs(order.steps or {}) do
        if step.state == Const.StepState.DONE then
            local service = Pricing.findService(step.service)

            if service then
                local kind = Variant.kindOf(service)

                -- The chameleon paint too: it is a colour like any other and lives
                -- in the same slot. Checked against COLOR alone it would fail and
                -- be gone after the next spawn.
                if Variant.isColor(kind) then
                    allow(COLOR_KEYS[service.target] or {})
                elseif VARIANT_KEYS[kind] then
                    if kind == Variant.Kind.LAYOUT and service.layout == 'plate' then
                        allow({ 'plateIndex' })
                    else
                        allow(VARIANT_KEYS[kind])
                    end
                end

                if service.tyreLetters ~= nil then
                    allow({ 'modCustomTiresF', 'modCustomTiresR' })
                end

                -- A REMOVAL without a colour choice ('removes', e.g.
                -- 'tiresmoke_remove') may write the same fields as the colour
                -- service for the same target. It has no 'variants', so it would
                -- fail above - and 'modSmokeEnabled' would be turned back to
                -- 'true' on save. The smoke would be back after the next spawn.
                if service.removes and type(service.target) == 'string'
                    and COLOR_KEYS[service.target]
                then
                    allow(COLOR_KEYS[service.target])
                end

                -- A repair may write the damage state. Without this every repair
                -- would have no effect once the vehicle was parked and taken out
                -- again.
                if service.restores or service.repairs then
                    allow(DAMAGE_KEYS)
                end

                -- The wheel change. It really repairs the tyre ('putWheelBack' in
                -- client/work/wheels.lua) but carries no 'restores' - see the
                -- explanation at 'TYRE_KEYS'.
                if Const.TyreServices[step.service] then
                    allow(TYRE_KEYS)
                end

                -- ONLY its own mod slot. A collective flag 'allowed.mods = true'
                -- would let EVERY key matching 'mod' + letters through - an
                -- antenna for a few hundred dollars would unlock engine, turbo,
                -- armour, brakes and transmission without a part from storage.
                if service.modType then
                    allowed['modType_' .. service.modType] = true
                end

                if service.tuning and TUNING_KEYS[service.tuning.feature] then
                    allow(TUNING_KEYS[service.tuning.feature])
                end
            end
        end
    end

    return allowed
end

--- Which permission key a property needs.
---
--- ESX writes mod parts as 'mods' (a table) OR as single 'modEngine' /
--- 'modTurbo' fields, depending on the version. Both must map to the same
--- slot, otherwise the check depends on the spelling.
local MOD_SLOTS = {
    modSpoilers = 0, modFrontBumper = 1, modRearBumper = 2, modSideSkirt = 3,
    modExhaust = 4, modFrame = 5, modGrille = 6, modHood = 7, modFender = 8,
    modRightFender = 9, modRoof = 10, modEngine = 11, modBrakes = 12,
    modTransmission = 13, modHorns = 14, modSuspension = 15,
    -- Both spellings: ESX writes 'modArmor'.
    modArmor = 16, modArmour = 16,
    modTurbo = 18, modXenon = 22, modFrontWheels = 23, modBackWheels = 24,
    modPlateHolder = 25, modVanityPlate = 26, modTrimA = 27, modOrnaments = 28,
    modDashboard = 29,
    modDial = 30, modDoorSpeaker = 31, modSeats = 32, modSteeringWheel = 33,
    modShifterLeavers = 34, modAPlate = 35, modSpeakers = 36, modTrunk = 37,
    modHydrolic = 38, modEngineBlock = 39, modAirFilter = 40, modStruts = 41,
    modArchCover = 42, modAerials = 43, modTrimB = 44, modTank = 45,
    modWindows = 46, modLivery = 48,
    -- The light bar. ESX calls it 'modKit49'.
    modKit49 = 49,
}

-- Tuning has an authoritative database baseline. Live wear/damage does not:
-- it changes while driving, long before the garage writes the next snapshot.
local LIVE_KEYS = {
    fuelLevel = true, dirtLevel = true, oilLevel = true,
    bodyHealth = true, engineHealth = true, tankHealth = true,
    petrolTankHealth = true, damage = true, deformation = true,
    wear = true, mileage = true, tyres = true, wheelsHealth = true,
}
for _, key in ipairs(DAMAGE_KEYS) do LIVE_KEYS[key] = true end

local TUNING_FIELDS = { plateIndex = true, bulletProofTyres = true }
for _, group in ipairs({ COLOR_KEYS, VARIANT_KEYS, TUNING_KEYS }) do
    for _, keys in pairs(group) do
        for _, key in ipairs(keys) do TUNING_FIELDS[key] = true end
    end
end

local function tuningKey(key)
    return TUNING_FIELDS[key] or MOD_SLOTS[key] ~= nil
        or (type(key) == 'string' and key:match('^mod') ~= nil)
end

-- A partial ESX properties table: deliberately contains no health, doors,
-- windows, tyres or deformation, so synchronising tuning cannot heal old damage.
function Persistence.tuningProps(plate)
    local tuning = {}
    for key, value in pairs(Db.storedProps(plate) or {}) do
        if tuningKey(key) then tuning[key] = value end
    end
    return tuning
end

local function currentKey(allowed, key)
    local slot = MOD_SLOTS[key]
    return slot and allowed['modType_' .. slot] == true or allowed[key] == true
end

--- The slot and index the finished step paid for, when it is a fixed one:
--- the performance tiers carry it on the service ('modIndex'), a chosen part in
--- the step's value. The writer's properties may set that slot to this index
--- only - not to a higher tier than the one sold.
local function paidIndex(installedStep)
    local service = installedStep and Pricing.findService(installedStep.service)
    if not service or service.modType == nil or service.toggle then return nil end

    local value = installedStep.value
    local index = type(value) == 'table' and tonumber(value.index) or tonumber(service.modIndex)
    if not index then return nil end

    return service.modType, index
end

local function slotOf(key)
    if type(key) == 'number' then return key end
    if type(key) ~= 'string' then return nil end
    return MOD_SLOTS[key] or tonumber(key:match('^modType_(%d+)$')) or tonumber(key)
end

Persistence.paidIndex = paidIndex

local function mergeProperties(stored, incoming, installedStep)
    local merged, rejected = {}, {}
    local paidSlot, paid = paidIndex(installedStep)

    local function overpaid(key, value)
        return paidSlot ~= nil and slotOf(key) == paidSlot and type(value) == 'number' and value ~= paid
    end

    for key, value in pairs(stored or {}) do merged[key] = value end
    -- Only the newly finished installation can change tuning. An engine step
    -- completed earlier is not permission to overwrite it with a stale
    -- snapshot later during a paint, oil or battery step.
    local allowed = installedStep and allowedKeys({ steps = { installedStep } }) or {}
    for key, value in pairs(incoming) do
        if overpaid(key, value) then
            rejected[#rejected + 1] = key
        elseif LIVE_KEYS[key] or currentKey(allowed, key) then
            merged[key] = value
        elseif key == 'mods' and type(value) == 'table' then
            local mods = {}
            for slot, old in pairs(type(merged.mods) == 'table' and merged.mods or {}) do mods[slot] = old end
            for slot, mod in pairs(value) do
                local number = tonumber(slot) or MOD_SLOTS[slot]
                if number and allowed['modType_' .. number] and not overpaid(number, mod) then
                    mods[slot] = mod
                end
            end
            if next(mods) then merged.mods = mods end
        elseif not IGNORED_KEYS[key]
            and json.encode(merged[key]) ~= json.encode(value) then
            rejected[#rejected + 1] = key
        end
    end
    table.sort(rejected)
    return merged, #rejected > 0 and table.concat(rejected, ', ') or nil
end

Persistence.merge = mergeProperties

--- Saves the properties of a vehicle after the work is done.
---
--- PASS 'order' when the caller knows it. Without it this function looks one
--- up by plate - and that is not unique: 'Repository.activeForPlate' returns
--- an order on this plate that is not cancelled, billed ones included
--- (intended, custody depends on it). With several orders on one plate the
--- wrong one may be found, and the checks below then fail
--- ('order.not_yours', 'general.not_on_duty' for an order in another
--- workshop, or 'general.internal_error' from 'hasCompletedWork') - the part
--- was installed and billed, but the database keeps the old state, which the
--- garage re-applies on the next park.
---
--- The mechanic check does NOT need loosening for this: whoever arrives
--- here passed 'Steps.finish', which only lets the assigned mechanic through
--- (unless management, server/order/steps.lua, 'accessibleStep'). With the
--- right order the comparison is correct by itself.
function Persistence.save(source, plate, props, installedStep, order)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return false, 'general.internal_error' end

    order = order or Repository.activeForPlate(plate)
    if not order then return false, 'order.not_found' end
    if order.mechanic ~= xPlayer.identifier then return false, 'order.not_yours' end

    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then
        return false, 'general.not_on_duty'
    end

    local vehicle = Db.vehicle(plate)
    if not vehicle then
        Log.debug('%s is not an owned vehicle, properties not stored', plate)
        return true
    end

    if not Order.hasCompletedWork(order) then
        return false, 'general.internal_error'
    end

    -- Read ONCE, needed twice: once to see what changed, and once to reset
    -- uncovered changes onto it.
    local stored = Db.storedProps(plate)
    local kept, rejected = mergeProperties(stored, props, installedStep)

    if rejected then
        -- WITH the sold services next to it: the question about a dropped
        -- field is always "and what was allowed?".
        local sold = {}
        for _, step in ipairs(order.steps or {}) do
            if step.state == Const.StepState.DONE then sold[#sold + 1] = step.service end
        end

        Log.warn('Properties for %s partly dropped (%s, order #%d): %s - '
            .. 'finished: %s', plate, xPlayer.identifier, order.id, rejected,
            #sold > 0 and table.concat(sold, ', ') or 'no steps')
    end

    props = kept

    if not Garage.saveVehicleProps(plate, props) then
        return false, 'general.internal_error'
    end

    Log.debug('properties for %s stored after order #%d', plate, order.id)

    -- The paint fields with their VALUES, not just "saved".
    --
    -- Needed to diagnose lost paint (the customer sees matte and pearlescent
    -- after the work, but another client entering later sees the old paint):
    -- if the values here are already wrong, the snapshot read from the vehicle
    -- was wrong (suspect: read without network ownership); if they are right
    -- here and wrong in the database later, something overwrites them after
    -- saving - then the entering client is the suspect.
    --
    -- Only for paint orders, so the log does not get an extra line for every
    -- oil change.
    local isPaint = false
    for _, step in ipairs(order.steps or {}) do
        local service = step.state == Const.StepState.DONE
            and Pricing.findService(step.service) or nil

        if service and Variant.isColor(Variant.kindOf(service)) then
            isPaint = true
            break
        end
    end

    if isPaint then
        -- A freely mixed colour is a table of three in the same field as the
        -- palette index. 'tostring' on it gives a memory address ('table:
        -- 538454...') - and exactly the RGB cases are the interesting ones
        -- here. Same formatting as in te_garage when parking.
        local function colour(value)
            if type(value) ~= 'table' then return tostring(value) end
            return ('rgb(%s,%s,%s)'):format(tostring(value[1]),
                tostring(value[2]), tostring(value[3]))
        end

        Log.debug('Paint saved %s (#%d): color1=%s paintType1=%s '
            .. 'pearlescent=%s wheel=%s color2=%s paintType2=%s',
            plate, order.id,
            colour(props.color1 ~= nil and props.color1 or props.colorPrimary),
            tostring(props.paintType1),
            tostring(props.pearlescentColor),
            tostring(props.wheelColor),
            colour(props.color2 ~= nil and props.color2 or props.colorSecondary),
            tostring(props.paintType2))
    end

    return true
end

--- Saving without an order, for /admintuning.
---
--- The whole check chain above depends on an order: which property may be
--- changed is said by the step that sold it. For the admin install there is
--- no order, and the permission is the answer to the same question - whoever
--- has the ACE may set anything anyway.
---
--- So the check here is a single one, and it is the right one: does this
--- player have the ACE? Whoever bypasses it cannot even open the catalog.
function Persistence.adminSave(source, plate, props)
    if not Permissions.mayAdminTune(source) then
        return false, 'general.no_permission'
    end

    if type(plate) ~= 'string' or type(props) ~= 'table' then
        return false, 'general.internal_error'
    end

    -- See server/catalog/api.lua: nil would run into the database query and
    -- leave the caller without an answer.
    local trimmed = Const.Plate(plate)
    if not trimmed then return false, 'general.internal_error' end

    -- No vehicle from the garage: there is nothing to save, and that is not
    -- an error. The car keeps its tuning until it despawns.
    if not Db.vehicle(trimmed) then
        Log.debug('%s is not an owned vehicle, admin tuning not stored', trimmed)
        return true
    end

    if not Garage.saveVehicleProps(trimmed, props) then
        return false, 'general.internal_error'
    end

    Log.debug('properties for %s stored after admin tuning', trimmed)
    return true
end

TE.callback.registerCb('te_mechanic:adminSaveProps', function(source, cb, plate, props)
    local ok, reason = Persistence.adminSave(source, plate, props)
    cb({ ok = ok, reason = reason })
end)
