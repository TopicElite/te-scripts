local function nearestWorkshop(source)
    local coords = GetEntityCoords(GetPlayerPed(source))
    local closestId, closestDistance = nil, math.huge

    for id, workshop in pairs(Config.Workshops) do
        local points = Const.CatalogPoints(workshop)
        if #points == 0 and workshop.counter then points[1] = workshop.counter end

        for _, point in ipairs(points) do
            local distance = #(coords - vector3(point.x, point.y, point.z))
            if distance < closestDistance then
                closestId, closestDistance = id, distance
            end
        end
    end

    if closestDistance > 20.0 then return nil end
    return closestId
end

TE.callback.registerCb('te_mechanic:catalog', function(source, cb, netId, vehicleClass)
    if type(vehicleClass) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local workshopId = nearestWorkshop(source)
    if not workshopId then return cb({ ok = false, reason = 'general.too_far_away' }) end

    -- The server resolves value and class. The price scales linearly with the
    -- value, so a value from the client would let the client set its prices.
    local vehicleValue
    vehicleValue, vehicleClass = Valuation.resolve(netId, vehicleClass)

    if not Classes.workshopAccepts(workshopId, vehicleClass) then
        return cb({ ok = false, reason = 'order.vehicle_class_denied' })
    end

    local xPlayer = TE.getPlayer(source)
    local plate = Valuation.plateOf(netId)

    cb({
        ok       = true,
        workshop = { id = workshopId, label = Config.Workshops[workshopId].label },
        catalog  = Availability.catalog(workshopId, vehicleValue, vehicleClass),
        groups   = Config.ServiceGroups,
        -- The limit belongs in the UI, not only in the rejection.
        maxServices = Config.Catalog.maxServices,
        -- The tuning state, as the order check is about to read it.
        --
        -- The client has it too (state bag on the vehicle), but not always yet:
        -- on a freshly streamed car it is empty, and then every removal tile
        -- would vanish - in a purely illegal workshop the whole "removal" tab.
        tuning   = (Config.Tuning.enabled and TuningStore and plate)
            and TuningStore.get(plate) or nil,
        -- What this customer is entitled to here. Display only - the server
        -- calculates again when the order is created.
        pricing  = {
            -- WITH plate: whether a discount applies also depends on the
            -- vehicle - the company car may have a different contract than the
            -- same driver's private car.
            discount = xPlayer and Billing.discountFor(xPlayer.identifier, workshopId,
                plate) or nil,
            discountPercent = Config.Pricing.discount,
            rushPercent = Config.Pricing.surcharge.rush or 0,
        },
    })
end)

--- What the selection will really cost this customer (Billing.quote, the same rule as the order), for the
--- total in the catalog. Display only; the order is priced again when it is created.
TE.callback.registerCb('te_mechanic:catalogQuote', function(source, cb, netId, vehicleClass, services, rush)
    if type(services) ~= 'table' or #services > Config.Catalog.maxServices or type(vehicleClass) ~= 'number' then
        return cb({ ok = false })
    end
    for _, id in ipairs(services) do
        if type(id) ~= 'string' then return cb({ ok = false }) end
    end

    local workshopId = nearestWorkshop(source)
    if not workshopId then return cb({ ok = false }) end

    local vehicleValue
    vehicleValue, vehicleClass = Valuation.resolve(netId, vehicleClass)

    local xPlayer = TE.getPlayer(source)
    local plate = Valuation.plateOf(netId)

    -- The order continues an open tow order of this workshop, so its fee belongs in the total here too.
    local towOrder = plate and Lifecycle.continuableTow(Repository.openForPlate(plate), workshopId) or nil
    local towing = Lifecycle.feeTotal(towOrder)
    local total, quote = Billing.quote(xPlayer and xPlayer.identifier, workshopId, plate,
        services, vehicleValue, vehicleClass, rush == true, towing)
    local paid = (towOrder and tonumber(towOrder.deposit) or 0) > 0

    cb({ ok = true, total = total, retail = quote.retail, atCost = quote.atCost,
        discountKind = quote.discountKind, discount = quote.discount, towing = towing,
        deposit = paid and 0 or Pricing.deposit(total, quote.parts) })
end)

TE.callback.registerCb('te_mechanic:submitOrder', function(source, cb, request)
    if type(request) ~= 'table'
        -- The column is VARCHAR(8), and an
        -- arbitrarily long string has no business in the database.
        or type(request.plate) ~= 'string' or #request.plate == 0 or #request.plate > 8
        or type(request.services) ~= 'table'
        or #request.services == 0
        or type(request.vehicleClass) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    if #request.services > Config.Catalog.maxServices then
        Log.warn('Order from %s rejected: %d services, %d allowed',
            tostring(source), #request.services, Config.Catalog.maxServices)
        return cb({ ok = false, reason = 'catalog.too_many' })
    end

    if request.values ~= nil and type(request.values) ~= 'table' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local workshopId = nearestWorkshop(source)
    if not workshopId then return cb({ ok = false, reason = 'general.too_far_away' }) end

    -- The order is for the car that is here, not for any plate typed in.
    if not Valuation.presentVehicle(source, request.plate, request.netId, Config.WorkGuard.orderReach) then
        return cb({ ok = false, reason = 'general.vehicle_not_found' })
    end

    -- Value and class come from the server, not from the order.
    request.vehicleValue, request.vehicleClass =
        Valuation.resolveFor(request.plate, request.netId, request.vehicleClass)

    -- With plate: the check whether a part is already installed depends on it.
    local valid, offending, why = Availability.validateSelection(request.services, workshopId,
        request.vehicleClass, request.values, request.plate)
    if not valid then
        -- THE SERVICE BELONGS IN THE MESSAGE.
        --
        -- With only the reason ("this workshop does not offer that"), the customer
        -- faces twenty selected items of which a single one is the problem.
        local service = Pricing.findService(offending)
        local label = service and service.label or tostring(offending)

        Log.debug('rejected service %s (%s) from %s (%s)', tostring(offending), label,
            tostring(source), why or 'catalog.unavailable')

        return cb({
            ok     = false,
            reason = why or 'catalog.unavailable',
            service = label,
            -- 'steps.needs_station' is the only one of these reasons with a
            -- placeholder. Without the station name a raw %s would be in the
            -- message.
            detail = (why == 'steps.needs_station') and service and service.station or nil,
        })
    end

    request.workshop = workshopId
    request.rush = request.rush == true

    -- Only the server sets these, see Lifecycle.create.
    request.customerOverride = nil
    request.serverDiscount = nil
    request.consented = nil
    request.shownDeposit = tonumber(request.deposit) or 0

    local order, reason = Lifecycle.create(source, request)
    if not order then return cb({ ok = false, reason = reason }) end

    local _, total, modifiers =
        Billing.depositFor(order, request.vehicleValue, request.vehicleClass)

    TriggerClientEvent('te_mechanic:notify', source, 'success', 'order.created', order.id,
        Billing.workshopLabel(order.workshop))

    cb({ ok = true, order = order, deposit = order.deposit or 0, total = total, modifiers = modifiers })
end)

-- ── /admintuning ────────────────────────────────────────────────────────
--
-- The catalog without workshop, order or invoice. Meant for tests, events and
-- support cases.
--
-- What happens here is deliberately THE SAME as at the end of a real order:
-- server-side effects go through Steps.applyEffects, the visible parts are
-- set by the client through Install.apply. A second install path would
-- sooner or later have side effects different from the regular one, and
-- nobody notices until someone wonders.

TE.callback.registerCb('te_mechanic:adminCatalog', function(source, cb, vehicleClass)
    if not Permissions.mayAdminTune(source) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    if type(vehicleClass) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    cb({
        ok      = true,
        admin   = true,
        catalog = Availability.adminCatalog(vehicleClass),
        groups  = Config.ServiceGroups,
    })
end)

TE.callback.registerCb('te_mechanic:adminApply', function(source, cb, request)
    if not Permissions.mayAdminTune(source) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    if type(request) ~= 'table'
        or type(request.plate) ~= 'string'
        or type(request.services) ~= 'table'
        or #request.services == 0
        or #request.services > 60
        or type(request.vehicleClass) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    if request.values ~= nil and type(request.values) ~= 'table' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    -- The sibling path 'catalogApply' checks the length, this one did not - and
    -- an empty plate would become nil here and run into the database query.
    -- That dies on '{ nil }', and because it happens INSIDE a callback, 'cb' is
    -- never called: the admin's catalog window then waits forever.
    local plate = Const.Plate(request.plate)
    if not plate then return cb({ ok = false, reason = 'general.internal_error' }) end

    local values = request.values or {}
    local applied = {}

    -- Checked anyway: the permission says "may install anything", not "may send
    -- any values". A broken variant does the same damage to the vehicle,
    -- whoever sent it.
    for _, serviceId in ipairs(request.services) do
        local service = Pricing.findService(serviceId)

        if not service then
            return cb({ ok = false, reason = 'general.internal_error' })
        end

        local valid, value = Variant.validate(service, values[serviceId])
        if not valid then
            return cb({ ok = false, reason = 'catalog.variant_invalid' })
        end

        applied[#applied + 1] = { id = serviceId, value = value }
    end

    -- Check first, then apply. Otherwise on the first broken variant half of it
    -- is on the vehicle and the other half is not.
    for _, entry in ipairs(applied) do
        Steps.applyEffects(plate, entry.id, entry.value, nil, nil)
    end

    local xPlayer = TE.getPlayer(source)

    Log.info('admin tuning: %s applied %d service(s) to %s',
        xPlayer and xPlayer.identifier or tostring(source), #applied, plate)

    -- An admin laying hands on it replaces the workshop visit.
    --
    -- Running only 'Steps.applyEffects' would leave the emergency repair marker
    -- in place: the lock and the fallback would stay on the vehicle, and after
    -- every entry it would drop back to the old damage. 'Wear.clearSelfRepair'
    -- is the same path as after a workshop repair and logs by itself.
    Wear.clearSelfRepair(plate, ('Admin tuning by %s'):format(
        xPlayer and xPlayer.getName() or tostring(source)))

    Log.webhook('Admin tuning', ('%s on %s'):format(
        xPlayer and xPlayer.getName() or tostring(source), plate), {
        { name = 'Services', value = tostring(#applied), inline = true },
    })

    cb({ ok = true, services = applied })
end)

TE.callback.registerCb('te_mechanic:drafts', function(source, cb)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    cb({ ok = true, drafts = Drafts.list(xPlayer.identifier) })
end)

--- The name of a draft as stored: whitespace at the edges removed, 1 to 64
--- characters (that is the column width). Otherwise nil.
local function draftLabel(label)
    if type(label) ~= 'string' then return nil end

    label = label:gsub('^%s+', ''):gsub('%s+$', '')
    if #label == 0 or utf8.len(label) == nil or utf8.len(label) > 64 then return nil end

    return label
end

TE.callback.registerCb('te_mechanic:saveDraft', function(source, cb, label, services, values)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    -- The player enters the name himself.
    label = draftLabel(label)

    -- Every rejection with a reason, both in the log AND in the response.
    --
    -- A generic 'general.internal_error' for every failure, with the UI not even
    -- evaluating the response, would make the button visibly do nothing with
    -- nothing in the log either.
    if not label
        or type(services) ~= 'table' or #services == 0
        or (values ~= nil and type(values) ~= 'table')
    then
        Log.warn('Draft from %s refused: header data (label=%s, %d services)',
            tostring(source), tostring(label),
            type(services) == 'table' and #services or -1)
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    if #services > Config.Catalog.maxServices then
        Log.warn('Draft from %s refused: %d services, %d allowed',
            tostring(source), #services, Config.Catalog.maxServices)
        return cb({ ok = false, reason = 'catalog.too_many' })
    end

    local kept = {}

    for _, serviceId in ipairs(services) do
        local service = Pricing.findService(serviceId)

        if not service then
            Log.warn('Draft from %s rejected: service %s does not exist',
                tostring(source), tostring(serviceId))
            return cb({ ok = false, reason = 'catalog.unavailable' })
        end

        local ok, value = Variant.validate(service, values and values[serviceId])

        if not ok then
            Log.warn('Draft from %s rejected: %s on service %s',
                tostring(source), tostring(value), tostring(serviceId))
            return cb({ ok = false, reason = type(value) == 'string' and value
                or 'catalog.variant_invalid' })
        end

        if value ~= nil then kept[serviceId] = value end
    end

    local draft = Drafts.save(xPlayer.identifier, label, services, kept)

    if not draft then
        Log.warn('Draft from %s could not be saved', tostring(source))
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    cb({ ok = true, draft = draft })
end)

TE.callback.registerCb('te_mechanic:loadDraftCode', function(source, cb, code)
    if type(code) ~= 'string' or #code ~= 8 then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local services, values = Drafts.byCode(code:upper())
    cb(services and { ok = true, services = services, values = values }
        or { ok = false, reason = 'app.empty' })
end)

-- Renames a saved draft.
TE.callback.registerCb('te_mechanic:renameDraft', function(source, cb, draftId, label)
    local xPlayer = TE.getPlayer(source)
    label = draftLabel(label)

    if not xPlayer or type(draftId) ~= 'number' or not label then
        return cb({ ok = false, reason = 'catalog.draft_name_invalid' })
    end

    if not Drafts.rename(xPlayer.identifier, draftId, label) then
        return cb({ ok = false, reason = 'catalog.draft_unknown' })
    end

    cb({ ok = true, label = label })
end)

TE.callback.registerCb('te_mechanic:deleteDraft', function(source, cb, draftId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(draftId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    Drafts.remove(xPlayer.identifier, draftId)
    cb({ ok = true })
end)

--- The command itself.
---
--- Registered as restricted, so only players with the ACE
--- command.admintuning can run it, under every spelling (e.g. add_ace
--- group.admin command.admintuning allow).
---
--- The check in the body stays anyway, and that is not a duplicate: it is
--- the only one that also applies when the catalog callbacks are called
--- directly instead of through the command (Permissions.mayAdminTune).
Command('admintuning', { restricted = true }, function(src)
    if src <= 0 then return end

    if not Permissions.mayAdminTune(src) then
        return TriggerClientEvent('te_mechanic:notify', src, 'error', 'general.no_permission')
    end

    TriggerClientEvent('te_mechanic:openAdminTuning', src)
end)

-- Listed in the admin tools of te_bridge (/teadmin; while te_staff runs, on its Vehicles tab next to Full tune);
-- te_mechanic never calls te_staff itself.
if TE.admin then
    local staffRight = Config.AdminTuningStaffRight
    TE.admin.register({
        id = 'admintuning',
        label = { en = 'Admin tuning', de = 'Admin-Tuning' },
        description = { en = 'Install catalogue parts on the current vehicle, free of charge',
            de = 'Katalogteile am aktuellen Fahrzeug einbauen, kostenlos' },
        icon = 'wrench',
        ace = 'command.admintuning',
        staffRight = type(staffRight) == 'string' and staffRight ~= '' and staffRight or nil,
        open = { event = 'te_mechanic:openAdminTuning' },
        placement = 'vehicles.tuning',
    })
end
