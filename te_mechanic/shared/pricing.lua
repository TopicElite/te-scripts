Pricing = {}

-- Shared so the catalog can show the same number the server will charge.
-- The client display is convenience, the server calculation is the truth.

local function round(value)
    return math.floor(value + 0.5)
end

function Pricing.findService(serviceId)
    for _, services in pairs(Config.Services) do
        if services[serviceId] then return services[serviceId] end
    end
    return nil
end

--- Which parts a service consumes on THIS vehicle.
---
--- Usually exactly 'service.parts'. On a motorbike wheel parts ('wheel = true'
--- in Config.Parts) are capped at Config.BikeWheelParts: it has two
--- wheels, "replace tyres" must not take four tyres from storage.
function Pricing.partsFor(service, vehicleClass)
    local parts = service and service.parts
    if type(parts) ~= 'table' or tonumber(vehicleClass) ~= Classes.BIKE_CLASS then
        return parts
    end

    local limit = Config.BikeWheelParts or 2
    local adjusted, changed = {}, false

    for item, count in pairs(parts) do
        local part = Config.Parts[item]

        if part and part.wheel and count > limit then
            count, changed = limit, true
        end
        adjusted[item] = count
    end

    return changed and adjusted or parts
end

--- 'parts' may be passed: an order step carries its own parts, already
--- capped and with its count (see Order.buildSteps).
function Pricing.partsCost(service, vehicleClass, parts)
    local total = 0

    for item, count in pairs(parts or Pricing.partsFor(service, vehicleClass) or {}) do
        local part = Config.Parts[item]
        if part then
            total = total + (part.buyPrice * count)
        end
    end

    local consumes = service and service.consumes
    if consumes then
        local part = Config.Parts[consumes.item]
        local entry = Const.TierOf(consumes.item, consumes.tier)
        local price = (entry and entry.buyPrice) or (part and part.buyPrice) or 0
        total = total + price
    end

    return total
end

function Pricing.servicePrice(service, vehicleValue, vehicleClass)
    local price = service.price or 0

    -- A service with price 0 is free on purpose (scrapping, for example). It
    -- must not be raised to the minimum price.
    if price <= 0 then return 0 end

    if Config.Pricing.base == Const.PriceBase.VEHICLE_VALUE then
        local reference = Config.Pricing.referenceValue

        -- NOT '(vehicleValue or reference)': in Lua 0 is TRUE, so the intended
        -- fallback would not apply at 0 - the price would become 0 and land on the
        -- minimum price. Hence the check for a usable number.
        local value = tonumber(vehicleValue)
        if not value or value <= 0 then value = reference end

        price = price * (value / reference)
    end

    price = price * Classes.factor(vehicleClass)
    return math.max(round(price), Config.Pricing.minServicePrice)
end

function Pricing.applySurcharge(price, surcharge)
    local percent = Config.Pricing.surcharge[surcharge] or 0
    return round(price * (1 + percent / 100))
end

--- How many percent a discount stands for.
---
--- Two forms, because there are two sources: the fixed discounts are a key in
--- Config.Pricing.discount ('regular', 'employee'), the one granted by the
--- workshop is a free number on the order. Both end up in the same place, so
--- it accepts both.
function Pricing.discountPercent(discount)
    if type(discount) == 'number' then return discount end
    if type(discount) ~= 'string' then return 0 end

    return Config.Pricing.discount[discount] or 0
end

function Pricing.applyDiscount(price, discount)
    local percent = Pricing.discountPercent(discount)
    if percent <= 0 then return price end

    return round(price * (1 - percent / 100))
end

--- Surcharges and discounts that depend on the CUSTOMER, not the service.
---
--- The order is deliberate: first the rush surcharge, then the discount. A
--- regular customer thus gets his ten percent on the rush surcharge too - he
--- pays for the hurry, but at his price.
---
--- 'modifiers' comes from the server (Billing.modifiersFor); the client only
--- gets it for display.
function Pricing.applyModifiers(price, modifiers)
    if type(modifiers) ~= 'table' then return price end

    -- At cost means at cost.
    --
    -- No rush surcharge and no further discount: the amount ALREADY is the most
    -- the workshop can give without losing money. A percentage off would be a
    -- loss, a surcharge on top would no longer be an employee price.
    if modifiers.atCost then return price end

    if modifiers.rush then
        price = Pricing.applySurcharge(price, 'rush')
    end

    if modifiers.discount then
        price = Pricing.applyDiscount(price, modifiers.discount)
    end

    return price
end

--- What the workshop keeps from a payment.
function Pricing.workshopCut(amount)
    local share = Config.Pricing.workshopShare or 100
    if share >= 100 then return amount end

    return round(amount * (share / 100))
end

--- What an order costs - and what the parts in it are worth.
---
--- 'atCost' calculates at PURCHASE PRICE: only the parts, no labour. That is
--- the employee price. A percentage would not do that - a discount sticks to
--- the sale price and still applies to a service without parts, although it
--- cost the workshop nothing.
function Pricing.orderTotal(serviceIds, vehicleValue, vehicleClass, workshopId, atCost)
    local total, parts = 0, 0

    for _, serviceId in ipairs(serviceIds) do
        local service = Pricing.findService(serviceId)
        if service then
            local cost = Pricing.partsCost(service, vehicleClass)
            parts = parts + cost

            if atCost then
                total = total + cost
            else
                total = total + Pricing.servicePrice(service, vehicleValue, vehicleClass)
            end
        end
    end

    return total, parts
end

function Pricing.deposit(orderTotal, partsCost)
    local config = Config.Pricing.deposit

    if not config or config.mode == Const.DepositMode.OFF then return 0 end
    if orderTotal < (config.minOrder or 0) then return 0 end

    local amount = 0
    if config.mode == Const.DepositMode.PARTS then
        amount = partsCost
    elseif config.mode == Const.DepositMode.PERCENT then
        amount = orderTotal * (config.percent / 100)
    elseif config.mode == Const.DepositMode.FIXED then
        amount = config.amount
    end

    amount = round(amount)
    if config.min > 0 then amount = math.max(amount, config.min) end
    if config.max > 0 then amount = math.min(amount, config.max) end

    return math.min(amount, orderTotal)
end

--- What the FINISHED work of an order is worth, before surcharges, discounts and what was already paid. 'atCost' as in
--- 'orderTotal'.
function Pricing.completedValue(order, vehicleValue, vehicleClass, atCost)
    local total = 0
    local fees = 0
    local work = false

    for _, step in ipairs(order.steps or {}) do
        if step.state == Const.StepState.DONE then
            -- A FEE (so far only towing) counts with its own amount and is not
            -- recalculated: it has no service in 'Config.Services', and it does
            -- not depend on the vehicle value - the tow truck drives the same
            -- distance for everyone.
            --
            -- Also at the EMPLOYEE PRICE: 'atCost' means purchase price, and the
            -- purchase price of a fee without parts would be zero. The workshop
            -- still made the trip. To change that, put an 'if atCost then' here.
            if Order.isFee(step) then
                fees = fees + step.fixedPrice
            else
                local service = Pricing.findService(step.service)
                if service then
                    work = true

                    -- A step can be several pieces (the windows, see
                    -- Order.buildSteps). Its parts are already multiplied by the
                    -- count, the price is multiplied here.
                    if atCost then
                        total = total + Pricing.partsCost(service, vehicleClass, step.parts)
                    else
                        total = total + Pricing.servicePrice(service, vehicleValue, vehicleClass)
                            * (tonumber(step.units) or 1)
                    end
                end
            end
        end
    end

    -- The switch from Config.Pricing: is the towing fee still due when the
    -- tow request never became a repair?
    --
    -- 'Billing.depositFor' asks the same for the estimate.
    -- Lives HERE and not where the estimate is declined: "declined" is not a
    -- state the order keeps - "no work was done" is, and that is the same
    -- statement. One place instead of two that drift apart.
    if fees > 0 and not work and Config.Pricing.towingFeeOnDecline == false then
        fees = 0
    end

    return total + fees
end
