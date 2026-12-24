Garage = {}

local RESOURCE = 'te_garage'

function Garage.isAvailable()
    return Safe.IsAvailable(RESOURCE)
end

function Garage.openCustody(workshopId)
    return Safe.Export(RESOURCE, 'OpenGarage', Const.CustodyGarageId(workshopId)) ~= nil
end

function Garage.parkInCustody(workshopId)
    return Safe.Export(RESOURCE, 'ParkVehicle', Const.CustodyGarageId(workshopId)) ~= nil
end

function Garage.hasKey(vehicle)
    return Safe.Export(RESOURCE, 'HasKeys', vehicle) == true
end
