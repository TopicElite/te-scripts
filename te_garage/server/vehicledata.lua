-- Vehicle data for other resources.
--
-- Purely additive: te_garage itself uses none of it. Other scripts should
-- query ownership, storage state and props through this interface instead
-- of interpreting the vehicle table by their own rules – otherwise there
-- are two truths about the same table.

--- Is this a vehicle from the vehicle table (ESX owned_vehicles, QBCore/Qbox player_vehicles)?
exports('IsOwnedVehicle', function(plate)
    if type(plate) ~= 'string' or plate == '' then return false end

    local row = MySQL.single.await(VehicleDb.sql('SELECT 1 AS ok FROM {vehicles} WHERE plate = ?'), { plate })
    return row ~= nil
end)

--- Who owns the vehicle? Returns the raw owner string
--- ('char1:abc' or 'job:police') plus the broken down form.
exports('GetVehicleOwner', function(plate)
    if type(plate) ~= 'string' or plate == '' then return nil end

    local row = MySQL.single.await(VehicleDb.sql('SELECT owner FROM {vehicles} WHERE plate = ?'), { plate })
    if not row then return nil end

    local jobName = Garage.JobFromOwner(row.owner)

    return {
        owner = row.owner,
        job   = jobName,
        isFleet = jobName ~= nil,
        identifier = jobName == nil and row.owner or nil,
    }
end)

--- Is the vehicle in a garage right now?
exports('IsVehicleStored', function(plate)
    if type(plate) ~= 'string' or plate == '' then return false end

    local row = MySQL.single.await(VehicleDb.sql('SELECT {stored} AS stored FROM {vehicles} WHERE plate = ?'), { plate })
    return row ~= nil and row.stored ~= 0
end)

--- Saves vehicle props immediately, without going through storing.
---
--- Meant for workshops: otherwise the customer would have to drive into the
--- garage after every modification so the work is really saved.
---
--- Merge instead of replace: fields te_garage maintains itself (damage and
--- the extra fields from stripHealthFromProps) stay.
exports('SaveVehicleProps', function(plate, props)
    if type(plate) ~= 'string' or plate == '' then return false end
    if type(props) ~= 'table' then return false end

    local row = MySQL.single.await(
        VehicleDb.sql('SELECT {props} AS vehicle FROM {vehicles} WHERE plate = ?'), { plate })
    if not row then return false end

    local merged = props

    if type(row.vehicle) == 'string' and row.vehicle ~= '' then
        local ok, stored = pcall(json.decode, row.vehicle)
        if ok and type(stored) == 'table' then
            merged = {}
            for key, value in pairs(stored) do merged[key] = value end
            for key, value in pairs(props) do merged[key] = value end

            -- These four belong to te_garage and must not be overwritten
            -- from outside.
            merged.damage       = stored.damage
            merged.plate        = stored.plate or props.plate
            merged.engineHealth = stored.engineHealth
            merged.bodyHealth   = stored.bodyHealth
        end
    end

    local encodeOk, encoded = pcall(json.encode, merged)
    if not encodeOk then
        Garage.Log(('SaveVehicleProps(%s): props not encodable'):format(plate))
        return false
    end

    MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {props} = ? WHERE plate = ?'), { encoded, plate })
    return true
end)

--- Removes the world entity for a plate — interface for other resources.
---
--- Why an own export and not Garage.DeleteWorldVehicle directly: the
--- internal function works in two stages — our tracking, then a netId sent
--- by the client. Admin panels and in-game menus only know the plate, never
--- a netId; there only stage 1 applies. For everything te_garage did not
--- spawn itself (shop purchase, vehicles from before a resource restart) the
--- pass over GetAllVehicles() is needed here.
---
--- On the server, not the client: under OneSync DeleteEntity on the client
--- only works for entities that client owns — for others the call silently
--- does nothing.
---
--- @param plate string plate; trimmed on both sides
--- @return boolean true if no vehicle with this plate is left in the world afterwards
exports('DeleteWorldVehicle', function(plate)
    if type(plate) ~= 'string' then return false end
    plate = plate:gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then return false end

    -- Stage 1: our tracking. Also clears the tracking entry.
    Garage.DeleteWorldVehicle(plate)

    -- Stage 2: pass over all vehicles. The expensive part and so second
    -- choice — only runs on storing/deleting, not during normal play.
    local matches = {}
    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh) then
            -- Trim both sides: GTA pads at the front too (" D54SD  "). A
            -- one-sided trim makes the comparison fail, and the vehicle would
            -- stay although it should be deleted.
            local entPlate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
            if entPlate == plate then
                matches[#matches + 1] = veh
            end
        end
    end

    for _, veh in ipairs(matches) do
        if DoesEntityExist(veh) then DeleteEntity(veh) end
    end

    -- Check only after deleting, not during: otherwise the export reports
    -- success for an entity that still exists.
    for _, veh in ipairs(matches) do
        if DoesEntityExist(veh) then
            Garage.Log(('DeleteWorldVehicle(%s): entity %s could not be removed'):format(plate, veh))
            return false
        end
    end

    return true
end)
