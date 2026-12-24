-- The mechanic performs the work. Only the current network owner writes the
-- vehicle natives; the server authorises, finishes and persists that operation.
local leases, sequence = {}, 0
local rollback

local function failed(reason)
    return { ok = false, reason = reason or 'step.install_failed' }
end

local function vehicleFor(source, order, netId, model)
    local vehicle = NetworkGetEntityFromNetworkId(netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) or GetEntityType(vehicle) ~= 2
        or not Const.SamePlate(GetVehicleNumberPlateText(vehicle), order.plate)
        or (model and GetEntityModel(vehicle) ~= model) then
        return nil, 'general.vehicle_not_found'
    end

    local ped = GetPlayerPed(source)
    if ped == 0 or not DoesEntityExist(ped)
        or GetPlayerRoutingBucket(source) ~= GetEntityRoutingBucket(vehicle)
        or #(GetEntityCoords(ped) - GetEntityCoords(vehicle))
            > (Config.VehicleDistance or 4.0) + 3.0 then
        return nil, 'step.too_far'
    end
    return vehicle
end

local function requestOwner(source, vehicle, request)
    local owner = NetworkGetEntityOwner(vehicle)
    local target = owner and owner > 0 and GetPlayerName(owner) and owner or source
    Log.debug('Network install %s on %s: netId %d, network owner server ID %s, run %d',
        tostring(request.serviceId), request.plate, request.netId, tostring(owner), target)

    sequence = sequence + 1
    local token = ('%d:%d:%d'):format(GetGameTimer(), target, sequence)
    request.token = token
    leases[token] = { target = target, deadline = GetGameTimer() + 8000,
        mechanic = source, request = request }
    local answer, done = promise.new(), false
    local function resolve(result)
        if done then
            -- Never retry an ambiguous timeout. If the original writer replies
            -- late, undo its reversible installation on the current owner.
            if type(result) == 'table' and result.ok and result.captured
                and request.action == 'apply' then
                CreateThread(function()
                    rollback(source, { id = request.orderId, plate = request.plate }, request, result.captured)
                end)
            end
            return
        end
        done = true
        leases[token] = nil
        answer:resolve(result)
    end
    SetTimeout(8000, function()
        if not done then resolve(failed('step.network_unavailable')) end
    end)
    local ok, errorMessage = pcall(function()
        CreateThread(function() resolve(TE.callback.await('te_mechanic:installOnOwner', target, request)) end)
    end)
    if not ok then resolve(failed('step.network_unavailable')) end
    local result = Citizen.Await(answer)
    if not ok or type(result) ~= 'table' then
        Log.debug('Network install %s on %s: client %d does not answer (%s)',
            tostring(request.serviceId), request.plate, target, tostring(errorMessage or result))
        return failed('step.network_unavailable')
    end
    return result
end

-- Deferred door/window/headlight repairs stay grouped at the end of the order.
-- Their queue belongs to the server's order, so ownership may change between
-- steps. The flag lives in the existing steps JSON; no SQL migration is needed.
local function repairsAtEnd(order, index)
    local paid, indices = {}, {}
    for i, step in ipairs(order.steps) do
        if i ~= index and step.state ~= Const.StepState.DONE
            and step.state ~= Const.StepState.SKIPPED then return nil, nil end
    end
    for i, step in ipairs(order.steps) do
        local service = Pricing.findService(step.service)
        local what = service and service.restores
        if Installation.deferred[what] and not step.repairApplied
            and (i == index or step.state == Const.StepState.DONE) then
            -- Three windows in one step are three windows (Order.buildSteps).
            paid[what] = (paid[what] or 0) + math.max(1, math.floor(tonumber(step.units) or 1))
            indices[#indices + 1] = i
        end
    end
    return next(paid) and paid or nil, indices
end

rollback = function(source, order, request, captured)
    if type(captured) ~= 'table' then return end
    local vehicle = NetworkGetEntityFromNetworkId(request.netId)
    if vehicle == 0 or not DoesEntityExist(vehicle)
        or GetEntityModel(vehicle) ~= request.model
        or not Const.SamePlate(GetVehicleNumberPlateText(vehicle), request.plate) then return end
    local undo = {
        action = 'revert', netId = request.netId, model = request.model,
        plate = request.plate, serviceId = request.serviceId, captured = captured,
        needsControl = true, orderId = order.id,
    }
    local result = requestOwner(source, vehicle, undo)
    if not result.ok then
        Log.error('Rollback for order #%d on %s failed: %s',
            order.id, order.plate, tostring(result.reason))
    end
end

-- A delayed packet must not install after its server request timed out or the
-- order was cancelled. The owner checks this immediately before writing.
TE.callback.register('te_mechanic:installationLease', function(source, token)
    local lease = type(token) == 'string' and leases[token] or nil
    if not lease or lease.target ~= source or GetGameTimer() >= lease.deadline then return false end
    local request = lease.request
    local vehicle = NetworkGetEntityFromNetworkId(request.netId)
    if vehicle == 0 or not DoesEntityExist(vehicle)
        or GetEntityModel(vehicle) ~= request.model
        or not Const.SamePlate(GetVehicleNumberPlateText(vehicle), request.plate) then return false end
    if request.action == 'revert' then return true end
    local order, step = Steps.installable(lease.mechanic, request.orderId, request.index)
    return order ~= nil and step.service == request.serviceId
end)

local function finishInstallation(source, orderId, index, netId, report)
    local order, step, reason = Steps.installable(source, orderId, index)
    if not order then return failed(reason) end
    local service = Pricing.findService(step.service)
    if not service then return failed('step.install_failed') end

    local vehicle, why = vehicleFor(source, order, netId)
    if not vehicle then return failed(why) end
    local paid, repairIndices = repairsAtEnd(order, index)
    local request = {
        action = 'apply', netId = netId, model = GetEntityModel(vehicle),
        orderId = orderId, index = index,
        plate = order.plate, serviceId = step.service, value = step.value,
        tuning = Persistence.tuningProps(order.plate),
        needsControl = Installation.needsControl(service, step.service) or paid ~= nil,
        repairPaid = paid,
    }

    local applied
    if not request.needsControl then
        -- No native to write: do not depend on another client's response for a
        -- battery, oil, inspection or protection step. Keep this client's live
        -- damage and merge all existing tuning from the database when saving.
        applied = { ok = true, props = type(report.liveProps) == 'table' and report.liveProps or nil }
    else
        for attempt = 1, 3 do
            vehicle, why = vehicleFor(source, order, netId, request.model)
            if not vehicle then return failed(why) end
            local current, currentStep, denied = Steps.installable(source, orderId, index)
            if not current or currentStep ~= step then return failed(denied or 'order.closed') end
            applied = requestOwner(source, vehicle, request)
            -- Only retry a refusal made BEFORE touching anything. A missing reply
            -- or lost control after applying is ambiguous and must not be repeated.
            if applied.ok or applied.reason ~= 'step.no_control' then break end
            Wait(100)
        end
    end
    report.liveProps = nil
    if not applied.ok then
        rollback(source, order, request, applied.captured)
        return applied
    end

    vehicle, why = vehicleFor(source, order, netId, request.model)
    if not vehicle then
        rollback(source, order, request, applied.captured)
        return failed(why)
    end
    local finished, finishedStep, effect = Steps.finish(source, orderId, index, report)
    if not finished then
        rollback(source, order, request, applied.captured)
        return failed(finishedStep)
    end

    if paid then
        for _, i in ipairs(repairIndices) do order.steps[i].repairApplied = true end
        Repository.saveSteps(order)
    end

    -- Use the writer's properties. Reading the mechanic's still-stale clone
    -- here would store the old paint/mod and undo the authoritative installation.
    local saved, saveReason = true, nil
    if type(applied.props) == 'table' then
        -- PASS THE ORDER, not just the plate.
        --
        -- 'Persistence.save' would otherwise look up the order by plate itself and
        -- find the wrong one when there are several - the reasoning is at that
        -- function. Here the right one is already known: 'finished' comes fresh from
        -- 'Steps.finish'.
        saved, saveReason = Persistence.save(source, order.plate, applied.props,
            finishedStep, finished)

        -- A second attempt before billing.
        --
        -- At this point the install is confirmed and the step done - if only saving
        -- fails, the customer pays for work that disappears on the next park. With
        -- the fix above it can no longer be the checks; what remains is a hiccup
        -- while writing, and that is worth a second try.
        if not saved then
            Log.debug('Order #%d, step %d: saving on %s failed '
                .. '(%s) - second attempt', order.id, index, order.plate,
                tostring(saveReason))

            saved, saveReason = Persistence.save(source, order.plate, applied.props,
                finishedStep, finished)
        end
    elseif request.needsControl then
        saved, saveReason = false, 'step.save_failed'
    end
    if not saved then
        Log.error('Order #%d, step %d: install confirmed, saving on %s failed (%s)',
            order.id, index, order.plate, tostring(saveReason))
    end
    return { ok = true, order = finished, step = finishedStep, effect = effect,
        authoritative = true, propsSaved = saved == true }
end

TE.callback.registerCb('te_mechanic:finishInstalledStep', function(source, cb, orderId, index, netId, report)
    if type(orderId) ~= 'number' or orderId % 1 ~= 0 or orderId < 1
        or type(index) ~= 'number' or index % 1 ~= 0 or index < 1
        or type(netId) ~= 'number' or netId % 1 ~= 0 or netId < 1 then
        return cb(failed('general.internal_error'))
    end
    -- The same lock as every other step action: no reset or cancel can return
    -- the parts while this step is being installed and finished.
    local result, busy = Repository.withLock(orderId, finishInstallation, source, orderId, index, netId,
        type(report) == 'table' and report or {})
    cb(result or failed(busy))
end)
