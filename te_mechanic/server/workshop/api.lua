local function workshopOf(source)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then return nil end
    return workshopId, xPlayer
end

-- ── What the workshop is told ───────────────────────────────────────────
--
-- ONE way to tell everyone on duty something, instead of a hand-written loop
-- per case (all workshops x all players). Who is on duty is already known by
-- 'Colleagues.onDuty' - the same check the handover and the staff directory
-- use.
--
-- Sent through 'te_mechanic:notify', the same way as every other message of
-- the resource. No window of its own, no mechanism of its own.

Alerts = {}

-- When a workshop and plate last rang.
local told = {}

-- For this long the same vehicle does not ring again at the same workshop.
local QUIET_SECONDS = 60

--- Tells all employees of a workshop on duty something.
---
--- 'except' is the server ID of whoever triggered it: whoever started the
--- thing does not need to be told about it.
function Alerts.toWorkshop(workshopId, except, kind, key, ...)
    for _, colleague in ipairs(Colleagues.onDuty(workshopId, except)) do
        TriggerClientEvent('te_mechanic:notify', colleague.source, kind, key, ...)
    end
end

--- A new order nobody is taking care of yet.
---
--- ONLY what a customer submitted himself is reported - the order from the
--- showroom. If a MECHANIC creates the order (from the accepted estimate,
--- from the diagnosis, at the counter), it already belongs to him: he has it
--- in hand right now, and his colleagues should not be pinged for it. In
--- other words - work nobody has yet is reported.
---
--- The tow order does NOT go through here. It has its own way
--- ('te_mechanic:towRequest'), and that must stay separate: there the map
--- marker is created next to the message. Two messages for one thing would
--- be worse than one that does both.
function Alerts.newOrder(order, source)
    if type(order) ~= 'table' then return end
    if order.state ~= Const.OrderState.OPEN or order.mechanic then return end
    if not Config.Workshops[order.workshop] then return end

    -- If the creator is on duty at this workshop himself, it is his order.
    local xPlayer = TE.getPlayer(source)
    if xPlayer and Permissions.isOnDuty(xPlayer.job, order.workshop) then return end

    local now = os.time()

    -- Clean up while iterating: the table should not keep every plate
    -- that ever had an order over a server runtime.
    for key, at in pairs(told) do
        if (now - at) >= QUIET_SECONDS then told[key] = nil end
    end

    -- Not twice for the same vehicle.
    --
    -- A second OPEN order per plate cannot be created anyway
    -- (Repository.openForPlate rejects it, see Lifecycle.create) - but
    -- cancelling and immediately resubmitting is possible, and then it
    -- should not ring again. A minute is enough for that: it catches the
    -- slip without swallowing a real second visit.
    local key = ('%s|%s'):format(order.workshop, tostring(order.plate))
    if told[key] then return end

    told[key] = now

    -- A rush order announces itself louder: the customer paid for priority,
    -- so the workshop should not miss it among the ordinary messages.
    local rush = order.rush == true or order.rush == 1

    Alerts.toWorkshop(order.workshop, source, rush and 'warning' or 'inform',
        rush and 'order.new_rush' or 'order.new_open',
        tostring(order.id), tostring(order.plate))
end

-- The storage has NO callback of its own here.
--
-- The storage IS an ox_inventory stash, so it is shown through the
-- ox_inventory view. Choosing a storage area in the tablet closes the
-- tablet and opens the inventory - one interface for boxes instead of two.
--
-- Restocking does NOT go through te_mechanic either: the workshop buys its
-- parts from an ox_inventory shop maintained there - one place for prices
-- and stock instead of two that drift apart.
--
-- What remains is the storage itself: one ox_inventory stash per workshop
-- and storage area, plus the low-stock warning.

-- ── Money ───────────────────────────────────────────────────────────────
--
-- What a service costs depends on the value of the vehicle. That value
-- therefore does NOT come from the client: the price scales linearly with
-- it, and as long as the client sent it, the invoice amount would be its
-- claim. The NetId is passed, it is resolved in server/vehicle/valuation.lua.

--- Value and class for an order. First via the NetId the client sends; if
--- the car is gone, via the plate; otherwise the list price.
---
--- The NetId is checked against the order's plate (see
--- 'Valuation.resolveFor'): without the check the client could send the
--- NetId of any cheap vehicle and get its price.
local function valuationFor(order, netId, claimedClass)
    return Valuation.resolveFor(order.plate, netId, claimedClass)
end

--- The order of this mechanic, or the reason why not.
---
--- Logged on every refusal, WITH the values it failed on. 'not your order'
--- alone helps nobody - the question is always whose it is then and who is
--- asking.
--- Only set 'allowManagement' where it is really needed.
---
--- 'ownOrder' serves three callbacks: 'quote', 'sendQuote' and
--- 'billOrder'. The exception for the workshop management is only needed
--- for BILLING - because the client calls 'billOrder' by itself after
--- 'completeOrder' (client/ui/nui.lua), and finishing someone else's order
--- would otherwise end with 'order.not_yours' after the state is already
--- 'done'. Estimates stay with the assigned mechanic; management should
--- cancel, release and finish, not negotiate prices for other people's
--- orders.
local function ownOrder(source, orderId, allowManagement)
    local function no(reason, detail, ...)
        Log.debug('ownOrder(%s, %s) refused: %s%s', tostring(source), tostring(orderId),
            reason, detail and (' - ' .. detail:format(...)) or '')
        return nil, reason
    end

    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return no('general.no_permission', 'no workshop job') end
    if type(orderId) ~= 'number' then return no('general.internal_error', 'order number is not a number') end

    local order = Repository.get(orderId)
    if not order then return no('order.not_found') end

    if order.mechanic ~= xPlayer.identifier then
        -- The workshop boundary MUST be checked here: the check below is
        -- about the PLAYER's job, not the order's workshop - without
        -- 'order.workshop == workshopId' a boss could bill other
        -- workshops' orders.
        local asManagement = allowManagement
            and order.workshop == workshopId
            and Permissions.isBoss(xPlayer.job, workshopId)

        if not asManagement then
            return no('order.not_yours', 'belongs to %s, asked by %s',
                tostring(order.mechanic), tostring(xPlayer.identifier))
        end
    end

    if not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return no('general.not_on_duty', 'job %s grade %s',
            tostring(xPlayer.job and xPlayer.job.name), tostring(xPlayer.job and xPlayer.job.grade))
    end

    return order
end

--- Estimate: what the order would cost before any work is done.
TE.callback.registerCb('te_mechanic:quote', function(source, cb, orderId, netId, vehicleClass)
    local order, reason = ownOrder(source, orderId)
    if not order then return cb({ ok = false, reason = reason }) end

    local value, class = valuationFor(order, netId, vehicleClass)
    local deposit, total, modifiers = Billing.depositFor(order, value, class)

    cb({ ok = true, total = total, deposit = deposit, modifiers = modifiers })
end)

-- The quote each order last sent, by order id. Accepting takes exactly these
-- numbers, so the customer agrees to what the mechanic showed him and not to a
-- price recomputed from values his own client sends.
local offered = {}
local OFFER_SECONDS = 600

--- Sends the estimate to the customer.
---
--- The mechanic presses "send" in the tablet, the customer gets a dialog
--- with total, deposit and the surcharges/discounts and can accept or
--- decline.
---
--- Whoever is not around gets no dialog. That is not an error but the normal
--- case for an order the customer placed by phone - the mechanic should just
--- know.
TE.callback.registerCb('te_mechanic:sendQuote', function(source, cb, orderId, netId, vehicleClass)
    local order, reason = ownOrder(source, orderId)
    if not order then return cb({ ok = false, reason = reason }) end

    -- Before the work the quote asks for the deposit too; later (an order written
    -- up while the owner was away) it only asks for his consent, and only while
    -- he has not agreed to the total yet.
    local early = order.state == Const.OrderState.OPEN or order.state == Const.OrderState.ACCEPTED
    local late = order.state == Const.OrderState.WORKING or order.state == Const.OrderState.DONE

    if not early and not late then
        return cb({ ok = false, reason = 'quote.too_late' })
    end

    local customer = order.customer and TE.getPlayerByIdentifier(order.customer)
    if not customer then return cb({ ok = false, reason = 'quote.customer_away' }) end

    local value, class = valuationFor(order, netId, vehicleClass)
    local deposit, total, modifiers = Billing.depositFor(order, value, class)

    if (order.deposit or 0) > 0 or late then deposit = 0 end

    if (Repository.approved(order) or -1) >= total then
        return cb({ ok = false, reason = (order.deposit or 0) > 0 and 'quote.deposit_paid' or 'quote.already_agreed' })
    end

    offered[order.id] = { total = total, deposit = deposit, at = os.time() }

    -- What the customer sees is computed by the server. Only the order
    -- number is passed: 'acceptQuote' computes everything again on
    -- accept, so no price can come back from the dialog.
    TriggerClientEvent('te_mechanic:quoteOffer', customer.source, {
        orderId   = order.id,
        plate     = order.plate,
        workshop  = Billing.workshopLabel(order.workshop),
        total     = total,
        deposit   = deposit,
        modifiers = modifiers,
    })

    cb({ ok = true, total = total, deposit = deposit })
end)

--- The customer declines. Only a message to the mechanic: a declined
--- estimate changes nothing on the order - the customer can still have it
--- cancelled, and the mechanic can send a new one.
RegisterNetEvent('te_mechanic:quoteDeclined', function(orderId)
    if type(orderId) ~= 'number' then return end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return end

    local order = Repository.get(orderId)
    if not order or order.customer ~= xPlayer.identifier then return end

    local mechanic = order.mechanic and TE.getPlayerByIdentifier(order.mechanic)
    if not mechanic then return end

    TriggerClientEvent('te_mechanic:notify', mechanic.source, 'warning', 'quote.declined')
end)

--- The customer accepts the estimate and pays the deposit.
---
--- The state is checked, and a deposit already paid is not charged again: a
--- double click must not charge twice while only counting once.
TE.callback.registerCb('te_mechanic:acceptQuote', function(source, cb, orderId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order = Repository.get(orderId)
    if not order then return cb({ ok = false, reason = 'order.not_found' }) end

    -- Only the customer may accept. His acceptance is the consent billing needs:
    -- 'approved' is the total computed here, not a number from the dialog.
    if order.customer ~= xPlayer.identifier then
        return cb({ ok = false, reason = 'order.not_yours' })
    end

    local result, busy = Repository.withLock(order.id, function()
        local early = order.state == Const.OrderState.OPEN or order.state == Const.OrderState.ACCEPTED
        local late = order.state == Const.OrderState.WORKING or order.state == Const.OrderState.DONE
        if not early and not late then return { ok = false, reason = 'general.internal_error' } end

        local offer = offered[order.id]
        if not offer or os.time() - offer.at > OFFER_SECONDS then
            return { ok = false, reason = 'estimate.expired' }
        end
        offered[order.id] = nil

        local deposit, total = offer.deposit, offer.total

        if (Repository.approved(order) or -1) >= total then
            return { ok = false, reason = 'quote.already_agreed' }
        end

        if not early or (order.deposit or 0) > 0 then deposit = 0 end

        if deposit > 0 and not Billing.takeDeposit(order, source, deposit) then
            return { ok = false, reason = 'quote.deposit_failed' }
        end

        Repository.approve(order, total)
        WorkshopKey.consent(order, source)
        -- The quote covers every step, so its total is the price of the order now;
        -- 'Billing.chargeable' reads from it that he agreed to all of it.
        Repository.update(order, { price = total })

        -- The mechanic is told: he sent the estimate and is waiting to be
        -- allowed to start (or to bill).
        local mechanic = order.mechanic and TE.getPlayerByIdentifier(order.mechanic)
        if mechanic then
            TriggerClientEvent('te_mechanic:notify', mechanic.source, 'success', 'quote.accepted')
        end

        return { ok = true, deposit = deposit }
    end)

    cb(result or { ok = false, reason = busy or 'general.internal_error' })
end)

--- Bills a finished order. ONE call, not two.
---
--- Everything that decides the amount and the charge itself lives on the server
--- (server/workshop/billing.lua); the client only triggers it and shows the result.
---
--- 'Safe.Call' around the billing: if it throws, 'cb' is still called.
--- Without that the client hangs in the await, and the tablet stays on
--- 'busy' - for the player "nothing works any more".
TE.callback.registerCb('te_mechanic:billOrder', function(source, cb, orderId, netId, vehicleClass)
    local order, reason = ownOrder(source, orderId, true)
    if not order then return cb({ ok = false, reason = reason }) end

    local value, class = valuationFor(order, netId, vehicleClass)

    -- One bill per order: a second click while the first still waits on the bank
    -- is refused, and 'Billing.charge' refuses an order that is already BILLED.
    local result, busy = Repository.withLock(order.id, Billing.charge, order, value, class)

    cb(result or { ok = false, reason = busy or 'general.internal_error' })
end)

-- Custody starts from the garage itself: parking in the workshop garage
-- fires 'te_mechanic:custodyParked' below. There is no separate
-- start/end event and therefore no rollback: if nothing was parked, the
-- message never comes.

--- A vehicle was parked in the workshop garage.
---
--- Reported by the hook te_garage fires on parking. If there is an order of
--- this workshop for the plate, it counts as in custody from now on.
---
--- Deliberately WITHOUT the check 'the order is yours': whoever may open the
--- garage works for the workshop - te_garage decided that through
--- HasGarageAccess before anything was parked. A colleague who puts the car
--- away for another is the normal case and no abuse.
---
--- No order is NOT an error: a workshop may also just park a vehicle. Then
--- nothing happens here.
TE.callback.registerCb('te_mechanic:custodyParked', function(source, cb, workshopId, plate)
    if type(workshopId) ~= 'string' or type(plate) ~= 'string' then
        return cb({ ok = false })
    end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false }) end

    if not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    -- Without a plate do not even search: further down the value ends up
    -- as a parameter in a query, and a hole in the parameter list is
    -- harder to read than a clear refusal.
    local trimmed = Const.Plate(plate)
    if not trimmed then return cb({ ok = false, reason = 'general.internal_error' }) end

    -- Custody means the car stands parked in THIS workshop's garage. The vehicle
    -- table says so (te_garage writes it when parking); the client's word does not.
    -- The client reports while te_garage is still storing, so the row may lag a moment.
    local wanted = Const.CustodyGarageId(workshopId)
    local garage, stored
    for _ = 1, 12 do
        garage, stored = Db.garageOf(trimmed)
        if garage == wanted and stored then break end
        Wait(250)
    end
    if garage ~= wanted or not stored then
        -- No message and no warning: the hook fires before te_garage decides, so this
        -- is also what a refused parking looks like, and te_garage told the player why.
        Log.debug('Custody report from %s ignored: %s is not parked in the garage of %s',
            tostring(source), trimmed, workshopId)
        return cb({ ok = false })
    end

    -- Parked: from here on custody decides about the workshop's key.
    WorkshopKey.endGrace(trimmed)

    local order = Repository.activeForPlate(trimmed)

    -- The most common case is NOT the running order: the mechanic
    -- finishes, bills and only then puts the car away for pickup. See
    -- Repository.deliverableForPlate.
    if not order or order.workshop ~= workshopId then
        order = Repository.deliverableForPlate(trimmed, workshopId)
    end

    if not order or order.workshop ~= workshopId then return cb({ ok = false }) end
    if order.custody == 1 then
        -- Back from the lift: billed in the meantime means ready from now on.
        if order.pickup == 1 then Custody.tellReady(order) end
        return cb({ ok = false })
    end

    local started, reason = Custody.start(source, order.id, nil, true)
    cb(started and { ok = true } or { ok = false, reason = reason })
end)

--- Ends custody without the customer collecting the vehicle.
---
--- Needed when parking fails after the record already exists: a custody
--- without a vehicle in custody locks the plate for the next order.
---
--- Billing happens COMPLETELY NORMALLY through 'Custody.finish'. A way that
--- skips billing would be a way to not pay for finished work: start
--- custody, cancel, take the car. Right after parking nothing is finished
--- anyway, the amount is then 0.
TE.callback.registerCb('te_mechanic:reclaimVehicle', function(source, cb, orderId)
    if type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, billed = Repository.withLock(orderId, Custody.reclaim, source, orderId)
    cb(order and { ok = true, billed = billed } or { ok = false, reason = billed })
end)

--- What the custody window needs beyond the order list.
---
--- The plates do NOT come from the client: it could otherwise ask for any
--- other vehicles and get their names back. The server knows itself what
--- belongs to this customer at this workshop.
TE.callback.registerCb('te_mechanic:custodyDesk', function(source, cb, workshopId)
    if type(workshopId) ~= 'string' then return cb({ ok = false }) end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false }) end

    -- Guarded, because the window WAITS for this answer: if the call
    -- breaks off here, none comes - and the customer stands in front of a
    -- menu that no longer opens. Better without labels than not at all.
    local ok, result = pcall(function()
        local parked = Custody.parkedWithoutOrder(xPlayer.identifier, workshopId)
        local plates, due = {}, {}

        for _, plate in ipairs(parked) do plates[#plates + 1] = plate end

        for _, order in ipairs(Repository.custodyOf(xPlayer.identifier, workshopId)) do
            -- Through the temporary variable: an unusable plate should not
            -- silently end up as a gap in the list - it would only append
            -- nothing there, and the next change to this loop would walk into
            -- the trap.
            local key = Const.Plate(order.plate)
            if key then plates[#plates + 1] = key end

            -- As text: order ids as numbers would turn into a list full of holes.
            local amount, unagreed = Custody.due(order)
            due[tostring(order.id)] = { amount = amount, unagreed = unagreed }
        end

        return { parked = parked, names = Db.vehicleNames(plates), due = due }
    end)

    if not ok then
        Log.warn('Custody window for %s at %s: %s', tostring(xPlayer.identifier),
            workshopId, tostring(result))
        return cb({ ok = true, parked = {}, names = {} })
    end

    cb({ ok = true, parked = result.parked, names = result.names, due = result.due })
end)

TE.callback.registerCb('te_mechanic:reclaimParked', function(source, cb, workshopId, plate)
    if type(workshopId) ~= 'string' or type(plate) ~= 'string' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Custody.reclaimParked(source, workshopId, plate)
    cb({ ok = ok, reason = reason })
end)

-- ── Agreed discounts ────────────────────────────────────────────────────
--
-- Every contract looks different: a faction negotiates different rates for
-- its FLEET than for its members' private cars, and a single customer can
-- have his own. Hence one row per agreement instead of one number in the
-- config.

local VALID_KIND  = { job = true, player = true }
local VALID_SCOPE = { all = true, fleet = true, private = true }

TE.callback.registerCb('te_mechanic:discounts', function(source, cb)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return cb({ ok = false, reason = 'general.no_permission' }) end

    if not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.not_on_duty' })
    end

    cb({
        ok = true,
        discounts = Discounts.describe(Db.discounts(workshopId)),
        -- The limits come along, so the tablet only offers what the server
        -- also accepts.
        max = Config.Pricing.discount.agreedMax or 50,
    })
end)

Discounts = {}

--- The jobs of the server by name (te_bridge getJobs).
function JobsByName()
    local byName = {}
    for _, job in ipairs(exports.te_bridge:getJobs() or {}) do byName[job.name] = job end
    return byName
end

--- The contracts as someone may read them.
---
--- For a player contract the column 'target' holds his IDENTIFIER. That is
--- none of the workshop's business and must not land on any screen - it is
--- replaced by the name, and the field itself drops out of the answer. For a
--- faction it holds the internal job name; nobody likes reading that either,
--- so its label comes along.
function Discounts.describe(rows)
    local jobs = JobsByName()
    local described = {}

    for index, row in ipairs(rows or {}) do
        local copy = {}
        for key, value in pairs(row) do copy[key] = value end

        if row.kind == 'player' then
            copy.label = Db.playerName(row.target) or row.note or '?'
        else
            local job = jobs[row.target]
            copy.label = job and job.label or row.target
        end

        copy.target = nil
        described[index] = copy
    end

    return described
end

--- The jobs of the server with their labels.
---
--- Needed for the discount management: the internal name ('ambulance')
--- appears nowhere in the game, the mechanic only knows its label. The list
--- therefore comes from the framework and not from a text field.
TE.callback.registerCb('te_mechanic:jobList', function(source, cb)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return cb({ ok = false, reason = 'general.no_permission' }) end

    if not Permissions.canManage(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local jobs = {}

    for name, job in pairs(JobsByName()) do
        jobs[#jobs + 1] = { name = name, label = job.label or name }
    end

    table.sort(jobs, function(a, b) return a.label < b.label end)

    cb({ ok = true, jobs = jobs })
end)

TE.callback.registerCb('te_mechanic:setAgreedDiscount', function(source, cb, entry)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return cb({ ok = false, reason = 'general.no_permission' }) end

    if not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.not_on_duty' })
    end

    -- Not every mechanic closes contracts. The same grade as for the
    -- business account.
    if not Permissions.canManage(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    if type(entry) ~= 'table' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    -- For a player the mechanic picks a PERSON, not an identifier: he
    -- does not know it, and it should not go through the client. The
    -- server resolves the server id itself - and writes the name as a
    -- note, so the list does not just show a string.
    if entry.kind == 'player' and entry.targetSource then
        local other = TE.getPlayer(tonumber(entry.targetSource) or 0)
        if not other then return cb({ ok = false, reason = 'estimate.no_receiver' }) end

        entry.target = other.identifier

        if type(entry.note) ~= 'string' or entry.note == '' then
            entry.note = other.getName()
        end
    end

    if not VALID_KIND[entry.kind]
        or not VALID_SCOPE[entry.scope]
        or type(entry.target) ~= 'string' or entry.target == '' or #entry.target > 64
    then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local max = Config.Pricing.discount.agreedMax or 50
    local percent = math.floor(tonumber(entry.percent) or 0)
    if percent ~= percent then percent = -1 end

    -- 0 is allowed and means "entered, but without discount" - the
    -- contract stays visible even if nothing is granted right now.
    if percent < 0 or percent > max then
        return cb({ ok = false, reason = 'discount.out_of_range', extra = { 0, max } })
    end

    local note = type(entry.note) == 'string' and entry.note:sub(1, 64) or nil

    Db.setDiscount(workshopId, entry.kind, entry.target, entry.scope, percent, note,
        xPlayer.identifier)

    Log.info('%s enters discount: %s %s (%s) = %d%% at %s', xPlayer.identifier,
        entry.kind, entry.target, entry.scope, percent, workshopId)

    cb({ ok = true, discounts = Discounts.describe(Db.discounts(workshopId)) })
end)

TE.callback.registerCb('te_mechanic:removeAgreedDiscount', function(source, cb, id)
    local workshopId, xPlayer = workshopOf(source)
    if not workshopId then return cb({ ok = false, reason = 'general.no_permission' }) end

    if not Permissions.canManage(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    if type(id) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    Db.removeDiscount(workshopId, id)

    Log.info('%s removes discount #%d at %s', xPlayer.identifier, id, workshopId)

    cb({ ok = true, discounts = Discounts.describe(Db.discounts(workshopId)) })
end)

--- The workshop grants a discount on this order.
---
--- Everyone on duty may do this, not only the assigned mechanic: whoever is
--- at the counter talks about the price.
---
--- Only as long as it is not billed - after that the number changes nothing
--- on the invoice that is already out, and would be a display that lies.
TE.callback.registerCb('te_mechanic:setDiscount', function(source, cb, orderId, percent)
    if type(orderId) ~= 'number' or type(percent) ~= 'number' or percent ~= percent then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    local order = Repository.get(orderId)
    if not order then return cb({ ok = false, reason = 'order.not_found' }) end

    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    -- The price of an order is negotiated by whoever has it, or by management.
    if order.mechanic ~= xPlayer.identifier and not Permissions.canManage(xPlayer.job, order.workshop) then
        return cb({ ok = false, reason = 'order.not_yours' })
    end

    if order.state == Const.OrderState.BILLED
        or order.state == Const.OrderState.CANCELLED
    then
        return cb({ ok = false, reason = 'discount.too_late' })
    end

    local limits = Config.Pricing.discount
    percent = math.floor(percent)

    -- 0 means "none", everything else must fit the range. The limits
    -- apply HERE and not in the UI: a select field is no protection, the
    -- call comes from the client.
    if percent ~= 0 and (percent < (limits.manualMin or 1)
        or percent > (limits.manualMax or 0))
    then
        return cb({ ok = false, reason = 'discount.out_of_range',
                    extra = { limits.manualMin or 1, limits.manualMax or 0 } })
    end

    Repository.update(order, { discount = percent })

    cb({ ok = true, order = Repository.describe(order), percent = percent })
end)

-- ── Pickup and handover ─────────────────────────────────────────────────
--
-- The mechanic decides how a finished order ends: the car stays in the
-- workshop garage for pickup, or it goes straight back. See
-- server/workshop/custody.lua.

TE.callback.registerCb('te_mechanic:releasePickup', function(source, cb, orderId, cancel)
    if type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, reason
    if cancel == true then
        order, reason = Custody.unrelease(source, orderId)
    else
        order, reason = Custody.release(source, orderId)
    end

    if not order then return cb({ ok = false, reason = reason }) end

    -- The described order back, so the card in the tablet switches
    -- immediately. Without it the list reloads, and the expanded card
    -- collapses.
    cb({ ok = true, order = Repository.describe(order) })
end)

TE.callback.registerCb('te_mechanic:handOverVehicle', function(source, cb, orderId)
    if type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local order, parked, where = Custody.handOver(source, orderId)
    if not order then return cb({ ok = false, reason = parked }) end

    cb({
        ok     = true,
        order  = Repository.describe(order),
        parked = parked,
        garage = where and (Garage.labelOf(where) or where) or nil,
    })
end)

--- The customer collected his released vehicle from the workshop garage.
---
--- Reported by the hook on 'te_garage:vehicleSpawned'. Everything is checked
--- again here: the message comes from a client, and a client making it up
--- would otherwise end any custody it can name.
TE.callback.registerCb('te_mechanic:vehicleCollected', function(source, cb, workshopId, plate)
    if type(workshopId) ~= 'string' or type(plate) ~= 'string' then
        return cb({ ok = false })
    end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false }) end

    local order = Repository.activeForPlate(Const.Plate(plate))
    if not order or order.workshop ~= workshopId then return cb({ ok = false }) end
    if order.custody ~= 1 then return cb({ ok = false }) end

    -- Either the customer collects his released vehicle, or the workshop
    -- takes it out to work on it. Only the first case ends custody - in
    -- the second it stays, the car is still in the workshop.
    if order.customer ~= xPlayer.identifier then return cb({ ok = false }) end
    if order.pickup ~= 1 then return cb({ ok = false }) end

    Custody.collected(order)
    cb({ ok = true })
end)

TE.callback.registerCb('te_mechanic:saveProps', function(source, cb, plate, props)
    if type(plate) ~= 'string' or type(props) ~= 'table' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Persistence.save(source, plate, props)
    cb({ ok = ok, reason = reason })
end)

--- The workshops for other resources (the workshop app of te_tablet): job name -> { label, duty = grade from which an
--- employee works there, coords = { x, y, z } of the counter }. An illegal workshop only says { private = true, duty }:
--- its name and place are not public.
exports('GetWorkshops', function()
    local list = {}

    for id, workshop in pairs(Config.Workshops) do
        local entry = { duty = tonumber(workshop.duty) or 0 }
        local at = workshop.counter

        if workshop.kind == Const.WorkshopKind.ILLEGAL then
            entry.private = true
        else
            entry.label = workshop.label
            entry.coords = at and { x = at.x, y = at.y, z = at.z } or nil
        end
        list[id] = entry
    end
    return list
end)
