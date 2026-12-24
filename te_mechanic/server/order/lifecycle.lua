Lifecycle = {}

local function player(source)
    return TE.getPlayer(source)
end

--- Every refusal of the order flow runs through here.
---
--- That is why the logging is HERE and not at the thirty places that call
--- 'fail': a refusal nobody writes down makes debugging a dead end. The
--- player sees "not allowed", and the log says nothing.
---
--- 'debug.getinfo(2)' names the line the refusal came from. That is the
--- difference between "somewhere in the order" and "lifecycle.lua:112".
---
--- It is called as 'return nil, fail(...)' and NOT as 'return fail(...)'.
--- The latter is a tail call: Lua discards the caller's frame, and
--- 'getinfo(2)' would name the line in api.lua that called the lifecycle -
--- the log would always show the wrong place. With the 'nil' in front it is
--- an ordinary call.
local function fail(reason)
    if Config.Debug then
        local where = debug.getinfo(2, 'Sl')

        Log.debug('Order refused: %s (%s:%d)', tostring(reason),
            where and where.short_src or '?', where and where.currentline or 0)
    end

    return reason
end

local function workshopOf(source)
    local xPlayer = player(source)
    if not xPlayer then return nil end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then return nil end
    return workshopId, xPlayer
end

--- Does one of these services need a vehicle from the vehicle table?
---
--- The service says so itself ('needsRegistration',
--- Config.Services.illegal). Added are the effects that can do nothing at all without a
--- row in the vehicle table - so a new service with 'changesVin' does not
--- silently slip through just because the flag was forgotten. Wax and sealant
--- are stored per registered plate, on any other vehicle the step could never be finished.
function Lifecycle.needsRegistration(services)
    for _, serviceId in ipairs(services or {}) do
        local service = Pricing.findService(serviceId)

        if service and (service.needsRegistration or service.changesVin
            or service.rollsBackMileage or service.forges or service.scraps or service.protection)
        then
            return true
        end
    end

    return false
end

--- Can this running order be continued into a repair order?
---
--- Only a tow order nobody has worked on yet: type TOW, only fee lines, at
--- the same workshop, and not reported finished or billed yet. Everything
--- else is a real running order and stays an obstacle - exactly one belongs
--- to a plate.
---
--- The WORKSHOP must match: a car towed by one workshop does not become
--- another workshop's order because someone writes an estimate there. In
--- that case 'order.already_accepted' still applies - first the towing
--- workshop must close its order.
function Lifecycle.continuableTow(order, workshopId)
    if type(order) ~= 'table' then return nil end
    if order.type ~= Const.OrderType.TOW then return nil end
    if order.workshop ~= workshopId then return nil end

    if order.state ~= Const.OrderState.OPEN
        and order.state ~= Const.OrderState.ACCEPTED
    then
        return nil
    end

    -- DELIBERATELY 'pairs' here, unlike the counting above.
    --
    -- This is not a sum but a bolt: the question is "is there REALLY no
    -- work step". 'ipairs' stops at the first gap - a step behind it would
    -- go unnoticed, and a real running order would be continued as a tow
    -- order. For a check meant to prevent something, seeing too much is
    -- right.
    for _, step in pairs(order.steps or {}) do
        if type(step) == 'table' and not Order.isFee(step) then return nil end
    end

    return order
end

--- What the fee lines of an order add up to.
---
--- Public because the estimate needs it: it must name the same sum that ends
--- up on the invoice (server/workshop/estimate.lua).
---
--- Via 'ipairs' like 'Pricing.completedValue' and every other place that
--- walks the steps. Two different answers to the same question are worse
--- than one that is the same everywhere.
function Lifecycle.feeTotal(order)
    local total = 0

    for _, step in ipairs(order and order.steps or {}) do
        if Order.isFee(step) then total = total + step.fixedPrice end
    end

    return total
end

--- The fee lines of an order, in the order they are in. They move unchanged
--- into the continued order.
local function feeSteps(order)
    local kept = {}

    for _, step in ipairs(order and order.steps or {}) do
        if Order.isFee(step) then kept[#kept + 1] = step end
    end

    return kept
end

--- Tells the customer about his order: workshop, order number, plate. Not when he did it himself.
function Lifecycle.tellCustomer(source, order, key)
    local xPlayer = player(source)
    if not order.customer or (xPlayer and xPlayer.identifier == order.customer) then return end
    Custody.tellCustomer(order, key, Billing.workshopLabel(order.workshop), order.id, order.plate)
end

--- Tells everyone that this order is gone.
---
--- WHY THIS IS NEEDED: cancelling only happens on the server. The clients
--- keep working with their old copy afterwards, with two consequences:
---
---   * The order board and the order card at the vehicle would keep showing
---     the order as "accepted". The "cancel" button would still be there, and
---     the second click would run into 'general.internal_error' - logically,
---     because there is no transition out of 'cancelled'
---     (shared/order.lua).
---
---   * A mechanic working on a step would finish installing the part. The
---     server would then refuse to finish it with 'order.closed' - the
---     service would be on the car, paid by nobody (client/work/steps.lua
---     takes it back).
---
--- The CUSTOMER, the responsible MECHANIC and everyone on duty at this
--- workshop are told: whoever has the tablet open should not have to reload
--- the list by hand. Duplicate recipients are harmless - the client only
--- remembers one order number.
--- Also reachable from outside: 'Custody.reclaim' and 'Custody.expire'
--- cancel orders too and need the same message.
function Lifecycle.tellClosed(order)
    if type(order) ~= 'table' or type(order.id) ~= 'number' then return end

    local told = {}

    local function tell(target)
        if type(target) ~= 'number' or told[target] then return end

        told[target] = true
        TriggerClientEvent('te_mechanic:orderClosed', target, order.id,
            order.state, order.plate, order.state == Const.OrderState.BILLED and 'paid' or nil)
    end

    for _, colleague in ipairs(Colleagues.onDuty(order.workshop)) do
        tell(colleague.source)
    end

    local mechanic = order.mechanic and TE.getPlayerByIdentifier(order.mechanic)
    if mechanic then tell(mechanic.source) end

    local customer = order.customer and TE.getPlayerByIdentifier(order.customer)
    if customer then tell(customer.source) end
end

--- The mechanic of a cancelled order reads why his step ended: his client only stops the work. Not whoever cancelled
--- (he gets the answer to his click) and not a mechanic who is the customer himself, who has a message of his own.
function Lifecycle.tellMechanic(order, by)
    if not order.mechanic or order.mechanic == order.customer then return end

    local mechanic = TE.getPlayerByIdentifier(order.mechanic)
    if not mechanic or mechanic.source == by then return end

    TriggerClientEvent('te_mechanic:notify', mechanic.source, 'warning', 'order.cancelled', order.id)
end

-- One action often stores an order several times in a row; the cards reload once.
local TELL_DELAY_MS = 300
local waiting = {}

--- Tells the colleagues on duty and the mechanic that an order changed (step
--- done, accepted, handed over ...), so an order card or board open at a
--- colleague's reloads. A closed order has its own message ('tellClosed').
function Lifecycle.tellChanged(order)
    if type(order) ~= 'table' or type(order.id) ~= 'number' or waiting[order.id] then return end
    waiting[order.id] = true

    SetTimeout(TELL_DELAY_MS, function()
        waiting[order.id] = nil
        if order.state == Const.OrderState.BILLED or order.state == Const.OrderState.CANCELLED then return end

        local told = {}
        local function tell(target)
            if type(target) ~= 'number' or told[target] then return end
            told[target] = true
            TriggerClientEvent('te_mechanic:orderUpdated', target, order.id)
        end

        for _, colleague in ipairs(Colleagues.onDuty(order.workshop)) do tell(colleague.source) end

        local mechanic = order.mechanic and TE.getPlayerByIdentifier(order.mechanic)
        if mechanic then tell(mechanic.source) end
    end)
end

Repository.onChange = Lifecycle.tellChanged

local function create(source, request)
    local xPlayer = player(source)
    if not xPlayer then return nil, fail('general.internal_error') end

    local workshop = Config.Workshops[request.workshop]
    if not workshop then return nil, fail('general.wrong_workshop') end

    if not Economy.allPriced(request.services) then return nil, fail('catalog.unavailable') end

    if not Classes.workshopAccepts(request.workshop, request.vehicleClass) then
        return nil, fail('order.vehicle_class_denied')
    end

    -- A delivered TOW ORDER does not lock its own vehicle.
    --
    -- 'Towing.deliver' creates an order after delivery: type TOW, state
    -- ACCEPTED, the towing fee as its only line. According to
    -- 'Repository.openForPlate' this order is running - and EVERY further
    -- order for the same plate would fail with 'order.already_accepted',
    -- including the one from the accepted estimate. The towed car could not
    -- be repaired.
    --
    -- It is therefore CONTINUED instead of refused. No second order, no
    -- second invoice, no new concept: the tow order becomes the repair
    -- order, and the fee stays in it as a line.
    local running = Repository.openForPlate(request.plate)
    local towOrder = Lifecycle.continuableTow(running, request.workshop)

    if running and not towOrder then
        -- WITH workshop, state and order number into the log: an unfinished
        -- order of another workshop (all steps done, never closed) can lock
        -- the plate, and the mechanic would look for it on his own board -
        -- where it is not.
        Log.debug('Order for %s at %s refused: order #%s is running at %s ' ..
            '(state %s, mechanic %s, %d/%d steps done)',
            tostring(request.plate), tostring(request.workshop), tostring(running.id),
            tostring(running.workshop), tostring(running.state),
            tostring(running.mechanic or '-'),
            Order.countByState(running, Const.StepState.DONE)
                + Order.countByState(running, Const.StepState.SKIPPED),
            #(running.steps or {}))

        -- ANOTHER workshop gets its own sentence: it does not find the order
        -- on its own board, and only the other workshop can close it. The
        -- message deliberately does not name it - for illegal workshops that
        -- would be a hint where the car was.
        if running.workshop ~= request.workshop then
            return nil, fail('order.busy_other_workshop')
        end

        return nil, fail('order.already_accepted')
    end

    local steps = Order.buildSteps(request.services, request.values, request.vehicleClass)
    if #steps == 0 then return nil, fail('general.internal_error') end

    -- Services that write to the vehicle table (VIN, odometer, sticker,
    -- salvage) only work on a registered vehicle.
    --
    -- Otherwise it would only be noticed at the work step - or not at all:
    -- the new VIN would come back as nil, rolling back would report 'no
    -- vehicle', and the forged sticker would report success although the
    -- UPDATE hit no row. The order would be paid anyway. Here, BEFORE
    -- creating, the refusal costs nobody anything.
    if Lifecycle.needsRegistration(request.services) and not Db.isRegistered(request.plate) then
        Log.debug('Order for %s refused: service needs a registered vehicle',
            tostring(request.plate))
        return nil, fail('order.needs_registration')
    end

    -- ONLY the server sets 'customerOverride' (server/modules/repair.lua
    -- and server/workshop/estimate.lua fetch the holder via te_garage). If
    -- it came from the client, a foreign discount could be obtained with
    -- it.
    --
    -- Comes BEFORE the discount question: otherwise 'customer' would still
    -- be nil where the discount is computed, 'discountFor' would return nil
    -- - and regular, contract and employee prices would never apply on
    -- creation.
    local customer = request.customerOverride or xPlayer.identifier

    -- The discount also depends on the VEHICLE (company or private car), so the plate goes along.
    -- The same rule as the catalog preview (Billing.quote): the price base depends on the discount, an employee
    -- gets the purchase price, not a reduction. The fees of a continued tow order go in before the surcharges and
    -- discounts, as in the estimate and the invoice (Pricing.completedValue → Billing.applyModifiers), otherwise
    -- the three differ by exactly the discount.
    local total, quote = Billing.quote(customer, request.workshop, request.plate, request.services,
        request.vehicleValue, request.vehicleClass, request.rush == true, Lifecycle.feeTotal(towOrder))
    local discount, atCost, rush = quote.discountRaw, quote.atCost, quote.rush

    -- The reduction the mechanic gave in the estimate.
    --
    -- Like 'customerOverride' ONLY the server sets it: server/workshop/
    -- estimate.lua enters it after the customer accepted, and every way a
    -- client can call clears the field beforehand. Otherwise everyone
    -- would write his own discount into the order.
    --
    -- It is stored on the STEPS, not just computed into the price: the
    -- invoice recomputes from the finished steps (Billing.outstanding) and
    -- would otherwise not know it - the customer would get the estimate
    -- with the reduction and the invoice without. 'steps' is already JSON,
    -- the field costs no schema change (the same pattern as
    -- 'step.blocked').
    local extra = Billing.cappedEstimateDiscount(request.serverDiscount)

    if not atCost and extra > 0 then
        total = Pricing.applyDiscount(total, extra)

        for _, step in ipairs(steps) do step.estimateDiscount = extra end
    end

    -- The order type must be one of the known ones. 'Const.IsOrderType'
    -- exists exactly for that.
    local orderType = request.type
    if not Const.IsOrderType(orderType) then orderType = Const.OrderType.TUNING end

    -- Whoever agrees to the price here pays the deposit here, and BEFORE the order exists: without cover there is
    -- none. The server sets 'shownDeposit' to what he saw. Without it nobody was asked, and nothing is taken; a
    -- higher amount than shown is refused, not charged.
    local consenting = customer == xPlayer.identifier or request.consented == true
    local payer = consenting and TE.getPlayerByIdentifier(customer) or nil
    local shown = tonumber(request.shownDeposit)
    local deposit = 0

    if payer and shown and (towOrder and tonumber(towOrder.deposit) or 0) <= 0 then
        deposit = Pricing.deposit(total, quote.parts)
    end

    if deposit > 0 then
        if deposit > shown then return nil, fail('quote.deposit_changed') end

        local paying = towOrder or { workshop = request.workshop, plate = request.plate }
        if not Billing.payDeposit(paying, payer.source, deposit) then
            return nil, fail('quote.deposit_failed')
        end

        -- Paying waits on the framework; the tow order may have ended meanwhile.
        if Repository.openForPlate(request.plate) ~= running then
            Banking.refundCustomer(customer, deposit,
                Banking.reason('deposit_new', Billing.workshopLabel(request.workshop), tostring(request.plate)),
                request.plate)
            return nil, fail('order.busy')
        end
    end

    local order

    if towOrder then
        -- CONTINUE. The fee lines stay in front, the work steps come after -
        -- in the order it happened: first the trip, then the repair.
        --
        -- The mechanic stays who he is: whoever towed has the car in the
        -- hall. The state stays as well - it is ACCEPTED and goes to WORKING
        -- with the first step, like any other order.
        local fees = feeSteps(towOrder)
        local merged = {}

        for _, step in ipairs(fees) do merged[#merged + 1] = step end
        for _, step in ipairs(steps) do merged[#merged + 1] = step end

        -- THE ORDER CHANGES OWNER: from now on it belongs to whoever wrote
        -- the estimate, not to whoever towed.
        --
        -- If 'mechanic' stayed on the tower, two bad consequences:
        -- 'Estimate.answer' then calls 'Lifecycle.accept', and ACCEPTED ->
        -- ACCEPTED does not exist in shared/order.lua - accepting would
        -- fail. And every work step of the estimate writer would run into
        -- 'order.not_yours'. If the tower was offline, the plate would be
        -- stuck, because only one order belongs to a vehicle.
        --
        -- Whoever writes the estimate does the work - so the order belongs
        -- to him. The tower loses nothing: the towing fee goes to the
        -- WORKSHOP ('Banking.addToWorkshop'), not to a person, and it stays
        -- unchanged as a line in the order. Responsibility hangs on the
        -- order, not pay.
        --
        -- Only to someone on duty at this workshop. Otherwise it stays as it
        -- was - an order without a responsible mechanic would be worse than
        -- one with the wrong one.
        local owner = towOrder.mechanic

        if xPlayer.identifier ~= owner
            and Permissions.isOnDuty(xPlayer.job, towOrder.workshop)
        then
            owner = xPlayer.identifier

            -- The previous responsible person should know. An order that
            -- disappears from one's own list without a word looks like a
            -- bug.
            local before = towOrder.mechanic
                and TE.getPlayerByIdentifier(towOrder.mechanic)

            if before and before.source ~= source then
                TriggerClientEvent('te_mechanic:notify', before.source, 'inform',
                    'tow.handed_to', tostring(towOrder.plate), xPlayer.getName())
            end
        end

        -- The fee was agreed by whoever called the tow. If somebody else pays
        -- from now on, that consent is not his.
        if customer ~= towOrder.customer then
            Repository.update(towOrder, { approved = false })
        end

        Repository.update(towOrder, {
            customer = customer,
            mechanic = owner,
            type     = orderType,
            steps    = merged,
            price    = total,
            -- As a number, not a boolean: that is how 'Db.insertOrder' stores
            -- the column, and an order from the cache should not read
            -- differently from one from the database.
            rush     = rush and 1 or 0,
        })

        order = towOrder

        Log.debug('Tow order #%d (%s) continued into an order: ' ..
            '%d fee lines + %d steps, %d$ total',
            order.id, tostring(order.plate), #fees, #steps, total)
    else
        order = Repository.create({
            workshop = request.workshop,
            plate    = request.plate,
            -- The customer the price was computed for above - not the caller.
            -- Otherwise the mechanic would be here, and every caller would have
            -- to overwrite 'customer' by hand afterwards.
            customer = customer,
            type     = orderType,
            state    = Const.OrderState.OPEN,
            steps    = steps,
            price    = total,
            rush     = rush,
        })
    end

    if not order then
        Banking.refundCustomer(customer, deposit,
            Banking.reason('deposit_new', Billing.workshopLabel(request.workshop), tostring(request.plate)),
            request.plate)
        return nil, fail('general.internal_error')
    end

    if deposit > 0 then
        Repository.update(order, { deposit = deposit })
        TriggerClientEvent('te_mechanic:notify', payer.source, 'success', 'quote.deposit_taken', Money(deposit))
    end

    -- Consent with an amount: whoever places an order for himself agrees to its
    -- price, and an accepted estimate ('consented', set only by
    -- server/workshop/estimate.lua) is the payer's agreement. An order written up
    -- for somebody else has none until that person accepts the quote
    -- ('te_mechanic:acceptQuote'); billing never charges more than this.
    if consenting then
        Repository.approve(order, total)

        local agreeing = TE.getPlayerByIdentifier(customer)
        if agreeing then WorkshopKey.consent(order, agreeing.source) end
    end

    Log.debug('Order #%d for %s at %s created (%d steps, %d$, discount %s, reduction %d%%%s)',
        order.id, tostring(request.plate), request.workshop, #steps, total,
        tostring(discount or '-'), atCost and 0 or extra, rush and ', rush order' or '')

    Log.webhook('New order', ('#%d at %s'):format(order.id, workshop.label), {
        { name = 'Customer', value = xPlayer.getName(), inline = true },
        { name = 'Vehicle', value = request.plate, inline = true },
        { name = 'Total', value = tostring(total), inline = true },
    })

    -- The workshop should know while the order belongs to nobody yet.
    --
    -- Here and not at the callers: every way an order comes into being goes
    -- through this function - showroom, diagnosis, estimate, counter.
    -- 'Alerts.newOrder' (server/workshop/api.lua) decides in one place who
    -- is pinged and who is not, instead of four callers drifting apart.
    Alerts.newOrder(order, source)

    -- From now on the vehicle belongs to the workshop, even while it is
    -- outside.
    --
    -- So that after an unexpected server restart it does not reappear in
    -- the customer's garage while the workshop is still working on it - it
    -- then lands in the workshop garage, which only the workshop can access.
    --
    -- ONLY the garage assignment is rewritten, not the parked state; why
    -- that is the whole point is explained at 'Custody.claim'. And what
    -- fails there does NOT let the order fail: a vehicle without a row in
    -- the vehicle table has no garage, the order is valid anyway.
    Custody.claim(order)

    return order
end

local creating = {}

--- Creates an order. One at a time per vehicle: taking the deposit and writing the row both wait on other resources,
--- and a second click in between would pay twice.
function Lifecycle.create(source, request)
    local key = Const.Plate(request.plate) or tostring(request.plate)
    if creating[key] then return nil, fail('order.busy') end

    creating[key] = true
    local ok, order, reason = xpcall(create, debug.traceback, source, request)
    creating[key] = nil

    if not ok then error(order, 0) end
    return order, reason
end

function Lifecycle.accept(source, orderId)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return nil, fail('general.no_permission') end

    local order = Repository.get(orderId)
    if not order then return nil, fail('order.not_found') end
    if order.workshop ~= workshopId then return nil, fail('general.wrong_workshop') end

    if not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return nil, fail('general.not_on_duty')
    end

    -- Already mine: nothing to do, but no error either.
    --
    -- ACCEPTED -> ACCEPTED does not exist in shared/order.lua, and that is
    -- right - accepting twice is no state change. But it is no REFUSAL
    -- either if the order already belongs to whoever asks.
    --
    -- Needed for the continued tow order: it is created already accepted
    -- and booked on the estimate writer, and 'Estimate.answer' then calls
    -- the same acceptance as for any other order. Without these lines
    -- exactly the way all this is built for would fail. Also catches the
    -- second click on "accept".
    if order.state == Const.OrderState.ACCEPTED
        and order.mechanic == xPlayer.identifier
    then
        return order
    end

    if not Order.canTransition(order.state, Const.OrderState.ACCEPTED) then
        return nil, fail('order.taken')
    end

    Repository.update(order, {
        state    = Const.OrderState.ACCEPTED,
        mechanic = xPlayer.identifier,
    })
    Lifecycle.tellCustomer(source, order, 'order.accepted_customer')

    return order
end

function Lifecycle.handOver(source, orderId, targetSource)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return nil, fail('general.no_permission') end

    local order = Repository.get(orderId)
    if not order then return nil, fail('order.not_found') end
    if order.mechanic ~= xPlayer.identifier then return nil, fail('order.not_yours') end

    local target = player(targetSource)
    if not target then return nil, fail('general.internal_error') end
    if not Permissions.isOnDuty(target.job, workshopId) then
        return nil, fail('general.not_on_duty')
    end

    -- Handover goes from hand to hand, not across the map. 'targetSource'
    -- comes from the client, and the colleague list only shows those nearby
    -- anyway (Colleagues.nearby) - it just was not checked again here.
    local from = GetPlayerPed(source)
    local to = GetPlayerPed(targetSource)

    if not from or from == 0 or not to or to == 0
        or #(GetEntityCoords(from) - GetEntityCoords(to)) > Config.HandoverDistance
    then
        return nil, fail('general.too_far_away')
    end

    Repository.update(order, { mechanic = target.identifier })
    return order, target.getName()
end

--- May this player move SOMEONE ELSE'S order of his workshop?
---
--- With 'order.mechanic == xPlayer.identifier' as the only hurdle for
--- 'release', 'complete' and the steps, that one line carried the workshop
--- boundary IMPLICITLY: whoever is assigned an order necessarily works at the
--- workshop the order belongs to.
---
--- With management's right to other people's orders that implicit guarantee
--- is gone. The workshop boundary is therefore checked EXPLICITLY here.
--- Without 'order.workshop ~= workshopId' a boss of one workshop could
--- tidy up the orders of another - for illegal workshops that would be not
--- just one permission too many but an information leak.
---
--- Why it is needed at all: if the assigned mechanic is no longer online,
--- nobody can move his order any more. Such orders would stay stuck and
--- lock their plates (all steps 'done', transition to 'done' never
--- triggered, because only the client triggers it).
local function mayActAsManagement(source, xPlayer, order, workshopId)
    if type(order) ~= 'table' then return false end
    if order.workshop ~= workshopId then return false end

    return Permissions.isBoss(xPlayer and xPlayer.job, workshopId)
end

function Lifecycle.release(source, orderId)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return nil, fail('general.no_permission') end

    local order = Repository.get(orderId)
    if not order then return nil, fail('order.not_found') end

    local asManagement = mayActAsManagement(source, xPlayer, order, workshopId)
    if order.mechanic ~= xPlayer.identifier and not asManagement then
        return nil, fail('order.not_yours')
    end

    if not Order.canTransition(order.state, Const.OrderState.OPEN) then
        return nil, fail('general.internal_error')
    end

    -- Reset a running step before the order is released.
    --
    -- Otherwise it stays 'active' for the next mechanic: he can neither
    -- start nor finish it, and the part for it is already booked out.
    -- 'Steps.reset' puts it back into storage - exactly the way a
    -- cancelled step takes.
    --
    -- Via 'pairs' and with 'tonumber': the order went through JSON once,
    -- its keys can be strings.
    --
    -- 'Steps.reset' checks for the assigned mechanic itself via
    -- 'accessibleStep'. If management releases someone else's order, the
    -- same exception must apply there - otherwise resetting fails with
    -- 'order.not_yours', the order is released anyway, and the next
    -- mechanic finds a step on 'active' with a booked-out part.
    for key, step in pairs(order.steps or {}) do
        if type(step) == 'table' and step.state == Const.StepState.ACTIVE then
            Steps.reset(source, orderId, tonumber(key) or key, nil, asManagement)
        end
    end

    Repository.update(order, {
        state    = Const.OrderState.OPEN,
        -- 'false', not nil: nil in a table constructor means the key does
        -- not exist. The released order would keep showing the old mechanic,
        -- who could keep working on it.
        mechanic = false,
    })

    return order
end

function Lifecycle.complete(source, orderId)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return nil, fail('general.no_permission') end

    local order = Repository.get(orderId)
    if not order then return nil, fail('order.not_found') end

    if order.mechanic ~= xPlayer.identifier
        and not mayActAsManagement(source, xPlayer, order, workshopId)
    then
        return nil, fail('order.not_yours')
    end

    -- Already reported finished or already billed: an answer of its own,
    -- not "something went wrong".
    --
    -- The most common way here is a second click on "finish": an order
    -- without an open amount (employee price, service without parts) is
    -- billed immediately on finishing, and the card at the vehicle still
    -- showed "in progress". The state goes along as the third value, so
    -- the client can bill a finished but unbilled order again
    -- (client/ui/nui.lua).
    if order.state == Const.OrderState.DONE or order.state == Const.OrderState.BILLED then
        return nil, fail('order.already_done'), order
    end

    if not Order.isFinished(order) then return nil, fail('general.internal_error') end

    -- An order whose steps were ALL SKIPPED was never started and is still
    -- 'accepted'. There is no direct way from there to 'done'
    -- (shared/order.lua) - it counts as in progress here, otherwise it
    -- could never be finished.
    local from = order.state == Const.OrderState.ACCEPTED
        and Const.OrderState.WORKING or order.state

    if not Order.canTransition(from, Const.OrderState.DONE) then
        return nil, fail('general.internal_error')
    end

    Repository.update(order, { state = Const.OrderState.DONE })
    Lifecycle.tellCustomer(source, order, 'order.completed_customer')

    Log.debug('Order #%d (%s) reported finished by %s', order.id, tostring(order.plate),
        xPlayer.getName())

    return order
end

--- Cancel. Whoever already got work does not cancel for free.
---
--- If the CUSTOMER could cancel an order in state WORKING without checking
--- whether something is already finished, he could wait for the expensive
--- step (the effect stays in the database) and cancel the order afterwards -
--- never billed. Custody bills extra for exactly this case
--- (server/workshop/custody.lua).
function Lifecycle.cancel(source, orderId)
    local order = Repository.get(orderId)
    if not order then return nil, fail('order.not_found') end

    local xPlayer = player(source)
    if not xPlayer then return nil, fail('general.internal_error') end

    local isCustomer = order.customer == xPlayer.identifier
    local isMechanic = order.mechanic == xPlayer.identifier

    -- DECLINE: an order nobody has accepted yet may be rejected by anyone
    -- of the workshop.
    --
    -- 'isMechanic' requires the order to belong to someone already, and an
    -- open order does not. Without this an order the workshop does not
    -- want to or cannot do would stay on the board forever - and its
    -- vehicle would be locked, because only one running order may belong
    -- to a plate.
    --
    -- Only in state 'open'. From 'accepted' on someone has committed, and
    -- then it is no longer declining but cancelling - which only the
    -- responsible mechanic may do.
    local isDecline = order.state == Const.OrderState.OPEN
        and Permissions.isOnDuty(xPlayer.job, order.workshop)

    -- MANAGEMENT: may cancel EVERY order of its workshop, in every state,
    -- also a colleague's.
    --
    -- That is the emergency exit for orders whose assigned mechanic is no
    -- longer online: 'isMechanic' matches nobody any more, 'isDecline'
    -- only applies in state 'open' - and the plates would stay locked,
    -- because only ONE running order may belong to a plate. Such orders
    -- typically have all steps 'done'; the transition to 'done' is only
    -- triggered by the client.
    --
    -- The workshop boundary is in 'Permissions.isBoss(.., ORDER.workshop)'
    -- and not in the player's job: 'isBoss' requires 'isWorkingFor' for
    -- exactly this workshop. A boss of one workshop cannot reach another
    -- workshop's order.
    local isManagement = Permissions.isBoss(xPlayer.job, order.workshop)

    if not isCustomer and not isMechanic and not isDecline and not isManagement
        and not Permissions.hasAdminAce(source)
    then
        return nil, fail('general.no_permission')
    end

    -- An order REPORTED FINISHED but not billed can be cancelled too - but
    -- only by the workshop.
    --
    -- 'done -> cancelled' is deliberately not in shared/order.lua: from
    -- 'done' the way normally leads through the invoice. If that fails
    -- (the billing resource does not answer, the customer has no account),
    -- the order would be stuck: billing did not work, cancelling did not
    -- work - and because only ONE running order may belong to a plate, the
    -- vehicle would be locked for every further order.
    --
    -- The customer may not do this: for him it would be the most
    -- convenient way to take finished work without an invoice. Money
    -- already billed stays out of it as well - then the order is 'billed'
    -- and not available here anyway.
    -- Management belongs here: a finished but unbilled order of an absent
    -- colleague is exactly the case this way exists for. The customer stays
    -- excluded.
    local closeUnbilled = order.state == Const.OrderState.DONE
        and (tonumber(order.billed_amount) or 0) <= 0
        and (isMechanic or isManagement or Permissions.hasAdminAce(source))

    if not closeUnbilled and not Order.canTransition(order.state, Const.OrderState.CANCELLED) then
        return nil, fail('general.internal_error')
    end

    -- A cancellation by management on someone else's order explicitly
    -- belongs in the log: it is the only way a colleague's work is ended
    -- by someone else.
    if isManagement and not isMechanic and not isCustomer then
        Log.info('Order #%d (%s) at %s cancelled by MANAGEMENT ' ..
            '(%s), state was %s, assigned was %s',
            order.id, tostring(order.plate), tostring(order.workshop),
            xPlayer.getName(), tostring(order.state), tostring(order.mechanic))
    end

    if closeUnbilled then
        Log.info('Order #%d (%s) at %s is closed WITHOUT AN INVOICE - ' ..
            'reported finished, not billed, cancelled by %s',
            order.id, tostring(order.plate), tostring(order.workshop),
            xPlayer.getName())
    end

    -- Finished work is on the vehicle and in the database. A customer may
    -- not throw it away by cancelling - the mechanic then finishes the order
    -- and bills what is done. Only the workshop itself (and an admin) may
    -- really drop an order that was worked on.
    if isCustomer and not isMechanic and not Permissions.hasAdminAce(source)
        and Order.hasCompletedWork(order)
    then
        return nil, fail('order.work_done')
    end

    -- A customer who backs out after the workshop took the order on leaves his deposit there
    -- ('deposit.forfeitOnReclaim'), as when he takes the car back from custody. Everybody else's cancellation, and
    -- his own while nobody had accepted yet, returns what no finished work stands against.
    local forfeited = isCustomer and not isMechanic and order.state ~= Const.OrderState.OPEN
        and Config.Pricing.deposit.forfeitOnReclaim == true

    -- CLOSE FIRST, then clean up.
    --
    -- The state change must not come at the very end, after returning the
    -- parts and after billing. Real time lies in between: 'Custody.bill'
    -- books money through te_bridge, which waits on other resources. In
    -- that window the order would still count as running - a mechanic
    -- could keep working on it while his parts were already back in
    -- storage, and a second cancellation would run through billing a
    -- second time unchecked.
    --
    -- From here the order is closed: 'accessibleStep'
    -- (server/order/steps.lua) refuses every step command with
    -- 'order.closed', and a second cancellation fails above at
    -- 'Order.canTransition'. The cleanup below does not need the state - it
    -- computes from the FINISHED steps ('Billing.outstanding'), which the
    -- change does not touch.
    Repository.update(order, { state = Const.OrderState.CANCELLED })

    -- And out to the clients immediately, even before billing: whoever is
    -- working on a step should not even start fitting the part. Why is
    -- explained at 'Lifecycle.tellClosed'.
    Lifecycle.tellClosed(order)
    Lifecycle.tellMechanic(order, source)

    -- Nobody had it yet, so nobody is told above: the workshop saw it on the board and would look for it.
    if isCustomer and not order.mechanic then
        Alerts.toWorkshop(order.workshop, source, 'inform', 'order.withdrawn', tostring(order.id), tostring(order.plate))
    end

    Steps.returnAllParts(order)

    -- If the vehicle is IN CUSTODY in the workshop garage, custody ends
    -- with the order.
    --
    -- Otherwise the order would be cancelled, 'custody' would stay 1, and
    -- the vehicle would stay in the workshop garage - which the customer
    -- cannot access. The only way out would be reclaiming it himself
    -- ('Custody.reclaim'), and for that he would first have to notice that
    -- his order was cancelled.
    --
    -- The same way as every other end of custody: 'Custody.finish' puts the
    -- vehicle into the return garage via 'Custody.returnVehicle' and bills
    -- the FINISHED work. Finished work is on the vehicle and in the
    -- database - a cancellation must not make it free, just like a reclaim
    -- by the customer.
    --
    -- The CUSTOMER pays, not whoever cancels. That is the difference to
    -- 'Custody.reclaim', where both are the same person: here the mechanic
    -- usually cancels, and nothing may come off his account. If the
    -- customer is offline or cannot pay, nothing is charged and nothing is
    -- credited.
    --
    -- BILLING HAPPENS IN BOTH CASES, in custody or not.
    --
    -- A delivered tow order has 'custody = 0' - the assignment only writes
    -- the garage, not the custody record. If the mechanic cancels it (the
    -- obvious way when the customer declines the estimate), the towing fee
    -- must still be billed; 'towingFeeOnDecline = true' promises that.
    --
    -- Both cases compute with 'Custody.bill', i.e. through
    -- 'Billing.outstanding' like every other invoice - no second way. In
    -- custody 'Custody.finish' does it (it also puts the vehicle into the
    -- return garage), otherwise it is billed directly.
    --
    -- Finished work is on the vehicle and in the database. It costs,
    -- however the order ends - exactly the rule 'Custody.reclaim' already
    -- applies and 'Order.hasCompletedWork' protects further up. If nothing
    -- is finished, the result is 0 and nothing happens.
    local payer = order.customer and TE.getPlayerByIdentifier(order.customer) or nil
    local payerSource = payer and payer.source or nil
    local wasInCustody = order.custody == 1
    local billed

    if order.custody == 1 then
        local _, amount = Custody.finish(order, 'Order cancelled', payerSource)
        billed = amount or 0
    else
        billed = Custody.bill(order, payerSource) or 0

        -- 'Custody.bill' logs nothing itself - in custody 'Custody.finish'
        -- does. That does not exist here, so the line is here: an invoice
        -- without a trace in the log is the next complaint nobody can
        -- follow.
        if billed > 0 then
            Log.info('Order #%d (%s) cancelled - %d$ billed for finished work',
                order.id, tostring(order.plate), billed)
        end
    end

    if forfeited and (tonumber(order.deposit) or 0) > 0 then
        Custody.tellCustomer(order, 'quote.deposit_kept', Money(order.deposit))
    end
    Billing.releaseDeposit(order, forfeited)

    -- The order is gone, and with it the reason why the vehicle was
    -- assigned to the workshop. After custody ended this finds nothing any
    -- more - 'Custody.finish' already moved the vehicle.
    Custody.unclaim(order)

    -- The vehicle is gone AND it costs: the customer must learn that, as a
    -- sentence and not as a silent deduction. Only somebody online was
    -- charged, so he is there to read it.
    --
    -- Two texts, because there are two situations: if the vehicle was in
    -- the workshop garage, the customer must know WHERE it is now. If it
    -- was outside, it is still where he left it - then a hint at the
    -- return garage would be wrong.
    if billed > 0 then
        if wasInCustody then
            Custody.tellCustomer(order, 'custody.cancelled_billed', order.plate,
                Money(billed), Billing.workshopLabel(order.workshop))
        else
            Custody.tellCustomer(order, 'order.cancelled_billed', order.plate,
                Money(billed))
        end
    end

    -- The customer learns about it. Otherwise he would only notice a
    -- declined order because nobody ever starts.
    if not isCustomer then
        local customer = order.customer and TE.getPlayerByIdentifier(order.customer)

        if customer then
            TriggerClientEvent('te_mechanic:notify', customer.source, 'warning',
                isDecline and 'order.declined_customer' or 'order.cancelled_customer',
                Billing.workshopLabel(order.workshop), order.plate)
        end
    end

    -- The amount goes INTO the webhook if one was incurred. Otherwise it
    -- says "cancelled" there and a number on the customer's statement, and
    -- nobody connects the two.
    local fields = {
        { name = 'Vehicle', value = order.plate, inline = true },
        { name = 'By', value = xPlayer.getName(), inline = true },
    }

    if billed > 0 then
        fields[#fields + 1] = { name = 'Billed', value = tostring(billed), inline = true }
    end

    Log.webhook(isDecline and 'Order declined' or 'Order cancelled',
        ('#%d at %s'):format(order.id, Billing.workshopLabel(order.workshop)), fields)

    return order
end

-- ── Left-over orders: REMIND, do not close automatically ────────────────
--
-- An order whose steps are ALL finished (or skipped) but which was never
-- closed locks its plate for every other workshop - exactly one running
-- order belongs to a vehicle ('Repository.openForPlate').
--
-- THE WORKSHOP MUST CLOSE IT ITSELF. The server does NOT touch the order
-- (no automatic finishing or billing), it only reminds.
--
-- Reminded are:
--   * the assigned mechanic ('order.mechanic', an identifier) - if he is
--     online and currently working for this workshop (active job);
--   * the management - the same check with which 'Lifecycle.cancel' allows
--     it to cancel other people's orders: 'Permissions.isBoss(.., ORDER.
--     workshop)', i.e. the boss grades plus on duty. So only the OWN
--     workshop learns of its order; for illegal workshops the message
--     reveals nothing to anyone outside.
--
-- When: once shortly after login (te_bridge:characterLoaded) and then for
-- all online players every 'intervalMinutes'. Per player and order at most
-- once per 'cooldownMinutes' (memory only).
--
-- NOT reminded for:
--   * orders with an open step - there is still work.
--   * orders in custody ('custody = 1') - own flow with a deadline
--     ('Custody.expire').
--   * pure tow orders (fees only) - they wait for the estimate
--     ('continuableTow').
--
-- Configurable via 'Config.OrderReminder' (afterHours, intervalMinutes,
-- cooldownMinutes); if the block is missing, the values below apply.
local function reminderSetting(key, default)
    local settings = Config.OrderReminder
    local value = type(settings) == 'table' and tonumber(settings[key]) or nil
    if not value or value <= 0 then return default end
    return value
end

local function reminderAfterHours()      return reminderSetting('afterHours', 2) end
local function reminderIntervalMinutes() return reminderSetting('intervalMinutes', 30) end
local function reminderCooldownMinutes() return reminderSetting('cooldownMinutes', 30) end

-- At most this many single messages to one player at once; the rest comes
-- as one summary line. Fifteen messages on top of each other nobody reads.
local REMINDER_MAX_SINGLE = 3

-- identifier -> { [orderId] = os.time() of the last reminder }
local remindedAt = {}

local function onlyFees(order)
    local steps = order.steps or {}
    if #steps == 0 then return false end

    for _, step in ipairs(steps) do
        if not Order.isFee(step) then return false end
    end

    return true
end

--- Is this order left over - finished, but not closed?
local function isLeftOver(order)
    return type(order) == 'table'
        and order.state ~= Const.OrderState.BILLED
        and order.state ~= Const.OrderState.CANCELLED
        and order.custody ~= 1
        and #(order.steps or {}) > 0
        and not onlyFees(order)
        and Order.isFinished(order)
end

--- The left-over orders, sorted by workshop.
---
--- The age comes from 'updated_at' of the DATABASE (Db.staleOrderIds), not
--- from memory - there the timestamp is not kept up to date on changes.
function Lifecycle.leftOverOrders()
    local ids = Db.staleOrderIds({
        Const.OrderState.OPEN,
        Const.OrderState.ACCEPTED,
        Const.OrderState.WORKING,
        Const.OrderState.DONE,
    }, math.floor(reminderAfterHours() * 60 + 0.5))

    local byWorkshop, count = {}, 0

    for _, id in ipairs(ids) do
        local order = Repository.get(id)

        if isLeftOver(order) and Config.Workshops[order.workshop] then
            byWorkshop[order.workshop] = byWorkshop[order.workshop] or {}
            table.insert(byWorkshop[order.workshop], order)
            count = count + 1
        end
    end

    return byWorkshop, count
end

--- Reminds a player of his left-over orders.
---
--- Returns the number of reminders sent.
local function remindPlayer(source, byWorkshop)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or not xPlayer.identifier then return 0 end

    -- Only the workshop he is currently working for: he can only finish
    -- there too ('Lifecycle.complete' requires 'isOnDuty').
    local workshopId = xPlayer.job and xPlayer.job.name
    local orders = workshopId and byWorkshop[workshopId]
    if not orders or #orders == 0 then return 0 end

    local isManagement = Permissions.isBoss(xPlayer.job, workshopId)
    local now = os.time()
    local cooldown = reminderCooldownMinutes() * 60
    local seen = remindedAt[xPlayer.identifier] or {}
    remindedAt[xPlayer.identifier] = seen

    local due = {}

    for _, order in ipairs(orders) do
        local isMechanic = order.mechanic ~= nil and order.mechanic == xPlayer.identifier

        if (isMechanic or isManagement)
            and (not seen[order.id] or now - seen[order.id] >= cooldown)
        then
            due[#due + 1] = { order = order, why = isMechanic and 'mechanic' or 'management' }
        end
    end

    for index, entry in ipairs(due) do
        local order = entry.order
        seen[order.id] = now

        if index <= REMINDER_MAX_SINGLE then
            TriggerClientEvent('te_mechanic:notify', source, 'warning',
                'order.reminder_unfinished', order.id, tostring(order.plate or '-'))
        end

        Log.debug('Reminder to %s (%s, %s): order #%d (%s) at %s finished, but not ' ..
            'closed (state %s)', tostring(xPlayer.getName and xPlayer.getName() or source),
            tostring(xPlayer.identifier), entry.why, order.id, tostring(order.plate),
            tostring(order.workshop), tostring(order.state))
    end

    if #due > REMINDER_MAX_SINGLE then
        TriggerClientEvent('te_mechanic:notify', source, 'warning',
            'order.reminder_more', #due - REMINDER_MAX_SINGLE)
    end

    return #due
end

--- Reminds all online players (or only 'onlySource').
---
--- Returns the number of left-over orders and of reminders sent.
function Lifecycle.remindLeftOver(onlySource)
    local byWorkshop, count = Lifecycle.leftOverOrders()
    if count == 0 then return 0, 0 end

    local sent = 0

    if onlySource then
        sent = remindPlayer(onlySource, byWorkshop)
    else
        for _, playerId in ipairs(TE.getPlayers()) do
            local ok, n = pcall(remindPlayer, tonumber(playerId) or playerId, byWorkshop)
            if ok then
                sent = sent + (n or 0)
            else
                Log.warn('Reminder to player %s failed: %s', tostring(playerId), tostring(n))
            end
        end
    end

    return count, sent
end

-- Clean up reminders for players who are gone. Otherwise the table grows
-- over days with every identifier that was ever reminded.
local function pruneReminders()
    local limit = os.time() - reminderCooldownMinutes() * 60

    for identifier, seen in pairs(remindedAt) do
        for orderId, at in pairs(seen) do
            if at < limit then seen[orderId] = nil end
        end
        if next(seen) == nil then remindedAt[identifier] = nil end
    end
end

local function serverReady()
    return Bootstrap and Bootstrap.isReady and Bootstrap.isReady()
end

-- On login: wait briefly until client and HUD are up - a message into the
-- loading screen nobody sees.
AddEventHandler('te_bridge:characterLoaded', function(playerId)
    local source = tonumber(playerId)
    if not source then return end

    SetTimeout(45000, function()
        if not serverReady() or not GetPlayerName(source) then return end

        local ok, count, sent = pcall(Lifecycle.remindLeftOver, source)
        if not ok then
            Log.warn('Reminder on login (player %d) failed: %s',
                source, tostring(count))
        elseif sent > 0 then
            Log.debug('Player %d reminded on login of %d left-over order(s) ' ..
                '(%d left over in total)', source, sent, count)
        end
    end)
end)

CreateThread(function()
    -- Only once memory is in place: otherwise 'Repository.get' falls back
    -- to the database for every order.
    if not Bootstrap.awaitReady() then return end

    Wait(60000)

    while true do
        local ok, count, sent = pcall(Lifecycle.remindLeftOver)

        if not ok then
            Log.error('Reminder of left-over orders failed: %s', tostring(count))
        else
            Log.debug('%d left-over order(s) (all steps done, unchanged for at ' ..
                'least %s h, not closed), %d reminder(s) sent',
                count, tostring(reminderAfterHours()), sent)
        end

        pruneReminders()
        Wait(math.floor(reminderIntervalMinutes() * 60 * 1000))
    end
end)
