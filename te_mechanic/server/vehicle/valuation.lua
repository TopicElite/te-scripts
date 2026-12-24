Valuation = {}

-- What a vehicle is worth and which class it is in - answered on the SERVER.
--
-- 'vehicleValue' and 'vehicleClass' must never come unchecked from the client:
-- 'Pricing.servicePrice' scales the price linearly with them, so a
-- manipulated client could push every item down to 'minServicePrice' (or up).
--
-- The server cannot call 'GetVehicleClass', that native is client-only.
-- What it can do:
--
--   GetEntityModel   the model, and through it the value from the list below
--   GetVehicleType   the rough kind (automobile/bike/boat/heli/plane/...)
--
-- The class still comes from the client but is checked against
-- 'GetVehicleType' - the same pattern te_carwax used. A client can still
-- lie between 'Compact' and 'Super', but can no longer turn a sports car into
-- a bicycle. And since the VALUE no longer comes from the client, the lie
-- barely changes the price: the class is only the correction, the value is
-- the lever.

local function config()
    return Config.Pricing or {}
end

--- The vehicle for a net id, or nil.
local function entityOf(netId)
    if type(netId) ~= 'number' then return nil end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    return entity
end

function Valuation.valueOfModel(model)
    if type(model) ~= 'number' then return config().referenceValue end

    return Economy.vehicleValue(model) or config().referenceValue
end

--- The class the client claims, as long as it matches the vehicle type.
--- If it does not, 0 (Compact) applies - its factor is 1.0, the neutral case.
local function plausibleClass(entity, claimed)
    if type(claimed) ~= 'number' then return 0 end

    local class = math.floor(claimed)
    if class < 0 or class >= Const.VehicleClassCount then return 0 end

    if Classes.serverType(class) ~= GetVehicleType(entity) then
        Log.debug('class %d does not match vehicle type %s - using 0',
            class, tostring(GetVehicleType(entity)))
        return 0
    end

    return class
end

--- Value and class of a vehicle. 'netId' and the claimed class come from the
--- client, the result does not.
---
--- If the server cannot find the vehicle - because it despawned - the
--- reference value and class 0 apply. That is the list price without
--- correction, i.e. the middle, not the minimum: driving off before billing
--- earns no discount.
function Valuation.resolve(netId, claimedClass)
    local entity = entityOf(netId)
    if not entity then return config().referenceValue, 0 end

    return Valuation.valueOfModel(GetEntityModel(entity)), plausibleClass(entity, claimedClass)
end

--- The plate for a net id, or nil.
---
--- Needed for the price preview in the catalog: whether a discount applies
--- also depends on the vehicle (company or private car), and the catalog only
--- knows the net id.
---
--- If the vehicle is not there, nil is returned - the preview then uses the
--- rate for private vehicles. The price is calculated again when the order is
--- created anyway.
function Valuation.plateOf(netId)
    local entity = entityOf(netId)
    if not entity then return nil end

    return Const.Plate(GetVehicleNumberPlateText(entity))
end

--- Value and class for a SPECIFIC plate.
---
--- The path for everything tied to an order. 'Valuation.resolve' trusts the
--- net id the client sends and does not ask which vehicle it is: sending the
--- net id of a compact car instead of a supercar would get the compact price -
--- for the estimate, the deposit and the invoice.
---
--- If the net id does not match the order's plate it is treated as missing:
--- the vehicle is then looked up by plate, and if it is not found that way
--- either, the list price applies.
function Valuation.resolveFor(plate, netId, claimedClass)
    if type(plate) ~= 'string' then return Valuation.resolve(netId, claimedClass) end

    local entity = entityOf(netId)
    local wanted = Const.Plate(plate)

    if entity and Const.SamePlate(GetVehicleNumberPlateText(entity), wanted) then
        return Valuation.valueOfModel(GetEntityModel(entity)),
            plausibleClass(entity, claimedClass)
    end

    if entity then
        Log.debug('netId %s is not %s - falling back to the plate',
            tostring(netId), wanted)
    end

    return Valuation.resolveByPlate(wanted)
end

--- The vehicle an order is about, if it is really here: the net id the client
--- names must carry the plate and stand within 'reach' of the caller (same
--- routing bucket). nil otherwise - an order, an estimate or a scrap needs the
--- car on site, not just its plate.
function Valuation.presentVehicle(source, plate, netId, reach)
    local entity = entityOf(netId)
    local wanted = type(plate) == 'string' and Const.Plate(plate) or nil
    if not entity or not wanted or GetEntityType(entity) ~= 2
        or not Const.SamePlate(GetVehicleNumberPlateText(entity), wanted) then
        return nil
    end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 or not DoesEntityExist(ped)
        or GetPlayerRoutingBucket(source) ~= GetEntityRoutingBucket(entity) then
        return nil
    end

    if #(GetEntityCoords(ped) - GetEntityCoords(entity)) > (reach or 20.0) then return nil end
    return entity
end

--- The same by plate, for cases without a net id (billing when the car is long
--- gone). Only finds what is currently loaded.
function Valuation.resolveByPlate(plate)
    if type(plate) ~= 'string' or type(GetAllVehicles) ~= 'function' then
        return config().referenceValue, 0
    end

    local wanted = Const.Plate(plate)

    for _, entity in ipairs(GetAllVehicles()) do
        if Const.SamePlate(GetVehicleNumberPlateText(entity), wanted) then
            return Valuation.valueOfModel(GetEntityModel(entity)), 0
        end
    end

    return config().referenceValue, 0
end
