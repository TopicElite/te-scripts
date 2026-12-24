Availability = {}

-- A service with 'bridge' depends on another resource - as long as that one
-- does the install. With Config.Tuning.enabled te_mechanic does it itself,
-- then nothing needs to run there.
local function bridgeReady(bridge)
    if not bridge then return true end
    if bridge == 'tuner' then return Config.Tuning.enabled or Tuner.isAvailable() end

    return true
end

local function stationExists(workshop, station)
    if not station then return true end

    for _, entry in ipairs(workshop.stations or {}) do
        if entry.type == station then return true end
    end
    return false
end

-- A service without 'kind' is normal work and therefore belongs in the legal
-- catalog. A workshop with kind = 'all' carries both catalogs and therefore
-- accepts every service.
local function kindMatches(service, workshop)
    return Const.KindMatches(workshop.kind, service.kind or Const.WorkshopKind.LEGAL)
end

function Availability.reasonFor(serviceId, service, workshopId, vehicleClass)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return 'general.wrong_workshop' end

    if not kindMatches(service, workshop) then return 'catalog.unavailable' end
    if not Economy.servicePriced(serviceId, service) then return 'catalog.unavailable' end

    -- A reason of its own, not 'catalog.unavailable': the service is not
    -- missing at the workshop, it does not fit the VEHICLE. "This workshop does
    -- not offer that" would send the customer to the next workshop, where the
    -- same tile would be grey again.
    if not Classes.serviceAllowsClass(service, vehicleClass) then
        return 'catalog.wrong_vehicle'
    end
    if not stationExists(workshop, service.station) then return 'steps.needs_station' end
    if not bridgeReady(service.bridge) then return 'catalog.unavailable' end

    -- Only whoever manages the install can remove it. While te_tuner holds
    -- the data there is no way to do that.
    if service.tuning and service.tuning.remove and not Config.Tuning.enabled then
        return 'catalog.unavailable'
    end

    -- The vehicle inspection depends on Config.Inspection.enabled, the forged
    -- sticker additionally on Config.Inspection.forgery.enabled.
    --
    -- Without this check both services would stay in the catalog, could be put
    -- into an estimate and opened as an order - and only on execution would the
    -- step return 'nil' (server/order/steps.lua) or 'general.no_permission'
    -- (Inspection.forge). A switched-off inspection should not be offered at
    -- all.
    --
    -- Here, not in the service files: this place decides for EVERY path into the
    -- catalog - tiles for the customer, selection for the mechanic and accepting
    -- an estimate all go through 'Availability.reasonFor'.
    if service.inspects and not Config.Inspection.enabled then
        return 'catalog.unavailable'
    end
    if service.forges and not (Config.Inspection.enabled
        and Config.Inspection.forgery.enabled)
    then
        return 'catalog.unavailable'
    end
    if service.legalOnly and not Permissions.allowsLegal(workshopId) then
        return 'catalog.unavailable'
    end

    return nil
end

function Availability.catalog(workshopId, vehicleValue, vehicleClass)
    local catalog = {}

    -- 'catalogCategory' moves a service to another page without taking it out
    -- of its file: the core part repairs belong to maintenance, where the
    -- customer looks for them, but stay repairs.
    for category, services in pairs(Config.Services) do
        catalog[category] = catalog[category] or {}

        for serviceId, service in pairs(services) do
            local blocked = Availability.reasonFor(serviceId, service, workshopId, vehicleClass)
            local page = service.catalogCategory or category

            -- Hidden pages (Config.Catalog.hiddenCategories) get no entries, then
            -- the UI does not show the tab at all.
            local hidden = Config.Catalog.hiddenCategories
            if hidden and hidden[page] then goto continue end

            catalog[page] = catalog[page] or {}

            catalog[page][#catalog[page] + 1] = {
                id        = serviceId,
                label     = service.label,
                group     = service.group,
                order     = service.order or 100,
                price     = Pricing.servicePrice(service, vehicleValue, vehicleClass),
                station   = service.station,
                -- So the UI knows what is already installed: a removal tile on a
                -- vehicle without the part would be nonsense.
                tuning    = service.tuning,
                available = blocked == nil,
                reason    = blocked,
                -- Whether the customer still has to pick something. Which parts
                -- exist depends on the model, so only the client can answer that
                -- - it greys the tile out when the vehicle has none.
                needsVariant = Variant.isSelectable(service),
            }

            ::continue::
        end

    end

    -- By 'order' from the config first, then alphabetically. Otherwise the
    -- dashboard colour comes before the main paint. Only AFTER all categories,
    -- otherwise a moved service lands behind an already sorted list.
    for _, entries in pairs(catalog) do
        table.sort(entries, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a.label < b.label
        end)
    end

    return catalog
end

--- The same catalog, but without a workshop behind it: all categories, legal
--- and illegal, every service unlocked, every price at zero.
---
--- For /admintuning. The admin is not in a workshop, has no order and pays
--- nothing - every check tied to a workshop would be a question without a
--- subject here.
---
--- Only the vehicle class still counts: a service that simply does not exist
--- for a motorbike does not help an admin either.
function Availability.adminCatalog(vehicleClass)
    local catalog = {}

    for category, services in pairs(Config.Services) do
        catalog[category] = catalog[category] or {}

        for serviceId, service in pairs(services) do
            local blocked = nil
            local page = service.catalogCategory or category

            if not Classes.serviceAllowsClass(service, vehicleClass) then
                blocked = 'catalog.unavailable'
            end

            catalog[page] = catalog[page] or {}

            catalog[page][#catalog[page] + 1] = {
                id        = serviceId,
                label     = service.label,
                group     = service.group,
                order     = service.order or 100,
                price     = 0,
                station   = service.station,
                tuning    = service.tuning,
                available = blocked == nil,
                reason    = blocked,
                needsVariant = Variant.isSelectable(service),
            }
        end

    end

    for _, entries in pairs(catalog) do
        table.sort(entries, function(a, b)
            if a.order ~= b.order then return a.order < b.order end
            return a.label < b.label
        end)
    end

    return catalog
end

--- Is this install already done on the vehicle?
---
--- Without this check the same control unit could be sold twice: the catalog
--- kept offering the tile, the order went through, and the customer paid for
--- a part that was already in.
---
--- Only for tuning modules - their state lives in the TuningStore. Mod slots
--- (armour, engine stages) are only known to the vehicle itself, the catalog
--- locks those on the client.
---
--- Exceptions that deliberately do NOT count as installed:
---   neon, xenon colour  That is a colour ('colorOnly') - a colour change is
---                       a new order.
---   suspension          Stance kit, lift kit and tyre profile share the
---                       column 'stancer'. One of them is installed only
---                       when ALL sliders it unlocks are already unlocked.
---
--- The underglow and the xenon headlights themselves are installs like any
--- other: since they set the tuning state, you can read whether they are in.
--- The driver switches the tubes himself afterwards - a second install would
--- have nothing left to do.
function Availability.isInstalled(service, state)
    local tuning = service and service.tuning
    if not tuning or tuning.remove or type(state) ~= 'table' then return false end

    local feature = tuning.feature
    if tuning.colorOnly then return false end

    if feature == Tuning.Feature.XENON then
        return Tuning.xenonState(state.xenon_state).installed == true
    end

    if feature == Tuning.Feature.STANCER and tuning.unlocks then
        if state.stancer ~= true then return false end

        local profile = Tuning.stancerProfile(state.stancer_profile)
        local unlocked = profile and profile.unlocked or {}

        for _, part in ipairs(tuning.unlocks) do
            if unlocked[part] ~= true then return false end
        end
        return true
    end

    return state[feature] == true
end

--- Does this service need an install that is still missing?
---
--- The neon and xenon colour are only colour. Without the lights or
--- headlights the customer would pay for something he never sees. The part
--- must be installed or come along in the same order.
local function baseInstalled(feature, state)
    if feature == Tuning.Feature.XENON then
        return Tuning.xenonState(state.xenon_state).installed == true
    end

    return state[feature] == true
end

local function missesBase(service, state, serviceIds)
    local tuning = service and service.tuning
    if not tuning or not tuning.colorOnly or type(state) ~= 'table' then return false end
    if baseInstalled(tuning.feature, state) then return false end

    for _, otherId in ipairs(serviceIds) do
        local other = Pricing.findService(otherId)
        local entry = other and other.tuning

        if entry and entry.feature == tuning.feature and not entry.colorOnly and not entry.remove then
            return false
        end
    end

    return true
end

local function comesAlong(feature, serviceIds)
    for _, otherId in ipairs(serviceIds) do
        local other = Pricing.findService(otherId)
        local entry = other and other.tuning

        if entry and entry.feature == feature and not entry.colorOnly and not entry.remove then
            return true
        end
    end

    return false
end

local function missingRequirement(service, state, serviceIds)
    local tuning = service and service.tuning
    if not tuning or tuning.remove or type(tuning.requires) ~= 'table' or type(state) ~= 'table' then
        return nil
    end

    for _, feature in ipairs(tuning.requires) do
        if not baseInstalled(feature, state) and not comesAlong(feature, serviceIds) then
            return feature
        end
    end

    return nil
end

Availability.missingRequirement = missingRequirement

-- How many variants a slot really has can only be counted on the client, so the
-- value is checked for shape and range here and against the vehicle again when
-- it is fitted (client/vehicle/install.lua). A wrong index costs nothing but a
-- part that does not appear - it can never widen what the order is allowed to
-- touch, because that is decided by the service, not by its value.
--
-- 'plate' is optional. Without a plate only the check for already
-- installed parts is skipped. The third return value is the reason as a
-- locale key, if there is a more precise one than 'catalog.unavailable'.
function Availability.validateSelection(serviceIds, workshopId, vehicleClass, values, plate)
    -- Read only, and only if te_mechanic holds the tuning data itself.
    -- While te_tuner has it, the TuningStore is empty and would know nothing.
    local state = nil
    if plate and Config.Tuning.enabled and TuningStore then
        state = TuningStore.get(plate)
    end

    for _, serviceId in ipairs(serviceIds) do
        local service = Pricing.findService(serviceId)
        if not service then return false, serviceId, 'catalog.unavailable' end

        -- Pass the EXACT reason on, not just "no".
        --
        -- 'reasonFor' knows the cause (wrong vehicle type, missing station,
        -- illegal in a legal workshop) - without it the customer would get the
        -- same "this workshop does not offer that" for each of them.
        local blocked = Availability.reasonFor(serviceId, service, workshopId, vehicleClass)
        if blocked then
            return false, serviceId, blocked
        end

        local ok, why = Variant.validate(service, values and values[serviceId])
        if not ok then
            return false, serviceId, type(why) == 'string' and why or 'catalog.variant_invalid'
        end

        if state and Availability.isInstalled(service, state) then
            return false, serviceId, 'catalog.already_installed'
        end

        if state and missesBase(service, state, serviceIds) then
            return false, serviceId, 'catalog.needs_base'
        end

        local required = state and missingRequirement(service, state, serviceIds)
        if required then
            return false, serviceId, 'catalog.requires_' .. required
        end
    end

    return true
end
