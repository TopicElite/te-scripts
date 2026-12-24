Custody = {}

local function now()
    return Db.stamp(os.time())
end

function Custody.isEnabled()
    return Config.Custody.enabled == true
end

--- Takes a vehicle into custody.
---
--- 'anyEmployee' loosens the ownership check on the order. Needed for the way
--- through the garage: whoever may open it works for the workshop - te_garage
--- decided that through HasGarageAccess before parking. A colleague who puts
--- the car away for another is the normal case.
---
--- The caller must then check himself that the order belongs to HIS
--- workshop - see 'te_mechanic:custodyParked'.
function Custody.start(source, orderId, homeGarage, anyEmployee)
    if not Custody.isEnabled() then return nil, 'general.internal_error' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local order = Repository.get(orderId)
    if not order then return nil, 'order.not_found' end

    if not anyEmployee and order.mechanic ~= xPlayer.identifier then
        return nil, 'order.not_yours'
    end

    if order.custody == 1 then return order end

    Repository.update(order, {
        custody       = 1,
        custody_since = now(),
        custody_home  = homeGarage,
    })

    -- Billed first, parked afterwards: ready for pickup right away, as when the order is
    -- billed while the car already stands here ('Billing.settle').
    if order.state == Const.OrderState.BILLED then Custody.autoRelease(order) end

    Log.debug('Order #%d (%s) in custody at %s', order.id, tostring(order.plate),
        tostring(order.workshop))

    return order
end

--- The garage a vehicle of this workshop goes back to.
---
--- Every workshop has a public garage nearby (Config.Workshops,
--- 'custody.returnGarage'). Without it the general one from
--- Config.Custody applies - that one may be across town and is only the
--- fallback.
function Custody.returnGarageOf(workshopId)
    local workshop = Config.Workshops[workshopId]
    local custody = workshop and workshop.custody

    return (custody and custody.returnGarage) or Config.Custody.returnGarage
end

-- ── Assignment ──────────────────────────────────────────────────────────
--
-- A vehicle with an order belongs to the workshop, even while it is outside.
--
-- The case at hand: the server restarts unexpectedly while a customer
-- vehicle is being worked on in the workshop. Without this assignment it is
-- back in the CUSTOMER's garage afterwards - he drives off with it, the order
-- keeps running, and the workshop has nothing in hand.
--
-- ONLY 'garage_id' IS WRITTEN. Not 'stored'.
--
-- The reflex would be to set the vehicle to "out" as well. That would be
-- wrong, so wrong that it would make the vehicle unreachable: in te_garage
-- 'stored = 0' does not mean "belongs here but is outside", it means "the
-- entity exists in the world and is tracked there". A 'stored = 0' set by
-- UPDATE without a vehicle in the world cannot be taken out by anyone -
-- 'spawnRequest' requires 'stored = 1'.
--
-- It is not needed either. The vehicle really IS outside at that moment -
-- it drove to the workshop, 'stored' is 0 by itself and tells the truth.
-- Only one thing remains: making sure that "where does it belong when it
-- reappears" is the workshop.
--
-- te_garage does the rest itself. At start it cleans up every vehicle that
-- is listed as "in the world" but has no entity (te_garage/server/spawn.lua).
-- After a restart the car is thus parked in the garage entered here - the
-- workshop garage. The mechanics can access it ('kind = custody',
-- HasGarageControl), the customer cannot.
--
-- THE WAY BACK ALWAYS GOES TO THE RETURN GARAGE, never to the customer's
-- home garage.
--
-- 'custody_home' therefore stays empty for private vehicles: 'Custody.finish'
-- prefers 'custody_home', and a finished vehicle would suddenly be in the
-- customer's garage instead of next to the workshop. That is what
-- 'custody.returnGarage' per workshop (Config.Workshops) is for - a
-- public garage within walking distance. Whoever collects his car should
-- not have to drive across town first.
--
-- All ways end where they always ended. 'Custody.returnVehicle' is the one
-- place for it.

--- Assigns the vehicle of an order to the workshop garage.
---
--- Failures are NO reason to let the order fail: a car without a row in the
--- vehicle table (world vehicle, admin spawn, towed car without
--- registration) has no garage that could be rebooked. The order runs
--- anyway - it only loses the safety net.
function Custody.claim(order)
    if not Custody.isEnabled() then return false end
    if type(order) ~= 'table' or type(order.plate) ~= 'string' then return false end

    local garageId = Const.CustodyGarageId(order.workshop)

    -- Only into a garage that exists.
    --
    -- This is the most dangerous line of this function when missing: a
    -- garage id te_garage does not know cannot be opened - and after the
    -- next restart the vehicle would be parked in a garage nobody can
    -- open. Not gone, but unreachable, which for the customer is the
    -- same.
    --
    -- It is registered at start (Garage.registerCustodyGarage); if
    -- te_garage is not running right now, 'hasGarage' answers no, and
    -- then nothing is assigned.
    if not Garage.hasGarage(garageId) then
        Log.warn('Order #%d: workshop garage %s is not registered with te_garage ' ..
            '- %s is not assigned', order.id, garageId,
            tostring(order.plate))
        return false
    end

    local home, stored = Db.garageOf(order.plate)

    -- Already assigned: do nothing.
    if home == garageId then return true end

    -- If it is currently PARKED, it stays where it is.
    --
    -- A vehicle in its garage is not in the workshop - the order was then
    -- created at the counter before the customer even drove up. Rebooking
    -- it now would make it vanish from its garage without ever having been
    -- here. If he drives up later and the workshop parks it, custody
    -- applies as before.
    --
    -- This also covers 'stored = 2': an impounded vehicle belongs to the
    -- impound and not to the workshop.
    if stored then
        Log.debug('Order #%d: %s is parked in %s - no assignment',
            order.id, tostring(order.plate), tostring(home))
        return false
    end

    if not Db.rebookGarage(order.plate, garageId) then
        Log.debug('Order #%d: %s is not a registered vehicle - no assignment',
            order.id, tostring(order.plate))
        return false
    end

    Log.debug('Order #%d: %s assigned to workshop garage %s (came from %s)',
        order.id, tostring(order.plate), garageId, tostring(home or '-'))

    -- A FLEET VEHICLE does not find its way back alone.
    --
    -- The way back deliberately goes to the workshop's return garage and
    -- not to the home garage - right for a customer who collects his car on
    -- foot (the reasoning is below at 'Custody.returnVehicle').
    --
    -- A faction vehicle has no customer who collects it though: it belongs
    -- to 'job:<name>', and in a PUBLIC garage te_garage lists it for nobody -
    -- not for the faction, because the garage_id does not match, and not for
    -- a player, because the owner is none. Not gone, but unreachable.
    --
    -- Hence ONLY for the fleet: for a private vehicle 'custody_home' stays
    -- empty, and all ways end where they always ended.
    -- 'Custody.returnVehicle' prefers the field by itself - noting it is all
    -- that is needed.
    if home and home ~= '' and Billing.fleetJobOf(order.plate) then
        Repository.update(order, { custody_home = home })

        Log.debug('Order #%d: %s belongs to a fleet - way home %s noted',
            order.id, tostring(order.plate), home)
    end

    return true
end

--- Puts the vehicle of an order where the customer collects it.
---
--- THE ONE PLACE for the way back. Every way an order ends goes through here -
--- custody ended, order cancelled, invoice written. A second way next to it
--- would be a second place where a garage id can be set.
---
--- 'parked' says whether the vehicle is PARKED:
---
---   true   It is in the workshop garage. It moves including its parked state
---          ('stored = 1') into the return garage - the customer collects it
---          there.
---   false  It is outside in the world. Then only the ownership moves;
---          'stored' is not touched, otherwise a vehicle someone is driving
---          would be in a garage.
function Custody.returnVehicle(order, parked)
    local back = order.custody_home or Custody.returnGarageOf(order.workshop)
    if not back or back == '' then return false end

    local ok = parked and Db.moveToGarage(order.plate, back, Const.CustodyGarageId(order.workshop))
        or (not parked and Db.rebookGarage(order.plate, back))

    if ok then
        Log.debug('Order #%d: %s booked to %s%s', order.id, tostring(order.plate),
            back, parked and ' (parked)' or '')
    else
        Log.error('Order #%d: %s could not be moved to %s',
            order.id, tostring(order.plate), tostring(back))
    end

    return ok == true
end

--- Takes the assignment back.
---
--- For every way an order ends WITHOUT the vehicle being in the workshop
--- garage: cancelled, billed and driven off, a tow order that never became a
--- repair. If the workshop garage stayed in the row, the vehicle would be
--- there after the next restart - and the customer could not reach it.
---
--- Does NOT run while the vehicle is in custody: then it really is in the
--- workshop garage, and 'Custody.finish' is responsible - it uses the same
--- way back.
function Custody.unclaim(order)
    if type(order) ~= 'table' or type(order.plate) ~= 'string' then return false end
    if order.custody == 1 then return false end

    -- Not assigned, so nothing to take back.
    if Db.garageOf(order.plate) ~= Const.CustodyGarageId(order.workshop) then
        return false
    end

    return Custody.returnVehicle(order, false)
end

-- Ends custody however it was triggered: mechanic releases it, customer reclaims
-- it, or the time limit runs out. The completed work is always billed. Without
-- that the customer could have the work done and simply drive away.
function Custody.finish(order, reason, payerSource, prebilled)
    if order.custody ~= 1 then return order, 0 end

    local billed, unpaid = prebilled or 0, nil

    if Config.Custody.billOnEnd and prebilled == nil then
        billed, unpaid = Custody.bill(order, payerSource)
    end

    if unpaid then
        Log.info('Order #%d (%s) at %s: custody ended without payment for finished work (%s)',
            order.id, tostring(order.plate), tostring(order.workshop), unpaid)
    end

    Repository.update(order, {
        custody       = 0,
        custody_since = false,   -- false means NULL, see Db.updateOrder
    })

    -- Moves the vehicle out of the workshop garage.
    --
    -- Without this it stays there, and the owner cannot access a workshop
    -- garage - the access protection that makes custody sensible in the
    -- first place ensures that. His vehicle would be unreachable after
    -- custody ends, and the workshop would have to hand it out by hand.
    --
    -- 'custody_home' would be the nicer way (the garage it came from), but
    -- it is only filled for fleet vehicles (see 'Custody.claim'). What
    -- remains is the configured return garage, and that is the right one: a
    -- public garage within walking distance of the workshop.
    --
    -- Through the same way back as cancelling an order ('Custody.unclaim').
    -- Here with 'parked = true': the vehicle is in the workshop garage and
    -- should also be parked in the return garage.
    Custody.returnVehicle(order, true)

    Log.webhook('Custody ended', ('#%d – %s'):format(order.id, reason), {
        { name = 'Vehicle', value = order.plate, inline = true },
        { name = 'Billed', value = tostring(billed), inline = true },
    })

    return order, billed
end

--- What is still to pay when custody ends.
---
--- Value and class come from 'Valuation', not as nil: with a reference value
--- and factor 1.0 the reclaim price for a supercar would be a fraction of the
--- invoice price - it would be cheaper to "reclaim" the car than to wait for
--- the invoice.
---
--- Computed through 'Billing.outstanding' like the normal invoice, so the
--- employee price ('atCost') and the estimate reduction apply here too.
---
--- @return number charged, string|nil why agreed work stayed unpaid
function Custody.bill(order, payerSource)
    -- A settled order is paid; a price that moved since must not charge him again.
    if order.state == Const.OrderState.BILLED then return 0 end

    local value, class = Valuation.resolveByPlate(order.plate)

    -- No more than the customer agreed to; work nobody agreed to is not charged.
    local amount = Billing.chargeable(order, Billing.outstanding(order, value, class), true) or 0

    if amount <= 0 then return 0 end

    -- Expiry and handover have no caller who pays: the customer, if he is online.
    if not payerSource and order.customer then
        local payer = TE.getPlayerByIdentifier and TE.getPlayerByIdentifier(order.customer)
        payerSource = payer and payer.source or nil
    end
    if not payerSource then return 0, 'billing.customer_offline' end

    -- Bank, then cash, as for every bill. Only what was really taken is credited and
    -- counts as collected; what he cannot pay stays open on the order.
    local reason = Billing.reason(order, 'custody')
    if not Banking.chargeCustomer(payerSource, amount, reason) then
        return 0, 'custody.cannot_pay'
    end

    Banking.addToWorkshop(order.workshop, Pricing.workshopCut(amount), reason)
    Repository.update(order, { billed_amount = (order.billed_amount or 0) + amount })
    return amount
end

--- Has the vehicle been in custody long enough that the owner may take it back
--- although work he never agreed to is open ('Custody.reclaimFreeAfterHours')? The
--- way out when a workshop did unwanted work and never comes back.
local function waitedLongEnough(order)
    local hours = tonumber(Config.Custody.reclaimFreeAfterHours) or 0
    if hours <= 0 then return false end

    local since = Custody.toTimestamp(order.custody_since)
    return since ~= nil and os.time() - since >= hours * 3600
end

--- Is work open that the customer did not agree to? The deposit counts as forfeited
--- when the settings say so, as in the reclaim itself.
local function hasUnagreedWork(order)
    local view = setmetatable({}, { __index = order })
    if Config.Pricing.deposit.forfeitOnReclaim then view.deposit = 0 end

    local value, class = Valuation.resolveByPlate(order.plate)
    return Billing.chargeable(view, Billing.outstanding(view, value, class)) == nil
end

-- ── Pickup ──────────────────────────────────────────────────────────────
--
-- A finished order ends in one of two ways, and the MECHANIC chooses
-- both:
--
--   'Release for pickup'      The car stays in the workshop garage. The
--                             customer may now access this garage and takes
--                             it out there - like a real workshop where you
--                             collect your car.
--
--   'Hand over directly'      The car switches back immediately. If it is in
--                             the workshop garage, it goes to the customer's
--                             return garage; if it is in the workshop, the
--                             customer is only told - he is right next to
--                             it.
--
-- Both require that it is BILLED. Otherwise the handover would be the most
-- convenient way to get finished work without an invoice: after custody
-- ends nobody bills anything any more.

local function finished(order)
    return order.state == Const.OrderState.BILLED
end

--- What taking the vehicle back costs right now, for the window at the garage. 'unagreed': there is work he never agreed
--- to, so 'Custody.reclaim' would refuse.
---
--- @return number amount, boolean unagreed
function Custody.due(order)
    if finished(order) or not Config.Custody.billOnEnd then return 0, false end

    local lenient = Config.Custody.reclaimWithoutPayment == true
    if not lenient and not waitedLongEnough(order) and hasUnagreedWork(order) then return 0, true end

    local view = setmetatable({}, { __index = order })
    if Config.Pricing.deposit.forfeitOnReclaim then view.deposit = 0 end

    local value, class = Valuation.resolveByPlate(order.plate)
    return Billing.chargeable(view, Billing.outstanding(view, value, class), true) or 0, false
end

--- Tells the customer his car is ready, but only while it really stands in the workshop garage. Custody goes on while a
--- mechanic has it out on the lift; then the message waits until it is parked again ('te_mechanic:custodyParked').
function Custody.tellReady(order)
    local garage, stored = Db.garageOf(order.plate)
    if garage ~= Const.CustodyGarageId(order.workshop) or not stored then return false end

    return Custody.tellCustomer(order, 'pickup.customer_ready', Billing.workshopLabel(order.workshop), order.plate)
end

--- The mechanic releases the vehicle for pickup.
function Custody.release(source, orderId)
    if not Custody.isEnabled() then return nil, 'general.internal_error' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local order = Repository.get(orderId)
    if not order then return nil, 'order.not_found' end

    -- As with parking deliberately WITHOUT 'the order is yours': whoever
    -- is on duty works for the workshop. A colleague releasing the
    -- finished car is the normal case.
    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then
        return nil, 'general.no_permission'
    end

    if order.custody ~= 1 then return nil, 'pickup.not_parked' end
    if not finished(order) then return nil, 'pickup.not_billed' end
    if order.pickup == 1 then return order end

    Repository.update(order, { pickup = 1 })

    Custody.tellReady(order)

    Log.webhook('Released for pickup', ('#%d at %s'):format(order.id,
        Billing.workshopLabel(order.workshop)), {
        { name = 'Vehicle', value = order.plate, inline = true },
    })

    return order
end

--- Release on billing, without anyone having to click.
---
--- Called from 'Billing.settle'. Whoever paid should get to his vehicle -
--- the mechanic's handshake is no door lock. Without it the manual release
--- step is easily overlooked, and paid customers stay locked out.
---
--- The protective purpose of the lock stays untouched: 'Custody.mayCollect'
--- goes through ALL orders of the customer at this workshop and only opens
--- when none is in progress any more. A second car still on the lift keeps
--- the door shut - only the one just paid is released here.
---
--- 'Custody.unrelease' stays: if it turns out there is still something to
--- do, the workshop takes the release back by hand.
function Custody.autoRelease(order)
    if not Custody.isEnabled() then return end
    if type(order) ~= 'table' then return end

    -- Only what really is in the workshop garage. An order without custody
    -- has nothing to release - the vehicle is with the customer.
    if order.custody ~= 1 then return end
    if order.pickup == 1 then return end

    Repository.update(order, { pickup = 1 })

    Custody.tellReady(order)

    Log.debug('Order #%d (%s): released for pickup with the billing',
        order.id, tostring(order.plate))
end

--- Takes the release back.
---
--- Needed when there is still something to do. Without this way the
--- workshop would have to take the car out and park it again just to lock
--- the customer out again.
function Custody.unrelease(source, orderId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local order = Repository.get(orderId)
    if not order then return nil, 'order.not_found' end

    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then
        return nil, 'general.no_permission'
    end

    if order.pickup ~= 1 then return order end

    Repository.update(order, { pickup = 0 })
    return order
end

--- The mechanic hands the vehicle over directly.
function Custody.handOver(source, orderId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local order = Repository.get(orderId)
    if not order then return nil, 'order.not_found' end

    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then
        return nil, 'general.no_permission'
    end

    if not finished(order) then return nil, 'pickup.not_billed' end

    local parked = order.custody == 1
    local where = nil

    if parked then
        -- Nothing is charged here: the order is billed ('Custody.bill').
        Repository.update(order, { pickup = 0 })
        Custody.finish(order, 'Direct handover', nil)

        where = order.custody_home or Config.Custody.returnGarage
    end

    -- The customer has his car again.
    WorkshopKey.endGrace(order.plate, order.workshop)

    Custody.tellCustomer(order,
        parked and 'pickup.customer_handed_garage' or 'pickup.customer_handed',
        Billing.workshopLabel(order.workshop), order.plate,
        where and (Garage.labelOf(where) or where) or nil)

    Log.webhook('Vehicle handed over', ('#%d at %s'):format(order.id,
        Billing.workshopLabel(order.workshop)), {
        { name = 'Vehicle', value = order.plate, inline = true },
        { name = 'Route', value = parked and ('garage ' .. tostring(where)) or 'on site', inline = true },
    })

    return order, parked, where
end

--- The customer collected his vehicle from the workshop garage.
---
--- Reported by the hook on 'te_garage:vehicleSpawned'. Custody ends here
--- WITHOUT re-parking and WITHOUT a new invoice: the car is already outside,
--- and it is paid, otherwise it would never have been released.
function Custody.collected(order)
    if order.custody ~= 1 then return order end

    Repository.update(order, {
        custody       = 0,
        pickup        = 0,
        custody_since = false,
    })

    Log.webhook('Picked up', ('#%d at %s'):format(order.id,
        Billing.workshopLabel(order.workshop)), {
        { name = 'Vehicle', value = order.plate, inline = true },
    })

    return order
end

--- May this customer access this workshop's garage?
---
--- Only if something of his is there and ALL of it is released.
---
--- The 'all' is the point. te_garage only answers 'HasGarageAccess' with yes
--- or no, without a plate - whoever gets in sees every own vehicle there and
--- can take it out. If the customer had two cars at the workshop, a finished
--- one and one in progress, he could take the second along with the release
--- of the first. Hence the door only opens when nothing is in progress any
--- more.
function Custody.mayCollect(identifier, workshopId)
    if not Custody.isEnabled() then return false end

    local orders = Repository.custodyOf(identifier, workshopId)
    if #orders == 0 then return false end

    for _, order in ipairs(orders) do
        if order.pickup ~= 1 then
            -- The case that looks like a bug and is not: a second vehicle is
            -- still in progress, so the door stays shut.
            Log.debug('Pickup for %s at %s locked: order #%d (%s) is not released yet',
                tostring(identifier), workshopId, order.id, tostring(order.plate))
            return false
        end
    end

    -- The same again, but thought from the VEHICLE instead of custody.
    --
    -- The loop above only sees orders with 'custody = 1'. Since the
    -- assignment (Custody.claim) a customer vehicle can also be in the
    -- workshop garage WITHOUT a custody record: after a server restart
    -- te_garage sets every assigned vehicle to 'parked', the order keeps
    -- running and knows nothing about it.
    --
    -- If the customer had a finished, released order next to it, the door
    -- would open - and inside would also be the car still being worked on.
    -- Exactly the gap this check exists for.
    for _, row in ipairs(Db.vehiclesInGarage(Const.CustodyGarageId(workshopId), identifier)) do
        -- 'plate and' instead of "plate ~= ''": 'Const.Plate' returns nil for
        -- an empty column, and 'nil ~= \'\'' would have been true.
        local plate = Const.Plate(tostring(row.plate or ''))
        local running = plate and Repository.openForPlate(plate) or nil

        if running and running.workshop == workshopId and running.pickup ~= 1 then
            Log.debug('Pickup for %s at %s locked: %s is there and ' ..
                'belongs to the running order #%d',
                tostring(identifier), workshopId, plate, running.id)
            return false
        end
    end

    return true
end

--- A message to the customer if he is around.
---
--- If he is not, it is dropped: a queue just for notices would be effort for
--- one line of text.
function Custody.tellCustomer(order, key, ...)
    local customer = order.customer and TE.getPlayerByIdentifier(order.customer)
    if not customer then return false end

    TriggerClientEvent('te_mechanic:notify', customer.source, 'inform', key, ...)
    return true
end

--- Own vehicles in the workshop garage WITHOUT an order.
---
--- The normal case is the car with an order. It also works without: te_garage
--- parks, and whether there is an order for it is only decided afterwards
--- ('te_mechanic:custodyParked'). If there is none, no custody record is
--- created either - and without this way the car would then be in a garage
--- the customer cannot access.
function Custody.parkedWithoutOrder(identifier, workshopId)
    if not Custody.isEnabled() then return {} end
    if type(identifier) ~= 'string' or not Config.Workshops[workshopId] then return {} end

    local withOrder = {}

    for _, order in ipairs(Repository.custodyOf(identifier, workshopId)) do
        -- Through the temporary variable: 'Const.Plate' returns nil for an
        -- empty or whitespace-only plate, and 't[nil] = true' is a runtime
        -- error in Lua.
        local key = Const.Plate(order.plate)
        if key then withOrder[key] = true end
    end

    local plates = {}

    for _, row in ipairs(Db.vehiclesInGarage(Const.CustodyGarageId(workshopId), identifier)) do
        local plate = Const.Plate(tostring(row.plate or ''))

        -- A RUNNING order is a reason not to hand it out - even without a
        -- custody record.
        --
        -- Exactly this case arises from the assignment (Custody.claim) after a
        -- server restart: the vehicle belongs to the workshop garage and is set
        -- to 'parked' by te_garage at start, but the order keeps running with
        -- 'custody = 0'. Without this check the car would show up for the
        -- customer as 'ready without order' at the custody desk - he could take
        -- his vehicle out in the middle of the repair without paying.
        local running = plate and Repository.openForPlate(plate) or nil

        if plate and not withOrder[plate]
            and not (running and running.workshop == workshopId)
        then
            plates[#plates + 1] = plate
        end
    end

    return plates
end

--- Reclaims such a vehicle.
---
--- There is nothing to bill and nothing to cancel: without an order nobody
--- worked on it. The car only moves from the workshop garage to the return
--- garage, the same one the end of a real custody uses.
function Custody.reclaimParked(source, workshopId, plate)
    if not Config.Custody.allowReclaim then return false, 'general.no_permission' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return false, 'general.internal_error' end
    if not Config.Workshops[workshopId] then return false, 'general.internal_error' end

    local wanted = Const.Plate(type(plate) == 'string' and plate or '')
    local mine = false

    for _, own in ipairs(Custody.parkedWithoutOrder(xPlayer.identifier, workshopId)) do
        if own == wanted then
            mine = true
            break
        end
    end

    if not mine then return false, 'custody.none_of_yours' end

    if not Db.moveToGarage(wanted, Custody.returnGarageOf(workshopId), Const.CustodyGarageId(workshopId)) then
        return false, 'general.internal_error'
    end

    Log.debug('%s was at %s without an order and was reclaimed by the customer',
        wanted, workshopId)

    return true
end

function Custody.reclaim(source, orderId)
    if not Config.Custody.allowReclaim then return nil, 'general.no_permission' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local order = Repository.get(orderId)
    if not order then return nil, 'order.not_found' end
    if order.customer ~= xPlayer.identifier then return nil, 'order.not_yours' end
    if order.custody ~= 1 then return nil, 'general.internal_error' end

    -- Pickup or cancellation? The state decides.
    --
    -- If the work is finished and billed, the customer collects his
    -- vehicle - then nothing is forfeited, and the order stays what it is.
    -- Otherwise a finished order would show up as cancelled in the history
    -- although the workshop did the work.
    local collecting = finished(order)

    -- Open work is paid before the car goes: bank, then cash. Work he did not agree
    -- to keeps the car until he accepts the estimate or it has waited long enough
    -- ('reclaimFreeAfterHours'); the agreed part is due in any case. The operator can
    -- let the car go regardless ('reclaimWithoutPayment').
    local lenient = Config.Custody.reclaimWithoutPayment == true
    local billed = 0
    local deposit, forfeit = 0, false

    if not collecting then
        if Config.Custody.billOnEnd and not lenient and not waitedLongEnough(order)
            and hasUnagreedWork(order)
        then
            return nil, 'custody.unpaid_work'
        end

        -- Forfeited BEFORE billing: 'Billing.outstanding' subtracts the deposit.
        deposit = order.deposit
        forfeit = Config.Pricing.deposit.forfeitOnReclaim and (tonumber(deposit) or 0) > 0
        if forfeit then Repository.update(order, { deposit = 0 }) end

        if Config.Custody.billOnEnd then
            local unpaid
            billed, unpaid = Custody.bill(order, source)

            if unpaid and not lenient then
                if forfeit then Repository.update(order, { deposit = deposit }) end
                return nil, unpaid
            end
        end
    end

    -- THE STATE CHANGE FIRST, then the cleanup.
    --
    -- The other way round there was a window between 'returnAllParts' and
    -- the change in which the order still counted as running:
    -- 'accessibleStep' let a mechanic's 'stepAction reset' through during
    -- that time, and the same set of parts went into storage a SECOND time.
    -- 'Lifecycle.cancel' uses the same order.
    --
    -- And the clients learn about it instead of working on with their old
    -- copy - otherwise the order stays on the mechanic's board, and his next
    -- click runs into 'general.internal_error'.
    if not collecting then
        Repository.update(order, { state = Const.OrderState.CANCELLED, deposit = deposit or 0 })
        Lifecycle.tellClosed(order)
        Lifecycle.tellMechanic(order, source)

        Steps.returnAllParts(order)
        Billing.releaseDeposit(order, forfeit)
    end

    Custody.finish(order, collecting and 'Pickup by customer' or 'Reclaim by customer', source, billed)

    return order, billed
end

local function stillInWorkshopGarage(order)
    return Db.garageOf(order.plate) == Const.CustodyGarageId(order.workshop)
end

function Custody.dropStale()
    if not Custody.isEnabled() then return 0 end

    local dropped = 0

    for _, row in ipairs(Db.expiredCustody(0)) do
        local order = Repository.get(row.id) or row

        if order.custody == 1 and not stillInWorkshopGarage(order) then
            Repository.update(order, {
                custody       = 0,
                pickup        = 0,
                custody_since = false,
            })

            Log.debug('Order #%d: custody ended, %s is no longer in the workshop garage (%s)',
                order.id, tostring(order.plate), tostring(Db.garageOf(order.plate)))

            dropped = dropped + 1
        end
    end

    return dropped
end

function Custody.expire()
    if not Custody.isEnabled() then return 0 end

    local stale = Custody.dropStale()
    if stale > 0 then
        Log.debug('%d orphaned custody record(s) without vehicle ended', stale)
    end

    local expired = Db.expiredCustody(Config.Custody.limitHours)
    local count = 0

    for _, row in ipairs(expired) do
        local order = Repository.get(row.id) or row

        -- Under the lock of the order: a reclaim or a cancellation running right now
        -- bills it too. A locked one is left for the next round.
        local ended = Repository.withLock(order.id, function()
            if order.custody ~= 1 or not stillInWorkshopGarage(order) then return false end

            local running = not finished(order)
            if running then
                Repository.update(order, { state = Const.OrderState.CANCELLED })
                Lifecycle.tellClosed(order)
                Lifecycle.tellMechanic(order)

                Steps.returnAllParts(order)
            end

            Custody.finish(order, 'Time limit expired', nil)
            if running then Billing.releaseDeposit(order) end
            return true
        end)

        if ended then count = count + 1 end
    end

    return count
end

--- A remaining time in seconds as a readable phrase: '40 minutes',
--- '1 hour', '3 hours', '2 days'.
---
--- The same grading as for the inspection sticker (Inspection.remainingText),
--- and for the same reason: otherwise 'ends in 0 hours' would show for every
--- custody expiring in less than an hour. Below an hour it counts in minutes,
--- and it rounds UP: whoever has 35 minutes should not read '0'.
---
--- Singular and plural are separate locale keys - '1 minutes' is just as
--- wrong as '0 hours'.
local MINUTE, HOUR, DAY = 60, 3600, 86400

function Custody.remainingText(seconds)
    if seconds <= 0 then return L('custody.remaining_now') end

    if seconds < HOUR then
        local minutes = math.max(1, math.ceil(seconds / MINUTE))
        return L(minutes == 1 and 'custody.remaining_minute'
            or 'custody.remaining_minutes', minutes)
    end

    if seconds < DAY then
        local hours = math.max(1, math.floor(seconds / HOUR))
        return L(hours == 1 and 'custody.remaining_hour'
            or 'custody.remaining_hours', hours)
    end

    local days = math.floor(seconds / DAY)
    return L(days == 1 and 'custody.remaining_day'
        or 'custody.remaining_days', days)
end

function Custody.warnings()
    local warnings = {}
    local limit = Config.Custody.limitHours
    local warnFrom = limit - Config.Custody.warnBeforeExpiryHours

    for _, order in ipairs(Repository.inCustody()) do
        local since = order.custody_since
        if since then
            local elapsed = (os.time() - Custody.toTimestamp(since)) / 3600
            if elapsed >= warnFrom and elapsed < limit then
                -- 'hoursLeft' carries the FINISHED text, not the rounded
                -- number of hours. The only caller
                -- (server/core/maintenance.lua) passes the value unchanged to
                -- 'custody.expires_soon', which has a placeholder for a phrase.
                warnings[#warnings + 1] = {
                    order = order,
                    hoursLeft = Custody.remainingText((limit - elapsed) * HOUR),
                }
            end
        end
    end

    return warnings
end

--- Converts a value from 'custody_since' into a Unix time.
---
--- The column is 'datetime', but oxmysql does NOT return it as text -
--- node-mysql2 returns a Date object, which arrives in Lua as a NUMBER.
--- Calling 'value:match' directly would die with "attempt to index a number
--- value (local 'value')".
---
--- The damage would not be in this function but in the caller: the error
--- would abort 'warnAboutExpiringCustody', and with it the three steps
--- AFTER it in server/core/maintenance.lua - 'warnAboutLowStock',
--- 'Stations.sweep' and 'Towing.expire'. The last is the most expensive:
--- without it an unaccepted tow order stays around (see the comment there).
function Custody.toTimestamp(value)
    -- Unreadable means "right now": no warning becomes due.
    return Db.toEpoch(value) or os.time()
end

-- te_garage asks this on every open, park and unpark of a custody garage.
-- Answering nothing means "no access", which is the safe default.
--
-- Two groups may enter, and they may do very different things:
--
--   The WORKSHOP, while on duty. It sees the complete stock and also takes
--   out other people's property - 'HasGarageControl' answers that.
--
--   The CUSTOMER whose vehicle is released. For him te_garage's normal rules
--   keep applying: he only sees his own vehicles and can only take those
--   out. Hence 'may enter' is enough here - the rest follows without
--   te_garage having to know anything about orders.
exports('HasGarageAccess', function(source, workshopId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return false end

    if Permissions.isOnDuty(xPlayer.job, workshopId) then return true end

    local mayCollect = Custody.mayCollect(xPlayer.identifier, workshopId)

    -- Logged, because te_garage only knows its own refusal ("access
    -- denied"), not the reason - and that is here.
    Log.debug('Garage access %s for %s: duty no, pickup %s',
        workshopId, tostring(xPlayer.identifier), mayCollect and 'yes' or 'no')

    return mayCollect
end)

--- Who may dispose of OTHER people's property there? Only the workshop.
---
--- Without this answer the mechanic sees only his private vehicles in his own
--- workshop garage and cannot take out the customer car he put in himself.
exports('HasGarageControl', function(source, workshopId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return false end

    local onDuty = Permissions.isOnDuty(xPlayer.job, workshopId)

    Log.debug('Garage control %s for %s (%s/%s): %s', workshopId,
        tostring(xPlayer.identifier), tostring(xPlayer.job and xPlayer.job.name),
        tostring(xPlayer.job and xPlayer.job.grade), onDuty and 'yes' or 'no')

    return onDuty
end)
