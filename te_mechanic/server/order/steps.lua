Steps = {}

--- Every refusal of the step handling runs through here - including the line
--- it came from. A 'general.internal_error' for the player says nothing; the
--- line number says everything.
---
--- Called as 'return nil, fail(...)', not as 'return fail(...)': the second
--- is a tail call, the caller's frame is then gone and 'getinfo(2)' names the
--- line in api.lua instead of the one here.
local function fail(reason)
    if Config.Debug then
        local where = debug.getinfo(2, 'Sl')

        Log.debug('Step refused: %s (%s:%d)', tostring(reason),
            where and where.short_src or '?', where and where.currentline or 0)
    end

    return reason
end

--- Does the config know this part?
---
--- There is ONE storage per workshop - the shelf does not decide where a
--- part lies, only which shelf the mechanic walks to (client/work/carry.lua).
---
--- What remains as a check is the actual question: is the part in
--- Config.Parts at all? An item missing there does not belong in the
--- storage.
local function knownPart(item)
    return Config.Parts[item] ~= nil
end

-- Take every part the step needs. If one of them is missing, everything already
-- taken goes back - a half booked step leaves the storage wrong and the work
-- undone.
local function takeParts(workshopId, step)
    local taken = {}
    local count = 0

    for item, amount in pairs(step.parts or {}) do
        if not knownPart(item) or not Inventory.takePart(workshopId, item, amount) then
            -- WITH the reason: 'unknown part' and 'storage empty' look the same
            -- to the caller (both 'false, item'), but lead to very different
            -- follow-up questions.
            -- An empty storage is daily business; a part missing from Config.Parts needs the admin.
            local report = knownPart(item) and Log.debug or Log.warn
            report('Part %s x%d for %s cannot be booked (%s) - returning %d already taken',
                tostring(item), amount, tostring(step.service),
                knownPart(item) and 'storage empty' or 'part is not in Config.Parts',
                count)

            for takenItem, takenCount in pairs(taken) do
                Inventory.returnPart(workshopId, takenItem, takenCount)
            end

            return false, item
        end

        taken[item] = amount
        count = count + 1
    end

    Log.debug('%d part items for %s booked from the storage of %s',
        count, tostring(step.service), workshopId)
    return true
end

-- Wax and sealant come from the storage like every part, but cannot be
-- grabbed there by name alone: the three tiers are the same item and only
-- differ in 'metadata.tier'. Booked like a part - taken at start, put back
-- into the shelf on reset.
local function consumableOf(step)
    local service = Pricing.findService(step.service)
    return service and service.consumes or nil
end

local function takeConsumable(workshopId, step)
    local consumes = consumableOf(step)
    if not consumes then return true end

    if not knownPart(consumes.item) then return false, consumes.item end

    local ok, metadata = Inventory.takeTieredPart(workshopId, consumes.item, consumes.tier)
    if not ok then return false, consumes.item end

    step.consumed = metadata or { tier = consumes.tier }
    return true
end

local function returnConsumable(workshopId, step)
    local consumes = consumableOf(step)
    if not consumes or not step.consumed then return end

    if not knownPart(consumes.item) then return end

    if not Inventory.returnTieredPart(workshopId, consumes.item,
        step.consumed, consumes.tier)
    then
        Log.error('%s: %s (%s) could not go back into storage - storage full?',
            workshopId, consumes.item, tostring(consumes.tier))
    end

    step.consumed = nil
end

--- Parts back into storage. If that fails, the storage is full - and the
--- part is gone, because it was already taken.
---
--- No rollback helps against that (the part exists nowhere any more), only a
--- loud message: without it material disappears and nobody knows why the
--- stock is off.
local function returnParts(workshopId, step)
    for item, count in pairs(step.parts or {}) do
        if knownPart(item) and not Inventory.returnPart(workshopId, item, count) then
            Log.error('%s: %dx %s could not go back into storage - storage full? ' ..
                'The part is lost.', workshopId, count, item)
        end
    end
end

--- What a part is called in a message.
---
--- 'mech_clearcoat' says nothing to a mechanic; Config.Parts has a
--- readable label. If the label is missing, the item name stays - a
--- technical name is better than none.
local function partLabel(item)
    local part = Config.Parts[item]
    return (part and part.label) or item
end

--- What the storage lacks for this step, as a readable sentence. nil means:
--- everything is there.
---
--- This is the PRE-CHECK. With the taking itself as the only check, part by
--- part, it stops at the first missing one. Two consequences:
---
---   1. A paint job needs paint, primer and clear coat. Only the first
---      missing one would be reported. Whoever restocked it would be back
---      at the next attempt, with the next line.
---   2. If the third part fails, the first two are already taken and must
---      go back. If returning them fails (shelf full), the material is
---      gone - for a step that never ran.
---
--- Both go away when counting first and then taking. The taking still stays
--- the authority: between counting and booking a second mechanic can take
--- the last part, and only 'RemoveItem' decides that.
local function shortOfParts(workshopId, step)
    local names = {}

    for item, count in pairs(step.parts or {}) do
        local stocked = knownPart(item) and Inventory.stashCount(workshopId, item) or 0

        if stocked < count then
            names[#names + 1] = ('%dx %s'):format(count - stocked, partLabel(item))
        end
    end

    local consumes = consumableOf(step)
    if consumes then
        local stocked = knownPart(consumes.item)
            and Inventory.tieredCount(workshopId, consumes.item, consumes.tier) or 0

        if stocked < 1 then names[#names + 1] = partLabel(consumes.item) end
    end

    if #names == 0 then return nil end

    table.sort(names)
    return table.concat(names, ', ')
end

--- The same for the case that taking fails although the stock is enough.
---
--- Then it is not the stock: a part without a shelf (Config.Parts,
--- 'area'), a shelf ox_inventory does not know, or a second mechanic who
--- grabbed it between counting and booking. Then what the step needs is
--- reported - a message without content would be worse (the text
--- 'missing in storage: %s' must always get an argument).
local function missingForStep(workshopId, step)
    local short = shortOfParts(workshopId, step)
    if short then return short end

    local names = {}
    for item in pairs(step.parts or {}) do names[#names + 1] = partLabel(item) end

    local consumes = consumableOf(step)
    if consumes then names[#names + 1] = partLabel(consumes.item) end

    if #names == 0 then return '?' end

    table.sort(names)
    return table.concat(names, ', ')
end

--- The step this mechanic may work on - or the reason why not.
---
--- With the VALUES it failed on. 'not your order' alone helps nobody: the
--- question is always whose it is then and who is asking.
--- 'resume' means: an order reported as FINISHED may be reopened. Only
--- 'Steps.start' uses it, and only because exactly this way is intended -
--- shared/order.lua explicitly lets 'done' go back to 'working'.
---
--- Without it every step of a finished order is refused: if billing gets
--- stuck, the order sits on 'done' - and then neither a skipped step could
--- be caught up nor the chain started. Billed and cancelled stay closed:
--- there the order really is off the table.
--- 'asManagement' is EXPLICITLY not reachable from the client.
---
--- There is exactly one caller that sets it: 'Lifecycle.release', when the
--- workshop management releases someone else's order and its running step
--- has to be reset. The step buttons themselves stay reserved for the
--- assigned mechanic - by design, steps are hands-on work on the vehicle.
local function accessibleStep(source, orderId, index, resume, asManagement)
    local function no(reason, detail, ...)
        Log.debug('Step %s of order %s for source %s refused: %s%s',
            tostring(index), tostring(orderId), tostring(source), reason,
            detail and (' - ' .. detail:format(...)) or '')
        return nil, nil, reason
    end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return no('general.internal_error', 'player not found') end

    local order = Repository.get(orderId)
    if not order then return no('order.not_found') end

    if order.mechanic ~= xPlayer.identifier
        and not (asManagement and Permissions.isBoss(xPlayer.job, order.workshop))
    then
        return no('order.not_yours', 'belongs to %s, asked by %s',
            tostring(order.mechanic), tostring(xPlayer.identifier))
    end

    -- A billed or cancelled order is closed, one reported as finished only
    -- for everything except starting (see 'resume').
    --
    -- Without this check a step could still be reset and restarted after
    -- billing - the invoice was out, the order kept changing, and it was
    -- never billed a second time.
    if order.state == Const.OrderState.BILLED
        or order.state == Const.OrderState.CANCELLED
        or (order.state == Const.OrderState.DONE and not resume)
    then
        return no('order.closed', 'order is in state %s', tostring(order.state))
    end

    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then
        return no('general.not_on_duty', 'workshop %s, job %s grade %s',
            tostring(order.workshop), tostring(xPlayer.job and xPlayer.job.name),
            tostring(xPlayer.job and xPlayer.job.grade))
    end

    local step = Order.stepAt(order, index)
    if not step then return no('general.internal_error', 'step does not exist') end

    -- Nobody works on a FEE.
    --
    -- The towing fee is a line in the order (Order.towStep) and is finished
    -- from the start - the towing happened before the order existed. It has
    -- no station, no duration and no part: starting, resetting or skipping
    -- would yield nothing.
    --
    -- The three ways reject a FINISHED step anyway, but here is the reason -
    -- and every further step command inherits it without anyone having to
    -- think about it.
    if Order.isFee(step) then
        return no('order.closed', 'step %d is a fee, not work', index)
    end

    return order, step
end

--- Is the mechanic at the order's vehicle? Work is done at the car, so the car
--- has to be there and he near it; the reach is generous (lag, long vehicles).
local function atVehicle(source, order, reach)
    return Permissions.standsAt(source, order.plate, reach)
end

--- The shortest time a step can take, in seconds: a share of its duration. The
--- client plays the whole duration between start and finish, so a finish that
--- comes much earlier did not do the work.
function Steps.minimumSeconds(step)
    local duration = tonumber(step and step.duration) or 0
    local share = tonumber(Config.WorkGuard.minStepShare) or 0
    return math.floor(duration / 1000 * share)
end

--- Has enough time passed since the step started? A step started before this
--- check existed has no start time and is let through.
function Steps.longEnough(step, now)
    local started = tonumber(step and step.startedAt)
    if not started then return true end
    return (now or os.time()) - started >= Steps.minimumSeconds(step)
end

-- Reuse the same permission and order-state checks for network installations.
-- The caller receives the server's step/value, never a client-supplied service.
function Steps.installable(source, orderId, index)
    local order, step, reason = accessibleStep(source, orderId, index)
    if not order then return nil, nil, reason end
    if step.state ~= Const.StepState.ACTIVE then
        return nil, nil, 'general.internal_error'
    end
    return order, step
end

function Steps.start(source, orderId, index)
    local order, step, reason = accessibleStep(source, orderId, index, true)
    if not order then return nil, fail(reason) end

    Log.debug('Start step %d (%s) of order #%d, state %s',
        index, tostring(step.service), order.id, tostring(step.state))

    -- BLOCKED counts like PENDING.
    --
    -- BLOCKED means exactly one thing: the start failed on the stock.
    -- Nothing was taken, so there is nothing to roll back - and the natural
    -- way out is to restock and start again (without a pointless reset that
    -- would return parts that were never taken).
    -- A step that is already RUNNING gets its own reason.
    --
    -- This happens when the mechanic loses the connection while a step runs:
    -- the step stays 'active', and after reconnecting a generic
    -- 'general.internal_error' would be a dead end.
    --
    -- The case is now cleaned up on disconnect (see 'Steps.releaseOrphaned'
    -- below). The own reason stays anyway: it names the way out when a step
    -- gets stuck some other way.
    if step.state == Const.StepState.ACTIVE then
        return nil, fail('step.already_active')
    end

    if step.state ~= Const.StepState.PENDING and step.state ~= Const.StepState.BLOCKED then
        return nil, fail('general.internal_error')
    end

    if not atVehicle(source, order, Config.WorkGuard.startReach) then
        return nil, fail('step.too_far')
    end

    -- NOT 'return nil, fail(...), missing': a function call that is not in
    -- last position is truncated to ONE value. What came back was then
    -- 'nil, missing' - the item name ended up as the reason, and the
    -- client showed 'mech_oil' as the error message.
    --- The step stays put, with a reason.
    ---
    --- 'step.blocked' is stored in the order and thus also in the tablet:
    --- whoever expands the step sees what is missing without asking. 'steps'
    --- is already JSON, the field costs no schema change.
    local function blocked(short)
        step.state = Const.StepState.BLOCKED
        step.blocked = short or missingForStep(order.workshop, step)
        Repository.saveSteps(order)

        Log.debug('Step %d (%s) of order #%d blocked - missing in storage: %s',
            index, tostring(step.service), order.id, tostring(step.blocked))

        return nil, 'step.part_missing', step.blocked
    end

    -- COUNT first, THEN take. Without the pre-check the taking was the
    -- check, and it stops at the first missing part - with returning the
    -- already taken ones as a side effect.
    if (next(step.parts or {}) or consumableOf(step)) and not Inventory.storageReadable(order.workshop) then
        return nil, fail('step.storage_unavailable')
    end

    local short = shortOfParts(order.workshop, step)
    if short then return blocked(short) end

    local ok = takeParts(order.workshop, step)
    if not ok then return blocked() end

    local hasItem = takeConsumable(order.workshop, step)
    if not hasItem then
        returnParts(order.workshop, step)
        return blocked()
    end

    -- The step runs: what held it up is resolved and no longer belongs in
    -- the order.
    step.blocked = nil
    step.state = Const.StepState.ACTIVE
    step.startedAt = os.time()

    -- From here a booked part hangs on this connection. If it is lost,
    -- 'playerDropped' clears the step again.
    Steps.remember(source, order.mechanic)

    if order.state == Const.OrderState.ACCEPTED then
        Repository.update(order, { state = Const.OrderState.WORKING })
    end

    -- A reopened order goes back to work.
    --
    -- Without this line it would stay on 'done', and already finishing the
    -- same step ('Steps.finish' asks WITHOUT 'resume') would run into
    -- 'order.closed': the step would be started, the part booked and never
    -- finishable. 'done -> working' is in shared/order.lua.
    if order.state == Const.OrderState.DONE then
        Log.debug('Order #%d was reported finished and is reopened for step %d',
            order.id, index)
        Repository.update(order, { state = Const.OrderState.WORKING })
    end

    Repository.saveSteps(order)
    return order, step
end

--- What a finished service does to the vehicle, as far as the server does it:
--- reset wear, enter tuning, paint protection, VIN, inspection sticker.
---
--- Public and without an order behind it, because there are two callers: the
--- finished work step and the admin direct install (/admintuning). Both
--- should do the same - otherwise the admin way sooner or later has other
--- side effects than the real one, and nobody notices exactly that.
---
--- 'workshopId' may be nil: the inspection sticker needs a workshop,
--- nothing else does.
function Steps.applyEffects(plate, serviceId, value, workshopId, report)
    local service = Pricing.findService(serviceId)
    if not service then return nil end

    if Config.Wear.enabled then
        if service.resets then
            -- Billed per piece also means: credited per piece.
            --
            -- 'perUnit' creates one step PER affected part
            -- (Repair.buildSteps) - four burst tyres are four steps and
            -- four tyres from storage. If each of them set the whole wear
            -- to zero, the first would be free and the other three
            -- pointless.
            --
            -- A quarter, because a car has four wheels and 'tire' is the
            -- only service with 'perUnit' AND 'resets'. If a second one
            -- comes along, the share belongs on the service.
            if service.perUnit then
                Wear.reduce(plate, service.resets, 0.25)
            else
                Wear.reset(plate, service.resets)
            end
        end

        -- Which core part this service restores.
        --
        -- Normally the one with the same name. 'repairsCore' says it
        -- explicitly - for services named differently from the part, e.g.
        -- 'engine_overhaul'. 'keepsWear' suppresses it for those that only
        -- fix the acute damage and leave the wear.
        local core = service.repairsCore
            or (not service.keepsWear and Config.Wear.coreParts[serviceId] and serviceId)

        if core then Wear.repairCore(plate, core) end

        -- Paint damage. Without this 'wear.paint' would stay forever: it is
        -- stored with math.max (server/modules/repair.lua), and no other
        -- service lowers it again.
        if service.resetsPaint then Wear.resetPaint(plate) end
    end

    if service.protection then
        return Protection.grant(plate, service)
    end

    if service.tuning then
        return TuningStore.applyService(plate, service, value)
    end

    -- Without a row in the vehicle table there is no number that could be
    -- changed. '{ vin = nil }' would be a result, so the step would count
    -- as done and be billed. Lifecycle.create rejects such orders; this
    -- catches a vehicle that disappeared from the registration afterwards.
    if service.changesVin then
        local vin = Illegal.changeVin(plate)
        if not vin then return nil, 'order.needs_registration' end

        return { kind = 'vin', vin = vin }
    end

    if not Config.Inspection.enabled then return nil end

    if service.inspects and workshopId then
        local validUntil, reason, details = Inspection.perform(plate, report or {}, workshopId)

        -- A FAILED inspection is a result: it was inspected, and the fee is
        -- due. A vehicle without registration, on the other hand, never got a
        -- sticker - that is a failure.
        --
        -- 'general.no_permission' belongs in the same group: a workshop that
        -- may not issue a real sticker (Config.Inspection.legalOnly) did not
        -- inspect and found nothing. Otherwise the step would count as done,
        -- the fee would be due, and the mechanic would see "failed".
        if reason == 'order.needs_registration'
            or reason == 'general.no_permission'
        then
            return nil, reason
        end

        -- The plate goes along: the client logs a refusal without a list of
        -- defects, and without the plate it would only say THAT one came.
        return {
            kind = 'inspection', plate = plate,
            validUntil = validUntil, reason = reason, details = details,
        }
    end

    -- The forgery knows no "failed". If no date comes back, no sticker is
    -- in the database - the step must not count as finished and the
    -- forgery must not be paid.
    if service.forges and workshopId then
        local validUntil, reason = Inspection.forge(plate, workshopId)
        if not validUntil then return nil, reason or 'order.needs_registration' end

        return { kind = 'forgery', validUntil = validUntil }
    end

    return nil
end

local function applyServiceEffects(order, step, report)
    return Steps.applyEffects(order.plate, step.service, step.value, order.workshop, report)
end

--- Whether this service has a server-side effect at all. Only then does an
--- empty result mean "failed" - for a pure add-on part it means "nothing to
--- enter here".
local function hasServerEffect(service)
    if not service then return false end

    return service.protection ~= nil or service.tuning ~= nil
        or service.changesVin == true or service.forges == true
end

function Steps.finish(source, orderId, index, report)
    local order, step, reason = accessibleStep(source, orderId, index)
    if not order then return nil, fail(reason) end

    Log.debug('Step %d (%s) of order #%d is being finished, state before %s',
        index, tostring(step.service), order.id, tostring(step.state))

    if step.state ~= Const.StepState.ACTIVE then
        return nil, fail('general.internal_error')
    end

    if not atVehicle(source, order, Config.WorkGuard.finishReach) then
        return nil, fail('step.too_far')
    end

    if not Steps.longEnough(step) then
        Log.warn('Step %d of order #%d finished by %s after %ds, at least %ds expected',
            index, order.id, tostring(source), os.time() - (tonumber(step.startedAt) or 0),
            Steps.minimumSeconds(step))
        return nil, fail('step.too_fast')
    end

    -- Enter first, THEN tick off. The other way round the step would be
    -- 'finished' and billed even if the wax never reached the database -
    -- the consumable gone, nothing happened on the vehicle, and nobody
    -- noticing.
    local effect, failure = applyServiceEffects(order, step, report)
    local service = Pricing.findService(step.service)

    -- 'failure' also counts for a service that otherwise needs no
    -- result: the effect then says explicitly that it failed.
    if not effect and (failure or hasServerEffect(service)) then
        -- The step stays active: the mechanic can finish it again or
        -- reset it, and the part is still booked.
        Log.debug('Effect of %s on %s did not happen (%s) - step stays active',
            tostring(step.service), tostring(order.plate), tostring(failure or '-'))

        return nil, fail(failure or 'step.install_failed')
    end

    -- The effect waited on the database. If the order was cancelled or the step
    -- reset meanwhile, its parts are already back in storage: it must not count.
    if step.state ~= Const.StepState.ACTIVE or order.state == Const.OrderState.CANCELLED
        or order.state == Const.OrderState.BILLED then
        Log.warn('Step %d of order #%d changed while it was being finished (%s, order %s)',
            index, order.id, tostring(step.state), tostring(order.state))
        return nil, fail('order.closed')
    end

    step.state = Const.StepState.DONE
    step.startedAt = nil
    Repository.saveSteps(order)

    Steps.logToServiceBook(order, step, service, report)

    return order, step, effect
end

local function seatedIn(source, plate)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end

    local vehicle = GetVehiclePedIsIn(ped, false)
    if not vehicle or vehicle == 0 then return false end

    return Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate)
end

local function mobileService(step)
    local service = Pricing.findService(step.service)
    if not service or type(service.mobile) ~= 'table' then return nil end
    return service
end

function Steps.mobileSteps(source, plate)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(plate) ~= 'string' then return {} end

    local order = Repository.openForPlate(plate)
    if not order or order.mechanic ~= xPlayer.identifier then return {} end

    local list = {}
    for index, step in ipairs(order.steps or {}) do
        local service = mobileService(step)
        if service and (step.state == Const.StepState.PENDING or step.state == Const.StepState.BLOCKED) then
            list[#list + 1] = {
                orderId = order.id,
                index = index,
                service = step.service,
                label = service.label,
                kind = service.mobile.kind,
            }
        end
    end

    return list
end

function Steps.installMobile(source, orderId, index)
    local order, step, reason = accessibleStep(source, orderId, index, true)
    if not order then return nil, fail(reason) end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer or not Permissions.canTune(xPlayer.job) then return nil, fail('general.no_permission') end

    local service = mobileService(step)
    if not service then return nil, fail('mobile.not_mobile') end

    if step.state ~= Const.StepState.PENDING and step.state ~= Const.StepState.BLOCKED then
        return nil, fail('step.already_active')
    end

    if not seatedIn(source, order.plate) then return nil, fail('mobile.not_seated') end

    local tuning = service.tuning
    local current = Config.Tuning.enabled and TuningStore and TuningStore.get(order.plate) or nil
    if not current then return nil, fail('step.tuning_unavailable') end

    for _, feature in ipairs(tuning and tuning.requires or {}) do
        if current[feature] ~= true then return nil, fail('catalog.requires_' .. feature) end
    end

    local module = Inventory.takeModule(source, service.mobile.item, service.mobile.kind)
    if not module then return nil, fail('mobile.no_module') end

    local previous = step.state
    step.state = Const.StepState.ACTIVE

    local effect, failure = applyServiceEffects(order, step, nil)
    if not effect then
        step.state = previous
        Inventory.returnModule(source, service.mobile.item, module)
        Log.debug('Mobile install %s on %s failed (%s), module returned',
            tostring(step.service), tostring(order.plate), tostring(failure or '-'))
        return nil, fail(failure or 'step.install_failed')
    end

    step.state = Const.StepState.DONE
    step.blocked = nil
    step.mobile = true

    if order.state == Const.OrderState.ACCEPTED or order.state == Const.OrderState.DONE then
        Repository.update(order, { state = Const.OrderState.WORKING })
    end

    Repository.saveSteps(order)
    Steps.logToServiceBook(order, step, service, nil)

    Log.debug('Mobile install: %s on %s (order #%d, step %d) by %s',
        tostring(step.service), tostring(order.plate), order.id, index, xPlayer.getName())

    return order, step, effect
end

--- Writes the entry into the service book.
---
--- Without it the service book would be a window that always stays empty -
--- although it is the actual point when buying a used car.
---
--- The illegal workshop writes nothing into it. That is exactly its product
--- ('skipServiceBook').
--- How many not yet saved metres a client may send along for the service
--- book entry. The same limit as MAX_METERS_PER_REPORT in
--- server/vehicle/lifecycle.lua.
local MAX_UNSAVED_METERS = 50000

function Steps.logToServiceBook(order, step, service, report)
    if not service or service.skipServiceBook then return end
    if not Config.ServiceBookEntries or Config.ServiceBookEntries <= 0 then return end

    local vehicle = Db.vehicle(order.plate)
    if not vehicle then return end

    -- For maintenance the exchanged parts go into the book, otherwise the
    -- service itself. An oil change should show 'oil' and not the service
    -- label - that way it reads like a service record when buying used.
    local parts = service.resets
    if type(parts) ~= 'table' then
        parts = { parts or step.label or step.service }
    end

    -- The mileage including what the mechanic has not reported yet.
    --
    -- The database only knows what the clients write - every five
    -- minutes or when leaving the vehicle (client/vehicle/mileage.lua).
    -- Whoever just drove the car onto the lift often still has the
    -- distance in the buffer, and the book would say '0 km'. The client
    -- sends the buffer along with the step; it is believed only up to the
    -- same limit 'te_mechanic:addMileage' applies. It is NOT written here
    -- - the client does that at its next write, otherwise the distance
    -- would count twice.
    local unsaved = math.floor(tonumber(type(report) == 'table' and report.unsavedMeters) or 0)
    unsaved = math.max(0, math.min(unsaved, MAX_UNSAVED_METERS))

    local km = math.floor(((vehicle.mileage or 0) + unsaved) / 1000)

    Db.appendServiceLog(order.plate, {
        at    = os.time(), -- Unix seconds; the NUI shows the player's zone
        km    = km,
        parts = parts,
        shop  = order.workshop,
    })

    Log.debug('Service book %s: %s at %d km (of which %d m not yet saved)',
        tostring(order.plate), tostring(step.service), km, unsaved)
end

-- Reset puts the step back to pending and returns its parts. Meant for the case
-- where something went wrong mid-step, so nobody gets stuck.
--- MIND THE PARAMETER ORDER.
---
--- 'asManagement' is in FIFTH position, and that is not cosmetic.
--- 'te_mechanic:stepAction' (server/order/api.lua) calls EVERY step handler
--- as 'handler(source, orderId, index, report)' - the fourth parameter comes
--- from the client. If the flag were there, any employee could send an
--- arbitrary 'report = {}' and reset steps on his colleagues' orders. The
--- fourth position therefore stays reserved for the unused 'report'; the
--- client cannot reach the fifth.
---
--- When moving these parameters, look at 'stepActions' there first.
--- The client working on this step stops: the step was taken from it (tablet, management), its parts are back.
local function tellStopped(order, index)
    local mechanic = order.mechanic and TE.getPlayerByIdentifier(order.mechanic)
    if mechanic then TriggerClientEvent('te_mechanic:stepStopped', mechanic.source, order.id, index) end
end

function Steps.reset(source, orderId, index, _report, asManagement)
    local order, step, reason = accessibleStep(source, orderId, index, false, asManagement)
    if not order then return nil, fail(reason) end

    Log.debug('Step %d (%s) of order #%d is being reset, state before %s',
        index, tostring(step.service), order.id, tostring(step.state))

    -- Only what is not finished yet is reset: a running, a blocked or a
    -- skipped step.
    --
    -- A FINISHED step must not be resettable: it would drop out of the
    -- invoice although the work is on the vehicle, and could be restarted
    -- although it was already done.
    if step.state ~= Const.StepState.ACTIVE
        and step.state ~= Const.StepState.BLOCKED
        and step.state ~= Const.StepState.SKIPPED
    then
        return nil, fail(step.state == Const.StepState.DONE and 'step.already_done'
            or 'general.internal_error')
    end

    -- ONLY for a running step. A finished step has its part installed in
    -- the vehicle and its wax on the paint - it is no longer in storage, and
    -- booking it back would create it out of nothing.
    --
    -- Allowing DONE here would enable: start step, finish (service is on the
    -- vehicle), reset (part back in storage, step no longer in the invoice).
    -- Repeatable at will, and the customer gets the work for free.
    if step.state == Const.StepState.ACTIVE then
        returnParts(order.workshop, step)
        returnConsumable(order.workshop, step)
        tellStopped(order, index)
    end

    -- Also the note of what was missing: a reset step is PENDING, and a
    -- 'clear coat missing' on a step that can be started right away is
    -- simply wrong.
    step.blocked = nil
    step.state = Const.StepState.PENDING
    Repository.saveSteps(order)

    return order, step
end

-- Skipping leaves the step undone on purpose - part out of stock, customer in a
-- hurry. It is not billed, because it was not done.
function Steps.skip(source, orderId, index)
    local order, step, reason = accessibleStep(source, orderId, index)
    if not order then return nil, fail(reason) end

    Log.debug('Step %d (%s) of order #%d is being skipped, state before %s',
        index, tostring(step.service), order.id, tostring(step.state))

    if step.state == Const.StepState.DONE then
        return nil, fail('general.internal_error')
    end

    if step.state == Const.StepState.ACTIVE then
        returnParts(order.workshop, step)
        returnConsumable(order.workshop, step)
        tellStopped(order, index)
    end

    step.blocked = nil
    step.state = Const.StepState.SKIPPED
    Repository.saveSteps(order)

    return order, step
end

-- A cancelled order returns what it took - parts AND consumables. Without
-- the second line the wax of a cancelled protection order disappears
-- from storage without a trace, because it was booked out at start and
-- never put back.
function Steps.returnAllParts(order)
    for _, step in ipairs(order.steps or {}) do
        if step.state == Const.StepState.ACTIVE then
            returnParts(order.workshop, step)
            returnConsumable(order.workshop, step)
            step.state = Const.StepState.PENDING
        end
    end
    Repository.saveSteps(order)
end

-- ── Disconnect ──────────────────────────────────────────────────────────
--
-- A work step is booked on the SERVER and completed on the CLIENT. If the
-- client drops in between, the step stays 'active': 'Work.perform' never
-- reaches its 'abort', and nobody else touches it. The part is then booked
-- out of storage, the step can neither be started ('step.already_active')
-- nor finished - the order is stuck.
--
-- Who started which order is stored on the order itself. Only the mapping
-- source -> identifier is kept here: in 'playerDropped' the player may
-- already be gone from the framework depending on handler order, but the
-- number is still there.
local workingFor = {}

--- Sets the started steps of a mechanic back to 'open'.
---
--- The same way 'Lifecycle.release' goes: parts and consumables back into
--- storage, step to PENDING. Only without 'Steps.reset', because there is no
--- source left to ask.
function Steps.releaseOrphaned(identifier)
    local released = 0

    for _, order in ipairs(Repository.byMechanic(identifier)) do
        local touched = false

        -- Via 'pairs' and with 'tonumber': the order went through JSON once,
        -- its keys can be strings.
        for key, step in pairs(order.steps or {}) do
            if type(step) == 'table' and step.state == Const.StepState.ACTIVE then
                returnParts(order.workshop, step)
                returnConsumable(order.workshop, step)

                step.blocked = nil
                step.state = Const.StepState.PENDING

                touched = true
                released = released + 1

                Log.debug('Step %s (%s) of order #%s was still active when %s ' ..
                    'lost the connection - back to open, parts back into storage',
                    tostring(key), tostring(step.service), tostring(order.id),
                    tostring(identifier))
            end
        end

        if touched then Repository.saveSteps(order) end
    end

    return released
end

--- Who is working on a step right now. Set at start, read on disconnect.
function Steps.remember(source, identifier)
    if type(source) == 'number' and type(identifier) == 'string' then
        workingFor[source] = identifier
    end
end

AddEventHandler('playerDropped', function()
    local src = source
    local identifier = workingFor[src]

    workingFor[src] = nil
    if not identifier then return end

    local released = Steps.releaseOrphaned(identifier)

    if released > 0 then
        Log.debug('%d started steps of %s released after disconnect',
            released, tostring(identifier))
    end
end)

function Steps.missingParts(order)
    local missing = {}
    if not Inventory.storageReadable(order.workshop) then return missing end

    for key, count in pairs(Order.requiredParts(order)) do
        local item, tier = Const.SplitPartKey(key)

        if knownPart(item) then
            local stocked = tier
                and Inventory.tieredCount(order.workshop, item, tier)
                or Inventory.stashCount(order.workshop, item)

            if stocked < count then missing[key] = count end
        end
    end
    return missing
end
