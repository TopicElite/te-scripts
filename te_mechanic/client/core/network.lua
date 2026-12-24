VehicleControl = {}

-- Script control is the authority needed by the vehicle natives. A player
-- index returned by NetworkGetEntityOwner is not a substitute for this test.
function VehicleControl.acquire(vehicle, timeout)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end
    if not NetworkGetEntityIsNetworked(vehicle) then return true end

    local netId = VehToNet(vehicle)
    local model = GetEntityModel(vehicle)
    local deadline = GetGameTimer() + (timeout or 1000)
    repeat
        if not DoesEntityExist(vehicle) or GetEntityModel(vehicle) ~= model
            or VehToNet(vehicle) ~= netId then return false end
        if NetworkHasControlOfEntity(vehicle) then return true end

        NetworkRequestControlOfNetworkId(netId)
        NetworkRequestControlOfEntity(vehicle)
        Wait(50)
    until GetGameTimer() >= deadline

    return DoesEntityExist(vehicle) and VehToNet(vehicle) == netId
        and GetEntityModel(vehicle) == model and NetworkHasControlOfEntity(vehicle)
end
