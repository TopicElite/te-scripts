Billing = {}

--- The name of the workshop. Public, because the estimate in
--- server/workshop/api.lua needs the same name - and a second local
--- 'workshopLabel' there would be the same function twice.
function Billing.workshopLabel(workshopId)
    local workshop = Config.Workshops[workshopId]
    return workshop and workshop.label or workshopId
end

local workshopLabel = Billing.workshopLabel

local function typeLabel(orderType)
    local key = 'order_type.' .. tostring(orderType)
    return HasLocale(key) and L(key) or orderType
end

--- What the customer's and the business account's statements say about a booking of this order.
function Billing.reason(order, kind)
    return Banking.reason(kind or 'order', workshopLabel(order.workshop), order.id, typeLabel(order.type))
end

--- Does this vehicle belong to a COMPANY?
---
--- te_garage writes fleet vehicles with 'job:<name>' into the owner column -
--- the difference hangs on that and nothing else. If the garage does not
--- answer, the vehicle counts as private: that is the side on which a
--- mistake only costs money and gives no fleet away.
---
--- 'GetVehicleOwner' returns a TABLE ({ owner, job, isFleet, identifier }).
--- A plain string is still accepted as a fallback for older garage
--- versions.
---
--- @return string|nil job name of the fleet, nil for a private vehicle
function Billing.fleetJobOf(plate)
    if type(plate) ~= 'string' or plate == '' then return nil end

    local owner = Garage.vehicleOwner(plate)

    if type(owner) == 'table' then
        if type(owner.job) == 'string' and owner.job ~= '' then return owner.job end
        owner = owner.owner
    end

    if type(owner) ~= 'string' then return nil end

    return owner:match('^job:(.+)$')
end

--- The reduction from an estimate, capped to the allowed range
--- (Config.Estimate.maxDiscount).
---
--- A limit of its own, NOT 'manualMax': the reduction in the estimate is
--- something else than the discount the workshop later sets on the order,
--- and comes on top of it (Config.Estimate).
function Billing.cappedEstimateDiscount(percent)
    local limit = (Config.Estimate and Config.Estimate.maxDiscount) or 0
    local wanted = math.floor(tonumber(percent) or 0)

    if wanted <= 0 or limit <= 0 then return 0 end
    return math.min(wanted, limit)
end

--- The reduction from the estimate attached to this order.
---
--- It is stored on the steps (see Lifecycle.create), because the order has
--- no column for it. It is read capped like the granted discount: what is
--- in the database may have been put there by hand.
function Billing.estimateDiscount(order)
    local best = 0

    for _, step in pairs(order and order.steps or {}) do
        if type(step) == 'table' then
            best = math.max(best, math.floor(tonumber(step.estimateDiscount) or 0))
        end
    end

    return Billing.cappedEstimateDiscount(best)
end

--- The discount a workshop has agreed for this customer.
---
--- Order: employee, then the highest agreed rate, then regular customer.
--- Always only ONE - three discounts on top of each other would end up
--- giving the work away.
---
--- The employee discount is NOT a percentage but the purchase price of the
--- parts. A percentage sticks to the sale price and also applies to a
--- service without parts, although it cost the workshop nothing; the
--- purchase price is the amount at which the workshop breaks exactly even.
--- That is what "at cost" means.
---
--- @return string|number|nil 'employee' | 'regular' | percentage
--- @return string|nil        label for the customer
--- ALL jobs of a customer, not just the active one.
---
--- The server may run multijob (see shared/permissions.lua): a discount is a
--- matter of MEMBERSHIP, not of the uniform. Someone in the police does not
--- lose his faction discount because he is logged in as a mechanic right
--- now - and an employee gets his purchase price even if he holds a second
--- job.
---
--- Without a multijob answer only the active job remains. That is the old
--- answer and thus at most too strict, never too generous.
local function jobsOf(identifier)
    local names, seen = {}, {}

    local function add(name)
        if type(name) == 'string' and name ~= '' and not seen[name] then
            seen[name] = true
            names[#names + 1] = name
        end
    end

    add(Db.jobOf(identifier))

    -- Further jobs of a multijob script (te_bridge area `multijob`), nil without one.
    local extra = Safe.Export('te_bridge', 'getMultijobs', identifier)

    if type(extra) == 'table' then
        for _, job in ipairs(extra) do
            add(type(job) == 'table' and TE.multijobEntry(job) or job)
        end
    end

    return names
end

Billing.jobsOf = jobsOf

function Billing.discountFor(customer, workshopId, plate)
    if not customer or not workshopId then return nil end

    local discount = Config.Pricing.discount or {}
    local customerJobs = jobsOf(customer)

    if discount.employeeAtCost ~= false then
        for _, name in ipairs(customerJobs) do
            if name == workshopId then return 'employee' end
        end
    end

    local best, label = nil, nil

    -- The agreed rates. A company vehicle counts through the job of the
    -- VEHICLE, a private car through the jobs of the customer.
    local fleetJob = Billing.fleetJobOf(plate)

    for _, row in ipairs(Db.discountsFor(workshopId, customer, customerJobs, fleetJob) or {}) do
        local percent = math.min(math.floor(tonumber(row.percent) or 0), 100)
        local fits

        if row.kind == 'player' then
            -- A player discount applies to his own car. He does not have it
            -- on his employer's company car.
            fits = row.scope == 'all'
                or (row.scope == 'fleet' and fleetJob ~= nil)
                or (row.scope == 'private' and fleetJob == nil)
        elseif row.kind == 'job' then
            local memberOf = false
            for _, name in ipairs(customerJobs) do
                if name == row.target then memberOf = true break end
            end

            fits = (row.scope ~= 'private' and fleetJob == row.target)
                or (row.scope ~= 'fleet' and fleetJob == nil and memberOf)
        end

        if fits and percent > 0 and (best == nil or percent > best) then
            best, label = percent, row.note
        end
    end

    local from = discount.regularFrom or 0

    if (discount.regular or 0) > 0 and from > 0
        and (best == nil or discount.regular > best)
        and Db.billedOrderCount(customer, workshopId) >= from
    then
        return 'regular'
    end

    if best then return best, label end

    return nil
end

--- The discount the workshop granted itself, in percent.
---
--- Read with clean bounds and not only checked when set: the value is in the
--- database, and what is there may come from an old version or by hand. It
--- is clamped against 'manualMax' (100, a workshop may go as far as giving
--- the work away). A 150 in the column still does not give 150 %.
function Billing.grantedDiscount(order)
    local percent = math.floor(tonumber(order.discount) or 0)
    if percent <= 0 then return 0 end

    return math.min(percent, Config.Pricing.discount.manualMax or 0)
end

--- All surcharges and discounts attached to this order.
---
--- The discount is a NUMBER, not a key: there are three sources (regular
--- customer, employee, granted by the workshop), and only the first two are
--- in the config. 'kind' says which one won - the customer should read in
--- the estimate WHY he pays less.
---
--- At most one still applies: an employee is usually also a regular
--- customer and still negotiates, and three discounts on top of each other
--- would end up giving the work away.
function Billing.modifiersFor(order)
    local kind, note = Billing.discountFor(order.customer, order.workshop, order.plate)

    -- Employees pay the purchase price. That is not a reduction on the sale
    -- price but a different calculation - see 'atCost' in
    -- shared/pricing.lua.
    --
    -- If the workshop entered a discount on THIS order, it is passed along:
    -- if the sale price minus that discount is cheaper than the purchase
    -- price, it applies instead of the employee price (Billing.outstanding,
    -- Billing.depositFor). It stays at ONE discount, the larger one wins.
    -- Without this a 100 % voucher would be accepted and shown while the
    -- invoice still came at the full employee price.
    if kind == 'employee' then
        local granted = Billing.grantedDiscount(order)

        return {
            atCost = true,
            discountKind = 'employee',
            granted = granted > 0 and granted or nil,
            rush = order.rush == 1 or order.rush == true,
        }
    end

    local percent = Pricing.discountPercent(kind)
    local granted = Billing.grantedDiscount(order)

    if granted > percent then
        kind, percent, note = 'granted', granted, nil
    end

    -- The reduction from the estimate comes ON TOP, as when creating
    -- (Lifecycle.create) and as the customer saw it in the estimate. It is
    -- only here for display and for 'Billing.applyModifiers'.
    local estimate = Billing.estimateDiscount(order)

    return {
        rush = order.rush == 1 or order.rush == true,
        estimateDiscount = estimate > 0 and estimate or nil,
        discount = percent > 0 and percent or nil,
        -- A number is not a language key. An agreed rate comes back as a
        -- number, and for the customer that simply means "discount".
        discountKind = percent > 0 and (type(kind) == 'string' and kind or 'agreed') or nil,
        discountNote = percent > 0 and note or nil,
    }
end

--- All surcharges and discounts on an amount, including the reduction from
--- the estimate.
---
--- 'Pricing.applyModifiers' (shared/pricing.lua) only knows ONE discount.
--- The estimate reduction is added afterwards - in exactly the order in which
--- the estimate (server/workshop/estimate.lua) and the creation
--- (Lifecycle.create) computed it. With the employee price it is dropped, as
--- there.
function Billing.applyModifiers(price, modifiers)
    local total = Pricing.applyModifiers(price, modifiers)

    if not modifiers.atCost and (modifiers.estimateDiscount or 0) > 0 then
        total = Pricing.applyDiscount(total, modifiers.estimateDiscount)
    end


    return total
end

--- What a new order with these services costs this customer, the one rule for the catalog preview and for
--- Lifecycle.create: employees pay the purchase price (no surcharge, no discount), everybody else the sale price
--- with the rush surcharge and then their discount. 'fees' (a continued tow order) come before the modifiers.
---
--- @return number total, table { retail, parts, atCost, discountKind, discount, rush }
function Billing.quote(customer, workshopId, plate, services, vehicleValue, vehicleClass, rush, fees)
    local discount = customer and Billing.discountFor(customer, workshopId, plate) or nil
    local atCost = discount == 'employee'
    rush = rush == true and (Config.Pricing.surcharge.rush or 0) > 0

    local function priced(cost, kind)
        local base, parts = Pricing.orderTotal(services, vehicleValue, vehicleClass, workshopId, cost)
        return Pricing.applyModifiers(base + (fees or 0),
            { rush = rush, atCost = cost, discount = not cost and kind or nil }), parts
    end

    local total, parts = priced(atCost, discount)
    local percent = not atCost and Pricing.discountPercent(discount) or 0

    return total, {
        retail = (priced(false, nil)),
        -- What the parts cost the workshop, for 'Pricing.deposit'.
        parts = parts,
        atCost = atCost,
        discountKind = atCost and 'employee' or (percent > 0 and (type(discount) == 'string' and discount or 'agreed')) or nil,
        discount = percent > 0 and percent or nil,
        rush = rush,
        discountRaw = discount,
    }
end

--- The sale price with the entered discount, as a counter-offer to the
--- employee price. nil if there is none.
---
--- The rush surcharge belongs to it as for every other customer: whoever pays
--- the sale price instead of the purchase price pays it in full.
local function grantedInstead(modifiers)
    if not modifiers.atCost or not modifiers.granted then return nil end

    return {
        rush = modifiers.rush,
        discount = modifiers.granted,
        discountKind = 'granted',
    }
end

function Billing.outstanding(order, vehicleValue, vehicleClass)
    local modifiers = Billing.modifiersFor(order)
    local base = Pricing.completedValue(order, vehicleValue, vehicleClass, modifiers.atCost)
    local total = Billing.applyModifiers(base, modifiers)

    -- Employee with an entered discount: the larger discount wins.
    local instead = grantedInstead(modifiers)
    if instead then
        local retail = Pricing.completedValue(order, vehicleValue, vehicleClass, false)
        local other = Billing.applyModifiers(retail, instead)

        if other < total then total = other end
    end

    -- What was paid already counts in full: taken off before the discount it would only count for a part of it, and
    -- the bill would come out above the estimate.
    return math.max(0, total - (tonumber(order.billed_amount) or 0) - (tonumber(order.deposit) or 0))
end

--- What may be charged for the order: the outstanding amount, never more than
--- the customer agreed to ('approved'). nil and the reason when nothing may.
---
--- Work he did not agree to (a tow order continued with a repair) is refused, so the
--- mechanic sends the estimate for the rest instead of the bill quietly stopping at
--- the old amount. The agreed part is taken instead when he agreed to the whole
--- order ('order.price'; the value of a car that is not in the world can come out
--- higher than at the estimate), for a small excess ('WorkGuard.overAgreedShare'),
--- and with 'capped': when custody ends that is all that may be charged.
function Billing.chargeable(order, amount, capped)
    if amount <= 0 then return 0 end

    local approved = Repository.approved(order)
    if not approved then return nil, 'billing.needs_approval' end

    -- What was already collected (deposit, custody, an earlier part) counts against it.
    local left = approved - (tonumber(order.billed_amount) or 0) - (tonumber(order.deposit) or 0)
    local price = tonumber(order.price) or 0
    local agreedToAll = price > 0 and approved >= math.floor(price)
    if left <= 0 then
        -- The deposit already covered all he agreed to (purchase price, 100 percent): nothing is left to pay.
        if agreedToAll and (tonumber(order.deposit) or 0) > 0 then return 0 end
        return nil, 'billing.needs_approval'
    end

    if amount > left then
        Log.debug('order #%d (%s): %d$ outstanding, the customer agreed to %d$ (%d$ left)',
            order.id, tostring(order.plate), amount, approved, left)
        local share = tonumber(Config.WorkGuard and Config.WorkGuard.overAgreedShare) or 0
        if not capped and not agreedToAll and amount - left > approved * share then
            return nil, 'billing.needs_approval'
        end
        return left
    end

    return amount
end

--- Bills a finished order: work out the amount, charge the customer, close the order.
---
--- Only money really taken from the customer reaches the business account. If he
--- is not online, has not agreed or cannot pay, the order stays FINISHED and can
--- be billed again (or is settled when he collects the car from custody).
---
--- @return table { ok, settled|invoiced, amount, reason }
function Billing.charge(order, vehicleValue, vehicleClass)
    if order.state == Const.OrderState.BILLED then
        return { ok = false, reason = 'billing.already_billed' }
    end
    if order.state == Const.OrderState.CANCELLED then
        return { ok = false, reason = 'order.closed' }
    end

    local outstanding = Billing.outstanding(order, vehicleValue, vehicleClass)

    -- Nothing open: close the order anyway, or it blocks its own vehicle for the next order.
    if outstanding <= 0 then
        Billing.settle(order, 0)
        return { ok = true, settled = true }
    end

    local amount, refusal = Billing.chargeable(order, outstanding)
    if not amount then return { ok = false, amount = outstanding, reason = refusal } end
    if amount <= 0 then
        Billing.settle(order, 0)
        return { ok = true, settled = true }
    end

    if not Banking.isAvailable() then
        Log.warn('order #%d (%s): te_bridge is not running - not billed', order.id, tostring(order.plate))
        return { ok = false, amount = amount, reason = 'billing.bank_offline' }
    end

    local src = Banking.customerSource(order.customer)
    if not src then
        return { ok = false, amount = amount, reason = 'billing.customer_offline' }
    end

    local reason = Billing.reason(order)
    local charged, account = Banking.chargeCustomer(src, amount, reason)
    if not charged then
        Log.debug('order #%d (%s): neither bank nor cash of the customer covered %d$ - the order stays FINISHED',
            order.id, tostring(order.plate), amount)
        return { ok = false, amount = amount, reason = 'billing.invoice_declined' }
    end

    Banking.addToWorkshop(order.workshop, Pricing.workshopCut(amount), reason)
    Log.debug('order #%d (%s): %d$ charged to the customer from %s (%s)', order.id, tostring(order.plate), amount,
        tostring(account), reason)

    Billing.settle(order, amount)
    Custody.tellCustomer(order, 'billing.charged_customer', Money(amount), Billing.workshopLabel(order.workshop),
        order.id, order.plate)

    return { ok = true, invoiced = true, amount = amount }
end

function Billing.markPayment(workshop, orders)
    local ids = {}
    for _, order in ipairs(orders) do
        if order.state == Const.OrderState.BILLED and (tonumber(order.billed_amount) or 0) > 0 then
            ids[#ids + 1] = order.id
        end
    end

    local states = Banking.invoiceStates(workshop, ids)
    if not states then return orders end

    for _, order in ipairs(orders) do
        if order.state == Const.OrderState.BILLED then
            order.payment = states[order.id] or 'paid'
        end
    end
    return orders
end

function Billing.settle(order, amount)
    local keyUntil = WorkshopKey.graceEnd(order)

    Repository.update(order, {
        billed_amount = (order.billed_amount or 0) + amount,
        state         = Const.OrderState.BILLED,
        -- In the same step, or the key would be gone for a moment.
        key_until     = keyUntil and Db.stamp(keyUntil) or false,
    })

    -- A bill above zero already counted the whole deposit.
    Billing.releaseDeposit(order, amount > 0)

    -- Paid means: the vehicle belongs to the customer again.
    --
    -- It was assigned to the workshop garage while the order ran
    -- (Custody.claim). If the assignment stayed, it would be in a garage
    -- the customer cannot access after the next restart.
    --
    -- If it is IN CUSTODY for pickup in the workshop garage, nothing happens
    -- here: then it really is there, and custody clears it when he collects
    -- it ('Custody.finish').
    Custody.unclaim(order)

    -- Paid also means: ready for pickup.
    --
    -- If the vehicle is in the workshop garage, it is released here -
    -- without anyone having to press "hand over". That step is easily
    -- overlooked, leaving paid orders unreleased in custody.
    --
    -- The lock itself stays in effect: 'Custody.mayCollect' only opens the
    -- door once NO order of the customer at this workshop is running any
    -- more. Only the one just paid is released here.
    Custody.autoRelease(order)

    -- Open windows of colleagues, the mechanic and the customer show the billed state without reloading.
    Lifecycle.tellClosed(order)

    Log.info('Order #%d (%s) at %s billed: %d$ (total %d$)', order.id,
        tostring(order.plate), tostring(order.workshop), amount, order.billed_amount or amount)

    Log.webhook('Invoice', ('#%d at %s'):format(order.id, workshopLabel(order.workshop)), {
        { name = 'Vehicle', value = order.plate, inline = true },
        { name = 'Amount', value = tostring(amount), inline = true },
    })
end

--- The estimate for the whole order: deposit, total, modifiers. The total must be what 'Billing.outstanding' charges
--- once every step is done, or the customer agrees to an amount the bill then refuses.
function Billing.depositFor(order, vehicleValue, vehicleClass)
    local services, fees = {}, 0

    -- A step with several pieces (the windows) counts as often as it has
    -- pieces - otherwise the estimate would show one window instead of three.
    for _, step in ipairs(order.steps or {}) do
        if Order.isFee(step) then
            fees = fees + step.fixedPrice
        else
            for _ = 1, tonumber(step.units) or 1 do
                services[#services + 1] = step.service
            end
        end
    end

    -- As in 'Pricing.completedValue': without work the fee may be waived.
    if #services == 0 and Config.Pricing.towingFeeOnDecline == false then fees = 0 end

    local modifiers = Billing.modifiersFor(order)

    local total, parts = Pricing.orderTotal(services, vehicleValue, vehicleClass,
        order.workshop, modifiers.atCost)

    total = Billing.applyModifiers(total + fees, modifiers)

    -- As in 'Billing.outstanding': the larger discount wins. The surcharges
    -- and discounts come along so the estimate shows which one.
    local instead = grantedInstead(modifiers)
    if instead then
        local retail, retailParts = Pricing.orderTotal(services, vehicleValue,
            vehicleClass, order.workshop, false)
        local other = Billing.applyModifiers(retail + fees, instead)

        if other < total then
            total, parts, modifiers = other, retailParts, instead
        end
    end

    return Pricing.deposit(total, parts), total, modifiers
end

--- Takes a deposit from the bank account of the customer. The workshop gets it when the order ends
--- ('Billing.releaseDeposit'): until then a cancelled order can be refunded without asking the business account.
---
--- 'order' may not exist yet (Lifecycle.create pays before it creates); then the statement names the plate.
function Billing.payDeposit(order, source, amount)
    if amount <= 0 then return true end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return false end

    -- 'getAccount' can return nil when the player is just disappearing.
    -- Without the guard it throws IN THE MIDDLE of the callback, 'cb' is never
    -- called, and the client hangs in AwaitServerCallback without a timeout.
    local account = xPlayer.getAccount('bank')
    if not account or (account.money or 0) < amount then return false end

    local reason = order.id and Billing.reason(order, 'deposit')
        or Banking.reason('deposit_new', workshopLabel(order.workshop), tostring(order.plate))
    return Banking.takeFromBank(source, amount, reason) == true
end

function Billing.takeDeposit(order, source, amount)
    if amount <= 0 then return true end
    if not Billing.payDeposit(order, source, amount) then return false end

    Repository.update(order, { deposit = amount })
    return true
end

--- How much of the deposit the work of an ended order uses up.
local function usedDeposit(order, deposit)
    local open = false
    for _, step in ipairs(order.steps or {}) do
        if step.state ~= Const.StepState.DONE then open = true break end
    end
    -- Everything he agreed to is done. Not recalculated: the value of a parked car can come out lower.
    if not open then return deposit end

    local view = setmetatable({ deposit = 0 }, { __index = order })
    local value, class = Valuation.resolveByPlate(order.plate)
    return math.min(deposit, Billing.outstanding(view, value, class))
end

--- The order is over: the workshop gets its deposit, the customer what no work stands against. Call it once, after
--- the last billing. 'keepAll': the deposit is forfeited, or the bill already counted it in full.
---
--- @return number refund
function Billing.releaseDeposit(order, keepAll)
    local deposit = math.floor(tonumber(order.deposit) or 0)
    if deposit <= 0 then return 0 end

    local used = keepAll and deposit or usedDeposit(order, deposit)
    local refund = deposit - used

    if refund > 0 then Repository.update(order, { deposit = used }) end
    if used > 0 then
        Banking.addToWorkshop(order.workshop, Pricing.workshopCut(used), Billing.reason(order, 'deposit'))
    end
    if refund > 0 then
        -- Paid later (offline): 'Banking.flushRefunds' tells him then.
        if Banking.refundCustomer(order.customer, refund, Billing.reason(order, 'deposit_refund'), order.plate) then
            Custody.tellCustomer(order, 'quote.deposit_refunded', Money(refund), order.plate)
        end
    end

    return refund
end
