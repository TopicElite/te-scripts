Order = {}

local allowedTransitions = {
    [Const.OrderState.OPEN]     = { [Const.OrderState.ACCEPTED] = true, [Const.OrderState.CANCELLED] = true },
    [Const.OrderState.ACCEPTED] = { [Const.OrderState.WORKING] = true, [Const.OrderState.OPEN] = true, [Const.OrderState.CANCELLED] = true },
    -- Also from ongoing work back to the board.
    --
    -- If this only worked from 'ACCEPTED', whoever started a step would be stuck
    -- with the order, and if he went off shift the car would sit there until
    -- someone cancelled the order. Finished steps stay finished - the next
    -- mechanic continues where the last one stopped.
    [Const.OrderState.WORKING]  = { [Const.OrderState.DONE] = true, [Const.OrderState.OPEN] = true, [Const.OrderState.CANCELLED] = true },
    [Const.OrderState.DONE]     = { [Const.OrderState.BILLED] = true, [Const.OrderState.WORKING] = true },
    [Const.OrderState.BILLED]   = {},
    [Const.OrderState.CANCELLED] = {},
}

function Order.canTransition(from, to)
    local targets = allowedTransitions[from]
    return targets ~= nil and targets[to] == true
end

--- The duration of a work step, compressed by Config.TimeScale.
---
--- In ONE place, because this is the only spot where a service becomes an
--- order step: a factor in every service table would be over a hundred
--- numbers to turn back.
---
--- Never below one second. A step without visible duration looks like one
--- that never happened - and then a test checks something different from
--- what runs later.
function Order.scaledDuration(duration)
    if type(duration) ~= 'number' then return duration end

    local scale = Config.TimeScale or 1.0
    if scale >= 1.0 then return duration end

    return math.max(1000, math.floor(duration * scale))
end

function Order.buildStep(serviceId, service, value, vehicleClass)
    return {
        service  = serviceId,
        label    = service.label,
        state    = Const.StepState.PENDING,
        station  = service.station,
        parts    = Pricing.partsFor(service, vehicleClass),
        duration = Order.scaledDuration(service.duration),
        bridge   = service.bridge,
        value    = value,
        variant  = Variant.describe(service, value),
    }
end

--- Is this step a FEE and not work?
---
--- A fee is a line on the invoice nobody works on: it has no station, no
--- duration, no part and no service in 'Config.Services'. Its price is on the
--- step itself ('fixedPrice') and does not depend on the vehicle value.
---
--- So far there is exactly one: towing.
function Order.isFee(step)
    return type(step) == 'table' and type(step.fixedPrice) == 'number'
end

--- The towing fee as an order line.
---
--- WHY A STEP AND NOT A SURCHARGE: the invoice is recalculated from the
--- FINISHED STEPS ('Billing.outstanding' -> 'Pricing.completedValue'). An
--- amount that only lives in 'order.price' falls out of that (the same
--- pitfall as with 'estimateDiscount' in server/order/lifecycle.lua). As a
--- step the fee survives every recalculation and is also visible on the order
--- card.
---
--- It is created FINISHED: the towing happened before the order is created.
--- An open step would make the order impossible to complete, because nobody
--- can work on it (server/order/steps.lua, 'accessibleStep').
---
--- NOT a service in 'Config.Services': everything there ends up in the
--- showroom catalog (server/catalog/availability.lua lists every service, it
--- can only be greyed out, not hidden). An orderable "towing" tile would be
--- exactly wrong - the fee comes from a trip that already happened.
function Order.towStep(fee)
    return {
        service    = 'towing',
        label      = L and L('tow.fee_line') or 'Towing',
        state      = Const.StepState.DONE,
        fixedPrice = math.max(0, math.floor(tonumber(fee) or 0)),
        duration   = 0,
    }
end

-- The order of the steps in the order: first everything without a station,
-- then the lift, finally the paint booth. That way the car goes onto the lift
-- once and into the booth once, instead of back and forth. Other stations
-- (dyno) sit between lift and booth - painting comes last.
local STATION_RANK = {
    [Const.Station.LIFT]       = 2,
    [Const.Station.PAINTBOOTH] = 4,
}

local function stationRank(step)
    if not step.station then return 1 end
    return STATION_RANK[step.station] or 3
end

local TUNING_RANK = {
    [Tuning.Feature.CONTROLUNIT] = 1,
    [Tuning.Feature.NEON]        = 2,
}

local function tuningRank(step)
    local service = Pricing.findService(step.service)
    local entry = service and service.tuning
    if not entry or entry.remove or entry.colorOnly then return 3 end
    return TUNING_RANK[entry.feature] or 3
end

--- One more piece on a step with 'mergeUnits' (the windows).
---
--- Parts, duration and label follow the count, so does the price
--- (Pricing.completedValue includes 'units'). Recomputed from the service, not
--- incremented: 'parts' initially points at the table in the config, and that
--- must not grow.
local function addUnit(step, service, vehicleClass)
    local units = (step.units or 1) + 1
    local parts = {}

    for item, count in pairs(Pricing.partsFor(service, vehicleClass) or {}) do
        parts[item] = count * units
    end

    local duration = Order.scaledDuration(service.duration)

    step.units = units
    step.parts = parts
    step.label = ('%s (%dx)'):format(service.label, units)
    if type(duration) == 'number' then step.duration = duration * units end
end

--- 'vehicleClass' decides the parts: on a motorbike a wheel part only needs
--- two pieces (Pricing.partsFor).
function Order.buildSteps(serviceIds, values, vehicleClass)
    local steps = {}
    local merged = {}

    for _, serviceId in ipairs(serviceIds) do
        local service = Pricing.findService(serviceId)
        if service then
            local ok, value = Variant.validate(service, values and values[serviceId])
            if ok then
                -- A service with 'mergeUnits' appears only ONCE in the order, every
                -- further mention is one more piece in that step.
                local existing = service.mergeUnits and merged[serviceId]

                if existing then
                    addUnit(existing, service, vehicleClass)
                else
                    local step = Order.buildStep(serviceId, service, value, vehicleClass)
                    steps[#steps + 1] = step

                    if service.mergeUnits then merged[serviceId] = step end
                end
            end
        end
    end

    -- Stable sort: within a group the order in which the services came stays -
    -- four tyres stay four steps in a row. 'table.sort' alone is not stable,
    -- hence the position as the second key.
    local position = {}
    for index, step in ipairs(steps) do position[step] = index end

    table.sort(steps, function(a, b)
        local ra, rb = stationRank(a), stationRank(b)
        if ra ~= rb then return ra < rb end
        local ta, tb = tuningRank(a), tuningRank(b)
        if ta ~= tb then return ta < tb end
        return position[a] < position[b]
    end)

    return steps
end

function Order.stepAt(order, index)
    return order.steps and order.steps[index] or nil
end

function Order.countByState(order, state)
    local count = 0

    for _, step in ipairs(order.steps or {}) do
        if step.state == state then count = count + 1 end
    end
    return count
end

function Order.isFinished(order)
    for _, step in ipairs(order.steps or {}) do
        if step.state ~= Const.StepState.DONE and step.state ~= Const.StepState.SKIPPED then
            return false
        end
    end
    return true
end

function Order.hasCompletedWork(order)
    return Order.countByState(order, Const.StepState.DONE) > 0
end

function Order.progress(order)
    local steps = order.steps or {}
    if #steps == 0 then return 0 end

    local finished = Order.countByState(order, Const.StepState.DONE)
        + Order.countByState(order, Const.StepState.SKIPPED)
    return math.floor((finished / #steps) * 100)
end

--- What must still be in storage for the open steps, by storage entry. An
--- entry is usually an item; wax and sealant count per tier separately,
--- because three tiers of the same item sit side by side in the slot.
function Order.requiredParts(order)
    local required = {}

    for _, step in ipairs(order.steps or {}) do
        if step.state == Const.StepState.PENDING then
            for item, count in pairs(step.parts or {}) do
                required[item] = (required[item] or 0) + count
            end

            local service = Pricing.findService(step.service)
            local consumes = service and service.consumes

            if consumes then
                local key = Const.PartKey(consumes.item, consumes.tier)
                required[key] = (required[key] or 0) + 1
            end
        end
    end
    return required
end
