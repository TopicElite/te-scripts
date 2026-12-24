-- Hooks into te_garage. Both events exist because the order matters and timing
-- alone would not be reliable.

AddEventHandler('te_garage:vehicleSpawned', function(data)
    if type(data) ~= 'table' or type(data.plate) ~= 'string' then return end

    -- The garage is passed along: from it the server decides whether the
    -- workshop key is due (server/vehicle/lifecycle.lua).
    TriggerServerEvent('te_mechanic:vehicleSpawned', data.plate, data.netId, data.garageId)

    -- And ask for the tuning state explicitly once.
    --
    -- The SERVER does not see the plate of a freshly spawned vehicle yet: the
    -- client creates the car, then sets the properties (and with them the
    -- plate) and fires this event immediately - at least one network tick
    -- passes before the server sees the new plate. 'te_mechanic:vehicleSpawned'
    -- compares exactly that plate and gives up on a mismatch, so the tuning
    -- state (neon, xenon, suspension, exhaust) would only appear after the
    -- driver got out and back in.
    --
    -- The request keeps retrying on the server until the plate is there
    -- (server/vehicle/tuning.lua) - asking once is enough.
    if type(data.netId) == 'number' and data.netId ~= 0 then
        TriggerServerEvent('te_mechanic:requestTuning', data.netId)
    end
end)

AddEventHandler('te_garage:vehicleParked', function(data)
    if type(data) ~= 'table' or type(data.plate) ~= 'string' then return end

    Mileage.flush(data.plate)
    TriggerServerEvent('te_mechanic:vehicleParked', data.plate)
end)
