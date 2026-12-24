-- Every entry point the client can reach. Each one validates its input before
-- using it: a plate or an order id from the UI is a claim, not a fact.

local function notify(source, kind, key, ...)
    TriggerClientEvent('te_mechanic:notify', source, kind, key, ...)
end

local function respond(cb, order, reason, extra)
    if not order then
        return cb({ ok = false, reason = reason, extra = extra })
    end
    -- Described: the order board replaces its row with this one, and without the names it would say "offline".
    return cb({ ok = true, order = Repository.describe(order) })
end

local function isValidIndex(value)
    return type(value) == 'number' and value >= 1 and value % 1 == 0
end

local function isValidPlate(value)
    return type(value) == 'string' and #value > 0 and #value <= 8
end

TE.callback.registerCb('te_mechanic:listOrders', function(source, cb)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    -- The discount range is sent along: the tablet should only offer what the
    -- server accepts, and the numbers live in Config.Pricing. Maintained
    -- twice they would drift apart.
    local discount = Config.Pricing.discount

    -- Whether the caller is the workshop management is decided by THE SERVER.
    --
    -- The UI only needs it for display - for the "All" tab and for which buttons
    -- appear on someone else's order. Still the answer comes from here and not
    -- from the client: 'shared/permissions' is there too, so the client could
    -- set the flag itself. It is checked again server-side on every action
    -- anyway (Lifecycle.release/complete/cancel, ownOrder) - a forged flag would
    -- only bring buttons that lead nowhere. Computing it here costs nothing and
    -- keeps the answer in one place.
    cb({
        ok      = true,
        orders  = Billing.markPayment(workshopId, Repository.describeAll(Repository.byWorkshop(workshopId))),
        maxDiscount = discount.manualMax or 0,
        minDiscount = discount.manualMin or 1,
        isBoss  = Permissions.isBoss(xPlayer.job, workshopId),
    })
end)

-- One order instead of the whole board: the tablet opened at a vehicle shows
-- only that vehicle's job.
TE.callback.registerCb('te_mechanic:orderForPlate', function(source, cb, plate)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or not isValidPlate(plate) then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local order = Repository.activeForPlate(plate)
    if not order or order.workshop ~= workshopId then
        -- No order does not mean "nothing is going on".
        --
        -- A tow request only becomes an order on DELIVERY
        -- (server/modules/towing.lua, Towing.deliver). Before that there is none -
        -- and "there is no order for ..." would read like an error to the mechanic,
        -- although it is correct. Whoever is towing the car right now should learn
        -- the reason instead.
        local tow = Towing and Towing.pendingFor and Towing.pendingFor(plate) or nil

        if tow and tow.workshop == workshopId then
            return cb({
                ok = false,
                reason = tow.accepted and 'tow.not_delivered' or 'tow.not_accepted',
            })
        end

        return cb({ ok = false, reason = 'order.none_for_vehicle' })
    end

    -- The discount range as in 'listOrders': the order card at the vehicle
    -- offers the field as well.
    local discount = Config.Pricing.discount

    cb({
        ok     = true,
        order  = Billing.markPayment(workshopId, { Repository.describe(order) })[1],
        isBoss = Permissions.isBoss(xPlayer.job, workshopId),
        maxDiscount = discount.manualMax or 0,
        minDiscount = discount.manualMin or 1,
    })
end)

TE.callback.registerCb('te_mechanic:myOrders', function(source, cb)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    cb({ ok = true, orders = Repository.describeAll(Repository.byCustomer(xPlayer.identifier)) })
end)

TE.callback.registerCb('te_mechanic:acceptOrder', function(source, cb, orderId)
    if type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, reason = Lifecycle.accept(source, orderId)
    if order then notify(source, 'success', 'order.accepted', order.id) end
    respond(cb, order, reason)
end)

TE.callback.registerCb('te_mechanic:releaseOrder', function(source, cb, orderId)
    if type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, reason = Lifecycle.release(source, orderId)
    respond(cb, order, reason)
end)

TE.callback.registerCb('te_mechanic:handOverOrder', function(source, cb, orderId, targetSource)
    if type(orderId) ~= 'number' or type(targetSource) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, result = Lifecycle.handOver(source, orderId, targetSource)
    if order then
        notify(source, 'success', 'order.handed_over', order.id, result)
        notify(targetSource, 'inform', 'order.accepted', order.id)
        return respond(cb, order)
    end
    cb({ ok = false, reason = result })
end)

TE.callback.registerCb('te_mechanic:completeOrder', function(source, cb, orderId)
    if type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, reason, current = Repository.withLock(orderId, Lifecycle.complete, source, orderId)
    if order then notify(source, 'success', 'order.completed', order.id) end

    -- Already finished or billed: state and plate are sent along. The client
    -- uses them to bill a finished order again, and the card at the vehicle shows
    -- a billed one as done instead of as an error.
    if not order and current then
        return respond(cb, nil, reason, {
            id    = current.id,
            plate = current.plate,
            state = current.state,
        })
    end

    respond(cb, order, reason)
end)

TE.callback.registerCb('te_mechanic:cancelOrder', function(source, cb, orderId)
    if type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, reason = Repository.withLock(orderId, Lifecycle.cancel, source, orderId)
    if order then notify(source, 'inform', 'order.cancelled', order.id) end
    respond(cb, order, reason)
end)

--- For other resources (the workshop app of te_tablet): the customer cancels his own order. The same rules as the
--- callback above, but only for the customer. → true, or false and the reason as text.
exports('CancelOwnOrder', function(source, orderId)
    source, orderId = tonumber(source), tonumber(orderId)
    local xPlayer = source and TE.getPlayer(source)
    local found = orderId and Repository.get(orderId)
    if not xPlayer or not found or found.customer ~= xPlayer.identifier then
        return false, L('order.not_found')
    end

    local order, reason = Repository.withLock(orderId, Lifecycle.cancel, source, orderId)
    if not order then return false, L(reason or 'general.internal_error') end

    notify(source, 'inform', 'order.cancelled', order.id)
    return true
end)

--- Whether a customer who cancels after the workshop accepted leaves his deposit there.
exports('DepositKeptOnCancel', function()
    return Config.Pricing.deposit.forfeitOnReclaim == true
end)

local stepActions = {
    start  = Steps.start,
    finish = Steps.finish,
    reset  = Steps.reset,
    skip   = Steps.skip,
}

TE.callback.registerCb('te_mechanic:stepAction', function(source, cb, action, orderId, index, report)
    local handler = stepActions[action]

    if not handler or type(orderId) ~= 'number' or not isValidIndex(index) then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    -- Under the order lock: a reset that slips in while a finish waits on the
    -- database would hand the parts back for a step that then counts as done.
    local order, result, extra = Repository.withLock(orderId, handler, source, orderId, index,
        type(report) == 'table' and report or nil)

    if not order then
        return cb({ ok = false, reason = result, extra = extra })
    end

    cb({ ok = true, order = Repository.describe(order), step = result, effect = extra })
end)

TE.callback.registerCb('te_mechanic:mobileSteps', function(source, cb, plate)
    cb({ ok = true, steps = Steps.mobileSteps(source, plate), counts = Inventory.moduleCounts(source) })
end)

TE.callback.registerCb('te_mechanic:mobileInstall', function(source, cb, orderId, index)
    if type(orderId) ~= 'number' or not isValidIndex(index) then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, result = Repository.withLock(orderId, Steps.installMobile, source, orderId, index)
    if not order then return cb({ ok = false, reason = result }) end

    cb({ ok = true, order = order.id, step = result and result.label })
end)

TE.callback.registerCb('te_mechanic:missingParts', function(source, cb, orderId)
    local order = type(orderId) == 'number' and Repository.get(orderId) or nil
    if not order then return cb({ ok = false, reason = 'order.not_found' }) end

    cb({ ok = true, missing = Steps.missingParts(order) })
end)
