local function requestVehicle(request)
    if type(request) ~= 'table' or type(request.netId) ~= 'number'
        or type(request.plate) ~= 'string' or type(request.model) ~= 'number' then return nil end
    if not NetworkDoesEntityExistWithNetworkId(request.netId) then return nil end
    local vehicle = NetToVeh(request.netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) or not IsEntityAVehicle(vehicle)
        or GetEntityModel(vehicle) ~= request.model
        or not Const.SamePlate(GetVehicleNumberPlateText(vehicle), request.plate) then return nil end
    return vehicle
end

TE.callback.register('te_mechanic:installOnOwner', function(request)
    -- Client-to-client and local TriggerEvent calls cannot authorise an install.
    if source ~= 65535 then return { ok = false, reason = 'general.no_permission' } end
    local vehicle = requestVehicle(request)
    if not vehicle then return { ok = false, reason = 'general.vehicle_not_found' } end
    local service = Pricing.findService(request.serviceId)
    if not service then return { ok = false, reason = 'step.install_failed' } end

    if request.needsControl and not VehicleControl.acquire(vehicle, 1500) then
        Log.debug('Network install %s on %s: no control, netId %d, local owner index %s, own server ID %d',
            request.serviceId, request.plate, request.netId,
            tostring(NetworkGetEntityOwner(vehicle)), GetPlayerServerId(PlayerId()))
        return { ok = false, reason = 'step.no_control' }
    end
    if requestVehicle(request) ~= vehicle then
        return { ok = false, reason = 'general.vehicle_not_found' }
    end

    if request.needsControl then
        local live = TE.callback.await('te_mechanic:installationLease', request.token)
        if not live then return { ok = false, reason = 'step.network_unavailable' } end
        -- Ownership or identity can change while awaiting the server's lease.
        if requestVehicle(request) ~= vehicle or not NetworkHasControlOfEntity(vehicle) then
            return { ok = false, reason = 'step.no_control' }
        end
    end

    if request.action == 'revert' then
        return { ok = Install.revert(vehicle, service, request.captured) == true }
    end
    if request.action ~= 'apply' then return { ok = false, reason = 'general.no_permission' } end

    -- Re-establish only the DB tuning baseline before editing its slot. Damage
    -- stays at the live client state; it is absent from this partial table.
    if request.needsControl and type(request.tuning) == 'table' and next(request.tuning) then
        exports.te_bridge:setVehicleProperties(vehicle, request.tuning)
        Wait(0)
        if requestVehicle(request) ~= vehicle or not NetworkHasControlOfEntity(vehicle) then
            return { ok = false, reason = 'step.no_control' }
        end
    end
    local captured = request.needsControl
        and (Variants.captureFor(vehicle, service) or Variants.captureSlot(vehicle, service)) or nil
    -- Deferred repairs are kept on the server order, never in an owner's local
    -- queue. Services with only a server effect need no vehicle native at all.
    if Installation.needsControl(service, request.serviceId)
        and not Install.apply(vehicle, service, request.value) then
        if captured then Install.revert(vehicle, service, captured) end
        return { ok = false, reason = 'step.install_failed' }
    end
    if Installation.wheelJobs[request.serviceId] then
        Repairs.apply(vehicle, 'axle')
        if not request.serviceId:match('^brake') then Repairs.restoreMissingWheels(vehicle) end
    end
    if request.repairPaid and not Repairs.applyPaid(vehicle, request.repairPaid) then
        if captured then Install.revert(vehicle, service, captured) end
        return { ok = false, reason = 'step.install_failed' }
    end

    -- Give the mod natives a frame before taking the persistence snapshot.
    if request.needsControl then Wait(0) end
    if requestVehicle(request) ~= vehicle then
        return { ok = false, reason = 'general.vehicle_not_found', captured = captured }
    end
    if request.needsControl and not NetworkHasControlOfEntity(vehicle) then
        return { ok = false, reason = 'step.control_lost', captured = captured }
    end
    local props = exports.te_bridge:getVehicleProperties(vehicle)
    if request.needsControl and type(props) ~= 'table' then
        return { ok = false, reason = 'step.install_failed', captured = captured }
    end
    Log.debug('Network install %s on %s confirmed on server ID %d (control %s)',
        request.serviceId, request.plate, GetPlayerServerId(PlayerId()),
        tostring(NetworkHasControlOfEntity(vehicle)))
    return { ok = true, captured = captured, props = props }
end)

function Install.finishStep(vehicle, order, index, report)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle)
        or not NetworkGetEntityIsNetworked(vehicle) then
        return { ok = false, reason = 'general.vehicle_not_found' }
    end
    report = report or {}
    report.liveProps = exports.te_bridge:getVehicleProperties(vehicle)
    return TE.callback.await('te_mechanic:finishInstalledStep',
        order.id, index, VehToNet(vehicle), report)
end
