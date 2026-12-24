Garage = {}

local RESOURCE = 'te_garage'

function Garage.isAvailable()
    return Safe.IsAvailable(RESOURCE)
end

function Garage.registerCustodyGarage(workshop, definition)
    return Safe.Export(RESOURCE, 'RegisterGarage', Const.CustodyGarageId(workshop), definition) == true
end

function Garage.unregisterCustodyGarage(workshop)
    return Safe.Export(RESOURCE, 'UnregisterGarage', Const.CustodyGarageId(workshop)) == true
end

function Garage.unregisterAll()
    return Safe.Export(RESOURCE, 'UnregisterGaragesOf', GetCurrentResourceName())
end

function Garage.hasGarage(id)
    return Safe.Export(RESOURCE, 'HasGarage', id) == true
end

--- The label of a garage, or nil.
---
--- Needed to tell the customer WHERE their vehicle was put. An id is not a
--- place where anyone would look for a car.
function Garage.labelOf(id)
    if type(id) ~= 'string' or id == '' then return nil end

    local label = Safe.Export(RESOURCE, 'GarageLabel', id)
    return type(label) == 'string' and label or nil
end

function Garage.giveWorkshopKey(netId, workshop)
    return Safe.Export(RESOURCE, 'GiveJobKey', netId, workshop) == true
end

function Garage.takeWorkshopKey(netId, workshop)
    return Safe.Export(RESOURCE, 'RemoveJobKey', netId, workshop) == true
end

--- The car with this plate in the world: { netId, takenOutBy } or nil. te_garage's own record
--- decides before the plate text, which a client can change.
function Garage.findVehicle(plate)
    local car = Safe.Export(RESOURCE, 'FindVehicleByPlate', plate)
    return type(car) == 'table' and car or nil
end

--- The plate te_garage knows for a car, or nil for one it did not bring out.
function Garage.plateOf(netId)
    return Safe.Export(RESOURCE, 'PlateForNetId', netId)
end

--- The key ids on a car, nil when it is not under te_garage's key system.
function Garage.keysOf(netId)
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    local keys = Entity(entity).state.keys
    return type(keys) == 'table' and keys or nil
end

--- Puts a car under te_garage's key system, with the key of its owner. Not while another key
--- script is in charge: its key holders would be locked out.
function Garage.secureVehicle(netId, owner)
    if Safe.Export('te_bridge', 'getIntegration', 'keys') ~= RESOURCE then return false end
    return Safe.Export(RESOURCE, 'SecureVehicle', netId, owner) == true
end

-- All of the following exist in te_garage: IsOwnedVehicle, GetVehicleOwner,
-- IsVehicleStored and SaveVehicleProps in server/vehicledata.lua,
-- ImpoundVehicle in server/impound.lua.
--
-- 'ImpoundVehicle' has exactly one caller: the impound fallback in
-- server/modules/towing.lua (Towing.expire).
--
-- It deliberately does NOT use the net event 'te_garage:impound'. That needs a
-- resolvable netId, a matching plate on the vehicle and a caller within 15 m -
-- three conditions that are right for an officer and impossible for a system
-- call. Here the clock triggers it, not a player.
--
-- NOTE: the export uses oxmysql await and therefore needs a thread.
-- 'Towing.expire' runs in the maintenance thread (server/core/maintenance), so
-- that fits. A call from outside a thread arrives here as 'false', because
-- Safe.Export runs in pcall.

function Garage.isOwnedVehicle(plate)
    return Safe.Export(RESOURCE, 'IsOwnedVehicle', plate) == true
end

function Garage.vehicleOwner(plate)
    return Safe.Export(RESOURCE, 'GetVehicleOwner', plate)
end

function Garage.isStored(plate)
    return Safe.Export(RESOURCE, 'IsVehicleStored', plate) == true
end

function Garage.impound(plate, reason, fee, garageId)
    return Safe.Export(RESOURCE, 'ImpoundVehicle', plate, reason, fee, garageId) == true
end

function Garage.saveVehicleProps(plate, props)
    return Safe.Export(RESOURCE, 'SaveVehicleProps', plate, props) == true
end

--- Does THIS player have a key for this vehicle?
---
--- The export lives in te_garage/server/keys.lua and checks the vehicle's key
--- state against the player's identifier AND job - a company car therefore
--- belongs to everyone on duty, and a borrowed key counts too.
---
--- Deliberately the SERVER-side export and not the client-side 'HasKeys': that
--- one answers "yes, anyone can drive" for an unlocked vehicle, which is right
--- as a pre-filter on the target eye and wrong as proof of ownership.
--- Together with 'Db.isRegistered' this answers the actual question: a
--- registered vehicle the player holds a key for.
function Garage.hasKey(source, netId)
    if type(source) ~= 'number' or type(netId) ~= 'number' then return false end
    return Safe.Export(RESOURCE, 'HasKey', source, netId) == true
end
