-- te_mechanic: the deposit. Whoever agrees to an order pays the deposit he was shown before the order exists; without
-- cover there is no order. The workshop gets the money when the order ends, a cancelled order returns what no finished
-- work stands against, and deposit + bill are always the estimate, also with a discount.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_deposit_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

-- luacheck: push ignore 111
Log = setmetatable({}, { __index = function() return function() end end })
function L(key) return key end
function HasLocale() return false end
Money = tostring
Config = assert(load(assert(io.open("te_mechanic/config/config.default.lua")):read("*a"), "config", "t", {}))()
Config.Workshops = { mechanic = { label = "Garage" } }

dofile("te_mechanic/shared/const.lua")
dofile("te_mechanic/shared/variant.lua")
dofile("te_mechanic/shared/classes.lua")
dofile("te_mechanic/shared/pricing.lua")
Classes.workshopAccepts = function() return true end
Tuning = { Feature = { CONTROLUNIT = "controlunit", NEON = "neon" } }
dofile("te_mechanic/shared/order.lua")

local callbacks, messages = {}, {}
function CreateThread() end
function SetTimeout() end
function RegisterNetEvent() end
function AddEventHandler() end
function TriggerClientEvent(_, target, _, key) messages[#messages + 1] = tostring(target) .. ":" .. tostring(key) end
local function said(text)
    for _, m in ipairs(messages) do if m == text then return true end end
    return false
end

local players = {}
local function person(src, identifier)
    players[src] = { source = src, identifier = identifier, bank = 1000000, job = { name = "mechanic" },
        getName = function() return identifier end }
    players[src].getAccount = function() return { money = players[src].bank } end
end
TE = {
    getPlayer = function(src) return players[src] end,
    getPlayerByIdentifier = function(id) for _, p in pairs(players) do if p.identifier == id then return p end end end,
    callback = { registerCb = function(name, fn) callbacks[name] = fn end },
}
Permissions = { isOnDuty = function(job) return job.onDuty == true end, isBoss = function() return false end,
    hasAdminAce = function() return false end }

local society, onPay = 0, nil
Banking = {
    isAvailable = function() return true end,
    customerSource = function(id) local p = TE.getPlayerByIdentifier(id) return p and p.source end,
    takeFromBank = function(src, amount) players[src].bank = players[src].bank - amount if onPay then onPay() end return true end,
    chargeCustomer = function(src, amount) players[src].bank = players[src].bank - amount return true, "bank" end,
    addToWorkshop = function(_, amount) society = society + amount end,
    refundCustomer = function(id, amount)
        local p = TE.getPlayerByIdentifier(id)
        if p then p.bank = p.bank + amount end
        return p ~= nil
    end,
    reason = function(key) return key end,
}

local rows = 0
Db = { insertOrder = function() rows = rows + 1 return rows end, updateOrder = function() end,
    stamp = function(t) return t end, isRegistered = function() return true end, vehicle = function() end }
WorkshopKey = { orderChanged = function() end, graceEnd = function() end, consent = function() end }
Economy = { allPriced = function() return true end }
Alerts = { newOrder = function() end, toWorkshop = function() end }
Steps = { returnAllParts = function() end }
Colleagues = { onDuty = function() return {} end }
Valuation = { resolveByPlate = function() return 80000, 0 end, resolveFor = function() return 80000, 0 end,
    presentVehicle = function() return true end }
Availability = { validateSelection = function() return true end }
Garage = { vehicleOwner = function() end }
function GetPlayers() return { "1", "2" } end
function GetPlayerPed(src) return src end
function GetEntityCoords() return setmetatable({}, { __sub = function() return setmetatable({}, { __len = function() return 1 end }) end }) end

dofile("te_mechanic/server/order/repository.lua")
dofile("te_mechanic/server/order/lifecycle.lua")
dofile("te_mechanic/server/workshop/billing.lua")
Custody = { claim = function() end, unclaim = function() end, autoRelease = function() end,
    tellCustomer = function(order, key)
        local p = TE.getPlayerByIdentifier(order.customer)
        if p then TriggerClientEvent("te_mechanic:notify", p.source, "inform", key) end
    end,
    bill = function() return 0 end }
dofile("te_mechanic/server/workshop/estimate.lua")
-- luacheck: pop

local discount
Billing.discountFor = function() return discount end
Billing.fleetJobOf = function() return nil end

local ids = {}
for _, group in pairs(Config.Services) do
    for id, service in pairs(group) do
        if Pricing.partsCost(service, 0) > 0 and (service.price or 0) > 0 and not service.variants and not service.perUnit then
            ids[#ids + 1] = id
        end
    end
end
table.sort(ids)
local services = { table.unpack(ids, 1, 4) }
Config.Pricing.deposit.minOrder = 0

local function fresh()
    players, messages, society, onPay = {}, {}, 0, nil
    person(1, "char1:owner")
    person(2, "char1:mech")
    players[2].job.onDuty = true
end
local plates = 0
local function request(shown)
    plates = plates + 1
    return { plate = "TE " .. plates, workshop = "mechanic", services = services, vehicleValue = 80000, vehicleClass = 0,
        shownDeposit = shown, type = "tuning" }
end
local function finish(order)
    for _, step in ipairs(order.steps) do step.state = Const.StepState.DONE end
    order.state = Const.OrderState.DONE
    return Billing.charge(order, 80000, 0)
end

for _, case in ipairs({ { "customer" }, { "regular customer", "regular" }, { "agreed rate", 15 }, { "employee", "employee" } }) do
    fresh()
    discount = case[2]
    local order = assert(Lifecycle.create(1, request(1e9)))
    check(order.deposit > 0 and players[1].bank == 1000000 - order.deposit, case[1] .. ": own order takes the deposit " .. order.deposit)
    check(society == 0 and said("1:quote.deposit_taken"), case[1] .. ": told, the workshop has nothing yet")
    local result = finish(order)
    local paid = 1000000 - players[1].bank
    check(result.ok and paid == order.price, ("%s: deposit + bill %s = price %s"):format(case[1], paid, order.price))
    check(society == Pricing.workshopCut(order.deposit) + Pricing.workshopCut(paid - order.deposit),
        case[1] .. ": the workshop received its share of both payments")
end
discount = nil

-- No cover, not shown, shown lower, a second click while paying.
fresh()
players[1].bank = 0
local before = rows
local order, why = Lifecycle.create(1, request(1e9))
check(not order and why == "quote.deposit_failed" and rows == before, "no cover: no order")
fresh()
order, why = Lifecycle.create(1, request(0))
check(not order and why == "quote.deposit_changed" and players[1].bank == 1000000, "more than shown: refused, nothing taken")
order = Lifecycle.create(1, request(nil))
check(order and not order.deposit and players[1].bank == 1000000, "nobody was asked: nothing taken")

local again, second = request(1e9), nil
onPay = function() onPay = nil second = select(2, Lifecycle.create(1, again)) end
order = Lifecycle.create(1, again)
check(order and second == "order.busy" and players[1].bank == 1000000 - order.deposit, "second click while paying: one order, one deposit")

-- Cancelled.
fresh()
order = Lifecycle.create(1, request(1e9))
assert(Lifecycle.cancel(2, order.id))
check(players[1].bank == 1000000 and society == 0 and said("1:quote.deposit_refunded"), "the workshop declines: refunded")
order = Lifecycle.create(1, request(1e9))
assert(Lifecycle.cancel(1, order.id))
check(players[1].bank == 1000000 and society == 0, "the customer cancels before anybody accepted: refunded")
order = Lifecycle.create(1, request(1e9))
order.state, order.mechanic = Const.OrderState.ACCEPTED, "char1:mech"
local deposit = order.deposit
assert(Lifecycle.cancel(1, order.id))
check(players[1].bank == 1000000 - deposit and society == Pricing.workshopCut(deposit) and said("1:quote.deposit_kept"),
    "the customer backs out after it was accepted: the workshop keeps it")

-- All steps skipped: nothing was done, the deposit goes back when the order is closed.
fresh()
order = Lifecycle.create(1, request(1e9))
for _, step in ipairs(order.steps) do step.state = Const.StepState.SKIPPED end
order.state = Const.OrderState.DONE
check(Billing.charge(order, 80000, 0).ok and players[1].bank == 1000000 and society == 0, "nothing done: refunded")

-- The estimate of the diagnosis: he sees the deposit, accepting takes exactly that.
fresh()
local offer
local trigger = TriggerClientEvent
TriggerClientEvent = function(event, target, data, ...) -- luacheck: ignore 111
    if event == "te_mechanic:estimateOffer" then offer = data return end
    return trigger(event, target, data, ...)
end
plates = plates + 1
assert(Estimate.send(2, { plate = "TE " .. plates, services = services, target = 1, discount = 5 }))
check(offer.deposit > 0 and players[1].bank == 1000000, "the estimate names the deposit " .. offer.deposit)
local ok, _, accepted = Estimate.answer(1, offer.id, true)
check(ok and accepted.deposit == offer.deposit and players[1].bank == 1000000 - offer.deposit, "accepted: exactly that is taken")
check(finish(accepted).ok and 1000000 - players[1].bank == offer.total, "deposit + bill = estimate " .. offer.total)

fresh()
players[1].bank = 0
plates = plates + 1
assert(Estimate.send(2, { plate = "TE " .. plates, services = services, target = 1 }))
before = rows
ok, why = Estimate.answer(1, offer.id, true)
check(not ok and why == "quote.deposit_failed" and rows == before, "estimate without cover: no order")

-- A refund for a customer who is offline waits, survives a restart, and is paid once when he is back.
local kvp, there, got, loaded = {}, false, 0, nil
local function startBanking()
    local env = setmetatable({
        json = { encode = function(v) return v end, decode = function(v) return v end },
        GetResourceKvpString = function(key) return kvp[key] end,
        SetResourceKvp = function(key, value) kvp[key] = { table.unpack(value) } end,
        AddEventHandler = function(_, fn) loaded = fn end,
        SetTimeout = function(_, fn) fn() end,
        Safe = { IsAvailable = function() return true end, Export = function(_, name, _, _, amount)
            if name == "getSourceByCharacterId" then return there and 1 or nil end
            if name == "addMoney" then got = got + amount return true end
        end },
    }, { __index = _G })
    assert(loadfile("te_mechanic/server/bridge/banking.lua", "t", env))()
    return env.Banking
end
-- The KVP holds text in the game; the table here stands for it.
check(startBanking().refundCustomer("char1:owner", 500, "x") == false and got == 0, "offline: the refund waits")
startBanking()
loaded()
check(got == 0, "somebody else joins: still waiting")
there = true
loaded()
loaded()
check(got == 500 and next(kvp["te_mechanic:banking:refunds"]) == nil, "after a restart he is back: paid once")
check(said("1:quote.deposit_refunded_away"), "and he reads why the money came")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
