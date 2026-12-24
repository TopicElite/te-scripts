-- te_mechanic: what the server enforces on orders. Billing charges only a customer who agreed, never more than
-- he agreed to, and credits the workshop only for money really taken; an order is billed once; a step finishes only
-- at the vehicle and after its time; a finished step may store only the tier it sold.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_security_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local warnings = 0
Log = setmetatable({ warn = function() warnings = warnings + 1 end }, -- luacheck: ignore 111
    { __index = function() return function() end end })
function L(key) return key end -- luacheck: ignore 111
function HasLocale() return false end -- luacheck: ignore 111

local source = assert(io.open("te_mechanic/config/config.default.lua")):read("*a")
Config = assert(load(source, "config", "t", {}))() -- luacheck: ignore 111

dofile("te_mechanic/shared/const.lua")
dofile("te_mechanic/shared/variant.lua")
dofile("te_mechanic/shared/classes.lua")
dofile("te_mechanic/shared/pricing.lua")
Tuning = { Feature = { CONTROLUNIT = "controlunit", NEON = "neon" } } -- luacheck: ignore 111
dofile("te_mechanic/shared/order.lua")

local saved = 0
Db = { updateOrder = function() saved = saved + 1 end, stamp = function(t) return t end } -- luacheck: ignore 111
-- The workshop keys have their own test (mechanic_key_test.lua).
WorkshopKey = { -- luacheck: ignore 111
    orderChanged = function() end, spawned = function() end, graceEnd = function() end, endGrace = function() end,
}
dofile("te_mechanic/server/order/repository.lua")
dofile("te_mechanic/server/workshop/billing.lua")
Billing.discountFor = function() return nil end

local told = {}
Money = tostring -- luacheck: ignore 111
Custody = { unclaim = function() end, autoRelease = function() end, tellCustomer = function(_, key) told[#told + 1] = key end } -- luacheck: ignore 111
Lifecycle = { tellClosed = function() end, tellMechanic = function() end } -- luacheck: ignore 111

-- The bank: who is online, what each charge returns, what the workshop received.
local online, pays, credited, charged = {}, true, 0, 0
Banking = { -- luacheck: ignore 111
    isAvailable = function() return true end,
    customerSource = function(identifier) return online[identifier] end,
    chargeCustomer = function(_, amount)
        if not pays then return false end
        charged = charged + amount
        return true, "bank"
    end,
    addToWorkshop = function(_, amount) credited = credited + amount end,
    reason = function(key) return key end,
}

local nextId = 0
local function finishedOrder(approved)
    nextId = nextId + 1
    local steps = Order.buildSteps({ "oil" }, {}, 0)
    for _, step in ipairs(steps) do step.state = Const.StepState.DONE end
    return { id = nextId, customer = "char1:owner", workshop = "mechanic", plate = "TE 1", rush = 0,
        state = Const.OrderState.DONE, steps = steps, approved = approved }
end

local outstanding = Billing.outstanding(finishedOrder(), 80000, 0)
check(outstanding > 0, "an oil change costs something: " .. tostring(outstanding))

-- Written up for somebody else, never agreed: nothing is charged, nothing is credited.
online["char1:owner"] = 7
local order = finishedOrder(nil)
local result = Billing.charge(order, 80000, 0)
check(not result.ok and result.reason == "billing.needs_approval", "no consent: refused")
check(credited == 0 and charged == 0 and order.state == Const.OrderState.DONE, "no consent: no money moved, still DONE")

-- Customer offline: no more "cash" that credits the workshop with money nobody paid.
online["char1:owner"] = nil
order = finishedOrder(outstanding)
result = Billing.charge(order, 80000, 0)
check(not result.ok and result.reason == "billing.customer_offline", "customer offline: refused")
check(credited == 0, "customer offline: the workshop gets nothing")

-- The customer cannot pay: nothing is credited.
online["char1:owner"] = 7
pays = false
result = Billing.charge(finishedOrder(outstanding), 80000, 0)
check(not result.ok and credited == 0, "charge declined: the workshop gets nothing")
pays = true

-- Normal case: agreed, online, paid. Credited exactly what was charged.
order = finishedOrder(outstanding)
result = Billing.charge(order, 80000, 0)
check(result.ok and result.amount == outstanding, "agreed order: charged " .. tostring(result.amount))
check(charged == outstanding and credited == Pricing.workshopCut(charged) and credited < charged,
    "credited: the workshop share of what was charged")
check(order.state == Const.OrderState.BILLED, "agreed order: BILLED")

check(#told == 1 and told[1] == "billing.charged_customer", "the customer is told what he paid, never without a charge")

-- Billed once: a second bill changes nothing.
local before = charged
result = Billing.charge(order, 80000, 0)
check(not result.ok and result.reason == "billing.already_billed" and charged == before, "second bill refused")

-- Far more open than agreed (a tow fee agreed, a repair added): a new estimate is needed, nothing is charged.
before = charged
order = finishedOrder(math.floor(outstanding / 2))
result = Billing.charge(order, 80000, 0)
check(not result.ok and result.reason == "billing.needs_approval" and charged == before,
    "open work beyond the agreed amount: billing.needs_approval")

-- Prices moved a little since the estimate: charged at the agreed amount.
local agreed = math.ceil(outstanding * 0.95)
result = Billing.charge(finishedOrder(agreed), 80000, 0)
check(result.ok and result.amount == agreed, "a small excess is charged at the agreed amount")

-- He agreed to the whole order and the value came out higher at billing: charged at the agreed amount.
order = finishedOrder(math.floor(outstanding / 2))
order.price = math.floor(outstanding / 2)
result = Billing.charge(order, 80000, 0)
check(result.ok and result.amount == order.approved, "agreed to the whole order: never refused, charged as agreed")

-- The lock: a call for the same order while one runs is refused, another order is not.
local inner, other
Repository.withLock(500, function()
    inner = select(2, Repository.withLock(500, function() return true end))
    other = Repository.withLock(501, function() return "free" end)
end)
check(inner == "order.busy", "same order while locked: order.busy")
check(other == "free", "another order is not blocked")
check(Repository.withLock(500, function() return "again" end) == "again", "the lock is released afterwards")
check(select(2, Repository.withLock(502, function() error("boom") end)) == "general.internal_error"
    and not Repository.isLocked(502), "an error releases the lock")

-- Consent never shrinks.
order = finishedOrder(nil)
Repository.approve(order, 300)
Repository.approve(order, 100)
check(Repository.approved(order) == 300, "an approval is not lowered")

-- Steps: the minimum time comes from the step's duration.
function AddEventHandler() end -- luacheck: ignore 111
function RegisterNetEvent() end -- luacheck: ignore 111
dofile("te_mechanic/server/order/steps.lua")
local step = { duration = 20000, startedAt = 1000 }
check(Steps.minimumSeconds(step) == 10, "20 s step: at least 10 s")
check(not Steps.longEnough(step, 1003), "finished after 3 s: too fast")
check(Steps.longEnough(step, 1012), "finished after 12 s: fine (lag allowed)")
check(Steps.longEnough({ duration = 20000 }, 0), "started before the check existed: let through")

-- Steps.finish: at the vehicle and after its time.
local near = true
Permissions = { -- luacheck: ignore 111
    isOnDuty = function() return true end,
    isBoss = function() return false end,
    standsAt = function() return near end,
}
TE = { getPlayer = function() return { identifier = "char1:mech", job = { name = "mechanic", grade = 1 } } end, -- luacheck: ignore 111
    callback = { registerCb = function() end, register = function() end } }
Wear = setmetatable({}, { __index = function() return function() end end }) -- luacheck: ignore 111
Steps.logToServiceBook = function() end
Config.Inspection.enabled = false

local working = finishedOrder(1000)
working.mechanic = "char1:mech"
working.state = Const.OrderState.WORKING
working.steps[1].state = Const.StepState.ACTIVE
working.steps[1].duration = 20000
working.steps[1].startedAt = os.time()
Repository.get = function() return working end

local done, reason = Steps.finish(1, working.id, 1, {})
check(not done and reason == "step.too_fast", "finish right after start: step.too_fast")
working.steps[1].startedAt = os.time() - 15
near = false
done, reason = Steps.finish(1, working.id, 1, {})
check(not done and reason == "step.too_far", "finish away from the car: step.too_far")
near = true
done = Steps.finish(1, working.id, 1, {})
check(done and working.steps[1].state == Const.StepState.DONE, "finish at the car after the time: DONE")

-- A finished tier may only store that tier.
local findService = Pricing.findService
Pricing.findService = function(id)
    if id == "engine2" then return { modType = 11, modIndex = 1 } end
end
json = { encode = function(value) return tostring(value) end } -- luacheck: ignore 111
dofile("te_mechanic/server/vehicle/persistence.lua")
local stored = { modEngine = 0 }
local merged, rejected = Persistence.merge(stored, { modEngine = 3 }, { service = "engine2", state = Const.StepState.DONE })
check(merged.modEngine == 0 and rejected ~= nil, "engine tier 2 sold, tier 4 reported: refused")
merged = Persistence.merge(stored, { modEngine = 1 }, { service = "engine2", state = Const.StepState.DONE })
check(merged.modEngine == 1, "engine tier 2 sold, tier 2 reported: stored")
merged = Persistence.merge(stored, { mods = { [11] = 3 } }, { service = "engine2", state = Const.StepState.DONE })
check(not merged.mods or merged.mods[11] ~= 3, "the same through the 'mods' table: refused")
Pricing.findService = findService

-- Multijob (Qbox): te_bridge answers { job, grade }; the second job counts for the employee price.
Db.jobOf = function() return "police" end
Safe = { Export = function(_, name) -- luacheck: ignore 111
    if name == "getMultijobs" then return { { job = "police", grade = 2 }, { job = "mechanic", grade = 0 } } end
end }
TE.multijobEntry = function(entry) return entry.job, entry.grade end
local jobs = table.concat(Billing.jobsOf("char1:owner"), ",")
check(jobs == "police,mechanic", "multijob entries with 'job': both jobs read (" .. jobs .. ")")
dofile("te_mechanic/shared/permissions.lua")
check(Permissions.belongsTo({ { job = "mechanic", grade = 0 } }, "mechanic"), "belongsTo reads { job, grade }")
check(not Permissions.belongsTo({ { job = "police", grade = 0 } }, "mechanic"), "belongsTo: another job does not count")

-- Workshop management: the boss flag of te_bridge, or the grade 'manage' when the workshop sets it.
do
    local before = Config.Workshops
    Config.Workshops = { mechanic = { duty = 1 }, bennys = { duty = 0, manage = 3 } }
    check(Permissions.isBoss({ name = "mechanic", grade = 4, boss = true }, "mechanic"), "boss grade: management")
    check(not Permissions.isBoss({ name = "mechanic", grade = 4, boss = false }, "mechanic"), "no boss flag, no 'manage': nobody")
    check(not Permissions.isBoss({ name = "police", grade = 4, boss = true }, "mechanic"), "boss of another job: no")
    check(not Permissions.isBoss({ name = "mechanic", grade = 0, boss = true }, "mechanic"), "below the duty grade: no")
    check(Permissions.isBoss({ name = "bennys", grade = 3 }, "bennys") and not Permissions.isBoss({ name = "bennys", grade = 2 }, "bennys"),
        "'manage' set: from that grade on")
    Config.Workshops = before
end
Safe.Export = function() return nil end

-- Custody: a reclaim pays open work first, bank then cash, and only what was really taken counts.
Valuation = { resolveByPlate = function() return 80000, 0 end } -- luacheck: ignore 111
Pricing.workshopCut = function(amount) return amount end
Db.toEpoch = function(value) return value end
local returned = 0
function exports() end -- luacheck: ignore 111
dofile("te_mechanic/server/workshop/custody.lua")
Custody.returnVehicle = function() returned = returned + 1 end
Steps.returnAllParts = function() end
Config.Custody.allowReclaim = true
Config.Custody.billOnEnd = true
Config.Custody.reclaimWithoutPayment = false
Config.Custody.reclaimFreeAfterHours = 48
Config.Pricing.deposit.forfeitOnReclaim = false
TE.getPlayer = function() return { identifier = "char1:owner" } end

local function inCustody(approved, hoursAgo)
    local o = finishedOrder(approved)
    o.state = Const.OrderState.WORKING
    o.custody = 1
    o.custody_since = os.time() - (hoursAgo or 1) * 3600
    o.deposit = 0
    Repository.get = function() return o end
    return o
end

-- Work not agreed, reclaimed at once: refused, the car stays, nothing moved.
local c0, r0 = charged, returned
order = inCustody(nil)
local got, why = Custody.reclaim(7, order.id)
check(not got and why == "custody.unpaid_work" and returned == r0 and charged == c0,
    "reclaim with work never agreed: refused, the car stays")
check(order.state == Const.OrderState.WORKING and order.custody == 1, "refused reclaim: order unchanged")

-- Agreed but he cannot pay (no bank, no cash): refused, no debt booked as paid.
pays = false
order = inCustody(outstanding)
got, why = Custody.reclaim(7, order.id)
check(not got and why == "custody.cannot_pay" and (order.billed_amount or 0) == 0 and returned == r0,
    "reclaim he cannot pay: refused, billed_amount unchanged")
pays = true

-- Normal case: agreed and paid (bank or cash through chargeCustomer), the car goes back, the workshop is credited.
local credit0 = credited
order = inCustody(outstanding)
local billed
got, billed = Custody.reclaim(7, order.id)
check(got and billed == outstanding and charged - c0 == outstanding and credited - credit0 == outstanding,
    "reclaim with agreed work: charged and credited " .. tostring(billed))
check(returned == r0 + 1 and order.custody == 0 and order.state == Const.OrderState.CANCELLED,
    "reclaim with agreed work: the car goes back")

-- The honest case: work nobody agreed to and nobody comes - after the wait he gets it back for the agreed part (0).
c0, r0 = charged, returned
order = inCustody(nil, 49)
got, billed = Custody.reclaim(7, order.id)
check(got and billed == 0 and charged == c0 and returned == r0 + 1, "after reclaimFreeAfterHours: back without charge")

-- The wait only covers work he did not agree to: an agreed bill is due after it as well.
pays = false
order = inCustody(outstanding, 49)
got, why = Custody.reclaim(7, order.id)
check(not got and why == "custody.cannot_pay" and order.custody == 1, "after the wait an agreed bill is still due")

-- A refused reclaim forfeits nothing.
Config.Pricing.deposit.forfeitOnReclaim = true
order = inCustody(outstanding)
order.deposit = 50
got = Custody.reclaim(7, order.id)
check(not got and order.deposit == 50, "refused reclaim: the deposit stays")
Config.Pricing.deposit.forfeitOnReclaim = false

-- The operator may let vehicles go without payment; nothing is booked as paid then.
Config.Custody.reclaimWithoutPayment = true
credit0 = credited
order = inCustody(outstanding)
got, billed = Custody.reclaim(7, order.id)
check(got and billed == 0 and (order.billed_amount or 0) == 0 and credited == credit0,
    "reclaimWithoutPayment: released, nothing booked as paid")
Config.Custody.reclaimWithoutPayment = false
pays = true

-- He agreed to the whole estimate; the parked car is valued higher than at the estimate: no refusal.
order = inCustody(math.floor(outstanding / 2))
order.price = order.approved
got, billed = Custody.reclaim(7, order.id)
check(got and billed == order.approved, "agreed to everything, higher value in custody: pays the agreed amount")

-- Picking up a settled order costs nothing, whatever the prices do.
c0 = charged
order = inCustody(outstanding * 2)
order.state = Const.OrderState.BILLED
order.billed_amount = math.floor(outstanding / 2)
got, billed = Custody.reclaim(7, order.id)
check(got and billed == 0 and charged == c0 and order.state == Const.OrderState.BILLED, "pickup of a paid order: free")

-- Somebody else's order: refused.
order = inCustody(outstanding)
order.customer = "char2:other"
got, why = Custody.reclaim(7, order.id)
check(not got and why == "order.not_yours", "reclaim of another customer's car: refused")

-- Custody ending with the customer offline: nothing counts as collected.
order = inCustody(outstanding)
check(Custody.bill(order, nil) == 0 and (order.billed_amount or 0) == 0, "custody bill without a payer: nothing booked")

-- The time limit: the customer pays if he is here, and an order busy with a reclaim is left for the next round.
TE.getPlayerByIdentifier = function(identifier) return online[identifier] and { source = online[identifier] } end
Custody.isEnabled = function() return true end
Db.garageOf = function() return Const.CustodyGarageId("mechanic"), true end
order = inCustody(outstanding, 200)
Db.expiredCustody = function(hours) return hours > 0 and { { id = order.id } } or {} end
c0 = charged
Repository.withLock(order.id, function()
    check(Custody.expire() == 0 and charged == c0 and order.custody == 1, "time limit during a reclaim: left alone")
end)
check(Custody.expire() == 1 and charged - c0 == outstanding and order.custody == 0, "time limit: charged once, released")

-- The real charge: bank first, then cash, and false when neither covers it.
do
    local stub, safe = Banking, Safe.Export
    local money = { bank = 10, cash = 500 }
    function GetResourceKvpString() return nil end -- luacheck: ignore 111
    Safe.Export = function(_, name, _, account, amount)
        if name ~= "removeMoney" or money[account] < amount then return false end
        money[account] = money[account] - amount
        return true
    end
    dofile("te_mechanic/server/bridge/banking.lua")
    local ok, account = Banking.chargeCustomer(7, 300, "x")
    check(ok and account == "cash" and money.cash == 200 and money.bank == 10, "money in cash: charged from cash")
    check(not Banking.chargeCustomer(7, 300, "x") and money.cash == 200, "neither covers it: nothing taken")
    Banking, Safe.Export = stub, safe -- luacheck: ignore 111
end

-- Workshop stash: server-only, opened by the server at a shelf for an employee on the job.
local events, warnedOpen = {}, {}
function RegisterNetEvent(name, fn) events[name] = fn end -- luacheck: ignore 111
local sentTo = {}
function TriggerClientEvent(name, _, _, key) sentTo[#sentTo + 1] = key or name end -- luacheck: ignore 111
function vector3(x, y, z) -- luacheck: ignore 111
    return setmetatable({ x = x, y = y, z = z }, { __sub = function(a, b)
        return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z },
            { __len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end })
    end })
end
local pedAt = vector3(0, 0, 0)
function GetPlayerPed() return 1 end -- luacheck: ignore 111
function GetEntityCoords() return pedAt end -- luacheck: ignore 111
Const.StashId = function(w) return "te_mechanic_" .. w end
Const.StoragePoints = function() return { { x = 10, y = 0, z = 0 } } end
Config.Workshops = { mechanic = { storage = { parts = true } } }
local opened, down, bag = 0, nil, {}
function Player() return { state = bag } end -- luacheck: ignore 111
Safe.Export = function(_, name, ...)
    if name == "getDownState" then return down end
    if name == "openStashForPlayer" then opened = opened + 1 return true end
    if name == "registerStash" then warnedOpen[#warnedOpen + 1] = (...) return true end
end
dofile("te_mechanic/server/bridge/inventory.lua")
dofile("te_mechanic/server/storage/stash.lua")
Inventory.registerStash("mechanic", "Workshop")
check(warnedOpen[1] and warnedOpen[1].serverOnly == true, "workshop stash registered server-only")

local job = { name = "mechanic", grade = 0 }
TE.getPlayer = function() return { identifier = "char1:mech", job = job } end
pedAt = vector3(500, 0, 0)
_G.source = 3
events["te_mechanic:openStash"]("mechanic")
check(opened == 0 and sentTo[#sentTo] == "storage.too_far", "stash from across the map: storage.too_far")
pedAt = vector3(10.5, 0, 0)
job = { name = "police", grade = 0 }
events["te_mechanic:openStash"]("mechanic")
check(opened == 0 and sentTo[#sentTo] == "general.no_permission", "stash for another job: refused")
job = { name = "mechanic", grade = 0 }
events["te_mechanic:openStash"]("mechanic")
check(opened == 1, "employee at the shelf: opened")
down = "dead"
events["te_mechanic:openStash"]("mechanic")
down, bag.isHandcuffed = nil, true
events["te_mechanic:openStash"]("mechanic")
bag.isHandcuffed = nil
check(opened == 1 and sentTo[#sentTo] == "storage.not_now", "down or cuffed: refused")
events["te_mechanic:openStash"](42)
check(opened == 1, "a malformed workshop id: ignored")

-- vehicleSpawned without a net id: only a car with that plate near the player is touched.
local drained = {}
Db.vehicle = function(plate) drained[#drained + 1] = plate return { wear = {} } end
Db.saveWear = function() end
Config.Wear.enabled = true
local nearby = {}
function GetAllVehicles() return nearby end -- luacheck: ignore 111
function GetVehicleNumberPlateText(entity) return entity.plate end -- luacheck: ignore 111
function NetworkGetNetworkIdFromEntity() return 77 end -- luacheck: ignore 111
function NetworkGetEntityFromNetworkId() return nearby[1] end -- luacheck: ignore 111
function DoesEntityExist(entity) return entity ~= nil and entity ~= 0 end -- luacheck: ignore 111
function CreateThread() end -- luacheck: ignore 111
GetEntityCoords = function(entity) return entity == 1 and pedAt or entity.at end
Const.SamePlate = function(a, b) return Const.Plate(a) == Const.Plate(b) end
Protection = { publish = function() end } -- luacheck: ignore 111
TuningStore = { publishTo = function() end } -- luacheck: ignore 111
Repository.activeForPlate = function() return nil end
Db.garageOf = function() return nil end
dofile("te_mechanic/server/vehicle/lifecycle.lua")
events["te_mechanic:vehicleSpawned"]("FAR 1", nil, nil)
check(#drained == 0, "spawn without net id, no such car near the player: no vehicle row touched")
nearby = { { plate = "NEAR 1", at = vector3(12, 0, 0) } }
events["te_mechanic:vehicleSpawned"]("NEAR 1", nil, nil)
check(drained[1] == "NEAR 1", "spawn without net id, the car stands next to him: handled")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
