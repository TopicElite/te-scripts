Repository = {}

local activeStates = {
    Const.OrderState.OPEN,
    Const.OrderState.ACCEPTED,
    Const.OrderState.WORKING,
    Const.OrderState.DONE,
}

local activeLookup = {}
for _, state in ipairs(activeStates) do activeLookup[state] = true end

local waiting = {
    [Const.OrderState.OPEN]     = true,
    [Const.OrderState.ACCEPTED] = true,
    [Const.OrderState.WORKING]  = true,
}

local cache = {}

--- Does this order still belong in memory?
---
--- An order in CUSTODY stays, whatever its state. Otherwise exactly the case
--- custody exists for drops out: finished, billed, vehicle waiting for pickup
--- in the workshop garage. 'billed' means "paid", not "off the table" - an
--- order is off the table only once the car is back with the customer.
local function isActive(order)
    if order.custody == 1 then return true end

    return order.state ~= Const.OrderState.BILLED
        and order.state ~= Const.OrderState.CANCELLED
end

local function cacheOrder(order)
    if not order then return nil end

    if isActive(order) then
        cache[order.id] = order
    else
        cache[order.id] = nil
    end
    return order
end

function Repository.load()
    local loaded = 0

    for workshopId in pairs(Config.Workshops) do
        for _, order in ipairs(Db.ordersByWorkshop(workshopId, activeStates)) do
            cache[order.id] = order
            loaded = loaded + 1
        end
    end

    Log.debug('%d active orders loaded', loaded)
    return loaded
end

function Repository.get(id)
    if cache[id] then return cache[id] end
    return cacheOrder(Db.orderById(id))
end

--- The order board of a workshop.
---
--- Memory only holds what is still running. That is not enough for the
--- tablet: a billed order would vanish the second it was finished - the
--- mechanic could not even check what he just billed, and handing the vehicle
--- over always comes AFTER billing. So the most recently closed ones are added
--- from the database.
function Repository.byWorkshop(workshopId)
    local orders, seen = {}, {}

    for _, order in pairs(cache) do
        if order.workshop == workshopId then
            orders[#orders + 1] = order
            seen[order.id] = true
        end
    end

    for _, row in ipairs(Db.recentlyBilled(workshopId,
        Config.Custody.deliverWithinHours or 24, 25))
    do
        if not seen[row.id] then orders[#orders + 1] = row end
    end

    -- Rush orders first, otherwise newest on top. A rush order is paid priority
    -- - if it gets lost in the list, the customer paid for nothing.
    table.sort(orders, function(a, b)
        local aRush = waiting[a.state] and (a.rush == 1 or a.rush == true) and 1 or 0
        local bRush = waiting[b.state] and (b.rush == 1 or b.rush == true) and 1 or 0

        if aRush ~= bRush then return aRush > bRush end
        return a.id > b.id
    end)

    return orders
end

function Repository.byCustomer(identifier)
    local orders = {}

    for _, order in pairs(cache) do
        if order.customer == identifier then
            orders[#orders + 1] = order
        end
    end

    table.sort(orders, function(a, b) return a.id > b.id end)
    return orders
end

--- The order that currently belongs to this vehicle.
---
--- A CANCELLED one no longer counts. It can still be in memory: 'isActive'
--- keeps every order with 'custody = 1', whatever its state - otherwise a
--- vehicle in the workshop garage would drop out of custody. Without this
--- check a cancelled order would still count as the current one: the board
--- shows none, but a new one cannot be created.
---
--- A BILLED one deliberately stays: as long as its vehicle is in the workshop
--- garage, custody depends on it (key handout, pickup, GetCustodyInfo).
--- 'Const.SamePlate' and not '==': 'order.plate' comes from the database and
--- may be lowercase, the search value arrives normalised. A raw comparison
--- would find NO order for any vehicle with a lowercase plate.
--- WHICH one, if several qualify.
---
--- The order of 'pairs' is not defined in Lua - returning on the first hit of
--- 'pairs(cache)' would, with several orders on one plate, return one but not
--- reliably the same and certainly not the intended one. Since billed orders
--- deliberately count (see above), a few completed visits to the same
--- workshop are enough for that. (E.g. 'Persistence.save' would find another
--- mechanic's billed order and fail with 'order.not_yours'; that caller now
--- passes its order, but there are other callers.)
---
--- The ranking therefore is: a still OPEN order wins (that is being worked
--- on, so it is the intended one in any case), otherwise the NEWEST. Both are
--- deterministic and match what callers expect.
function Repository.activeForPlate(plate)
    local open, newest

    for _, order in pairs(cache) do
        if Const.SamePlate(order.plate, plate) and order.state ~= Const.OrderState.CANCELLED then
            if activeLookup[order.state] then
                if not open or (order.id or 0) > (open.id or 0) then open = order end
            elseif not newest or (order.id or 0) > (newest.id or 0) then
                newest = order
            end
        end
    end

    return open or newest
end

--- Only an order still being worked on - billed and cancelled both do not
--- count. The question before creating a new order.
--- See 'Repository.activeForPlate': here too via 'Const.SamePlate'.
function Repository.openForPlate(plate)
    for _, order in pairs(cache) do
        if Const.SamePlate(order.plate, plate) and activeLookup[order.state] then return order end
    end
    return nil
end

--- Every order in memory for this plate.
function Repository.forPlate(plate)
    local orders = {}
    for _, order in pairs(cache) do
        if Const.SamePlate(order.plate, plate) then orders[#orders + 1] = order end
    end
    return orders
end

--- The plates of all orders in memory.
function Repository.plates()
    local plates, seen = {}, {}
    for _, order in pairs(cache) do
        local plate = Const.Plate(order.plate)
        if plate and not seen[plate] then
            seen[plate] = true
            plates[#plates + 1] = plate
        end
    end
    return plates
end

--- The order a just-parked vehicle belongs to.
---
--- First the running one. If there is none, the freshly billed one: that is
--- exactly how the normal case goes - the mechanic completes the order, gets
--- the invoice settled and THEN puts the car into the workshop garage for the
--- customer to collect. At that moment the order has already dropped out of
--- memory, and without this second look no custody would be created: the
--- vehicle would sit in the workshop garage without an order, and nobody
--- could release it.
---
--- With a time window, otherwise an old order would grab a vehicle weeks
--- later that was parked there for a completely different reason.
function Repository.deliverableForPlate(plate, workshopId)
    local row = Db.billedForPlate(plate, workshopId,
        Config.Custody.deliverWithinHours or 24)

    if not row then return nil end
    return Repository.get(row.id)
end

local function nameOf(identifier)
    if type(identifier) ~= 'string' then return nil end

    local xPlayer = TE.getPlayerByIdentifier(identifier)
    return xPlayer and xPlayer.getName() or nil
end

--- The panel shows people, not identifiers. Offline players stay nameless on
--- purpose: looking each one up would turn opening a panel into one database
--- query per order.
function Repository.describe(order)
    if not order then return nil end

    local described = {}
    for key, value in pairs(order) do described[key] = value end

    described.mechanicName = nameOf(order.mechanic)
    described.customerName = nameOf(order.customer)

    return described
end

function Repository.describeAll(orders)
    local described = {}

    for index, order in ipairs(orders) do
        described[index] = Repository.describe(order)
    end
    return described
end

--- The running orders of ONE mechanic.
---
--- Needed when he loses the connection: his started steps then stay on
--- 'active' and nobody cleans them up (Steps.releaseOrphaned).
function Repository.byMechanic(identifier)
    local orders = {}
    if type(identifier) ~= 'string' or identifier == '' then return orders end

    for _, order in pairs(cache) do
        if order.mechanic == identifier then
            orders[#orders + 1] = order
        end
    end
    return orders
end

function Repository.inCustody()
    local orders = {}

    for _, order in pairs(cache) do
        if order.custody == 1 then
            orders[#orders + 1] = order
        end
    end
    return orders
end

--- The orders of a customer in custody at a workshop.
---
--- Needed for the question whether the customer may use the workshop garage:
--- he may exactly when something of his is there and ALL of it is released.
function Repository.custodyOf(identifier, workshopId)
    local orders = {}

    for _, order in pairs(cache) do
        if order.custody == 1 and order.customer == identifier
            and (workshopId == nil or order.workshop == workshopId)
        then
            orders[#orders + 1] = order
        end
    end
    return orders
end

--- Every stored change of an order ends here; server/order/lifecycle.lua sets
--- 'Repository.onChange' and tells the open order cards.
local function changed(order)
    if Repository.onChange then Repository.onChange(order) end
end

function Repository.create(data)
    local id = Db.insertOrder(data)
    if not id then return nil end

    data.id = id
    data.created_at = Db.stamp(os.time())
    data.createdAt = os.time()
    cache[id] = data
    changed(data)
    return data
end

function Repository.update(order, fields)
    for column, value in pairs(fields) do
        -- In the database 'false' is NULL (see Db.updateOrder). In memory the same
        -- field should then be nil and not false - otherwise an order from the
        -- cache behaves differently from one loaded from the database after a
        -- restart.
        order[column] = value ~= false and value or nil
    end

    Db.updateOrder(order.id, fields)

    -- In BOTH directions, not just out. A billed order drops out of memory - if
    -- its vehicle is then put into the workshop garage, it is responsible again
    -- and has to come back. Only removing it would leave the custody in the
    -- database while nothing in the running server knew about it.
    cacheOrder(order)

    -- Here, because every way an order starts, ends or enters custody comes through.
    WorkshopKey.orderChanged(order, fields)
    changed(order)
    return order
end

function Repository.saveSteps(order)
    Db.updateOrder(order.id, { steps = order.steps })
    changed(order)
end

function Repository.forget(id)
    cache[id] = nil
end

-- Database calls yield, so two callbacks for the same order can interleave. Every
-- one-time effect on an order (book parts, finish a step, bill, cancel) runs under
-- this lock; a second call while it is held is refused instead of queued.
local held = {}

function Repository.withLock(id, fn, ...)
    if type(id) ~= 'number' then return nil, 'general.internal_error' end
    if held[id] then return nil, 'order.busy' end

    held[id] = true
    local results = table.pack(xpcall(fn, debug.traceback, ...))
    held[id] = nil

    if not results[1] then
        Log.error('Order #%d: %s', id, tostring(results[2]))
        return nil, 'general.internal_error'
    end

    return table.unpack(results, 2, results.n)
end

function Repository.isLocked(id)
    return held[id] == true
end

--- What the customer agreed to pay at most for this order (nil: nothing).
function Repository.approved(order)
    local value = order and tonumber(order.approved)
    return value and value >= 0 and math.floor(value) or nil
end

--- Records the customer's consent. Never lowers what he already agreed to.
function Repository.approve(order, amount)
    amount = math.max(0, math.floor(tonumber(amount) or 0))
    if amount <= (Repository.approved(order) or -1) then return order end

    return Repository.update(order, { approved = amount })
end
