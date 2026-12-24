Mileage = {}

-- Counted on this machine, written in batches. One write per kilometre would be
-- constant load on the database with a hundred drivers.
local pending = {}
local lastPosition = nil
local lastPlate = nil

-- The same distance a second time, for the display.
--
-- 'pending' is no good for that: it is emptied on every write, and the
-- display would jump back to an earlier value on each flush. This counter
-- runs over the whole drive and only starts at zero again on the next
-- entry - exactly when the display also fetches a fresh base value from the
-- server.
local session = { plate = nil, meters = 0.0 }

--- How far this vehicle has driven since the display got its base value. In
--- metres.
function Mileage.sessionMeters(plate)
    -- Via 'Const.SamePlate': the stored value is filled from the vehicle (so
    -- UPPER CASE), the lookup value may come from an order.
    if not Const.SamePlate(session.plate, plate) then return 0.0 end

    return session.meters
end

local function currentPlate(vehicle)
    return Const.Plate(GetVehicleNumberPlateText(vehicle))
end

--- What this vehicle has driven on THIS machine but not reported yet. In
--- metres.
---
--- Needed for the service book entry: it is created on the server from the
--- value in the database, which lags up to 'MileageFlushSeconds' behind (see
--- client/work/steps.lua, 'unsavedMeters').
--- The keys come from the VEHICLE and are therefore upper case. Here the
--- plate comes from an order (client/work/steps.lua) and may be lower case -
--- without normalising the lookup would find nothing, and the service book
--- would show '0 km' again.
function Mileage.pendingMeters(plate)
    local entry = pending[Const.Plate(plate)]
    return entry and math.floor(entry.meters) or 0
end

--- See 'Mileage.pendingMeters': the caller here is te_garage
--- (client/vehicle/lifecycle.lua), and its plate comes from the database.
function Mileage.flush(plate)
    -- ONE key for everything: read, delete and send.
    --
    -- Normalised when reading but raw when deleting, the delete hit nothing:
    -- the entry stayed and went to the server a SECOND time on the next batch
    -- run. And the service book showed kilometres that had long been reported.
    local key = Const.Plate(plate)
    if not key then return end

    local entry = pending[key]
    if not entry then return end

    -- Cleared even below one metre. Otherwise such an entry stayed for the
    -- whole session - a small but real leak.
    pending[key] = nil
    if entry.meters < 1 then return end

    TriggerServerEvent('te_mechanic:addMileage', key, math.floor(entry.meters),
        entry.class, entry.model)
end

function Mileage.flushAll()
    for plate in pairs(pending) do
        Mileage.flush(plate)
    end
end

CreateThread(function()
    while true do
        local ped = PlayerPedId()
        local vehicle = GetVehiclePedIsIn(ped, false)

        if vehicle ~= 0 and GetPedInVehicleSeat(vehicle, -1) == ped then
            local position = GetEntityCoords(vehicle)
            local plate = currentPlate(vehicle)

            -- 'plate and': a vehicle without plate text - a bicycle, for
            -- example - gives nil, and 'nil == nil' would have been true. Two
            -- lines further down 'pending[nil] = entry' follows, which is a
            -- runtime error in Lua: the counting thread would have died and
            -- WOULD NOT HAVE COUNTED FOR ANY VEHICLE until the player
            -- reconnects.
            if lastPosition and plate and Const.SamePlate(plate, lastPlate) then
                local entry = pending[plate]

                if not entry then
                    entry = {
                        meters = 0.0,
                        class = GetVehicleClass(vehicle),
                        model = GetEntityModel(vehicle),
                    }
                    pending[plate] = entry
                end

                local travelled = #(position - lastPosition)
                entry.meters = entry.meters + travelled

                -- Both sides come from the vehicle here, so a raw comparison
                -- would work too. Via 'Const.SamePlate' so that NO place in
                -- the resource compares two plates differently - exactly that
                -- inconsistency once hid a bug across forty places.
                if not Const.SamePlate(session.plate, plate) then
                    session.plate = plate
                    session.meters = 0.0
                end

                session.meters = session.meters + travelled
            end

            lastPosition = position
            lastPlate = plate
            Wait(1000)
        else
            lastPosition = nil
            lastPlate = nil
            session.plate = nil
            session.meters = 0.0
            Wait(2000)
        end
    end
end)

CreateThread(function()
    while true do
        Wait(Config.MileageFlushSeconds * 1000)
        Mileage.flushAll()
    end
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    Mileage.flushAll()
end)

-- Write on getting out.
--
-- "On logout" would be the natural moment - but the client has none: whoever
-- loses the connection executes nothing any more, and 'onClientResourceStop'
-- fires when the RESOURCE stops, not when a player disappears. Up to five
-- minutes of driving were lost on every crash.
--
-- Getting out is the substitute: it happens before almost every logout, costs
-- one event call and closes the gap almost completely.
TE.onCache('vehicle', function(vehicle)
    if vehicle then return end

    Mileage.flushAll()
end)
