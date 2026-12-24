Estimate = {}

-- The estimate from the fault diagnosis.
--
-- The mechanic reads out the vehicle, picks the items and sends the result to
-- ONE receiver nearby - himself included. The receiver sees the same numbers
-- and decides. Only his acceptance creates the order.
--
-- The server computes the prices at every step. From the mechanic only come
-- the selection, the receiver and his extra discount - if his numbers had
-- weight, the estimate would be a form to fill in yourself.

local pending = {}
local counter = 0

local function config()
    return Config.Estimate or {}
end

local function expire()
    local now = os.time()
    local seconds = config().timeoutSeconds or 180

    for id, entry in pairs(pending) do
        if now - entry.at > seconds then pending[id] = nil end
    end
end

--- Who stands close enough. The mechanic himself is included: he may send
--- the estimate to himself - for his own car, or to read it out.
function Estimate.nearby(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return {} end

    local origin = GetEntityCoords(ped)
    local range = config().range or 20.0
    local found = {}

    for _, playerId in ipairs(GetPlayers()) do
        local id = tonumber(playerId)
        local xPlayer = id and TE.getPlayer(id)
        local other = id and GetPlayerPed(id)

        if xPlayer and other and other ~= 0 then
            local distance = #(origin - GetEntityCoords(other))

            if distance <= range then
                found[#found + 1] = {
                    source   = id,
                    name     = xPlayer.getName(),
                    distance = math.floor(distance * 10) / 10,
                    isSelf   = id == source,
                }
            end
        end
    end

    table.sort(found, function(a, b) return a.distance < b.distance end)
    return found
end

--- The condition of a part in percent, from the database and not from the
--- mechanic's display.
---
--- The database stores core parts as CONSUMPTION, wear parts too. The
--- customer should read both in the same direction: what is left.
---
--- WHICH part belongs to a service is stated on the service - not in the
--- name. Reading the service name as the part would be wrong: 'engine' fixes
--- the crash damage and leaves the wear ('keepsWear'), so it would show the
--- engine wear under "core parts" while the engine overhaul
--- ('engine_overhaul'), which really fixes the wear, would show no state.
---
--- The same mapping as when crediting (Steps.applyEffects): 'resets' for
--- service parts, 'repairsCore' or the service of the same name without
--- 'keepsWear' for core parts. Returns the part and whether it is a core
--- part.
local function wearPartOf(serviceId)
    local service = Pricing.findService(serviceId)
    if not service then return nil, false end

    -- Several parts at once (the full service) have no single state.
    if type(service.resets) == 'string' and Config.Wear.serviceParts[service.resets] then
        return service.resets, false
    end

    local core = service.repairsCore
        or (not service.keepsWear and Config.Wear.coreParts[serviceId] and serviceId)

    if type(core) == 'string' and Config.Wear.coreParts[core] then
        return core, true
    end

    -- Service part of the same name without 'resets' - the old way, so
    -- nothing that was right before gets lost.
    if Config.Wear.serviceParts[serviceId] then return serviceId, false end

    return nil, false
end

local function conditionOf(wear, serviceId)
    local part = wearPartOf(serviceId)
    local value = part and wear and wear[part]
    if type(value) ~= 'number' then return nil end

    return math.floor(100 - value)
end

--- The items with their single prices. Computed like the total, so the parts
--- and the whole agree.
local function linesFor(services, value, class, workshopId, atCost, wear)
    local counted, order = {}, {}

    for _, serviceId in ipairs(services) do
        if not counted[serviceId] then
            counted[serviceId] = 0
            order[#order + 1] = serviceId
        end
        counted[serviceId] = counted[serviceId] + 1
    end

    local lines = {}

    for _, serviceId in ipairs(order) do
        local service = Pricing.findService(serviceId)
        local units = counted[serviceId]
        local single = Pricing.orderTotal({ serviceId }, value, class, workshopId, atCost)

        lines[#lines + 1] = {
            service   = serviceId,
            label     = service and service.label or serviceId,
            units     = units,
            price     = single * units,
            condition = conditionOf(wear, serviceId),
            core      = select(2, wearPartOf(serviceId)),
        }
    end

    return lines
end

--- The most the mechanic may knock off himself.
local function cappedDiscount(percent)
    local limit = config().maxDiscount or 0
    local wanted = math.floor(tonumber(percent) or 0)

    if wanted < 0 then return 0 end
    return math.min(wanted, limit)
end

--- Who pays for the order: the RECEIVER of the estimate, and only if there is
--- none, the owner.
---
--- What matters is that it is the SAME person for estimate, order and
--- invoice. If the estimate computed the discount for the receiver while the
--- invoice went to the owner ('order.customer', Billing.prepare), an estimate
--- sent to a colleague would show the employee price and the invoice would
--- come at full price.
---
--- Both sides use the receiver, so a third person can pay - someone has a
--- friend's car fixed and covers the cost.
---
--- That opens nothing: the receiver must stand nearby ('isNearby') AND accept
--- the estimate ('Estimate.answer') before it becomes an order. Whoever does
--- not agree does not pay.
---
--- DELIBERATELY unchanged is the direct path without an estimate
--- ('te_mechanic:createRepairOrder' in server/modules/repair.lua). There the
--- mechanic puts the order together alone, there is no consent and nobody to
--- choose - so the owner stays the customer there.
local function payerFor(plate, receiverIdentifier)
    if type(receiverIdentifier) == 'string' and receiverIdentifier ~= '' then
        return receiverIdentifier
    end

    local owner = Garage.vehicleOwner(plate)

    if type(owner) == 'table' and type(owner.identifier) == 'string' and owner.identifier ~= '' then
        return owner.identifier
    end

    return receiverIdentifier
end

local function isNearby(source, target)
    for _, entry in ipairs(Estimate.nearby(source)) do
        if entry.source == target then return true end
    end

    return false
end

function Estimate.send(source, request)
    expire()

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then
        return nil, 'general.no_permission'
    end

    if not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return nil, 'general.not_on_duty'
    end

    if type(request) ~= 'table' or type(request.plate) ~= 'string'
        or type(request.services) ~= 'table' or #request.services == 0
    then
        return nil, 'general.internal_error'
    end

    if #request.services > Config.Catalog.maxServices then
        Log.warn('Estimate from %s refused: %d services, %d allowed',
            tostring(source), #request.services, Config.Catalog.maxServices)
        return nil, 'catalog.too_many'
    end

    -- The receiver must REALLY stand next to it. The list comes from the
    -- server, but the choice from it comes from the client - and a server id
    -- is quickly made up.
    local target = tonumber(request.target)
    local receiver = target and TE.getPlayer(target)

    if not receiver or not isNearby(source, target) then
        return nil, 'estimate.no_receiver'
    end

    if not Valuation.presentVehicle(source, request.plate, request.netId, Config.WorkGuard.orderReach) then
        return nil, 'general.vehicle_not_found'
    end

    local value, class = Valuation.resolveFor(request.plate, request.netId, request.vehicleClass)

    local valid, offending, why = Availability.validateSelection(request.services,
        workshopId, class, nil)

    if not valid then
        -- THE REASON BELONGS IN THE MESSAGE - as in the catalog
        -- (server/catalog/api.lua). Without the third return value of
        -- 'validateSelection' the log only says THAT it failed, and whether it
        -- was the vehicle class, a missing station or the workshop cannot be
        -- told.
        local service = Pricing.findService(offending)
        local label = service and service.label or tostring(offending)

        Log.debug('Estimate with invalid service %s (%s) from %s: %s, '
            .. 'workshop %s, vehicle class %s',
            tostring(offending), label, tostring(source),
            why or 'catalog.unavailable', tostring(workshopId), tostring(class))

        -- Return the REAL reason, not a flat "this workshop does not offer
        -- that": with 'catalog.wrong_vehicle' that would send the mechanic to
        -- the next workshop, where the same service is rejected for the same
        -- reason.
        return nil, why or 'catalog.unavailable'
    end

    -- The discount depends on the PAYER, and that is the receiver - see 'payerFor'.
    local payer = payerFor(request.plate, receiver.identifier)
    local discount = Billing.discountFor(payer, workshopId, request.plate)
    local atCost = discount == 'employee'
    local extra = atCost and 0 or cappedDiscount(request.discount)

    local vehicle = Db.vehicle(request.plate)
    local lines = linesFor(request.services, value, class, workshopId, atCost,
        vehicle and vehicle.wear or nil)

    local subtotal, parts = Pricing.orderTotal(request.services, value, class, workshopId, atCost)

    -- The towing fee belongs in the estimate.
    --
    -- If a tow order of this workshop is still open for this vehicle, it is
    -- continued as the repair order on acceptance (Lifecycle.create) - the fee
    -- is then a line in it and ends up on the invoice. Without these lines the
    -- estimate would show a total below the later invoice, and the customer
    -- would only find the difference on his bank statement.
    --
    -- BEFORE 'applyModifiers': when billing, the fee goes through the same
    -- surcharges and discounts (Pricing.completedValue returns it as part of
    -- the total to Billing.applyModifiers). If it came after here, estimate and
    -- invoice would differ by exactly the discount.
    local towOrder = Lifecycle.continuableTow(Repository.openForPlate(request.plate), workshopId)
    local towing = Lifecycle.feeTotal(towOrder)

    if towing > 0 then
        -- At the very top: that is how it is in the order, and how it happened -
        -- first the trip, then the repair.
        table.insert(lines, 1, {
            service = 'towing',
            label   = L('tow.fee_line'),
            units   = 1,
            price   = towing,
        })

        subtotal = subtotal + towing
    end

    local total = Pricing.applyModifiers(subtotal, {
        atCost   = atCost,
        discount = not atCost and discount or nil,
    })

    if extra > 0 then total = Pricing.applyDiscount(total, extra) end

    -- Taken when he accepts (Lifecycle.create), so he has to see it here.
    local deposit = 0
    if (towOrder and tonumber(towOrder.deposit) or 0) <= 0 then deposit = Pricing.deposit(total, parts) end

    counter = counter + 1
    local id = counter

    pending[id] = {
        at       = os.time(),
        mechanic = source,
        target   = target,
        extra    = extra,
        deposit  = deposit,
        -- Remembered, not asked again on acceptance: the customer accepts
        -- exactly the estimate he saw.
        customer = payer,
        request  = {
            plate        = request.plate,
            services     = request.services,
            netId        = request.netId,
            vehicleClass = class,
            type         = request.type == Const.OrderType.TUNING and Const.OrderType.TUNING or nil,
        },
    }

    TriggerClientEvent('te_mechanic:estimateOffer', target, {
        id       = id,
        plate    = request.plate,
        workshop = Config.Workshops[workshopId].label,
        mechanic = xPlayer.getName(),
        faults   = type(request.faults) == 'table' and request.faults or {},
        lines    = lines,
        subtotal = subtotal,
        discount = Pricing.discountPercent(discount),
        -- As in the catalog (Billing.quote): a number is a rate agreed with the workshop.
        discountKind = type(discount) == 'string' and discount or 'agreed',
        atCost   = atCost,
        extra    = extra,
        total    = total,
        deposit  = deposit,
    })

    Log.debug('Estimate #%d for %s sent to %s (%d items, %d, discount %d%%, '
        .. 'reduction %d%%%s)', id, request.plate, receiver.getName(), #lines, total,
        Pricing.discountPercent(discount), extra, atCost and ', employee price' or '')

    return {
        id       = id,
        total    = total,
        receiver = receiver.getName(),
        atCost   = atCost,
        extra    = extra,
    }
end

function Estimate.answer(source, id, accepted)
    expire()

    local key = tonumber(id) or 0
    local entry = pending[key]

    if not entry then return false, 'estimate.expired' end
    if entry.target ~= source then return false, 'general.no_permission' end

    pending[key] = nil

    local mechanic = TE.getPlayer(entry.mechanic)

    if not accepted then
        if mechanic then
            TriggerClientEvent('te_mechanic:notify', entry.mechanic, 'warning',
                'estimate.declined')
        end
        return true
    end

    if not mechanic then return false, 'estimate.mechanic_away' end

    local request = entry.request
    request.workshop = mechanic.job and mechanic.job.name
    request.type = request.type or Const.OrderType.REPAIR
    request.serverDiscount = entry.extra

    -- The customer is the payer fixed when the estimate was sent (see
    -- 'payerFor') - whoever accepts the estimate confirms exactly that.
    request.customerOverride = entry.customer

    -- The receiver who accepts here is the payer ('payerFor'), so this is his
    -- consent to the total he was shown.
    local answering = TE.getPlayer(source)
    request.consented = answering ~= nil and entry.customer == answering.identifier

    request.shownDeposit = entry.deposit

    request.vehicleValue, request.vehicleClass =
        Valuation.resolveFor(request.plate, request.netId, request.vehicleClass)

    local order, reason = Lifecycle.create(entry.mechanic, request)

    -- The mechanic learns about it too. If the rejection only went back to
    -- the receiver, the mechanic would wait for an order that never comes,
    -- not knowing that one is already running for the vehicle.
    if not order then
        Log.debug('Estimate #%d for %s accepted, order not created: %s',
            key, tostring(request.plate), tostring(reason))

        TriggerClientEvent('te_mechanic:notify', entry.mechanic, 'error',
            reason or 'general.internal_error')

        return false, reason or 'general.internal_error'
    end

    -- The order belongs right away to whoever sent the estimate.
    --
    -- Otherwise it would be created OPEN, without a mechanic: whoever just read
    -- out the car and negotiated the price would have to accept it on the
    -- board himself - and a colleague could snatch it in the meantime.
    -- 'Lifecycle.accept' checks duty and workshop as for a manual accept.
    local taken, acceptFailure = Lifecycle.accept(entry.mechanic, order.id)

    if not taken then
        Log.debug('Order #%d from estimate #%d stays open: %s', order.id, key,
            tostring(acceptFailure))

        TriggerClientEvent('te_mechanic:notify', entry.mechanic, 'warning',
            acceptFailure or 'general.internal_error')
    end

    Log.debug('Estimate #%d accepted: order #%d for %s, %s', key, order.id,
        tostring(request.plate), taken and ('assigned to ' .. mechanic.getName()) or 'open')

    TriggerClientEvent('te_mechanic:notify', entry.mechanic, 'success',
        'estimate.accepted', order.id)

    return true, nil, order
end

TE.callback.registerCb('te_mechanic:nearbyPlayers', function(source, cb)
    cb({ ok = true, players = Estimate.nearby(source) })
end)

TE.callback.registerCb('te_mechanic:sendEstimate', function(source, cb, request)
    local result, reason = Estimate.send(source, request)
    cb(result and { ok = true, estimate = result } or { ok = false, reason = reason })
end)

TE.callback.registerCb('te_mechanic:mobileOffer', function(source, cb, request)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or not Permissions.canTune(xPlayer.job) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end
    if type(request) ~= 'table' or type(request.services) ~= 'table' or #request.services == 0 then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ped = GetPlayerPed(source)
    local vehicle = ped and ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    if vehicle == 0 then return cb({ ok = false, reason = 'mobile.not_seated' }) end

    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))
    if Repository.openForPlate(plate) then return cb({ ok = false, reason = 'mobile.order_open' }) end

    local current = Config.Tuning.enabled and TuningStore and TuningStore.get(plate) or nil
    if not current or current.controlunit ~= true then
        return cb({ ok = false, reason = 'catalog.requires_controlunit' })
    end

    local services = {}
    for _, id in ipairs(request.services) do
        local service = type(id) == 'string' and Pricing.findService(id)
        if not service or type(service.mobile) ~= 'table' then
            return cb({ ok = false, reason = 'mobile.not_mobile' })
        end
        services[#services + 1] = id
    end

    local result, reason = Estimate.send(source, {
        plate = plate,
        services = services,
        netId = NetworkGetNetworkIdFromEntity(vehicle),
        target = request.target,
        type = Const.OrderType.TUNING,
    })
    cb(result and { ok = true, estimate = result } or { ok = false, reason = reason })
end)

TE.callback.registerCb('te_mechanic:answerEstimate', function(source, cb, id, accepted)
    local ok, reason = Estimate.answer(source, id, accepted == true)
    cb({ ok = ok, reason = reason })
end)
