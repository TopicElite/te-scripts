Persistence = {}

local function vehicleByPlate(plate)
    for _, vehicle in pairs(GetGamePool('CVehicle')) do
        if Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate) then
            return vehicle
        end
    end
    return nil
end

-- Called after every completed step so a customer can drive off straight away
-- without parking first.
function Persistence.saveNow(plate)
    local vehicle = vehicleByPlate(plate)
    if not vehicle or vehicle == 0 then return false end

    -- Set the mod kit, as everywhere else in this resource.
    --
    -- Careful with the reasoning: the kit is required for WRITING mods, not
    -- for reading them ("Set modKit to 0 if you plan to call SET_VEHICLE_MOD.
    -- Most body modifications through SET_VEHICLE_MOD will not take effect
    -- until this is set to 0." - cfxnatives.dev, SET_VEHICLE_MOD_KIT). Neither
    -- ox_lib nor ESX call it before reading. The call here is caution and
    -- consistency, not a proven fix - removing it likely fixes nothing, but
    -- breaks nothing either.
    --
    -- It does NOT explain an observed case where an installed engine upgrade
    -- (modEngine = 3) read back as -1 at the next step a few minutes later,
    -- without parking in between. GET_VEHICLE_MOD returns -1 for the STOCK
    -- part, so -1 means "nothing installed at that moment", not "misread".
    -- The suspicion is on applying, not reading. Still open.
    --
    -- The coverage check cannot catch this: 'engine4' was done in the same
    -- order, so 'modEngine' counted as paid - and a covered value is taken
    -- over even if nothing is on the vehicle.
    SetVehicleModKit(vehicle, 0)

    local props = exports.te_bridge:getVehicleProperties(vehicle)
    if not props then return false end

    local response = TE.callback.await('te_mechanic:saveProps', plate, props)
    return response and response.ok == true
end

RegisterNetEvent('te_mechanic:persistVehicle', function(plate)
    if type(plate) ~= 'string' then return end
    Persistence.saveNow(plate)
end)
