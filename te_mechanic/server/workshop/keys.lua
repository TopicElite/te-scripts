WorkshopKey = {}

-- The workshop's key for a customer's car (te_garage job key 'job:<workshop>').
--
-- te_garage lets only the owner or a key holder park a car in the workshop garage, so the
-- workshop needs a key from the moment the customer agreed until the order is over - not
-- only after the car was parked once. After billing it keeps the key for
-- 'Custody.keyGraceMinutes', because the car is usually put away for pickup then.
--
-- Nothing is remembered about keys handed out. 'refresh' compares what the workshop may
-- have right now with what is on the car, so a restart of te_mechanic or te_garage and every
-- way an order can end lead to the same result. Only the job key is ever touched: a key the
-- customer gave to a person is another entry and stays.

local running = {
    [Const.OrderState.OPEN]     = true,
    [Const.OrderState.ACCEPTED] = true,
    [Const.OrderState.WORKING]  = true,
    [Const.OrderState.DONE]     = true,
}

-- Cars without an order that the staff took out of their workshop garage:
-- plate -> { workshop, by = server id of the employee }.
local takenOut = {}

-- Billed orders whose workshop keeps the key a little longer, to put the car away for pickup:
-- order id -> { plate, workshop, ends = Unix time }. The end stands on the order (key_until).
local grace = {}

local function graceSeconds()
    if not Config.Custody.enabled then return 0 end
    return math.max(0, tonumber(Config.Custody.keyGraceMinutes) or 0) * 60
end

--- Until when the workshop keeps its key for an order billed right now, or nil. In custody
--- the custody itself decides, and without consent there was no key to keep.
function WorkshopKey.graceEnd(order)
    local seconds = graceSeconds()
    if seconds <= 0 or order.key_consent ~= 1 or order.custody == 1 then return nil end
    return os.time() + math.floor(seconds)
end

local function holdGrace(order)
    local plate, ends = Const.Plate(order.plate), Db.toEpoch(order.key_until)
    -- A shorter setting after a restart counts for orders billed before it, too.
    ends = ends and math.min(ends, os.time() + math.floor(graceSeconds()))
    if not plate or not ends or ends <= os.time() then return end

    local entry = { plate = plate, workshop = order.workshop, ends = ends }
    grace[order.id] = entry
    SetTimeout((ends - os.time()) * 1000, function()
        if grace[order.id] ~= entry then return end
        grace[order.id] = nil
        WorkshopKey.refreshSoon(plate)
    end)
end

--- The grace of this car is over before its time: parked, handed over or a new order cancelled.
--- Written past Repository.update: a billed order is no longer in memory, and nothing else
--- reads the column.
function WorkshopKey.endGrace(plate, workshopId)
    plate = Const.Plate(plate)
    for id, entry in pairs(grace) do
        if entry.plate == plate and (not workshopId or entry.workshop == workshopId) then
            grace[id] = nil
            Db.updateOrder(id, { key_until = false })
            WorkshopKey.refreshSoon(plate)
        end
    end
end

--- At the start, before anything compares keys.
function WorkshopKey.load()
    if graceSeconds() <= 0 then return end
    for _, order in ipairs(Db.ordersInKeyGrace()) do holdGrace(order) end
end

local function isStaff(xPlayer, workshopId)
    return xPlayer ~= nil and Permissions.isOnDuty(xPlayer.job, workshopId)
end

--- Is anybody of the workshop on duty? With nobody there the key comes off the cars.
local function isStaffed(workshopId)
    local sources = Safe.Export('te_bridge', 'getOnDutySources', { workshopId })
    for _, source in ipairs(type(sources) == 'table' and sources or {}) do
        if isStaff(TE.getPlayer(source), workshopId) then return true end
    end
    return false
end

--- May this player agree to the workshop driving the car? The owner, a member of the faction
--- that owns it, or somebody he gave a key. An employee of the workshop counts only for a car
--- of his own: his key is not the customer's consent.
function WorkshopKey.mayConsent(source, plate, workshopId)
    local xPlayer = source and TE.getPlayer(source)
    if not xPlayer then return false end

    local owner = Garage.vehicleOwner(plate)
    if type(owner) ~= 'table' or not owner.owner then return false end
    if owner.identifier and owner.identifier == xPlayer.identifier then return true end
    if Permissions.isWorkingFor(xPlayer.job, workshopId) then return false end
    if owner.job and xPlayer.job and owner.job == xPlayer.job.name then return true end

    local car = Garage.findVehicle(plate)
    return car ~= nil and Garage.hasKey(source, car.netId)
end

--- The customer agreed to the order: from now on the workshop may have its key. Kept on the
--- order, so it holds after a restart and while he is offline.
function WorkshopKey.consent(order, source)
    if order.key_consent == 1 or not WorkshopKey.mayConsent(source, order.plate, order.workshop) then return end
    Repository.update(order, { key_consent = 1 })
end

--- Is the car outside because the customer collected it?
local function collectedByCustomer(order, car)
    if order.pickup ~= 1 or not car.takenOutBy then return false end
    local xPlayer = TE.getPlayer(car.takenOutBy)
    return xPlayer ~= nil and xPlayer.identifier == order.customer
end

local function isEntitled(plate, workshopId, car)
    for _, order in ipairs(Repository.forPlate(plate)) do
        if order.workshop == workshopId and order.state ~= Const.OrderState.CANCELLED then
            if order.custody == 1 and not collectedByCustomer(order, car) then return true end
            if running[order.state] and order.key_consent == 1 then return true end
        end
    end

    for _, entry in pairs(grace) do
        if entry.plate == plate and entry.workshop == workshopId and entry.ends > os.time() then return true end
    end

    if Towing.keyWorkshop(plate) == workshopId then return true end

    local out = takenOut[plate]
    return out ~= nil and out.workshop == workshopId and out.by == car.takenOutBy
end

--- The workshops whose key has to change on the car: { [workshop] = give (true) / take (false) }.
local function difference(plate)
    local car = Garage.findVehicle(plate)
    if not car then return nil end

    local keys = Garage.keysOf(car.netId)
    local changes
    for workshopId in pairs(Config.Workshops) do
        local has = keys ~= nil and keys['job:' .. workshopId] ~= nil
        local may = isEntitled(plate, workshopId, car) and isStaffed(workshopId)
        if has ~= may then
            changes = changes or {}
            changes[workshopId] = may
        end
    end
    return changes, car, keys
end

--- Puts the workshop keys of one car right. Needs a thread (owner lookup).
function WorkshopKey.refresh(plate)
    plate = Const.Plate(plate)
    if not plate or not Garage.isAvailable() or not difference(plate) then return end

    -- Only cars of the vehicle table: any other car may carry the job key for a reason of its own.
    local owner = Garage.vehicleOwner(plate)
    if type(owner) ~= 'table' or not owner.owner then return end

    -- Again, because the lookup took a moment: from here on nothing waits.
    local changes, car, keys = difference(plate)
    local ownerKey = owner.job and ('job:' .. owner.job) or ('char:' .. owner.owner)

    for workshopId, give in pairs(changes or {}) do
        if owner.job == workshopId then
            Log.debug('Workshop key for %s left alone: the car belongs to %s', plate, workshopId)
        elseif not give then
            Garage.takeWorkshopKey(car.netId, workshopId)
            Log.debug('Workshop key for %s taken from %s', plate, workshopId)
        elseif keys and not keys[ownerKey] then
            -- An officer took the car out of the impound: not even the owner has a key then.
            Log.debug('No workshop key for %s: its owner has none either', plate)
        elseif keys or Garage.secureVehicle(car.netId, owner.owner) then
            Garage.giveWorkshopKey(car.netId, workshopId)
            Log.debug('Workshop key for %s given to %s', plate, workshopId)
        end
    end
end

local scheduled = {}

--- The same from anywhere, also from code that must not wait.
function WorkshopKey.refreshSoon(plate)
    plate = Const.Plate(plate)
    if not plate or scheduled[plate] then return end

    scheduled[plate] = true
    CreateThread(function()
        scheduled[plate] = nil
        WorkshopKey.refresh(plate)
    end)
end

--- An order changed (Repository.update).
function WorkshopKey.orderChanged(order, fields)
    if fields.state == nil and fields.custody == nil and fields.key_consent == nil and fields.pickup == nil then
        return
    end

    local plate = Const.Plate(order.plate)
    if not plate then return end
    if not running[order.state] and order.custody ~= 1 then takenOut[plate] = nil end
    if fields.key_until then holdGrace(order) end
    -- Calling off a new order takes the key back, also the one kept from the order before.
    if fields.state == Const.OrderState.CANCELLED then WorkshopKey.endGrace(plate, order.workshop) end
    WorkshopKey.refreshSoon(plate)
end

--- A car came out of a garage. The key depends on the garage, not on an order: a car that was
--- only parked at the workshop must be movable too. 'garageId' comes from the client, so
--- the vehicle row and te_garage's record of who took the car out must agree.
function WorkshopKey.spawned(plate, netId, garageId, source)
    local workshopId = Const.WorkshopOfCustodyGarage(garageId)

    if workshopId and isStaff(TE.getPlayer(source), workshopId) then
        local car = Garage.findVehicle(plate)
        local order = Repository.openForPlate(plate)

        if Db.garageOf(plate) ~= garageId or not car or car.netId ~= netId or car.takenOutBy ~= source then
            Log.warn('Workshop key for %s refused: %s did not take it out of %s',
                plate, tostring(source), tostring(garageId))
        elseif not order then
            takenOut[plate] = { workshop = workshopId, by = source }
        elseif order.workshop == workshopId and order.custody ~= 1 and order.key_consent ~= 1 then
            -- After a server restart the car of a running order stands in the workshop garage
            -- although its owner never agreed to anything.
            TriggerClientEvent('te_mechanic:notify', source, 'warning', 'custody.key_needs_consent', plate)
        end
    end

    -- Out of a garage means it was parked since the billing. Only te_garage's record of who
    -- took it out counts, the event itself comes from a client.
    local car = Garage.findVehicle(plate)
    if car and car.netId == netId and car.takenOutBy == source then WorkshopKey.endGrace(plate) end

    WorkshopKey.refresh(plate)
end

--- After a restart of te_mechanic: a car the staff took out without an order keeps its key.
local function adopt(plate, car, keys)
    if not car.takenOutBy or Repository.openForPlate(plate) then return end

    local garage = Db.garageOf(plate)
    local workshopId = Const.WorkshopOfCustodyGarage(garage)
    if not workshopId or not keys['job:' .. workshopId]
        or not isStaff(TE.getPlayer(car.takenOutBy), workshopId)
        or Db.billedForPlate(plate, workshopId, Config.Custody.deliverWithinHours or 24)
    then
        return
    end
    takenOut[plate] = { workshop = workshopId, by = car.takenOutBy }
end

--- Puts every car right that has a workshop key or may have one.
---
--- 'world' also looks for keys on the cars themselves: after a restart nothing else knows them.
function WorkshopKey.refreshAll(world, afterStart)
    if not Garage.isAvailable() then return end

    local plates = {}
    for _, plate in ipairs(Repository.plates()) do plates[plate] = true end
    for _, plate in ipairs(Towing.keyPlates()) do plates[plate] = true end
    for plate in pairs(takenOut) do plates[plate] = true end
    for _, entry in pairs(grace) do plates[entry.plate] = true end

    if world then
        for _, entity in ipairs(GetAllVehicles()) do
            -- An earlier round of this loop may have waited on the database.
            local netId = DoesEntityExist(entity) and NetworkGetNetworkIdFromEntity(entity)
            local keys = netId and Garage.keysOf(netId)
            for workshopId in pairs(keys and Config.Workshops or {}) do
                if keys['job:' .. workshopId] then
                    local plate = Const.Plate(Garage.plateOf(netId) or GetVehicleNumberPlateText(entity))
                    local car = plate and Garage.findVehicle(plate)
                    if car and afterStart then adopt(plate, car, keys) end
                    if plate then plates[plate] = true end
                    break
                end
            end
        end
    end

    for plate in pairs(plates) do WorkshopKey.refresh(plate) end
end

local waiting = false

local function dutyChanged()
    if waiting then return end
    waiting = true
    -- One round for a whole shift change; a dropped player is off the lists by then, too.
    SetTimeout(1000, function()
        waiting = false
        if Bootstrap.isReady() then WorkshopKey.refreshAll() end
    end)
end

AddEventHandler('te_bridge:jobChanged', dutyChanged)
AddEventHandler('te_bridge:characterLoaded', dutyChanged)
AddEventHandler('playerDropped', dutyChanged)

AddEventHandler('te_garage:ready', function()
    if Bootstrap.isReady() then WorkshopKey.refreshAll(true) end
end)
