Billing = {}

-- How long to wait for an answer (milliseconds).
local FOREIGN_TIMEOUT = 10000

--- A server callback WITH a time limit. The billing goes through money exports of other resources
--- (te_bridge, the framework, a banking script); if one of them hangs, the NUI callback 'completeOrder'
--- would never answer and the tablet would stay frozen.
---
--- @return boolean arrived
--- @return any     answer
local function awaitForeign(name, ...)
    local answered, answer = false, nil

    TE.callback.trigger(name, function(result)
        answer = result
        answered = true
    end, ...)

    local deadline = GetGameTimer() + FOREIGN_TIMEOUT

    while not answered and GetGameTimer() < deadline do
        Wait(50)
    end

    if not answered then
        Log.error('%s did not answer within %d ms - is the call stuck in another resource?',
            tostring(name), FOREIGN_TIMEOUT)
        return false, nil
    end

    return true, answer
end

--- Have a finished order billed.
---
--- One call: the server works out the amount, charges it and reports back.
---
--- The invoice runs on the server. The client contributes nothing to it: it
--- triggers it and tells the mechanic how it went.
---
--- What is passed is the vehicle's NetId, NOT its value: the price scales
--- linearly with the value, so a value from the client would make the invoice
--- amount a client input. What the car is worth is decided by
--- server/vehicle/valuation.lua.
function Billing.send(orderId, netId, vehicleClass)
    -- Time limit: the call leads into the bank (fetch accounts, charge) on the
    -- server, which can get stuck.
    local reached, result = awaitForeign('te_mechanic:billOrder',
        orderId, netId, vehicleClass)

    if not reached then
        Notify.error('billing.invoice_unreachable')
        return false
    end

    if not result or not result.ok then
        -- The reason comes from the server because only it knows it: the bank
        -- does not say through the export WHY it refused (it simply returns
        -- 'false'). What was to be collected is in the server log.
        Notify.error(result and result.reason or 'billing.invoice_failed')
        return false
    end

    if result.settled then
        Notify.info('billing.nothing_to_bill')
        return true, 'paid'
    end

    -- The server charged the customer directly; there is no invoice left open.
    Notify.success('billing.invoice_sent', Money(result.amount))
    return true, 'paid'
end

--- The NetId and class of the vehicle for a plate, or nothing.
---
--- A service's price can depend on the vehicle's value, which the server
--- resolves via the NetId. If the car is gone, the server looks it up by
--- plate, and if that fails too the list price applies: driving off before
--- billing earns no discount.
local function vehicleHandle(plate)
    local vehicle = Work.vehicleForPlate(plate)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil, nil end

    return NetworkGetNetworkIdFromEntity(vehicle), GetVehicleClass(vehicle)
end

--- Bills a finished order. The price of a service can depend on what the car is
--- worth, so the invoice is raised where the car can still be looked at - if it
--- has already been driven off, the same fallback the diagnosis uses applies,
--- and services with a fixed price are unaffected either way.
function Billing.forOrder(order)
    if type(order) ~= 'table' or type(order.id) ~= 'number' then return false end

    local netId, class = vehicleHandle(order.plate)
    return Billing.send(order.id, netId, class)
end

-- ── Estimate ────────────────────────────────────────────────────────────
--
-- The mechanic sends the customer what the order will cost. If the customer
-- accepts, the deposit becomes due, and it counts against the invoice later.
--
-- All calculation happens on the server. This client triggers it and shows
-- the result - it carries no amount, in either direction.

--- The mechanic sends the estimate.
function Billing.sendQuote(orderId, plate)
    if type(orderId) ~= 'number' then return { ok = false, reason = 'general.internal_error' } end

    local netId, class = vehicleHandle(plate)

    -- With a time limit as for billing: the server asks other resources and
    -- the database on the way. If one of them hangs, the mechanic hangs too -
    -- and the order card stays blocked.
    local answered, response = awaitForeign('te_mechanic:sendQuote', orderId, netId, class)

    if not answered then
        Notify.error('billing.invoice_unreachable')
        return { ok = false, reason = 'billing.invoice_unreachable' }
    end

    if not response or not response.ok then
        Notify.error(response and response.reason or 'general.internal_error')
        return response or { ok = false, reason = 'general.internal_error' }
    end

    Notify.success('quote.sent', Money(response.total))
    return response
end

--- At the customer: the estimate as a dialog.
---
--- Only the order number goes back. The server recalculates the amount on
--- accepting - if it came from this dialog, the deposit would be a client
--- input.
RegisterNetEvent('te_mechanic:quoteOffer', function(offer)
    if type(offer) ~= 'table' or type(offer.orderId) ~= 'number' then return end

    local lines = {
        L('quote.offer_intro', offer.workshop or '?', offer.plate or '?'),
        '',
        L('quote.offer_total', Money(offer.total)),
    }

    if (offer.deposit or 0) > 0 then
        lines[#lines + 1] = L('quote.offer_deposit', Money(offer.deposit))
    end

    -- Surcharges and discounts are listed, otherwise the total looks
    -- arbitrary: a rush order costs more and a regular customer less, and the
    -- number should be explainable by both.
    local modifiers = offer.modifiers or {}

    if modifiers.rush then
        lines[#lines + 1] = L('quote.offer_rush')
    end
    -- 'discountKind' instead of 'discount': since the granted discount the
    -- latter is the percentage, and 'quote.offer_discount_5' does not exist.
    if modifiers.discountKind then
        lines[#lines + 1] = L('quote.offer_discount_' .. modifiers.discountKind,
            modifiers.discount)
    end
    -- The discount from the estimate is listed separately: it comes ON TOP of
    -- the discount above (Billing.applyModifiers on the server).
    if (modifiers.estimateDiscount or 0) > 0 then
        lines[#lines + 1] = L('quote.offer_estimate_discount', modifiers.estimateDiscount)
    end

    -- The first line is the introduction, the rest is listed below it.
    -- 'lines[2]' is the blank line that gave the two their spacing in the old
    -- dialog - the layout does that now (.mech-dialog__lines).
    local answer = Dialog.ask({
        kind    = 'confirm',
        title   = L('quote.title'),
        text    = lines[1],
        lines   = { table.unpack(lines, 3) },
        confirm = L('quote.accept'),
        cancel  = L('quote.decline'),
    })

    if not answer.confirmed then
        return TriggerServerEvent('te_mechanic:quoteDeclined', offer.orderId)
    end

    local netId, class = vehicleHandle(offer.plate)

    -- With a time limit here too: accepting collects the deposit and so leads
    -- into the bank via 'Billing.takeDeposit'. Without a limit the CUSTOMER
    -- is stuck in the dialog, and that is the case they can make the least
    -- sense of.
    local answered, result = awaitForeign('te_mechanic:acceptQuote', offer.orderId, netId, class)

    if not answered then
        return Notify.error('billing.invoice_unreachable')
    end

    if not result or not result.ok then
        return Notify.error(result and result.reason or 'general.internal_error')
    end

    if (result.deposit or 0) > 0 then
        Notify.success('quote.deposit_taken', Money(result.deposit))
    else
        Notify.success('quote.accepted_free')
    end
end)
