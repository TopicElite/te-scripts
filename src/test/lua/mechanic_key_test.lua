-- The workshop's key for a customer's car: the real te_mechanic modules (orders, tow, custody, workshop key) against
-- the real key store of te_garage, on stubbed natives. A mechanic must be able to park the car as soon as the owner
-- agreed, and has no key without that consent or after the order is over. After billing he keeps it for a short time.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_key_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

-- ── world ────────────────────────────────────────────────────────────
local world, players, exported, running, notes = {}, {}, {}, { te_garage = true, te_bridge = true }, {}
local shared = setmetatable({}, { __index = _G })
local vec = {}
vec.__index = vec
vec.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, vec) end
vec.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
function shared.vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, vec) end
local HERE = shared.vector3(0, 0, 0)

function shared.DoesEntityExist(e) return world[e] ~= nil end
function shared.NetworkGetEntityFromNetworkId(id) return world[id] and id or 0 end
function shared.NetworkGetNetworkIdFromEntity(e) return e end
function shared.NetworkGetEntityOwner() return 1 end
function shared.GetVehicleNumberPlateText(e) return world[e].plate end
function shared.GetEntityCoords() return HERE end
function shared.GetPlayerPed(src) return players[src] and 9000 + src or 0 end
function shared.GetAllVehicles() local o = {} for e in pairs(world) do o[#o + 1] = e end table.sort(o) return o end
function shared.GetResourceState(name) return running[name] and "started" or "missing" end
function shared.GetPlayerName(src) return "player" .. src end
function shared.GetGameTimer() return 0 end
function shared.SetVehicleDoorsLocked() end
function shared.Entity(e)
    local bag = world[e].state
    return { state = setmetatable({ set = function(_, k, v) bag[k] = v end }, { __index = bag }) }
end
function shared.AddStateBagChangeHandler() end
function shared.RegisterNetEvent() end
function shared.TriggerClientEvent(name, src, _, key) if name == "te_mechanic:notify" then notes[#notes + 1] = { src, key } end end
function shared.IsDuplicityVersion() return true end

-- Threads run when the test lets time pass.
local threads = {}
function shared.CreateThread(fn) threads[#threads + 1] = fn end
function shared.Wait() end
-- Short timers run with the threads, longer ones when the clock gets there.
local clock, timers = os.time(), {}
shared.os = setmetatable({ time = function() return clock end }, { __index = os })
function shared.SetTimeout(ms, fn)
    if ms <= 1000 then threads[#threads + 1] = fn else timers[#timers + 1] = { at = clock + ms / 1000, fn = fn } end
end
local function settle()
    while #threads > 0 do table.remove(threads, 1)() end
end
local function pass(minutes)
    clock = clock + minutes * 60
    local due = timers
    timers = {}
    for _, timer in ipairs(due) do
        if timer.at <= clock then timer.fn() else timers[#timers + 1] = timer end
    end
    settle()
end

local function player(src, id, job, onDuty)
    players[src] = { source = src, identifier = id, job = { name = job, grade = 5, onDuty = onDuty ~= false },
        getName = function() return id end }
end
local callbacks = {}
shared.TE = {
    getPlayer = function(src) return players[src] end,
    getPlayers = function() local o = {} for src in pairs(players) do o[#o + 1] = src end return o end,
    getPlayerByIdentifier = function(id) for _, p in pairs(players) do if p.identifier == id then return p end end end,
    callback = { registerCb = function(name, fn) callbacks[name] = fn end },
}

local vehicleRows, keyScript = {}, "te_garage"

--- A resource: its own globals, exports of the others through `exports`.
local function resource(name)
    local env = setmetatable({ handlers = {} }, { __index = shared })
    exported[name] = {}
    env.AddEventHandler = function(event, fn)
        env.handlers[event] = env.handlers[event] or {}
        table.insert(env.handlers[event], fn)
    end
    env.GetCurrentResourceName = function() return name end
    env.exports = setmetatable({}, {
        __call = function(_, export, fn) exported[name][export] = fn end,
        __index = function(_, other)
            return setmetatable({}, { __index = function(_, method)
                local fn = exported[other] and exported[other][method]
                assert(fn, "no such export: " .. other .. ":" .. tostring(method))
                return function(_, ...) return fn(...) end
            end })
        end,
    })
    env.load = function(file) assert(loadfile(name .. "/" .. file, "t", env))() end
    env.fire = function(event, ...) for _, fn in ipairs(env.handlers[event] or {}) do fn(...) end end
    return env
end

exported.te_bridge = {
    getIntegration = function() return keyScript end,
    getOnDutySources = function(jobs)
        local out = {}
        for src, p in pairs(players) do if p.job.name == jobs[1] and p.job.onDuty then out[#out + 1] = src end end
        return out
    end,
}

-- ── te_garage ────────────────────────────────────────────────────────
local G, active
local function startGarage()
    G, active = resource("te_garage"), {}
    G.Config = {}
    G.Garage = { Logger = setmetatable({}, { __index = function() return function() end end }) }
    G.GarageFindActive = function(plate)
        for tracked, rec in pairs(active) do if tracked:lower() == plate:lower() then return tracked, rec end end
    end
    G.GarageIsTrackedEntity = function(e)
        for _, rec in pairs(active) do if rec.entity == e then return true end end
        return false
    end
    G.GaragePlateForNetId = function(id) for plate, rec in pairs(active) do if rec.entity == id then return plate end end end
    G.load("shared/keys.lua")
    G.load("server/checks.lua")
    -- The lock sync loop of the file never ends; only its start is needed here.
    local real = shared.CreateThread
    shared.CreateThread = function() end
    G.load("server/keys.lua")
    shared.CreateThread = real
    exported.te_garage.GetVehicleOwner = function(plate)
        local owner = vehicleRows[plate] and vehicleRows[plate].owner
        if not owner then return nil end
        local job = owner:match("^job:(.+)$")
        return { owner = owner, job = job, identifier = not job and owner or nil }
    end
    exported.te_garage.HasGarage = function() return true end
    G.fire("onResourceStart", "te_garage")
end
startGarage()

local nextEntity = 0
--- te_garage brings a car out: tracked, with the key of its owner.
local function bringOut(plate, src, noOwnerKey)
    nextEntity = nextEntity + 1
    world[nextEntity] = { plate = plate, state = {} }
    active[plate] = { entity = nextEntity, netId = nextEntity, src = src }
    G.GarageKeysSet(nextEntity, noOwnerKey and {} or G.Keys.InitialForOwner(vehicleRows[plate].owner))
    vehicleRows[plate].stored = 0
    return nextEntity
end
local function despawn(plate)
    local entity = active[plate].entity
    world[entity], active[plate] = nil, nil
    G.fire("entityRemoved", entity)
end

--- The rule of te_garage for a workshop garage: the owner, or somebody with a key of the car.
local function mayPark(src, plate)
    local p = players[src]
    local entity = active[plate].entity
    if vehicleRows[plate].owner == p.identifier then return true end
    return exported.te_garage.HasVehicleKey(entity, p.identifier, p.job.name)
end
local function hasJobKey(plate, job)
    local keys = world[active[plate].entity].state.keys
    return keys ~= nil and keys["job:" .. (job or "mechanic")] == true
end

-- ── te_mechanic ──────────────────────────────────────────────────────
local M
local stored = {} -- the order table, survives a restart
local graceMinutes -- another Custody.keyGraceMinutes than the default
local function startMechanic()
    timers = {}
    M = resource("te_mechanic")
    local source = assert(io.open("te_mechanic/config/config.default.lua")):read("*a")
    M.Config = assert(load(source, "config", "t", {}))()
    M.Config.Workshops = { mechanic = { label = "A", duty = 0, kind = "all" }, second = { label = "B", duty = 0, kind = "all" } }
    if graceMinutes then M.Config.Custody.keyGraceMinutes = graceMinutes end
    M.L = function(key) return key end
    M.Money = tostring
    M.Log = setmetatable({}, { __index = function() return function() end end })
    M.load("shared/const.lua")
    M.load("shared/safe.lua")
    M.load("shared/permissions.lua")
    M.Pricing = { findService = function(id) return { id = id, label = id } end, workshopCut = function(n) return n end }
    M.Tuning = { Feature = { CONTROLUNIT = "controlunit", NEON = "neon" } }
    M.load("shared/order.lua")
    M.Order.buildSteps = function(services)
        local steps = {}
        for i, id in ipairs(services) do steps[i] = { service = id, state = M.Const.StepState.PENDING } end
        return steps
    end
    M.Const.DeliveryPoints = function() return { HERE } end
    M.Db = {
        insertOrder = function(o)
            stored[#stored + 1] = {}
            for k, v in pairs(o) do stored[#stored][k] = v end
            stored[#stored].id = #stored
            return #stored
        end,
        updateOrder = function(id, fields)
            for k, v in pairs(fields) do if v == false then stored[id][k] = nil else stored[id][k] = v end end
        end,
        orderById = function(id)
            local copy = {}
            for k, v in pairs(stored[id] or {}) do copy[k] = v end
            return stored[id] and copy
        end,
        ordersByWorkshop = function(workshop, states)
            local out = {}
            for _, o in ipairs(stored) do
                for _, state in ipairs(states) do
                    if o.workshop == workshop and o.state == state then
                        local copy = {}
                        for k, v in pairs(o) do copy[k] = v end
                        out[#out + 1] = copy
                    end
                end
            end
            return out
        end,
        stamp = function(t) return t end,
        toEpoch = function(t) return t end,
        garageOf = function(plate)
            local row = vehicleRows[plate]
            if row then return row.garage, row.stored ~= 0 end
            return nil, false
        end,
        rebookGarage = function(plate, garage) vehicleRows[plate].garage = garage return true end,
        moveToGarage = function(plate, garage) vehicleRows[plate].garage = garage return true end,
        billedForPlate = function(plate, workshop)
            for i = #stored, 1, -1 do
                local o = stored[i]
                if o.plate == plate and o.workshop == workshop and o.state == "billed" and o.custody ~= 1 then return o end
            end
        end,
        ordersInKeyGrace = function()
            local out = {}
            for _, o in ipairs(stored) do
                if o.state == "billed" and o.custody ~= 1 and (o.key_until or 0) > clock then out[#out + 1] = o end
            end
            return out
        end,
        vehiclesInGarage = function(garage, owner)
            local out = {}
            for plate, row in pairs(vehicleRows) do
                if row.garage == garage and row.owner == owner and row.stored == 1 then out[#out + 1] = { plate = plate } end
            end
            return out
        end,
        isRegistered = function(plate) return vehicleRows[plate] ~= nil end,
        expiredCustody = function(hours)
            local out = {}
            for _, o in ipairs(stored) do if o.custody == 1 and hours > 0 then out[#out + 1] = { id = o.id } end end
            return out
        end,
    }
    M.Economy = { allPriced = function() return true end, towingFee = function() return 200 end }
    M.Classes = { workshopAccepts = function() return true end }
    M.Alerts = { newOrder = function() end, toWorkshop = function() end }
    M.Steps = { returnAllParts = function() end }
    M.Colleagues = { onDuty = function() return {} end }
    M.Stations = { sweep = function() end }
    M.Banking = { chargeCustomer = function() return true end, addToWorkshop = function() end }
    M.Valuation = { resolveByPlate = function() return 1, 0 end }
    M.Bootstrap = { isReady = function() return true end, awaitReady = function() return false end }
    M.load("server/bridge/garage.lua")
    M.load("server/order/repository.lua")
    M.load("server/order/lifecycle.lua")
    M.load("server/workshop/billing.lua")
    M.Billing.quote = function() return 100, { atCost = false } end
    M.Billing.cappedEstimateDiscount = function() return 0 end
    M.Billing.outstanding = function() return 100 end
    M.Billing.fleetJobOf = function() return nil end
    M.Billing.reason = function() return "x" end
    M.load("server/workshop/custody.lua")
    M.load("server/workshop/keys.lua")
    M.load("server/modules/towing.lua")
    M.load("server/workshop/api.lua")
    M.Alerts = { newOrder = function() end, toWorkshop = function() end }
    -- like the start of the resource
    M.Repository.load()
    M.WorkshopKey.load()
    M.WorkshopKey.refreshAll(true, true)
    settle()
end

local plates = 0
--- A fresh scene: owner (1), mechanic (2), colleague (3), stranger (4), mechanic of another workshop (5).
local function scene(owner)
    for src in pairs(players) do players[src] = nil end
    player(1, "char1:owner", "unemployed")
    player(2, "char1:mech", "mechanic")
    player(3, "char1:mate", "mechanic")
    player(4, "char1:other", "unemployed")
    player(5, "char1:rival", "second")
    plates = plates + 1
    local plate = ("CAR %d"):format(plates)
    vehicleRows[plate] = { owner = owner or "char1:owner", garage = "square", stored = 1 }
    keyScript = "te_garage"
    bringOut(plate, 1)
    return plate
end
local STATE
--- An order as the callbacks create it: `by` calls, `customer` pays, `consented` from an accepted estimate.
local function order(plate, by, customer, consented)
    local o, why = M.Lifecycle.create(by, { plate = plate, workshop = "mechanic", services = { "oil" }, vehicleClass = 0,
        vehicleValue = 1, customerOverride = customer, consented = consented })
    assert(o, why)
    settle()
    return o
end
local function custodyGarage() return M.Const.CustodyGarageId("mechanic") end
--- The mechanic parks in the workshop garage and te_mechanic opens the custody.
local function park(plate, o)
    despawn(plate)
    vehicleRows[plate].garage, vehicleRows[plate].stored = custodyGarage(), 1
    if o then M.Custody.start(2, o.id, nil, true) end
    settle()
end
local function takeOut(plate, src)
    local entity = bringOut(plate, src)
    M.WorkshopKey.spawned(plate, entity, vehicleRows[plate].garage, src)
    settle()
    return entity
end

startMechanic()
STATE = M.Const.OrderState

-- ── consent gives the key ────────────────────────────────────────────
local plate = scene()
check(not mayPark(2, plate), "no order: the mechanic cannot park the car")
local o = order(plate, 1)
check(mayPark(2, plate) and mayPark(3, plate), "order placed by the owner: the mechanics can park it")
check(not mayPark(4, plate) and not mayPark(5, plate), "a stranger and another workshop cannot")
check(mayPark(1, plate) and exported.te_garage.HasKey(1, active[plate].netId), "the owner keeps his key")

plate = scene()
o = order(plate, 2, "char1:owner", true)
check(mayPark(2, plate), "estimate accepted by the owner: the mechanic can park it")
M.Lifecycle.accept(2, o.id)
settle()
check(mayPark(2, plate), "still after the mechanic accepted the order")

plate = scene()
exported.te_garage.GiveKey(4, active[plate].netId)
order(plate, 2, "char1:other", true)
check(mayPark(2, plate), "estimate accepted by somebody the owner gave a key: the mechanic can park it")

plate = scene("job:police")
player(4, "char1:other", "police")
order(plate, 4)
check(mayPark(2, plate), "fleet car, order placed by a member of the faction: the mechanic can park it")

-- The late consent to an order written up by the mechanic ('te_mechanic:acceptQuote').
plate = scene()
o = order(plate, 2, "char1:owner")
check(not mayPark(2, plate), "order written up by the mechanic alone: no key")
M.WorkshopKey.consent(o, 1)
settle()
check(mayPark(2, plate), "the owner accepts the quote later: the mechanic can park it")

-- ── no consent, no key ───────────────────────────────────────────────
plate = scene()
order(plate, 2)
check(not mayPark(2, plate), "the mechanic orders for himself on the car of somebody else: no key")
plate = scene()
order(plate, 2, "char1:other", true)
check(not mayPark(2, plate), "estimate accepted by somebody without a key: no key")
plate = scene()
exported.te_garage.GiveKey(3, active[plate].netId)
order(plate, 2, "char1:mate", true)
check(not hasJobKey(plate) and mayPark(3, plate), "estimate accepted by a colleague holding a key: only his own key")
plate = scene()
local other = scene()
bringOut(plate, 1)
order(plate, 1)
check(mayPark(2, plate) and not mayPark(2, other), "another plate of the same owner: no key")
check(not hasJobKey(plate, "second"), "the other workshop has no key")

-- A plate text painted over by a client does not move the key to another car.
plate, other = scene(), nil
nextEntity = nextEntity + 1
world[nextEntity] = { plate = plate, state = {} }
other = nextEntity
order(plate, 1)
check(world[other].state.keys == nil and mayPark(2, plate), "same plate text on another car: only the real one gets the key")
world[other] = nil

-- ── the key goes when the order ends ─────────────────────────────────
for _, case in ipairs({
    { "billed, time over", function(ord) M.Billing.settle(ord, 100) settle() pass(15) end },
    { "cancelled by the customer", function(ord) M.Lifecycle.cancel(1, ord.id) end },
    { "cancelled by the mechanic", function(ord) M.Lifecycle.accept(2, ord.id) M.Lifecycle.cancel(2, ord.id) end },
}) do
    plate = scene()
    o = order(plate, 1)
    exported.te_garage.GiveKey(3, active[plate].netId) -- by the owner's own hand
    case[2](o)
    settle()
    check(not mayPark(2, plate) and not hasJobKey(plate), case[1] .. ": the key is gone")
    check(mayPark(3, plate) and mayPark(1, plate), case[1] .. ": the key the customer gave stays")
end

-- ── a short time after billing ───────────────────────────────────────
local function callback(name, ...)
    local answer
    callbacks["te_mechanic:" .. name](..., function(result) answer = result end, select(2, ...))
    settle()
    return answer
end
local function access(src) return exported.te_mechanic.HasGarageAccess(src, "mechanic") end
--- Parked in the workshop garage the way the game does it: te_garage stores, the client of the mechanic reports.
local function parkAndReport(p)
    despawn(p)
    vehicleRows[p].garage, vehicleRows[p].stored = custodyGarage(), 1
    return callback("custodyParked", 2, "mechanic", p)
end
local function billed(consent)
    local p = scene()
    local ord = consent == false and order(p, 2, "char1:owner") or order(p, 1)
    M.Billing.settle(ord, 100)
    settle()
    return p, ord
end

plate, o = billed()
check(o.state == STATE.BILLED and mayPark(2, plate) and mayPark(3, plate), "billed: the mechanics can still park it")
check(not mayPark(4, plate) and not hasJobKey(plate, "second"), "billed: nobody else can")
pass(14)
check(mayPark(2, plate), "after 14 minutes: still")
pass(1)
check(not mayPark(2, plate) and mayPark(1, plate), "after 15 minutes: only the customer has a key")

plate, o = billed()
check(not access(1), "billed, not parked yet: the workshop garage stays closed for the customer")
check(parkAndReport(plate).ok and stored[o.id].custody == 1 and stored[o.id].key_until == nil,
    "billed, then parked: custody, and the time after billing is over")
check(access(1), "billed, then parked: the customer can open the workshop garage")
takeOut(plate, 1)
check(not hasJobKey(plate), "collected within the time: no key for the workshop")
check(callback("vehicleCollected", 1, "mechanic", plate).ok, "collected: custody ended")
check(not hasJobKey(plate) and stored[o.id].custody == 0, "collected: still no key")
startMechanic()
check(not hasJobKey(plate), "collected, restart within the time: still no key")

plate, o = billed()
parkAndReport(plate)
takeOut(plate, 2)
check(mayPark(3, plate), "parked after billing and taken out by the staff again: custody gives the key")
pass(20)
check(mayPark(2, plate), "the same after the time: custody still decides")
vehicleRows[plate].garage = custodyGarage()
check(callback("reclaimVehicle", 1, o.id).ok, "billed car in custody: the customer can get it back at the desk")
check(not mayPark(2, plate) and stored[o.id].state == STATE.BILLED, "back at the desk: the key is gone, the order stays billed")

plate, o = billed()
check(callback("handOverVehicle", 2, o.id).ok and not mayPark(2, plate), "handed over on site: the key is gone at once")

plate = billed()
despawn(plate) -- the customer put it into his own garage
takeOut(plate, 1)
check(not hasJobKey(plate), "parked elsewhere and taken out by the customer within the time: no key")

plate = billed(false)
check(not mayPark(2, plate), "billed without consent: no key after billing either")

for _, src in ipairs({ 1, 2 }) do
    plate = scene()
    o = order(plate, 1)
    M.Lifecycle.accept(2, o.id)
    M.Lifecycle.cancel(src, o.id)
    settle()
    check(not mayPark(2, plate) and stored[o.id].key_until == nil, "cancelled by " .. src .. ": no time after it")
end

plate = billed()
o = order(plate, 1)
check(o.state == STATE.OPEN and mayPark(2, plate), "new order within the time: a normal order")
pass(15)
check(mayPark(2, plate), "the time of the old order ends: the new order gives the key")
plate = billed()
o = order(plate, 2, "char1:owner")
check(mayPark(2, plate), "new order without consent within the time: the car can still be parked")
pass(15)
check(not mayPark(2, plate), "after the time: no key without consent")
plate = billed()
o = order(plate, 1)
M.Lifecycle.cancel(1, o.id)
settle()
check(not mayPark(2, plate), "new order cancelled within the time: the key is gone")

plate = billed()
players[2].job.onDuty, players[3].job.onDuty = false, false
M.fire("te_bridge:jobChanged", 2)
settle()
check(not hasJobKey(plate), "nobody on duty within the time: no key")

plate = billed()
pass(5)
startMechanic()
check(mayPark(2, plate), "restart of te_mechanic within the time: the key stays")
pass(9)
check(mayPark(2, plate), "14 minutes after billing: still")
pass(1)
check(not mayPark(2, plate), "15 minutes after billing: gone, the restart did not start the time again")

plate = billed()
timers, clock = {}, clock + 16 * 60 -- te_mechanic is down while the time ends
check(hasJobKey(plate), "te_mechanic down: the key is still on the car")
startMechanic()
check(not mayPark(2, plate) and mayPark(1, plate), "restart of te_mechanic after the time: the key is gone")

plate = billed()
timers, clock = {}, clock + 16 * 60 -- the timer got lost
M.WorkshopKey.refreshAll(true)
check(not mayPark(2, plate), "without the timer the maintenance takes it")

plate = billed()
startGarage()
M.fire("te_garage:ready")
settle()
local car = nextEntity
local function mechanicHolds() return exported.te_garage.HasVehicleKey(car, "nobody", "mechanic") end
check(mechanicHolds(), "restart of te_garage within the time: the key stays")
pass(15)
check(not mechanicHolds(), "after the time: gone")

plate = billed()
graceMinutes = 0
startMechanic()
check(not mayPark(2, plate), "switched off at a restart: the key goes")
plate, o = billed()
check(not mayPark(2, plate) and o.key_until == nil, "0 minutes: the key goes with the billing")
check(parkAndReport(plate) and access(1), "0 minutes: parked with the customer's key, he can collect it")
graceMinutes = nil
startMechanic()

-- ── custody ──────────────────────────────────────────────────────────
plate = scene()
o = order(plate, 1)
players[1] = nil
check(mayPark(2, plate), "the owner logged out after his consent: the car can still be parked")
park(plate, o)
takeOut(plate, 3)
check(mayPark(2, plate) and mayPark(3, plate), "taken out of the workshop garage to work on it: key again")
player(1, "char1:owner", "unemployed")
o.pickup = 1
M.Repository.update(o, { state = STATE.BILLED })
settle()
check(mayPark(2, plate), "billed while in custody: the workshop can still put it back")
park(plate)
local collected = takeOut(plate, 1)
check(not hasJobKey(plate), "collected by the customer: no key for the workshop")
M.Custody.collected(o)
settle()
check(not hasJobKey(plate), "custody over: still none")
M.WorkshopKey.spawned(plate, collected, custodyGarage(), 2)
check(not hasJobKey(plate), "a mechanic naming the collected car: refused")

plate = scene()
o = order(plate, 1)
park(plate, o)
takeOut(plate, 2)
M.Custody.reclaim(1, o.id)
settle()
check(o.state == STATE.CANCELLED and not mayPark(2, plate), "reclaimed by the customer: the key is gone")

plate = scene()
o = order(plate, 1)
park(plate, o)
takeOut(plate, 2)
vehicleRows[plate].garage = custodyGarage()
check(mayPark(2, plate) and M.Custody.expire() >= 1, "the time limit ends the custody")
settle()
check(not mayPark(2, plate), "time limit: the key is gone")

-- Only parked at the workshop, no order: movable for the staff that takes it out.
plate = scene()
park(plate)
takeOut(plate, 2)
check(mayPark(3, plate), "car without an order taken out by the staff: movable")
startMechanic()
check(mayPark(3, plate), "the same after a restart of te_mechanic")
despawn(plate)

-- After a server restart the car of an order without consent stands in the workshop garage.
plate = scene()
order(plate, 2, "char1:owner")
park(plate)
notes = {}
takeOut(plate, 2)
check(not mayPark(2, plate) and notes[1] and notes[1][2] == "custody.key_needs_consent",
    "order without consent, taken out of the workshop garage: no key, and he is told why")

-- ── tow ──────────────────────────────────────────────────────────────
plate = scene()
assert(M.Towing.request(1, plate, nil, "mechanic"))
settle()
check(not mayPark(2, plate), "tow called, nobody accepted: no key")
assert(M.Towing.accept(2, plate))
settle()
check(mayPark(2, plate) and not hasJobKey(plate, "second"), "tow accepted: the mechanic can park it")
M.Towing.release(2, plate)
settle()
check(not mayPark(2, plate), "tow handed back: the key is gone")
M.Towing.accept(2, plate)
settle()
M.Towing.abort(2, plate)
settle()
check(not mayPark(2, plate), "tow ended by the workshop: the key is gone")
assert(M.Towing.request(1, plate, nil, "mechanic"))
M.Towing.accept(2, plate)
players[1] = nil
o = assert(M.Towing.deliver(2, plate))
settle()
check(o.key_consent == 1 and mayPark(2, plate), "tow delivered, the owner offline: the mechanic can park it")
M.Repository.update(o, { state = STATE.CANCELLED })
settle()
check(not mayPark(2, plate), "tow order cancelled: the key is gone")

-- The management sees what a colleague accepted, and may only end it.
plate = scene()
players[3].job.boss = true
M.Colleagues.onDuty = function() return { { source = 2 }, { source = 3 } } end
local towEvents = {}
local realTrigger = shared.TriggerClientEvent
shared.TriggerClientEvent = function(name, src) towEvents[#towEvents + 1] = name:sub(13) .. ":" .. src end
local function towOf(src)
    for _, entry in ipairs(callback("listTows", src).requests) do if entry.plate == plate then return entry end end
end
local function sentTow(event)
    local found = false
    for _, entry in ipairs(towEvents) do found = found or entry == event end
    return found
end
assert(M.Towing.request(1, plate, nil, "mechanic"))
check(towOf(3) and towOf(3).colleague == nil, "open tow: a normal row for the management")
M.Towing.accept(2, plate)
check(towOf(3) and towOf(3).colleague == "char1:mech" and sentTow("towColleague:3"), "tow accepted: the management sees who has it, at once")
check(towOf(2) and towOf(2).colleague == nil and not sentTow("towColleague:2"), "the mechanic himself has his own row")
players[3].job.boss = nil
check(towOf(3) == nil, "without the rank: a colleague's tow is not listed")
check(select(2, M.Towing.abort(3, plate)) == "order.not_yours", "without the rank: he cannot end it")
players[3].job.boss = true
towEvents = {}
check(M.Towing.abort(3, plate) == true and towOf(3) == nil and towOf(2) == nil, "the management ends it: gone for both")
check(sentTow("towWithdrawn:2") and not sentTow("towWithdrawn:3"), "the mechanic is told, whoever ended it is not")
assert(M.Towing.request(1, plate, nil, "mechanic"))
M.Towing.accept(2, plate)
towEvents = {}
assert(M.Towing.deliver(2, plate))
check(sentTow("towExpired:3"), "delivered: the row of the management goes")
shared.TriggerClientEvent = realTrigger
M.Colleagues.onDuty = function() return {} end
settle()

-- The customer cannot cancel work already done, and reads why.
plate = scene()
o = order(plate, 1)
M.Lifecycle.accept(2, o.id)
o.steps[1].state = M.Const.StepState.DONE
check(select(2, M.Lifecycle.cancel(1, o.id)) == "order.work_done", "cancelled after work was done: a reason of its own")

-- ── duty ─────────────────────────────────────────────────────────────
plate = scene()
order(plate, 1)
players[2].job.name = "unemployed"
check(not mayPark(2, plate) and mayPark(3, plate), "the mechanic lost the job: no key, his colleague keeps it")
players[3].job.onDuty = false
M.fire("te_bridge:jobChanged", 3)
settle()
check(not hasJobKey(plate), "nobody on duty any more: the key is gone")
players[3].job.onDuty = true
M.fire("te_bridge:jobChanged", 3)
settle()
check(mayPark(3, plate), "back on duty: key again")
players[3] = nil
M.fire("playerDropped")
settle()
check(not hasJobKey(plate), "the last mechanic left the server: the key is gone")

-- ── restarts ─────────────────────────────────────────────────────────
plate = scene()
o = order(plate, 1)
exported.te_garage.GiveKey(4, active[plate].netId)
startMechanic()
check(mayPark(2, plate), "restart of te_mechanic with the order open: the key stays")
stored[o.id].state = STATE.BILLED -- ended while te_mechanic was down, long ago
startMechanic()
check(not mayPark(2, plate) and mayPark(4, plate), "order over at the restart of te_mechanic: only the workshop key is gone")

plate = scene()
o = order(plate, 1)
startGarage() -- its records of the cars outside are empty now
M.fire("te_garage:ready")
settle()
local entity = nextEntity
local function holds(job) return exported.te_garage.HasVehicleKey(entity, "nobody", job) end
check(holds("mechanic"), "restart of te_garage with the order open: the key stays")
M.Repository.update(o, { state = STATE.CANCELLED })
settle()
check(not holds("mechanic") and world[entity].state.keys["char:char1:owner"], "cancelled after the restart of te_garage: gone")

-- ── cars the key system does not own ─────────────────────────────────
-- The workshop's own fleet: the job key is the key of the owner.
plate = scene("job:mechanic")
o = order(plate, 2)
M.Billing.settle(o, 100)
settle()
pass(15)
check(hasJobKey(plate), "own fleet car of the workshop: keeps its key after the order")

-- A job vehicle of another script, not in the vehicle table.
plate = scene()
vehicleRows[plate] = nil
exported.te_garage.GiveJobKey(active[plate].netId, "mechanic")
M.WorkshopKey.refreshAll(true)
check(hasJobKey(plate), "job vehicle of another script: its key is left alone")

-- Taken out of the impound by an officer: not even the owner has a key.
plate = scene()
despawn(plate)
bringOut(plate, 4, true)
order(plate, 1)
check(not hasJobKey(plate), "car held by the police: no key")

-- A registered car te_garage never managed (another garage script).
local function unmanaged()
    local p = scene()
    despawn(p)
    nextEntity = nextEntity + 1
    world[nextEntity] = { plate = p, state = {} }
    return p, nextEntity
end
plate, entity = unmanaged()
order(plate, 1)
local keys = world[entity].state.keys
check(keys and keys["job:mechanic"] and keys["char:char1:owner"], "car without keys so far: owner and workshop get one")
plate, entity = unmanaged()
keyScript = "qb-vehiclekeys"
order(plate, 1)
check(world[entity].state.keys == nil, "another key script in charge: the car is left alone")

-- ── what the customer hears ──────────────────────────────────────────
plate = scene()
local heard = {}
shared.TriggerClientEvent = function(event, src, _, key) if event == "te_mechanic:notify" then heard[#heard + 1] = src .. ":" .. key end end
o = order(plate, 1)
M.Lifecycle.accept(2, o.id)
check(table.concat(heard, ",") == "1:order.accepted_customer", "accepted: the customer is told, once")
M.Lifecycle.accept(2, o.id)
for _, step in ipairs(o.steps) do step.state = M.Const.StepState.DONE end
o.approved, o.approved_total = true, 1000
M.Lifecycle.complete(2, o.id)
check(table.concat(heard, ",") == "1:order.accepted_customer,1:order.completed_customer", "finished: the customer is told")
heard = {}
plate = scene("char1:mech")
o = order(plate, 2)
M.Lifecycle.accept(2, o.id)
check(#heard == 0, "his own car: the mechanic is not told about himself")
local function toldMechanic()
    local count = 0
    for _, entry in ipairs(heard) do if entry == "2:order.cancelled" then count = count + 1 end end
    return count
end
M.Lifecycle.cancel(2, o.id)
check(toldMechanic() == 0, "his own car cancelled by himself: only the answer to his click")
for _, case in ipairs({ { 1, 1 }, { 2, 0 } }) do
    plate = scene()
    o = order(plate, 1)
    M.Lifecycle.accept(2, o.id)
    heard = {}
    M.Lifecycle.cancel(case[1], o.id)
    check(toldMechanic() == case[2], "cancelled by " .. case[1] .. ": the mechanic is told once, and not when he did it")
end
shared.TriggerClientEvent = function() end

plate = scene()
running.te_garage = nil
o = M.Lifecycle.create(1, { plate = plate, workshop = "mechanic", services = { "oil" }, vehicleClass = 0, vehicleValue = 1 })
settle()
check(o ~= nil and not hasJobKey(plate), "te_garage not running: the order works, no key, no error")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
