Bootstrap = {}

local problems = {}
local RECHECK_SECONDS = 10

-- Until startup is through, NOTHING may write.
--
-- A `return` in the start handler only aborts that handler. All server
-- callbacks and net events of the other files are long registered and keep
-- answering. On a conflict that would mean: `TuningStore.load()` is skipped,
-- the cache stays EMPTY, and the first write would put a row of nothing but
-- defaults over the real tuning state. The protection against data loss
-- would cause it.
--
-- Hence the flag here, which every write path checks, and which every
-- background job (maintenance, cleanup, duty clock) waits for through
-- Bootstrap.awaitReady(). A resource cannot stop itself - StopResource on the
-- own name does nothing - so the flag is the only bolt there is.
local ready = false
local failed = false

function Bootstrap.isReady()
    return ready
end

--- For background jobs: waits until startup is through. false when it failed,
--- the job must then end without touching anything.
function Bootstrap.awaitReady()
    while not ready and not failed do
        Wait(1000)
    end
    return ready
end

--- Startup failed: stays inactive and says so loudly. Error and warning lines
--- always reach the server console (te_bridge log area), with or without a log
--- script.
local function shutDown()
    failed = true
    Log.error('te_mechanic stays INACTIVE: no workshop, no order, no background job runs. ' ..
        'Fix the lines above and restart the resource.')
end

local function fail(message, ...)
    problems[#problems + 1] = select('#', ...) > 0 and message:format(...) or message
end

local validStationTypes = {
    [Const.Station.LIFT] = true,
    [Const.Station.PAINTBOOTH] = true,
    [Const.Station.DYNO] = true,
    [Const.Station.STORAGE] = true,
    [Const.Station.AIRCRAFT] = true,
}

local function validateStation(workshopId, index, station)
    if type(station) ~= 'table' or not validStationTypes[station.type] then
        fail("workshops.lua: '%s' station %d has an unknown type", workshopId, index)
        return
    end

    if not station.coords then
        fail("workshops.lua: '%s' station %d has no coords", workshopId, index)
    end

    if station.classes ~= nil and station.classes ~= 'all' then
        if type(station.classes) ~= 'table' then
            fail("workshops.lua: '%s' station %d classes must be 'all' or a list",
                workshopId, index)
        else
            for _, class in ipairs(station.classes) do
                if type(class) ~= 'number' or class < 0 or class >= Const.VehicleClassCount then
                    fail("workshops.lua: '%s' station %d has invalid vehicle class %s",
                        workshopId, index, tostring(class))
                end
            end
        end
    end

    local prop = station.prop
    if prop == nil then return end

    if type(prop) ~= 'table' then
        fail("workshops.lua: '%s' station %d has a malformed prop", workshopId, index)
        return
    end

    -- The lifts from the prop pack only name their kind, the models are in
    -- shared/liftkinds.lua.
    if prop.kind ~= nil then
        if not LiftKinds.kinds[prop.kind] then
            fail("workshops.lua: '%s' station %d has an unknown prop kind '%s'",
                workshopId, index, tostring(prop.kind))
        end
    elseif prop.case == nil and prop.platform == nil then
        fail("workshops.lua: '%s' station %d needs a prop case or platform",
            workshopId, index)
    end

    for _, field in ipairs({ 'offsetZ', 'caseOffsetZ', 'headingOffset', 'caseHeadingOffset' }) do
        local value = prop[field]
        if value ~= nil and type(value) ~= 'number' then
            fail("workshops.lua: '%s' station %d has an invalid prop %s - expected a number",
                workshopId, index, field)
        end
    end

    for _, field in ipairs({ 'case', 'platform' }) do
        local model = prop[field]
        if model ~= nil and type(model) ~= 'string' and type(model) ~= 'number' then
            fail("workshops.lua: '%s' station %d has an invalid prop %s - expected a "
                .. 'model name or hash', workshopId, index, field)
        end
    end
end

local function validateWorkshop(id, workshop)
    if type(workshop.label) ~= 'string' or workshop.label == '' then
        fail("workshops.lua: '%s' has no label", id)
    end

    if workshop.kind ~= Const.WorkshopKind.LEGAL
        and workshop.kind ~= Const.WorkshopKind.ILLEGAL
        and workshop.kind ~= Const.WorkshopKind.ALL
    then
        fail("workshops.lua: '%s' has kind '%s', expected 'legal', 'illegal' or 'all'",
            id, tostring(workshop.kind))
    end

    if workshop.classes ~= 'all' then
        if type(workshop.classes) ~= 'table' then
            fail("workshops.lua: '%s' classes must be 'all' or a list", id)
        else
            for _, class in ipairs(workshop.classes) do
                if type(class) ~= 'number' or class < 0 or class >= Const.VehicleClassCount then
                    fail("workshops.lua: '%s' has invalid vehicle class %s", id, tostring(class))
                end
            end
        end
    end

    if not workshop.counter then
        fail("workshops.lua: '%s' has no counter position", id)
    end

    for index, point in ipairs(Const.CatalogPoints(workshop)) do
        local kind = type(point)

        if kind ~= 'vector3' and kind ~= 'vector4'
            and not (kind == 'table' and type(point.x) == 'number')
        then
            fail("workshops.lua: '%s' catalog point %d is not a coordinate", id, index)
        end
    end

    if type(workshop.stations) ~= 'table' or #workshop.stations == 0 then
        fail("workshops.lua: '%s' has no stations", id)
    else
        for index, station in ipairs(workshop.stations) do
            validateStation(id, index, station)
        end
    end

    if workshop.toolCarts ~= nil then
        if type(workshop.toolCarts) ~= 'table' then
            fail("workshops.lua: '%s' toolCarts must be a list of coords", id)
        else
            for index, coords in ipairs(workshop.toolCarts) do
                if type(coords) ~= 'vector4' and type(coords) ~= 'vector3' then
                    fail("workshops.lua: '%s' tool cart %d has no coords", id, index)
                end
            end
        end
    end

    if Config.Decor.enabled and Config.Decor.toolCart and Config.Decor.toolCart.required
        and #(workshop.toolCarts or {}) == 0
    then
        fail("workshops.lua: '%s' has no toolCarts, but a tool cart is required "
            .. 'to work - see Config.Decor.toolCart.required', id)
    end

    -- 'storage' are the SHELVES, not four separate storages: where the
    -- mechanic walks to fetch a part. The storage behind them is one per
    -- workshop (Const.StashId).
    if type(workshop.storage) ~= 'table' then
        fail("workshops.lua: '%s' has no shelves", id)
    else
        for area in pairs(workshop.storage) do
            if not Const.IsStorageArea(area) then
                fail("workshops.lua: '%s' has unknown shelf '%s'", id, tostring(area))
            end

            local points = Const.StoragePoints(workshop, area)

            if #points == 0 then
                fail("workshops.lua: '%s' shelf '%s' has no point", id, tostring(area))
            end

            for index, point in ipairs(points) do
                local kind = type(point)

                if kind ~= 'vector3' and kind ~= 'vector4'
                    and not (kind == 'table' and type(point.x) == 'number')
                then
                    fail("workshops.lua: '%s' shelf '%s' point %d is not a coordinate",
                        id, tostring(area), index)
                end
            end
        end
    end

    if Config.Custody.enabled then
        local menu, spawns = Const.CustodyPoints(workshop)

        if #spawns == 0 then
            fail("workshops.lua: '%s' has no custody spawn point", id)
        elseif not menu then
            fail("workshops.lua: '%s' has no custody menu point", id)
        end
    end
end

local function validateParts()
    for item, part in pairs(Config.Parts) do
        -- 'area' is the shelf where the part is fetched, not its storage.
        if not Const.IsStorageArea(part.area) then
            fail("parts.lua: '%s' has unknown shelf '%s'", item, tostring(part.area))
        end

        for index, entry in ipairs(part.tiers or {}) do
            if type(entry.tier) ~= 'string' or entry.tier == '' then
                fail("parts.lua: '%s' tier %d has no id", item, index)
            end
            if type(entry.label) ~= 'string' or entry.label == '' then
                fail("parts.lua: '%s' tier %d has no label", item, index)
            end
            if entry.buyPrice ~= nil and (type(entry.buyPrice) ~= 'number' or entry.buyPrice < 0) then
                fail("parts.lua: '%s' tier %d has an invalid buyPrice", item, index)
            end
        end
        if type(part.buyPrice) ~= 'number' or part.buyPrice < 0 then
            fail("parts.lua: '%s' has no valid buyPrice", item)
        end
        if not Inventory.itemExists(item) then
            fail("parts.lua: item '%s' does not exist in the inventory (%s), see install/items/", item, Inventory.name())
        end
    end
end

--- Two services may only share a mod slot if they mean the same thing.
---
--- The slot is the place on the vehicle where GTA puts the part. Two
--- services with the same slot are either tiers of one thing (engine 1-4,
--- all on 11, each with its own 'modIndex') or a mistake.
---
--- Such a mistake is expensive: a cosmetic part entered on slot 11 installs
--- an ENGINE, one on slot 12 installs BRAKES - cheap cosmetic parts unlocking
--- expensive performance.
---
--- The check: a service where the CUSTOMER picks the variant ('variants')
--- and one with a fixed 'modIndex' can never mean the same thing. If they
--- meet in the same slot, one of them is entered wrongly.
local function validateModSlots()
    local picked, fixed = {}, {}

    for _, services in pairs(Config.Services) do
        for id, service in pairs(services) do
            if type(service.modType) == 'number' then
                if service.modIndex ~= nil then
                    fixed[service.modType] = fixed[service.modType] or {}
                    table.insert(fixed[service.modType], id)
                elseif service.variants then
                    picked[service.modType] = picked[service.modType] or {}
                    table.insert(picked[service.modType], id)
                end
            end
        end
    end

    for slot, chosen in pairs(picked) do
        if fixed[slot] then
            table.sort(chosen)
            table.sort(fixed[slot])

            fail("services: mod slot %d is claimed by '%s' (customer picks) and by " ..
                "'%s' (fixed index) - one of them sits in the wrong slot",
                slot, table.concat(chosen, ', '), table.concat(fixed[slot], ', '))
        end
    end
end

--- A service may set its body posture itself. If the name does not exist, it
--- silently has no effect - hence checked here.
local function validatePostures()
    local postures = Config.Carry.postures or {}

    for _, services in pairs(Config.Services) do
        for id, service in pairs(services) do
            if service.posture and not postures[service.posture] then
                fail("services: '%s' uses unknown posture '%s'", id, tostring(service.posture))
            end
        end
    end
end

--- Does this service do anything to the vehicle at all?
---
--- The most expensive kind of bug is the one you do NOT see: a repair
--- without an effect field runs through completely - parts booked out,
--- animation played, invoice sent - and the car leaves the workshop
--- unchanged. Only the customer notices, and only after paying.
---
--- Hence a bolt here instead of a visual check. One of these fields must be
--- set:
local EFFECT_FIELDS = {
    'modType',      -- installs a part
    'restores',     -- restores something on the vehicle
    'resets',       -- resets a wear value
    'resetsPaint',
    'repairs',      -- restores everything
    'protection',   -- wax, sealant
    'tuning',        'target',      'bridge',
    'layout',       -- neon layout (underglow)
    'livery',
    'toggle',       -- on/off instead of a tier, e.g. xenon
    'tyreLetters',  -- lettering on the tyre wall, on or off
    'inspects',      'changesVin',
    'forges',        'scraps',      'maxRollbackKm',
}

--- Services that deliberately touch nothing.
---
--- By name and not by a rule: each is here for its own reason, and a rule
--- that matched all would also match the wrong ones.
---
--- 'tire' does not need an exception: without an effect field the service
--- could not save the tyre state, and the freshly changed tyre would be flat
--- again after the next spawn. It carries 'resets = tires'.
local NO_EFFECT_OK = {
    -- Measuring changes nothing. The result is the report.
    --
    -- A 'diagnosis' service had no effect and delivered no report either
    -- (reading out hangs on the vehicle's eye option), so it is not in the
    -- catalog. If it comes back, the check below catches it as long as it
    -- does nothing.
    dyno      = true,
}

local function checkHasEffect(category, id, service)
    if NO_EFFECT_OK[id] then return end
    if Config.Wear.coreParts[id] then return end

    -- The vehicle extras work through 'SetVehicleExtra' and are therefore
    -- the only selection service WITHOUT a mod slot: every other one carries
    -- one (window tint e.g. modType 46) and passes this check through it.
    -- Extras are model parts, not a slot - a 'modType' here would even be
    -- dangerous, because through 'allowedKeys'
    -- (server/vehicle/persistence.lua) it would unlock a foreign slot.
    --
    -- Without this exception the whole resource stays inactive at the next
    -- restart ('te_mechanic stays inactive until these are fixed').
    --
    -- The comparison is deliberately against the string and not against
    -- 'Variant.Kind.EXTRA': this check runs at startup, and a dependency on
    -- the load order is exactly what you do not need at a place that
    -- decides between start and no start.
    if service.variants == 'extra' then return end

    for _, field in ipairs(EFFECT_FIELDS) do
        if service[field] ~= nil then return end
    end

    fail("services/%s.lua: '%s' (%s) changes nothing on the vehicle - no %s. "
        .. 'Otherwise a service that is paid for and does nothing is only noticed by the '
        .. 'customer', category, id, tostring(service.label),
        table.concat(EFFECT_FIELDS, '/'))
end

local function validateServices()
    -- Every id only ONCE across all files. Pricing.findService takes the
    -- first it finds - a duplicate id means that, depending on the order,
    -- the wrong service is installed.
    local owner = {}

    for category, services in pairs(Config.Services) do
        for id in pairs(services) do
            if owner[id] then
                fail("services: '%s' is in %s.lua AND in %s.lua - ids must be unique",
                    id, owner[id], category)
            end
            owner[id] = category
        end
    end

    for category, services in pairs(Config.Services) do
        for id, service in pairs(services) do
            if type(service.label) ~= 'string' or service.label == '' then
                fail("services/%s.lua: '%s' has no label", category, id)
            end
            if type(service.price) ~= 'number' then
                fail("services/%s.lua: '%s' has no price", category, id)
            end
            for item in pairs(service.parts or {}) do
                if not Config.Parts[item] then
                    fail("services/%s.lua: '%s' needs unknown part '%s'", category, id, item)
                end
            end

            if service.consumes then
                local consumes = service.consumes

                if type(consumes.item) ~= 'string' or type(consumes.tier) ~= 'string' then
                    fail("services/%s.lua: '%s' has a malformed 'consumes'", category, id)
                elseif not Config.Parts[consumes.item] then
                    fail("services/%s.lua: '%s' consumes unknown part '%s'",
                        category, id, consumes.item)
                elseif not Const.TierOf(consumes.item, consumes.tier) then
                    fail("services/%s.lua: '%s' consumes '%s' in tier '%s', which parts.lua "
                        .. 'does not list', category, id, consumes.item, consumes.tier)
                end
            end

            if service.protection then
                local protection = service.protection

                if protection.type ~= 'wax' and protection.type ~= 'sealant' then
                    fail("services/%s.lua: '%s' has protection type '%s', expected 'wax' "
                        .. "or 'sealant'", category, id, tostring(protection.type))
                end

                if type(protection.duration) ~= 'number' or protection.duration <= 0 then
                    fail("services/%s.lua: '%s' protection needs a duration in seconds",
                        category, id)
                end

                if protection.type == 'sealant' and type(protection.tier) ~= 'number' then
                    fail("services/%s.lua: '%s' is a sealant and needs a numeric tier",
                        category, id)
                end
            end

            if service.station ~= nil and not validStationTypes[service.station] then
                fail("services/%s.lua: '%s' names unknown station '%s'",
                    category, id, tostring(service.station))
            end

            if service.carry ~= nil and not Config.Carry.presets[service.carry] then
                fail("services/%s.lua: '%s' names unknown carry preset '%s'",
                    category, id, tostring(service.carry))
            end

            -- 'tool' reads from the same table. Otherwise a typo goes
            -- unnoticed: the mechanic silently gets the fallback in hand, and
            -- nobody looks for it.
            if service.tool ~= nil and not Config.Carry.presets[service.tool] then
                fail("services/%s.lua: '%s' names unknown tool preset '%s'",
                    category, id, tostring(service.tool))
            end

            for _, item in ipairs(service.salvage or {}) do
                if not Config.Parts[item] then
                    fail("services/%s.lua: '%s' salvages unknown part '%s'",
                        category, id, tostring(item))
                end
            end

            if service.group and not Config.ServiceGroups[service.group] then
                fail("services/%s.lua: '%s' names unknown group '%s'",
                    category, id, tostring(service.group))
            end

            if service.resets then
                local parts = type(service.resets) == 'table' and service.resets or { service.resets }

                for _, part in ipairs(parts) do
                    if not Config.Wear.serviceParts[part] then
                        fail("services/%s.lua: '%s' resets unknown wear part '%s'",
                            category, id, tostring(part))
                    end
                end
            end

            checkHasEffect(category, id, service)
        end
    end
end

local function validatePricing()
    local deposit = Config.Pricing.deposit

    if deposit.mode == Const.DepositMode.PERCENT and deposit.percent <= 0 then
        fail("pricing.lua: deposit mode is 'percent' but percent is 0")
    end
    if deposit.mode == Const.DepositMode.FIXED and deposit.amount <= 0 then
        fail("pricing.lua: deposit mode is 'fixed' but amount is 0")
    end
    if deposit.max > 0 and deposit.max < deposit.min then
        fail('pricing.lua: deposit max is lower than min')
    end
    if Config.Pricing.base == Const.PriceBase.VEHICLE_VALUE and Config.Pricing.referenceValue <= 0 then
        fail('pricing.lua: referenceValue must be greater than 0')
    end
end

local function validateWear()
    for id, neglected in pairs(Config.Wear.neglectDamages) do
        if not Config.Wear.serviceParts[id] then
            fail("wear.lua: neglectDamages references unknown service part '%s'", id)
        end
        if not Config.Wear.coreParts[neglected] then
            fail("wear.lua: neglectDamages points at unknown core part '%s'", neglected)
        end
    end
end

--- Checks Config.Work against reality.
---
--- Both tables point at names: 'zoneOfService' at services, 'zoneOfModType'
--- and 'zoneOfService' at zones. A typo in one of these names simply never
--- matches - the mechanic may then stand anywhere at the vehicle again, and
--- nobody notices because it looks as before. This kind of mistake should
--- show up at startup and not in game.
local function validateWork()
    if type(Config.Work) ~= 'table' then
        return fail('work.lua: Config.Work is missing')
    end

    if type(Config.Work.zones) ~= 'table' or next(Config.Work.zones) == nil then
        return fail('work.lua: no zones configured')
    end

    local validOut = {
        front = true, rear = true, left = true, right = true,
        nearest = true, center = true, ['end'] = true,
    }

    for name, zone in pairs(Config.Work.zones) do
        if type(zone) ~= 'table' then
            fail("work.lua: zone '%s' is not a table", name)
        else
            if zone.out and not validOut[zone.out] then
                fail("work.lua: zone '%s' has an unknown 'out' value '%s'", name, tostring(zone.out))
            end
            if type(zone.at) ~= 'table' and not zone.bones then
                fail("work.lua: zone '%s' has neither 'bones' nor 'at'", name)
            end
        end
    end

    for modType, zone in pairs(Config.Work.zoneOfModType or {}) do
        if not Config.Work.zones[zone] then
            fail("work.lua: zoneOfModType[%s] points at unknown zone '%s'",
                tostring(modType), tostring(zone))
        end
    end

    -- The body postures hang on the same zones (Config.Carry.byZone). A
    -- zone without a posture silently falls back to the default posture,
    -- and then every job looks the same again - that should show up.
    local postures = Config.Carry.postures or {}

    for zone, posture in pairs(Config.Carry.byZone or {}) do
        if not Config.Work.zones[zone] then
            fail("config.lua: Carry.byZone names unknown zone '%s'", tostring(zone))
        end
        if not postures[posture] then
            fail("config.lua: Carry.byZone['%s'] uses unknown posture '%s'",
                tostring(zone), tostring(posture))
        end
    end

    for zone in pairs(Config.Work.zones) do
        if not (Config.Carry.byZone or {})[zone] then
            fail("config.lua: Carry.byZone has no posture for zone '%s'", tostring(zone))
        end
    end

    -- Which door opens also hangs on the zones. A typo there never shows
    -- up otherwise: simply nothing opens, and that looks as before.
    if Config.Work.openDoors then
        for zone, door in pairs(Config.Work.openDoors) do
            if not Config.Work.zones[zone] then
                fail("work.lua: openDoors names unknown zone '%s'", tostring(zone))
            end
            if type(door) ~= 'number' or door < 0 or door > 5 or door % 1 ~= 0 then
                fail("work.lua: openDoors['%s'] is not a door index 0-5 (%s)",
                    tostring(zone), tostring(door))
            end
        end
    end

    for id, zone in pairs(Config.Work.zoneOfService or {}) do
        if not Config.Work.zones[zone] then
            fail("work.lua: zoneOfService['%s'] points at unknown zone '%s'", id, tostring(zone))
        end
        if not Pricing.findService(id) then
            fail("work.lua: zoneOfService references unknown service '%s'", id)
        end
    end

    -- The working height of the lift hangs on the same zones. A typo there
    -- does not show in game: the zone is not found, 'defaultWorkHeight'
    -- silently applies, and the vehicle is back at 1.2 m.
    for zone, height in pairs(Config.Lift.zoneHeights or {}) do
        if not Config.Work.zones[zone] then
            fail("config.lua: Lift.zoneHeights names unknown zone '%s'", tostring(zone))
        end
        if type(height) ~= 'number' or height < 0.0 or height > Config.Lift.maxHeight then
            fail("config.lua: Lift.zoneHeights['%s'] is not a height between 0 and %s (%s)",
                tostring(zone), tostring(Config.Lift.maxHeight), tostring(height))
        end
    end

    for id, height in pairs(Config.Lift.workHeights or {}) do
        if not Pricing.findService(id) then
            fail("config.lua: Lift.workHeights references unknown service '%s'", tostring(id))
        end
        if type(height) ~= 'number' or height < 0.0 or height > Config.Lift.maxHeight then
            fail("config.lua: Lift.workHeights['%s'] is not a height between 0 and %s (%s)",
                tostring(id), tostring(Config.Lift.maxHeight), tostring(height))
        end
    end
end

--- One storage per workshop.
---
--- The shelves are per area, the storage behind them is one - four separate
--- inventories would mean a part could lie in four places, each filling up
--- on its own, and purchases would have to be split four ways.
local function registerStashes()
    for id, workshop in pairs(Config.Workshops) do
        local label = L('storage.label', workshop.label)

        if not Inventory.registerStash(id, label) then
            Log.warn("stash '%s' could not be registered", Const.StashId(id))
        end
    end
end

--- Item names of older versions (Config.LegacyItems) in the workshop storages become the current ones. Players' own
--- items are left alone; the README tells operators how to rename those.
local function renameLegacyItems()
    for old, new in pairs(Config.LegacyItems or {}) do
        if type(old) == 'string' and type(new) == 'string' and old ~= new then
            local present = Inventory.itemExists(new)
            for id in pairs(Config.Workshops) do
                if present then
                    local moved, notMoved = Inventory.renameInStash(id, old, new)
                    if moved > 0 then Log.info("storage of '%s': %d stack(s) '%s' are now '%s'", id, moved, old, new) end
                    if notMoved > 0 then
                        Log.warn("storage of '%s': %d stack(s) '%s' could not become '%s'", id, notMoved, old, new)
                    end
                elseif Inventory.stashCount(id, old) > 0 then
                    Log.warn("storage of '%s' holds '%s', now '%s', which %s does not know - left as it is",
                        id, old, new, Inventory.name())
                end
            end
        end
    end
end

-- Forward-declared: the handler below uses it but comes first, so the
-- reasoning sits with it and not with the function.
local registerCustodyGarages

-- Listen for 'te_garage:ready' and register the workshop garages again.
--
-- Registered garages only live in te_garage's memory. A restart THERE
-- wipes them, and te_mechanic does not notice because it keeps running.
-- The workshop garage would be gone, a customer vehicle in it would sit on
-- a garage_id nobody knows any more, and the owner would get "not
-- allowed".
--
-- Registering is deliberately repeatable: Garage.Register overwrites an
-- existing entry, so registering twice does no harm.
AddEventHandler('te_garage:ready', function()
    if not Config.Custody.enabled then return end

    Log.debug('te_garage restarted - registering workshop garages again')
    registerCustodyGarages()
end)

function registerCustodyGarages()
    if not Config.Custody.enabled then return end

    for id, workshop in pairs(Config.Workshops) do
        local menu, spawns = Const.CustodyPoints(workshop)

        if #spawns > 0 then
            Garage.registerCustodyGarage(id, {
                label  = L('custody.garage_label', workshop.label),
                type   = 'car',
                kind   = 'custody',

                -- The full list goes through: every spot is a vehicle that can
                -- be out at the same time. te_garage takes a single point just
                -- as well as a list.
                spawn  = spawns,

                -- Where te_garage places the garage - for waypoint and display.
                -- Without it, it takes the first spawn point, which for a real
                -- workshop garage lies behind the gate.
                coords = menu,

                -- te_garage draws it ITSELF: blip on the map, ground marker and
                -- the interaction like any other garage, so the workshop garage
                -- does not feel like a special case.
                --
                -- The field is OFF by default in te_garage and must be set
                -- explicitly; house garages are not affected.
                draw = {
                    marker = true,
                    blip   = { sprite = Config.Custody.blipSprite or 357,
                               color  = Config.Custody.blipColour or 3 },
                },

                access = { resource = GetCurrentResourceName(), id = id },
            })
        end
    end
end

-- A return garage te_garage does not know strands every vehicle at the end of its custody, and nothing else would
-- say so until a customer asks where their car went. Each unknown id is reported once per start.
local reportedGarages = {}

local function checkGarages()
    if not Config.Custody.enabled then return end

    local function check(garageId, what, workshopId)
        if type(garageId) ~= 'string' or garageId == '' or Garage.hasGarage(garageId) then return end
        if reportedGarages[garageId] then return end
        reportedGarages[garageId] = true
        Log.warn("Workshop '%s': %s '%s' is not a garage of te_garage - add it to te_garage or change it in "
            .. 'config/config.lua', workshopId, what, garageId)
    end

    for id, workshop in pairs(Config.Workshops) do
        local _, spawns = Const.CustodyPoints(workshop)
        if #spawns > 0 then check(Const.CustodyGarageId(id), 'workshop garage', id) end
        check(workshop.custody and workshop.custody.returnGarage or Config.Custody.returnGarage, 'returnGarage', id)
    end
end

-- The resources te_mechanic replaced. If one of them keeps running while
-- te_mechanic does the same job, TWO systems write the same data - te_tuner
-- even from its own RAM cache, which overwrites at the next write
-- everything te_mechanic stored before.
--
-- That is not cosmetic, that is data loss. So te_mechanic does not start at
-- all in that case.
local function conflicts()
    local found = {}

    local rivals = {
        { resource = 'te_tuner',      active = Config.Tuning.enabled,
          reason = "Config.Tuning.enabled = true - both write the table '" ..
                   (Config.Tuning.table or 'te_mechanic_tuning') .. "'" },

        { resource = 'te_carwax',  active = Config.Protection.enabled,
          message = 'te_carwax is not needed with te_mechanic, remove it from server.cfg ' ..
                    '(te_mechanic brings wax and sealant itself; both write te_vehicle_protection)' },

        { resource = 'rcore_tuning',  active = true,
          reason = 'te_mechanic took over tuning - two systems on ' ..
                   'the same vehicle data' },
    }

    for _, rival in ipairs(rivals) do
        if rival.active and GetResourceState(rival.resource) == 'started' then
            found[#found + 1] = rival.message or ('%s (%s)'):format(rival.resource, rival.reason)
        end
    end

    return found
end

local function validate()
    if type(Config.Workshops) ~= 'table' or next(Config.Workshops) == nil then
        fail('workshops.lua: no workshop configured')
        return
    end

    for id, workshop in pairs(Config.Workshops) do
        validateWorkshop(id, workshop)
    end

    validateParts()
    validateServices()
    validatePricing()
    validateWear()
    validateWork()
    validatePostures()
    validateModSlots()
end

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    if not Inventory.isAvailable() then
        Log.error('te_bridge is not running – te_mechanic cannot work without it.')
        return shutDown()
    end
    if not Garage.isAvailable() then
        Log.error('te_garage is not running – te_mechanic cannot work without it.')
        return shutDown()
    end

    local rivals = conflicts()
    if #rivals > 0 then
        Log.error('Replaced resource(s) still running, %d conflict(s):', #rivals)
        for _, rival in ipairs(rivals) do
            Log.error('  - %s', rival)
        end
        Log.error('Remove them from server.cfg. te_mechanic shuts down, ' ..
            'so nothing gets overwritten.')
        return shutDown()
    end

    if not Schema.ensure() then
        Log.error('database schema could not be prepared – te_mechanic stays inactive.')
        return shutDown()
    end

    validate()

    -- Items may arrive a moment later (a script that registers them at its own start, after te_mechanic): check
    -- once more before staying inactive until the next restart.
    if #problems > 0 then
        Log.debug('Configuration not usable yet (%d problem(s)), checking again in %d s', #problems, RECHECK_SECONDS)
        Wait(RECHECK_SECONDS * 1000)
        problems = {}
        validate()
    end

    if #problems > 0 then
        Log.error('Configuration is not usable, %d problem(s):', #problems)
        for _, problem in ipairs(problems) do
            Log.error('  - %s', problem)
        end
        Log.error('te_mechanic stays inactive until these are fixed.')
        return shutDown()
    end

    registerStashes()
    renameLegacyItems()
    registerCustodyGarages()
    checkGarages()
    Stations.clear()
    Carts.clear()
    Repository.load()
    WorkshopKey.load()
    TuningStore.load()

    -- Writing is only allowed NOW: the caches are in place, the schema is
    -- right, no replaced resource runs against it.
    ready = true

    CreateThread(function() WorkshopKey.refreshAll(true, true) end)

    local removed = Db.cleanupOrders(Config.OrderRetentionDays)
    if removed > 0 then
        Log.debug('%d old orders removed', removed)
    end

    Log.info('ready – %d workshops', (function()
        local count = 0
        for _ in pairs(Config.Workshops) do count = count + 1 end
        return count
    end)())
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    Garage.unregisterAll()
end)
