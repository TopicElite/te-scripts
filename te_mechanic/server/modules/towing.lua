Towing = {}

local pending = {}

-- te_phone is optional: without it the customer's number stays empty.
local function phoneNumber(source)
    return Safe.Export(Safe.Optional('te_phone'), 'GetNumber', source)
end

--- Does any workshop of the matching kind have someone on duty right now?
---
--- If the duty source does not answer - because it is restarting or
--- missing - the answer is YES, not no. That is the careful side: a "no"
--- opens the emergency exit and sends every tow order to the impound, even
--- at peak time with a fully staffed workshop. A "yes" at worst keeps the
--- emergency exit shut while the other resource is gone.
local function anyWorkshopStaffed(kind)
    local answered = false

    for workshopId, workshop in pairs(Config.Workshops) do
        if Const.KindMatches(workshop.kind, kind) then
            local onDuty = OnDutyIdentifiers(workshopId)

            if type(onDuty) == 'table' then
                answered = true
                if #onDuty > 0 then return true end
            end
        end
    end

    if not answered then
        Log.warn('te_bridge did not answer the duty question - assuming a workshop is staffed')
        return true
    end

    return false
end

--- What of an order may go to a client.
---
--- NOT the whole table: it holds the identifiers of customer and mechanic
--- and the list of notified server IDs. A client needs none of that, and what
--- it does not need, it does not get.
local function forClient(request)
    if not request then return nil end

    return {
        plate = request.plate,
        coords = request.coords,
        workshop = request.workshop,
        target = request.target,
        requestedAt = request.requestedAt,

        -- What the customer was shown when calling, and nothing else.
        --
        -- NO REMOTE DIAGNOSIS: no vehicle state, no damage list, no wear
        -- values. The workshop learns WHO calls, WITH WHAT, WHERE and HOW to
        -- call back - what the car lacks it sees when it is there.
        --
        -- The DISPLAYED name, not the identifier: that stays where it was.
        customer = request.customerName,
        phone = request.customerPhone,
    }
end

--- An accepted order as the management sees it: with the name of the colleague who has it. It can end his order
--- ('Towing.abort'), so it has to see it.
local function forManagement(request)
    local payload = forClient(request)
    payload.colleague = request.mechanicName or '?'
    return payload
end

--- Who gets the messages about this order from now on.
local function remember(request, playerId)
    request.notified = request.notified or {}
    for _, known in ipairs(request.notified) do
        if known == playerId then return end
    end
    request.notified[#request.notified + 1] = playerId
end

--- Who is on duty at this workshop right now.
---
--- 'Colleagues.onDuty' is the check the handover and the staff directory use
--- too - and it counts those who are REALLY online and on duty.
local function staffOf(workshopId)
    return Colleagues.onDuty(workshopId, nil)
end

--- Does this workshop accept tow orders at all?
---
--- Only legal workshops and those with kind = 'all'. A PURELY illegal
--- workshop is not in the choice: a tow order is a public call through
--- dispatch where the customer sends name, plate, position and phone
--- number - a back-room shop does not advertise like that. Whoever wants to
--- go there drives himself or has himself towed to a legal workshop and on
--- from there.
---
--- 'allowsLegal' matches exactly that: 'legal' yes, 'all' yes, 'illegal' no.
local function acceptsTow(workshopId)
    return Permissions.allowsLegal(workshopId)
end

--- The workshop choice as the customer sees it.
---
--- ALL workshops, also the unstaffed ones: the player should see that they
--- exist and that nobody is working there right now. They are not selectable
--- - 'onDuty' decides that, and 'Towing.request' checks it again.
function Towing.workshops(source)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local here = GetEntityCoords(GetPlayerPed(source))
    local list = {}

    for workshopId, workshop in pairs(Config.Workshops) do
        -- Do not show purely illegal workshops at all - not even greyed
        -- out. Greyed out means "nobody there right now", which would be
        -- the wrong information here: nobody will ever be there.
        if acceptsTow(workshopId) then
            local staff = #staffOf(workshopId)
            local point = workshop.counter

            list[#list + 1] = {
                id       = workshopId,
                label    = workshop.label,
                kind     = workshop.kind,
                onDuty   = staff > 0,
                staff    = staff,
                distance = point
                    and math.floor(#(here - vector3(point.x, point.y, point.z)))
                    or nil,
            }
        end
    end

    table.sort(list, function(a, b)
        -- Staffed first, within that the nearest. What can be clicked is on
        -- top.
        if a.onDuty ~= b.onDuty then return a.onDuty end
        return (a.distance or math.huge) < (b.distance or math.huge)
    end)

    -- What is shared the customer sees BEFOREHAND - with the real values,
    -- not as a list of field names.
    return {
        workshops = list,
        share = {
            name  = xPlayer.getName and xPlayer.getName() or nil,
            phone = phoneNumber(source),
        },
    }
end

--- The entity with this plate nearest to the player, within 'reach'.
local function vehicleNear(source, plate, reach)
    if type(GetAllVehicles) ~= 'function' then return nil end
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end

    local origin, best, bestDistance = GetEntityCoords(ped), nil, reach
    for _, entity in ipairs(GetAllVehicles()) do
        if Const.SamePlate(GetVehicleNumberPlateText(entity), plate) then
            local distance = #(GetEntityCoords(entity) - origin)
            if distance <= bestDistance then best, bestDistance = entity, distance end
        end
    end
    return best
end

--- May this player call a tow for the vehicle? An owned car only by its owner,
--- its faction or whoever holds a key; otherwise a stranger could have any car
--- taken off the street. A car without a row (world vehicle) is free.
local function mayTow(source, xPlayer, plate, entity)
    local owner = Garage.vehicleOwner(plate)
    if type(owner) ~= 'table' or not owner.owner then return true end
    if owner.identifier and owner.identifier == xPlayer.identifier then return true end
    if owner.job and xPlayer.job and owner.job == xPlayer.job.name then return true end

    return Garage.hasKey(source, NetworkGetNetworkIdFromEntity(entity))
end

function Towing.request(source, plate, _coords, workshopId)
    -- The plate is normalised HERE, in every entry point of this module.
    --
    -- 'pending' is a table with the plate as key. If it is upper-cased in
    -- one place and read raw in another, you cannot find your own entry
    -- again - the order would be invisible and unacceptable. The clients
    -- send upper case, but the export 'CreateOrder' takes the plate of a
    -- FOREIGN resource unchecked, and that can come from the database.
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    -- The order goes to ONE workshop the customer picked. Sending it to
    -- everyone on duty (fastest wins) would not let the customer choose his
    -- workshop, and a workshop with nobody around would appear nowhere - to
    -- the player it would look as if it did not exist.
    local workshop = Config.Workshops[workshopId]
    if not workshop then return nil, 'general.wrong_workshop' end

    -- Once more, although the choice does not even offer it: what the
    -- client sends is a wish and not a fact. Without this line a modified
    -- client could send a tow order to a purely illegal workshop that is
    -- in no list.
    if not acceptsTow(workshopId) then return nil, 'general.wrong_workshop' end

    local fee = Economy.towingFee()
    if not fee then return nil, 'economy.no_price' end

    -- NOT 'tow.accepted': that key carries a placeholder ('%s took over
    -- your order') and is filled with the workshop name by
    -- 'te_mechanic:towAccepted'. As a refusal reason it arrives without an
    -- argument - the customer would read a raw '%s' and the wrong
    -- information on top: nobody accepted yet, there is just an order
    -- already.
    if pending[plate] then return nil, 'tow.already_open' end

    -- Only for a car the caller actually stands at. Without the check
    -- anyone could call for any plate - and if unaccepted orders ran into
    -- the impound, every vehicle of the server could be towed away.
    local entity = vehicleNear(source, plate, 25.0)
    if not entity then
        return nil, 'general.too_far_away'
    end

    if not mayTow(source, xPlayer, plate, entity) then
        return nil, 'tow.not_your_vehicle'
    end

    -- Where the car stands is read here, not taken from the call.
    local at = GetEntityCoords(entity)
    local coords = { x = at.x, y = at.y, z = at.z }

    pending[plate] = {
        plate = plate,
        target = workshopId,
        customer = xPlayer.identifier,
        customerName = xPlayer.getName and xPlayer.getName() or nil,
        customerPhone = phoneNumber(source),
        coords = coords,
        requestedAt = os.time(),
        fee = fee,
        keyConsent = WorkshopKey.mayConsent(source, plate, workshopId),
    }

    -- Who got the order. Needed to tell the same people later that it is
    -- gone: otherwise the map marker would stay for every mechanic who
    -- ever saw it, and three tow trucks would drive to a vehicle the
    -- first had already picked up.
    --
    -- The list is set ONLY AFTER the loop: it hangs on the same table that
    -- is sent, and would otherwise send itself along to every recipient.
    --
    -- Who is on duty is known by 'Colleagues.onDuty' - the same check the
    -- handover and the staff directory use.
    --
    -- The tow order stays its OWN event and does not go through
    -- 'Alerts.toWorkshop': 'te_mechanic:towRequest' also sets the map
    -- marker at the mechanic and fills the tablet. A plain message next to
    -- it would be a second message for the same thing.
    local notified = {}
    local payload = forClient(pending[plate])

    for _, colleague in ipairs(staffOf(workshopId)) do
        TriggerClientEvent('te_mechanic:towRequest', colleague.source, payload)
        notified[#notified + 1] = colleague.source
    end

    local reached = #notified
    pending[plate].notified = notified

    -- Nobody there: the order stays until someone accepts it. The expiry
    -- into the impound is switched off by default (Towing.expire) - nobody
    -- should have their vehicle taken just because no workshop was staffed
    -- at night. The player learns that here, otherwise he stands around
    -- clueless.
    if reached == 0 then
        TriggerClientEvent('te_mechanic:notify', source, 'warning', 'tow.none_on_duty')
    end

    return pending[plate]
end

--- Tells all mechanics who got this order that it is gone. The accepting one
--- is excluded - he still needs his marker.
local function tellOthers(request, event, except, ...)
    for _, playerId in ipairs(request.notified or {}) do
        if playerId ~= except then
            TriggerClientEvent(event, playerId, request.plate, ...)
        end
    end
end

function Towing.accept(source, plate)
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local request = pending[plate]
    if not request then return nil, 'order.not_found' end

    -- Only once. Without the check the second mechanic would overwrite
    -- 'workshop' and 'mechanic' and thus be responsible - the first drove
    -- there for nothing and could not deliver afterwards.
    if request.workshop then return nil, 'tow.already_taken' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return nil, 'general.not_on_duty'
    end

    -- Only the workshop the customer picked. An order called in at one
    -- workshop does not belong to whoever happens to hit the button
    -- faster.
    if request.target and request.target ~= workshopId then
        return nil, 'tow.not_your_workshop'
    end

    -- What this workshop rejected it does not accept any more either.
    -- Otherwise list and acceptance contradict each other: the row is gone
    -- there, but an old marker or a stale tablet could still offer it.
    if request.rejectedBy and request.rejectedBy[workshopId] then
        return nil, 'order.not_found'
    end

    request.workshop = workshopId
    request.mechanic = xPlayer.identifier
    request.mechanicName = xPlayer.getName()
    WorkshopKey.refreshSoon(plate)

    tellOthers(request, 'te_mechanic:towTaken', source,
        Config.Workshops[workshopId] and Config.Workshops[workshopId].label or workshopId)

    -- After 'towTaken', which cleared the row of the open order.
    for _, colleague in ipairs(staffOf(workshopId)) do
        local boss = colleague.source ~= source and TE.getPlayer(colleague.source)
        if boss and Permissions.isBoss(boss.job, workshopId) then
            remember(request, colleague.source)
            TriggerClientEvent('te_mechanic:towColleague', colleague.source, forManagement(request))
        end
    end

    -- NOT 'or -1': in FiveM -1 in TriggerClientEvent does not mean
    -- "nobody" but EVERYONE. If the customer is offline, simply nothing is
    -- sent.
    local customer = TE.getPlayerByIdentifier(request.customer)

    if customer then
        -- Own event instead of 'te_mechanic:notify': the customer must know
        -- WHICH plate was accepted - from then on the order can no longer be
        -- withdrawn, and the eye option on the vehicle follows that
        -- (client/work/towing.lua).
        TriggerClientEvent('te_mechanic:towAccepted', customer.source, plate,
            Config.Workshops[workshopId] and Config.Workshops[workshopId].label or workshopId)
    end

    return request
end

--- The customer withdraws his own order.
---
--- Only as long as nobody accepted it, and only by whoever placed it. Needed
--- because the expiry is off: an open order locks its plate for every
--- further one ('tow.already_open' in Towing.request), and without this way
--- there would be no way out of the lock.
function Towing.cancel(source, plate)
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local request = pending[plate]
    if not request then return nil, 'order.not_found' end
    if request.workshop then return nil, 'tow.already_taken' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end
    if request.customer ~= xPlayer.identifier then return nil, 'order.not_yours' end

    pending[plate] = nil
    tellOthers(request, 'te_mechanic:towWithdrawn', nil)

    return true
end

--- The workshop rejects a request without accepting it.
---
--- Accepting works, handing back after accepting works, cancelling is only
--- for the customer - without this, a request a workshop does not want to or
--- cannot serve would stay on its board forever. Normal orders solve the
--- same as 'isDecline' in Lifecycle.cancel; the permission check here is the
--- same: whoever is on duty at the requested workshop may reject.
---
--- The request is NOT deleted, only made invisible for this workshop. The
--- customer should be able to redirect instead of standing there without
--- feedback - 'Towing.reassign' can do that, it only needs the nudge.
--- Deleting would be the more convenient and the worse way: the customer
--- would learn nothing of the rejection and keep waiting for a truck that
--- never comes.
---
--- He never gets stuck: his 'mine[plate]' stays on 'open', so his own
--- cancellation via ox_target ('Tow.canCancel') still works. Both ways out
--- stay open - important because the expiry is off
--- (Config.Fallback.towTimeoutMinutes = 0) and a stranded request would
--- otherwise lock his plate permanently.
function Towing.reject(source, plate)
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local request = pending[plate]
    if not request then return nil, 'order.not_found' end

    -- What was accepted is not rejected but handed back
    -- ('Towing.release'). Otherwise a colleague could pull the order away
    -- from under the tow truck of whoever accepted it.
    if request.workshop then return nil, 'tow.already_taken' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return nil, 'general.not_on_duty'
    end

    if request.target and request.target ~= workshopId then
        return nil, 'tow.not_your_workshop'
    end

    request.rejectedBy = request.rejectedBy or {}
    if request.rejectedBy[workshopId] then return nil, 'order.not_found' end
    request.rejectedBy[workshopId] = true

    -- Clear marker and tablet row at all colleagues, just like when
    -- redirecting. Then empty the list, so a later redirect can build its
    -- own round.
    tellOthers(request, 'te_mechanic:towWithdrawn', nil)
    request.notified = {}

    local label = Config.Workshops[workshopId] and Config.Workshops[workshopId].label
        or workshopId

    local customer = TE.getPlayerByIdentifier(request.customer)

    -- No 'or -1': -1 in TriggerClientEvent means EVERYONE, not nobody. If
    -- the customer is offline, simply nothing goes out.
    if customer then
        TriggerClientEvent('te_mechanic:towRejected', customer.source, plate, label)
    end

    Log.debug('Tow order for %s rejected by %s (%s)',
        plate, tostring(workshopId), xPlayer.getName())

    return true
end

--- The workshop ends the order for good.
---
--- The case for it: the tow truck drives out, and the customer is no longer
--- there - logged out or simply driven on. The other ways do not help:
---
---   * 'Towing.release' only puts the order BACK on the board. It stays,
---     keeps locking the plate, and the next mechanic drives to the same
---     empty spot.
---   * 'Towing.cancel' is only for the customer - who is just gone.
---   * 'Towing.reject' only makes it invisible for one workshop; that does
---     not help the absent customer, his request stays.
---
--- Here it really disappears: 'pending[plate] = nil'. That matters because
--- an open request locks the plate for every further one ('tow.already_open'
--- in Towing.request) and the expiry is off
--- (Config.Fallback.towTimeoutMinutes = 0). Without this way a vehicle would
--- stay locked permanently once its owner logged out at the wrong moment.
---
--- Who may depends on the state - more narrowly than it looks:
---   * ACCEPTED: only the accepting mechanic or the workshop management. Not
---     every colleague: otherwise one could pull the order away from under
---     the tow truck while he is still driving there. The same reasoning
---     that protects 'Towing.accept' against double acceptance.
---   * STILL OPEN: everyone on duty at the requested workshop, as with
---     rejecting. Nobody can have anything taken away here.
function Towing.abort(source, plate)
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local request = pending[plate]
    if not request then return nil, 'order.not_found' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    -- The workshop the order currently belongs to: the accepting one,
    -- otherwise the requested one. An order without both belongs to nobody
    -- - nobody may end it in the name of a workshop either.
    local owner = request.workshop or request.target
    if not owner then return nil, 'tow.not_your_workshop' end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or workshopId ~= owner
        or not Permissions.isOnDuty(xPlayer.job, owner)
    then
        return nil, 'tow.not_your_workshop'
    end

    if request.workshop then
        local own = request.mechanic == xPlayer.identifier
        if not own and not Permissions.isBoss(xPlayer.job, owner) then
            return nil, 'order.not_yours'
        end
    end

    pending[plate] = nil
    WorkshopKey.refreshSoon(plate)

    -- To everyone who ever got it, the accepting one included: his marker
    -- must go, and his 'carrying' is resolved by the same way
    -- (client/work/towing.lua). Whoever ends it clears his own side.
    tellOthers(request, 'te_mechanic:towWithdrawn', source)

    -- Tell the customer it is gone. Unlike rejecting, his marker MUST drop
    -- here: the order no longer exists, and if 'mine[plate]' stayed, he
    -- could not request a new one.
    local customer = TE.getPlayerByIdentifier(request.customer)

    if customer then
        TriggerClientEvent('te_mechanic:towAborted', customer.source, plate,
            Config.Workshops[owner] and Config.Workshops[owner].label or owner)
    end

    Log.debug('Tow order for %s ABORTED by %s (%s), state was %s',
        plate, tostring(owner), xPlayer.getName(),
        request.workshop and 'accepted' or 'open')

    return true
end

--- Gives the own order to another workshop.
---
--- The case for it: the customer picked a workshop, and the last person
--- there logs out before anyone accepts. Without this way he could only
--- cancel and call again - the same in two steps, with a gap in between in
--- which he has no order at all.
---
--- Only as long as nobody accepted: a tow truck already on its way is not
--- redirected.
function Towing.reassign(source, plate, workshopId)
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local request = pending[plate]
    if not request then return nil, 'order.not_found' end
    if request.workshop then return nil, 'tow.already_taken' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end
    if request.customer ~= xPlayer.identifier then return nil, 'order.not_yours' end

    if not Config.Workshops[workshopId] or not acceptsTow(workshopId) then return nil, 'general.wrong_workshop' end
    if request.target == workshopId then return nil, 'tow.same_workshop' end

    -- The old workshop should no longer see the order. That goes to
    -- EVERYONE who ever got it - whoever works at the new workshop gets it
    -- again right after.
    tellOthers(request, 'te_mechanic:towWithdrawn', nil)

    request.target = workshopId
    request.keyConsent = WorkshopKey.mayConsent(source, plate, workshopId)

    local notified = {}
    local payload = forClient(request)

    for _, colleague in ipairs(staffOf(workshopId)) do
        TriggerClientEvent('te_mechanic:towRequest', colleague.source, payload)
        notified[#notified + 1] = colleague.source
    end

    request.notified = notified

    if #notified == 0 then
        TriggerClientEvent('te_mechanic:notify', source, 'warning', 'tow.none_on_duty')
    end

    return true
end

--- An accepted order goes back into the open round.
---
--- Doing this only on the client would clear the marker while the server
--- kept the order as accepted - then nobody could accept or deliver it any
--- more, and the car would stand forever.
function Towing.release(source, plate)
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local request = pending[plate]
    if not request or not request.workshop then return nil, 'order.not_found' end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer or request.mechanic ~= xPlayer.identifier then
        return nil, 'order.not_yours'
    end

    request.workshop = nil
    request.mechanic = nil
    request.mechanicName = nil
    WorkshopKey.refreshSoon(plate)

    -- Everyone who got it once gets it again. Not through 'tellOthers':
    -- that sends the plate as first value, and 'te_mechanic:towRequest'
    -- expects the whole order.
    --
    -- Whoever went on duty in the meantime fetches the state when opening
    -- the tablet anyway ('listTows').
    local payload = forClient(request)

    for _, playerId in ipairs(request.notified or {}) do
        if playerId ~= source then
            TriggerClientEvent('te_mechanic:towRequest', playerId, payload)
        end
    end

    local customer = TE.getPlayerByIdentifier(request.customer)
    if customer then
        -- Own event instead of 'te_mechanic:notify': the customer has a
        -- marker that controls the eye option on the vehicle, and it must go
        -- from 'accepted' back to 'open'. Otherwise he can never cancel his
        -- own order again.
        TriggerClientEvent('te_mechanic:towReopened', customer.source, plate)
    end

    return true
end

--- The caller learns that his car arrived, unless he towed it himself.
local function tellDelivered(source, customer, plate, workshop)
    if customer.source == source then return end
    TriggerClientEvent('te_mechanic:notify', customer.source, 'inform', 'tow.delivered_customer', plate, workshop.label)
end

-- Delivered vehicle becomes a repair order straight away, so the customer does
-- not have to explain the whole thing again at the counter.
function Towing.deliver(source, plate)
    plate = Const.Plate(plate)
    if not plate then return nil, 'general.internal_error' end

    local request = pending[plate]
    if not request or not request.workshop then return nil, 'order.not_found' end

    -- Only whoever accepted may deliver, and only on duty. Otherwise
    -- anyone could "deliver" any accepted order.
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or request.mechanic ~= xPlayer.identifier then
        return nil, 'order.not_yours'
    end

    if not Permissions.isOnDuty(xPlayer.job, request.workshop) then
        return nil, 'general.not_on_duty'
    end

    -- Delivered means: the car is at the workshop, as the client's check says
    -- (Const.DeliveryPoints, 'deliverDistance'), and the mechanic is with it.
    local workshop = Config.Workshops[request.workshop]
    local entity = workshop and vehicleNear(source, plate, 50.0)
    local nearest
    if entity then
        local at = GetEntityCoords(entity)
        for _, point in ipairs(Const.DeliveryPoints(workshop)) do
            local distance = #(at - point)
            if not nearest or distance < nearest then nearest = distance end
        end
    end
    if not nearest or nearest > ((Config.Towing and Config.Towing.deliverDistance) or 25.0) + 10.0 then
        return nil, 'tow.deliver_too_far'
    end

    -- Taken off the list BEFORE anything waits on the database: a second call
    -- for the same tow finds nothing and cannot add the fee twice.
    pending[plate] = nil

    -- The management still has the row of the accepted order.
    tellOthers(request, 'te_mechanic:towExpired', source)

    -- ONE ORDER PER PLATE - here too.
    --
    -- Creating the order blindly, without asking whether one already runs
    -- for the vehicle, would leave two active orders for one plate, and
    -- 'Repository.openForPlate' returns ANY one of them - exactly the basis
    -- 'Lifecycle.continuableTow' and 'Custody.unclaim' work on.
    --
    -- Delivered is still delivered: the car is in the workshop, and the
    -- tow order disappears from the list. Leaving it would make the
    -- mechanic read the same refusal every two seconds (watchDelivery keeps
    -- running).
    local running = Repository.openForPlate(plate)

    if running then
        pending[plate] = nil

        -- If the running order belongs to THIS workshop and is not
        -- finished yet, it gets the towing fee as a line. So it is not
        -- lost, and still no second order is created - the same idea as
        -- continuing an order.
        local mergeable = running.workshop == request.workshop
            and (running.state == Const.OrderState.OPEN
                or running.state == Const.OrderState.ACCEPTED
                or running.state == Const.OrderState.WORKING)

        if mergeable then
            local steps = {}

            -- Via 'pairs' and copied into a list: the order went through
            -- JSON.
            for _, step in pairs(running.steps or {}) do
                if type(step) == 'table' then steps[#steps + 1] = step end
            end

            steps[#steps + 1] = Order.towStep(request.fee)

            Repository.update(running, {
                steps = steps,
                price = (tonumber(running.price) or 0) + request.fee,
            })

            -- Whoever called the tow agreed to its fee; for somebody else's
            -- order it waits for that customer's consent like any other line.
            if running.customer == request.customer then
                Repository.approve(running, (Repository.approved(running) or 0) + request.fee)
            end

            if request.keyConsent then Repository.update(running, { key_consent = 1 }) end

            Log.debug('%s delivered - order #%d was already running, the towing fee ' ..
                'is now on it', plate, running.id)

            TriggerClientEvent('te_mechanic:notify', source, 'inform',
                'tow.added_to_order', tostring(running.id))
        else
            Log.debug('%s delivered, but order #%d (%s, %s) is already running - ' ..
                'no new order, the towing fee is dropped',
                plate, running.id, tostring(running.workshop), tostring(running.state))

            TriggerClientEvent('te_mechanic:notify', source, 'warning',
                'tow.order_exists', tostring(running.id))
        end

        Custody.claim(running)
        WorkshopKey.refreshSoon(plate)

        local waiting = TE.getPlayerByIdentifier(request.customer)
        if waiting then
            TriggerClientEvent('te_mechanic:towDone', waiting.source, plate)
            tellDelivered(source, waiting, plate, workshop)
        end

        return running
    end

    pending[plate] = nil

    -- The customer's marker must go: it hides the option on the vehicle,
    -- and the order is done.
    local customer = TE.getPlayerByIdentifier(request.customer)
    if customer then
        TriggerClientEvent('te_mechanic:towDone', customer.source, plate)
    end

    -- The order gets the towing fee as a LINE, not just as a price. Two
    -- reasons:
    --
    --   The invoice recomputes from the finished steps
    --   ('Pricing.completedValue') - an amount only in 'price' falls out.
    --
    --   And the customer should see on the invoice what he pays for. This
    --   order becomes the repair order right away (Lifecycle.create
    --   continues it), and then the trip is a line of its own above the
    --   repair.
    local order = Repository.create({
        workshop = request.workshop,
        plate    = plate,
        customer = request.customer,
        type     = Const.OrderType.TOW,
        state    = Const.OrderState.ACCEPTED,
        steps    = { Order.towStep(request.fee) },
        price    = request.fee,
    })

    if not order then
        pending[plate] = request
        return nil, 'general.internal_error'
    end

    if order then
        Repository.update(order, { mechanic = request.mechanic })

        -- The caller agreed to the fee when he asked for the tow.
        Repository.approve(order, request.fee)
        if request.keyConsent then Repository.update(order, { key_consent = 1 }) end

        -- The car is now at the workshop. From here it belongs to the
        -- workshop garage, even while it is still in the hall - otherwise it
        -- would be back in the customer's garage after a restart, and the
        -- towing would have been for nothing.
        --
        -- Here and not only at the estimate: between delivery and order lie
        -- reading out and computing, and exactly then the car is least
        -- secured.
        Custody.claim(order)

        if customer then tellDelivered(source, customer, plate, workshop) end
    end

    return order
end

-- The expiry into the impound. SWITCHED OFF by default.
--
-- Meant as a safety net: if nobody accepts the order at night, the impound
-- fetches the vehicle instead of leaving it at the roadside. In practice it
-- was the opposite - the player's car was taken and stored for a fee just
-- because no workshop was staffed.
--
-- Now the order stays until someone accepts it - even for hours. If the
-- customer decides before that he no longer needs it, he withdraws it
-- himself (Towing.cancel, eye option on the vehicle).
--
-- The code stays: 'towTimeoutMinutes = 0' is the switch, and whoever wants
-- the fallback back sets a number of minutes there. A deleted function
-- would be harder to bring back than one that does nothing.
function Towing.expire()
    local timeout = (Config.Fallback.towTimeoutMinutes or 0) * 60

    -- 0 means NEVER. Not "immediately": without this line every open order
    -- would be older than 0 seconds at the next maintenance run and thus
    -- in the impound immediately - exactly the opposite of what the value
    -- should say.
    if timeout <= 0 then return end

    for plate, request in pairs(pending) do
        if not request.workshop and (os.time() - request.requestedAt) > timeout then
            local impounded = Garage.impound(plate,
                L('tow.impound_reason'), Config.Pricing.towingFee, nil)

            local customer = TE.getPlayerByIdentifier(request.customer)
            if customer then
                -- Two different messages, because they are two different
                -- results. 'tow.no_workshop' says "the vehicle goes to the
                -- impound" - that may only show if it actually arrived
                -- there. If it fails (te_garage not running, the vehicle long
                -- in a garage), the car is still where it was, and the
                -- customer should learn that instead of looking for it in the
                -- impound.
                TriggerClientEvent('te_mechanic:notify', customer.source, 'warning',
                    impounded and 'tow.no_workshop' or 'tow.expired')
            end

            -- The marker must go, even if nobody ever accepted it: the vehicle
            -- is in the impound now and no longer there.
            tellOthers(request, 'te_mechanic:towExpired', nil)

            pending[plate] = nil
        end
    end
end

--- The workshop that may have its key for this car because it accepted the tow, or nil.
function Towing.keyWorkshop(plate)
    local request = pending[Const.Plate(plate)]
    return request and request.keyConsent and request.workshop or nil
end

--- The plates of all tows a workshop accepted.
function Towing.keyPlates()
    local plates = {}
    for plate in pairs(pending) do
        if Towing.keyWorkshop(plate) then plates[#plates + 1] = plate end
    end
    return plates
end

--- Is a tow order running for this plate that is not delivered yet?
---
--- Needed for the info at the vehicle (server/order/api.lua,
--- 'orderForPlate'). Without it that would say "no order for ...", which is
--- true and still misleading: the order only comes into being at DELIVERY,
--- and while the car is still on its way there is nothing to find. The
--- mechanic could not tell whether the flow is broken or whether it just has
--- not arrived yet.
---
--- ONLY what anyone may know comes back: the workshop the order is for, and
--- whether someone accepted it. No identifier, no phone number - that is
--- what 'forClient' is for.
---
--- @return table|nil { workshop, accepted }
function Towing.pendingFor(plate)
    if type(plate) ~= 'string' then return nil end

    local request = pending[Const.Plate(plate)]
    if not request then return nil end

    return {
        workshop = request.workshop or request.target,
        accepted = request.workshop ~= nil,
    }
end

--- NOT 'nil' (any kind) but 'legal' - and thus the same set that is in the
--- workshop choice ('acceptsTow').
---
--- Otherwise a staffed illegal workshop would count as "someone is there"
--- although the customer cannot call it: the choice would be empty and the
--- info would still say someone is on duty.
function Towing.isAnyoneOnDuty()
    return anyWorkshopStaffed(Const.WorkshopKind.LEGAL)
end

--- The workshop choice for the customer. Display only - choosing does not
--- mean calling yet, the check happens on the call.
TE.callback.registerCb('te_mechanic:towWorkshops', function(source, cb)
    local payload, reason = Towing.workshops(source)
    local fee = Economy.towingFee()
    if payload and not fee then return cb({ ok = false, reason = 'economy.no_price' }) end

    cb(payload and { ok = true, workshops = payload.workshops, share = payload.share, fee = fee }
        or { ok = false, reason = reason })
end)

TE.callback.registerCb('te_mechanic:requestTow', function(source, cb, plate, coords, workshopId)
    if type(plate) ~= 'string' or type(coords) ~= 'table' or type(workshopId) ~= 'string' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local request, reason = Towing.request(source, plate, coords, workshopId)
    cb(request and { ok = true, request = forClient(request) } or { ok = false, reason = reason })
end)

TE.callback.registerCb('te_mechanic:acceptTow', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb({ ok = false, reason = 'general.internal_error' }) end

    local request, reason = Towing.accept(source, plate)
    cb(request and { ok = true, request = forClient(request) } or { ok = false, reason = reason })
end)

TE.callback.registerCb('te_mechanic:cancelTow', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb({ ok = false, reason = 'general.internal_error' }) end

    local ok, reason = Towing.cancel(source, plate)
    cb(ok and { ok = true } or { ok = false, reason = reason })
end)

TE.callback.registerCb('te_mechanic:abortTow', function(source, cb, plate)
    local ok, reason = Towing.abort(source, plate)
    cb({ ok = ok == true, reason = reason })
end)

TE.callback.registerCb('te_mechanic:rejectTow', function(source, cb, plate)
    local ok, reason = Towing.reject(source, plate)
    cb({ ok = ok == true, reason = reason })
end)

TE.callback.registerCb('te_mechanic:reassignTow', function(source, cb, plate, workshopId)
    if type(plate) ~= 'string' or type(workshopId) ~= 'string' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local ok, reason = Towing.reassign(source, plate, workshopId)
    cb(ok and { ok = true } or { ok = false, reason = reason })
end)

TE.callback.registerCb('te_mechanic:releaseTow', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb({ ok = false, reason = 'general.internal_error' }) end

    local ok, reason = Towing.release(source, plate)
    cb(ok and { ok = true } or { ok = false, reason = reason })
end)

--- What the tablet shows: the open orders, the own accepted one and, for the
--- management, those its colleagues accepted.
---
--- Two reasons why this is a server call and not a client table:
--- 'te_mechanic:towRequest' only comes at the moment of the call, so a
--- mechanic going on duty later sees nothing - and a resource restart wipes
--- on the client what keeps running on the server.
TE.callback.registerCb('te_mechanic:listTows', function(source, cb)
    local xPlayer = TE.getPlayer(source)
    local workshopId = xPlayer and xPlayer.job and xPlayer.job.name

    if not workshopId or not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.not_on_duty' })
    end

    local list = {}
    local carrying = nil
    local isBoss = Permissions.isBoss(xPlayer.job, workshopId)

    for _, request in pairs(pending) do
        local ownedByMe = request.mechanic == xPlayer.identifier

        -- Only what is for this workshop. An order for the workshop next
        -- door is not in this tablet.
        -- Rejected orders only disappear for the workshop that rejected.
        -- Without this line the request would be back on the board after the
        -- next login - 'listTows' builds the list fresh from 'pending' and
        -- does not know the cleared markers.
        local rejected = request.rejectedBy and request.rejectedBy[workshopId]

        local forUs = (request.target == nil or request.target == workshopId)
            and not rejected

        local colleagues = isBoss and not ownedByMe and request.workshop == workshopId

        if colleagues or (forUs and (not request.workshop or ownedByMe)) then
            list[#list + 1] = colleagues and forManagement(request) or forClient(request)

            if ownedByMe then carrying = request.plate end

            -- Whoever sees the order now should also learn when it is gone.
            -- Without that his marker stays once someone else accepts.
            remember(request, source)
        end
    end

    cb({ ok = true, requests = list, carrying = carrying })
end)

TE.callback.registerCb('te_mechanic:deliverTow', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb({ ok = false, reason = 'general.internal_error' }) end

    local order, reason = Towing.deliver(source, plate)
    cb(order and { ok = true, order = order } or { ok = false, reason = reason })
end)

exports('IsWorkshopStaffed', function(kind)
    return anyWorkshopStaffed(kind)
end)

-- Since the customer picks his workshop, this way needs one too:
-- 'data.workshop'. If it is missing, it falls back to the nearest staffed
-- workshop - a foreign resource should not have to know what our
-- workshops are called.
--
-- → the request, or false and the reason: a leading nil would drop the reason on the way out.
exports('CreateOrder', function(data)
    if type(data) ~= 'table' then return false, 'general.internal_error' end

    local workshopId = data.workshop

    if not workshopId or not Config.Workshops[workshopId] then
        for id in pairs(Config.Workshops) do
            -- 'acceptsTow' here too: the fallback should not hit a workshop
            -- the customer could not call himself.
            if acceptsTow(id) and #staffOf(id) > 0 then workshopId = id break end
        end
    end

    local request, reason = Towing.request(data.source, data.plate, data.coords, workshopId)
    return request or false, reason
end)
