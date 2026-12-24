Scrap = {}

-- Taking a vehicle apart is the one service that destroys player property for
-- good: the row in the vehicle table is deleted and no garage will ever hand
-- the car out again.
--
-- Checked beforehand: job, duty, order ownership AND that the order actually
-- contains scrapping and the step is done. Without the last check an accepted
-- order for an oil change would be enough to delete any vehicle.

--- How much material a scrapped vehicle yields.
---
--- Calculated from the vehicle's VALUE, not the reference value - otherwise
--- every car would yield the same pile of parts, whatever it is worth.
local function salvageBudget(service, plate)
    local value = Valuation.resolveByPlate(plate)

    return math.floor((value or Config.Pricing.referenceValue)
        * (service.salvagePercent or 0) / 100)
end

-- Spends the budget on whatever the config allows, one part at a time, until
-- nothing affordable is left. Random order, so two scrapped cars do not yield
-- the same pile.
local function rollSalvage(service, plate)
    local budget = salvageBudget(service, plate)
    local maxParts = service.salvageMaxParts or 0
    local recovered = {}
    local total = 0

    local affordable = {}
    for _, item in ipairs(service.salvage or {}) do
        if Config.Parts[item] then affordable[#affordable + 1] = item end
    end

    while total < maxParts and #affordable > 0 do
        local index = math.random(#affordable)
        local item = affordable[index]
        local price = Config.Parts[item].buyPrice

        if price <= budget then
            budget = budget - price
            recovered[item] = (recovered[item] or 0) + 1
            total = total + 1
        else
            table.remove(affordable, index)
        end
    end

    return recovered
end

function Scrap.perform(order, netId)
    local service = Config.Services.illegal.scrap
    if not service or not service.scraps then return nil, 'general.no_permission' end

    -- Salvage FIRST: it needs the vehicle value, and 'Valuation' only finds it
    -- while the car is still there. Deleting first and rolling afterwards would
    -- lose car AND parts if the booking failed.
    local recovered = rollSalvage(service, order.plate)

    if not Db.deleteVehicle(order.plate) then
        return nil, 'general.vehicle_not_found'
    end

    if type(netId) == 'number' then
        -- Release the lift FIRST, THEN delete.
        --
        -- The other way round does not work: 'Stations.releaseVehicle' matches the
        -- vehicle against model and plate, and neither can be queried after
        -- deletion.
        --
        -- Without this call the lift stayed occupied with the net id of a deleted
        -- vehicle. Once GTA reused the number - which happens every few minutes - the
        -- lift pulled the next car (e.g. a police car) up onto itself.
        Stations.releaseVehicle(netId)

        local entity = NetworkGetEntityFromNetworkId(netId)
        if entity and entity ~= 0 and DoesEntityExist(entity) then
            DeleteEntity(entity)
        end
    end

    -- A custody entry pointing at a plate that no longer exists would keep the
    -- garage asking about a car nobody can produce.
    if order.custody == 1 then
        Repository.update(order, { custody = 0, custody_since = false })
    end

    for item, count in pairs(recovered) do
        if not Inventory.returnPart(order.workshop, item, count) then
            Log.error('%s: salvage %dx %s did not fit into the storage',
                order.workshop, count, item)
        end
    end

    Log.webhook('Vehicle scrapped', ('#%d – %s'):format(order.id, order.plate), {
        { name = 'Workshop', value = order.workshop, inline = true },
        { name = 'Mechanic', value = tostring(order.mechanic), inline = true },
    })

    return recovered
end

TE.callback.registerCb('te_mechanic:scrapVehicle', function(source, cb, orderId, netId)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(orderId) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Permissions.allowsIllegal(workshopId)
        or not Permissions.isOnDuty(xPlayer.job, workshopId) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local order = Repository.get(orderId)
    if not order then return cb({ ok = false, reason = 'order.not_found' }) end

    if order.workshop ~= workshopId or order.mechanic ~= xPlayer.identifier then
        return cb({ ok = false, reason = 'order.not_yours' })
    end

    -- The order must actually contain scrapping, and the step must be done.
    --
    -- Checking only job, duty and order ownership is not enough: it does not say
    -- WHAT the order is for. An accepted order for an oil change would be enough
    -- to delete the vehicle for good.
    local ordered = false

    for _, step in ipairs(order.steps or {}) do
        local service = Pricing.findService(step.service)

        if service and service.scraps and step.state == Const.StepState.DONE then
            ordered = true
            break
        end
    end

    if not ordered then
        Log.warn('rejected scrap for #%d by %s: no finished scrap step',
            order.id, xPlayer.identifier)
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    -- The car that is deleted must be the order's car, standing here: the net id
    -- names the entity that is removed, and the plate the row that is deleted.
    if not Valuation.presentVehicle(source, order.plate, netId, Config.WorkGuard.finishReach) then
        return cb({ ok = false, reason = 'general.vehicle_not_found' })
    end

    local recovered, reason = Repository.withLock(order.id, function()
        if order.scrapped == true or order.state == Const.OrderState.CANCELLED then
            return nil, 'order.closed'
        end
        local result, why = Scrap.perform(order, netId)
        if result then order.scrapped = true end
        return result, why
    end)
    if not recovered then return cb({ ok = false, reason = reason }) end

    cb({ ok = true, recovered = recovered })
end)
