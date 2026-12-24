-- Cases and target options of te_transport outside of FiveM: the state machine, the server around it (death, distance,
-- disconnect, robbery, second payout) and the options after the van streamed out and in again.
-- Start from the repository root: lua5.3 src/test/lua/te_transport_cases_test.lua

local fx = dofile("src/test/lua/fx_exports.lua")   -- calls between resources lose what FiveM loses
local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local V = {}
V.__index = V
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__add = function(a, b) return setmetatable({ x = a.x + b.x, y = a.y + b.y, z = a.z + b.z }, V) end
V.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, V) end

dofile("te_transport/shared/cases.lua")
dofile("te_transport/server/charges.lua")
local C = TransportCases

-- ---- the state machine ----
do
    local levels = { [0] = 10, [1] = 50, [2] = 120 }
    local function new() return { visited = {}, value = 10, level = 0, casesDelivered = 0, robbery = {}, driver = 1 } end

    local s = new()
    check(not C.collect(s, 1, "a", false, levels) and s.visited.a and s.level == 0 and not s.case, "empty station: visited, no case")
    check(C.collect(s, 1, "b", true, levels) and s.level == 1 and s.value == 50 and C.inTrunk(s) == 0, "a case raises the level and is in the hands, not in the trunk")
    check(not C.store(s, 2) and s.case ~= nil, "only the holder can store it")
    check(C.store(s, 1) and C.inTrunk(s) == 1, "stored: one in the trunk")
    check(C.take(s, 2) and C.inTrunk(s) == 0 and not C.take(s, 1), "taken by a colleague: nobody else can take it as well")
    check(C.giveBack(s, levels) == "trunk" and C.inTrunk(s) == 1 and s.level == 1, "let go: back in the trunk, level unchanged")

    C.collect(s, 1, "c", true, levels)
    check(s.level == 2 and s.value == 120, "second case")
    check(C.giveBack(s, levels) == "station" and s.level == 1 and s.value == 50 and not s.visited.c and C.isWaiting(s, "c"),
        "a case from a station goes back there: level and value as before, the station is open")
    C.collect(s, 1, "c", true, levels)
    check(s.level == 2 and not C.isWaiting(s, "c"), "picked up again: counted once")
    C.store(s, 1)
    C.collect(s, 1, "d", true, levels)
    check(s.level == 2 and s.value == 120 and C.inTrunk(s) == 2, "above the highest level nothing rises and the trunk keeps its two")
    C.giveBack(s, levels)
    check(s.level == 2 and s.value == 120, "and nothing falls when that one comes back")

    C.take(s, 1)
    local ok, last = C.deliver(s, 1)
    check(ok and not last and C.lootValue(s) == 60, "one of two handed over: a robbery finds the other half")
    C.take(s, 1)
    ok, last = C.deliver(s, 1)
    check(ok and last, "the last case")
    s.delivered = true
    check(C.lootValue(s) == 0, "after the delivery there is nothing to rob")
    check(C.lootValue(new()) == 10, "a van without cases carries its start value")
end

check(C.problem(false) == "gone" and C.problem(true, true, 1, 10) == "death" and C.problem(true, false, 11, 10) == "range"
    and C.problem(true, false, 9, 10) == nil and C.problem(true, false, nil, 10) == nil, "when the hands let go")
check(C.enter(5, 5, 0) == "store" and C.enter(5, 6, 0) == "leave" and C.enter(5, 0, 6) == "refuse" and C.enter(5, 0, 5) == nil
    and C.enter(5, 0, 0) == nil and C.enter(0, 6, 0) == "leave", "getting into a vehicle with a case")

do
    local tour = { driver = 1, trunk = 1, level = 1 }
    check(C.mayTake(tour, nil, true) and not C.mayTake(tour, nil, false) and not C.mayTake(tour, { netId = 7 }, true)
        and not C.mayTake(nil, nil, true), "take: security with free hands")
    check(C.mayStore(tour, { netId = 7 }, 7) and not C.mayStore(tour, { netId = 7 }, 8) and not C.mayStore(tour, nil, 7),
        "store: only into the van the case belongs to")
    check(not C.mayReturn(tour, 1) and C.mayReturn({ driver = 1, delivered = true }, 1) and C.mayReturn({ driver = 1, robbed = true }, 1)
        and not C.mayReturn({ driver = 1, delivered = true }, 2), "return: the driver, after the delivery or a robbery")
end

check(TransportMoney(25000, "en") == "$25,000" and TransportMoney(1234567.9, "de") == "1.234.567 $"
    and TransportMoney(900, "en") == "$900" and TransportMoney(nil, "de") == "0 $", "amounts in the way of the language")

-- ---- FiveM around the server files ----
local world, sent, threads, handlers, callbacks, paid

local function run()   -- every waiting thread one step
    local list = threads
    threads = {}
    for _, co in ipairs(list) do
        local ok, err = coroutine.resume(co)
        assert(ok, err)
        if coroutine.status(co) ~= "dead" then threads[#threads + 1] = co end
    end
end

local function fire(name, src, ...)
    source = src
    for _, fn in ipairs(handlers[name] or {}) do fn(...) end
end

local function sentTo(target, name)
    for i = #sent, 1, -1 do
        if sent[i].name == name and sent[i].target == target then return sent[i].args end
    end
end

local function server()
    world = { entities = {}, peds = {}, names = {}, jobs = {}, clock = 0, items = {}, alerts = {}, black = {}, removed = {} }
    sent, threads, handlers, callbacks, paid = {}, {}, {}, {}, 0
    local bridge = { secureVehicle = function(_, netId, owner) world.key = { netId, owner } return true end, log = function() end, addSocietyMoney = function(_, _, amount, reason) paid = paid + amount world.reason = reason return true end,
        getItemCount = function(_, src, item) return world.items[src .. item] or 1 end,
        removeItem = function(_, src, item) world.removed[#world.removed + 1] = item return true end,
        getInventorySystem = function() return world.inventory or "qb-inventory" end,
        canCarryItem = function(_, _, _, count) return count * 1000 <= 120000 end,
        addItem = function(_, src, item, count, metadata) world.loot = { src = src, item = item, count = count, metadata = metadata } return true end,
        notify = function(_, src, message) world.note = { src = src, text = message.text } end,
        addMoney = function(_, src, _, value) if world.noBlack then return false end world.black[src] = (world.black[src] or 0) + value return true end,
        dispatch = function(_, alert) world.alerts[#world.alerts + 1] = alert end }
    exports = fx.exports(setmetatable({ te_bridge = bridge }, { __call = function() end }))
    TE = {
        setLocale = function(l) return l end, locale = function(k, ...) return table.concat({ k, ... }, " ") end, notify = function() end, command = function() end,
        getPlayer = function(src) return world.jobs[src] and { identifier = "c" .. src, job = world.jobs[src], getName = function() return "P" .. src end } end,
        getLocale = function() return "en" end,
        callback = { register = function(name, fn) callbacks[name:match("[^:]+$")] = fn end },
    }
    local config = dofile("te_transport/config.default.lua")
    config.MaxLevel = 4
    config.SpawnPoint = vector3(config.SpawnPoint.x, config.SpawnPoint.y, config.SpawnPoint.z)
    for _, station in ipairs(config.Stations) do station.chance = 100 end
    Config = config

    function AddEventHandler(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
    function RegisterNetEvent(name, fn) if fn then AddEventHandler(name, fn) end end
    function TriggerClientEvent(name, target, ...) sent[#sent + 1] = { name = name, target = target, args = { ... } } end
    function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
    function Wait() coroutine.yield() end
    world.timers = {}
    function SetTimeout(_, fn) table.insert(world.timers, fn) end
    function GetGameTimer() return world.clock end
    function GetCurrentResourceName() return "te_transport" end
    function GetPlayerPed(src) return world.peds[src] and world.peds[src].id or 0 end
    function GetPlayerName(src) return world.names[src] end
    local function thing(id)
        if world.entities[id] then return world.entities[id] end
        for _, ped in pairs(world.peds) do if ped.id == id then return ped end end
    end
    function DoesEntityExist(id) return thing(id) ~= nil end
    function GetEntityCoords(id) return thing(id).at end
    function GetEntityHealth(id) return thing(id).health or 0 end
    function CreateVehicleServerSetter(_, _, x, y, z)
        world.entities[100] = { at = vector3(x, y, z), state = {} }
        return 100
    end
    function SetVehicleNumberPlateText() end
    function NetworkGetNetworkIdFromEntity(id) return id + 900 end
    function NetworkGetEntityFromNetworkId(id) return world.entities[id - 900] and id - 900 or 0 end
    function Entity(id)
        local e = world.entities[id]
        return { state = { set = function(_, key, value) e.state[key] = value end } }
    end
    function DeleteEntity(id)
        if not world.entities[id] then return end
        fire("entityRemoved", 0, id)
        world.entities[id] = nil
    end
    dofile("te_transport/server/main.lua")
    dofile("te_transport/server/robbery.lua")
end

local function join(src)
    world.peds[src] = { id = 200 + src, at = vector3(0, 0, 0), health = 200 }
    world.names[src] = "P" .. src
    world.jobs[src] = { name = Config.Job.Name, grade = Config.Job.MinRank }
end
local NET = 1000
local function place(src, at) world.peds[src].at = vector3(at.x, at.y, at.z) end
local function toStation(src, id)
    for _, st in ipairs(Config.Stations) do
        if st.id == id then place(src, st.coords) world.entities[100].at = vector3(st.coords.x + 5, st.coords.y, st.coords.z) end
    end
end
local function toBank(src)
    local c = Config.DeliveryPoints[2].coords
    place(src, c)
    world.entities[100].at = vector3(c.x + 3, c.y, c.z)
end
local function start()
    server()
    join(1) join(2)
    fire("te_transport:server:startSession", 1, { "l1", "l2" }, "fleeca_legion", false)
end
-- the bar at the bank: ask, wait, hand over
local function deliver(src)
    local quote = callbacks.getDeliveryQuote(src, NET)
    world.clock = world.clock + (quote.durationMs or 0)
    return callbacks.tryDeliver(src, NET)
end
local function charge(src, kind, wait)
    local answer = callbacks.startCharge(src, NET, kind)
    if not answer.ok then return answer end
    world.clock = world.clock + (wait or (kind == "c4" and Config.C4.placeDuration or Config.Thermite.placeWait))
    return callbacks.finishCharge(src, NET, kind)
end
local function timers() local list = world.timers world.timers = {} for _, fn in ipairs(list) do fn() end end
local function tour() return world.entities[100].state.te_transport_tour end

start()
check(tour() and tour().driver == 1 and tour().trunk == 0, "the van carries the state of the tour from the start")
check(world.key[1] == NET and world.key[2] == "job:" .. Config.Job.Name, "the company has the key, wherever the driver stands")
toStation(1, "l1")
check(callbacks.tryLoadStation(1, NET, "l1").loaded and tour().level == 1 and tour().trunk == 0, "case picked up")
check(callbacks.tryLoadStation(1, NET, "l2").holding == true, "asked again with a case in the hands: the client may show it again")
place(1, vector3(5000, 5000, 0))
check(callbacks.tryStoreCase(1, NET).reason == "too_far_from_vehicle", "storing needs the van")
run() run()
check(ActiveSessions[NET].case == nil and tour().level == 0 and sentTo(1, "te_transport:client:caseReturned")[1] == "case_back_station",
    "too far away: the case is at its station again and the player reads it")
check(#sentTo(1, "te_transport:client:tour")[3] == 0, "the station is open again for the driver")
run()
check(#threads == 0, "nothing keeps running without a case in the hands")

toStation(1, "l1")
check(callbacks.tryLoadStation(1, NET, "l1").loaded and tour().level == 1, "picked up again, counted once")
check(callbacks.tryStoreCase(2, NET).reason == "no_case_carried", "nobody else can store it")
check(callbacks.tryStoreCase(1, NET).ok and tour().trunk == 1, "in the trunk")
check(callbacks.tryStoreCase(1, NET).reason == "no_case_carried" and tour().trunk == 1, "a second time does nothing")
toStation(1, "l2")
callbacks.tryLoadStation(1, NET, "l2")
callbacks.tryStoreCase(1, NET)

toBank(1) toBank(2)
check(callbacks.getDeliveryQuote(1, NET).reason == "bank_wants_cases", "the bank wants the cases")
check(callbacks.tryTakeCase(2, NET).ok and callbacks.tryTakeCase(1, NET).reason == "case_in_hands" and tour().trunk == 1,
    "a colleague takes one, the driver cannot take the same time")
world.peds[2].health = 0
run() run()
check(tour().trunk == 2 and sentTo(2, "te_transport:client:caseReturned")[1] == "case_back_trunk", "dead: back in the trunk")
world.peds[2].health = 200
callbacks.tryTakeCase(2, NET)
world.names[2] = nil
fire("playerDropped", 2)
check(tour().trunk == 2 and ActiveSessions[NET].case == nil, "a colleague disconnects: back in the trunk, the tour goes on")
join(2) toBank(2)
callbacks.tryTakeCase(2, NET)
check(callbacks.tryDeliver(1, NET).reason == "bank_wants_cases", "only the hands with the case hand it over")
check(callbacks.getDeliveryQuote(2, NET).durationMs == nil and callbacks.tryDeliver(2, NET).allDelivered == false, "first case handed over")
callbacks.tryTakeCase(1, NET)
check(callbacks.tryDeliver(1, NET).reason == "delivery_too_fast" and paid == 0, "nobody skips the paperwork")
check(deliver(1).allDelivered == true
    and paid == Config.Levels[2] / 2, "last case: paid out")
check(world.reason == "reason_delivery Fleeca Legion Square 2", "the statement names the bank and the cases")
check(callbacks.tryDeliver(1, NET).ok == false and paid == Config.Levels[2] / 2, "no second payout")
check(callbacks.tryReturnVehicle(1, NET).reason == "return_at_hq", "the return needs the return point")
place(1, Config.SpawnPoint)
check(callbacks.tryReturnVehicle(1, NET).reason == "return_at_hq", "and the van there, not only the driver")
world.entities[100].at = Config.SpawnPoint
check(callbacks.tryReturnVehicle(2, NET).ok == false and callbacks.tryReturnVehicle(1, NET).ok and not world.entities[100]
    and next(ActiveSessions) == nil and next(DriverSessions) == nil, "returned: van and tour gone")

start()
for _, station in ipairs(Config.Stations) do station.chance = 0 end
toStation(1, "l1") callbacks.tryLoadStation(1, NET, "l1")
toStation(1, "l2") callbacks.tryLoadStation(1, NET, "l2")
toBank(1)
deliver(1)
deliver(1)
check(paid == Config.Levels[0] / 2, "a tour of empty stations pays once")
check(world.reason == "reason_empty_tour Fleeca Legion Square", "and says that there were no cases")

-- the tour is the drive of the van
start()
toBank(1)
local skippedTour = deliver(1)
check(skippedTour.ok and skippedTour.skipped and paid == 0, "straight to the bank without the stations: the tour ends, nothing is paid")
start()
toBank(1)
world.entities[100].at = Config.SpawnPoint
check(deliver(1).reason == "too_far_from_delivery" and paid == 0, "without the van at the bank nothing is handed over")
start()
toStation(1, "l1")
world.entities[100].at = Config.SpawnPoint
check(callbacks.tryLoadStation(1, NET, "l1").loaded, "a case from a station, the van still at the start")
place(1, Config.DeliveryPoints[2].coords)
check(deliver(1).reason == "too_far_from_delivery" and paid == 0, "and carried to the bank by hand: not without the van")
start()
fire("te_transport:server:startSession", 2, { "l1", "nowhere", "l1", 5, {} }, "fleeca_legion", false)
check(#ActiveSessions[DriverSessions[2]].orderedStationIds == 1, "a route keeps known stations, each once")
server() join(1)
fire("te_transport:server:startSession", 1, { "nowhere" }, "fleeca_legion", false)
check(next(ActiveSessions) == nil and not world.entities[100], "a route without a known station starts nothing")

-- charges
start()
place(2, world.entities[100].at)
check(callbacks.finishCharge(2, NET, "c4").reason == "charge_failed" and #world.removed == 0, "a charge nobody attached does not stick")
check(charge(2, "c4", 1000).reason == "charge_failed" and #world.removed == 0, "attached too quickly: nothing happens, the item stays")
check(#world.alerts == 1, "one alert for the attempt")
for _ = 1, 20 do callbacks.startCharge(2, NET, "c4") end
check(#world.alerts == 1, "starting again and again rings nobody a second time")
world.items["2c4_bomb"] = 0
check(callbacks.startCharge(2, NET, "c4").reason == "missing_item", "no item, no attempt")
world.items["2c4_bomb"] = 1
place(2, vector3(5000, 0, 0))
check(callbacks.startCharge(2, NET, "c4").reason == "too_far_from_vehicle", "far from the van: refused")
place(2, world.entities[100].at)
check(callbacks.startCharge(2, NET, "door").ok == false and callbacks.startCharge(2, NET, {}).ok == false
    and callbacks.startCharge(2, nil, "c4").ok == false, "nonsense is refused")
check(charge(2, "c4").ok and #world.removed == 1, "attached properly: it sticks and the item is gone")
check(world.entities[100].state.te_transport_c4.active and world.entities[100].state.te_transport_c4.x == nil,
    "every client learns of it through the van, without a position")
check(callbacks.startCharge(2, NET, "c4").reason == "charge_active", "one charge of a kind at a time")
fire("te_transport:server:defuseC4", 1, NET)
check(world.entities[100].state.te_transport_c4.active, "security has to stand at the van to take it off")
place(1, world.entities[100].at)
fire("te_transport:server:defuseC4", 1, NET)
check(world.entities[100].state.te_transport_c4 == false, "security takes it off")
local old = world.timers
world.timers = {}
check(charge(2, "c4").ok, "a second charge after that")
for _, fn in ipairs(old) do fn() end
check(world.entities[100].state.te_transport_c4.defusable and not ActiveSessions[NET].robbery.doorOpen,
    "the timers of the first charge do not touch the second")
timers()
local blast = sentTo(-1, "te_transport:client:c4Exploded")
check(ActiveSessions[NET].robbery.doorOpen and #blast == 1 and blast[1] == NET, "it goes off at the van, the server sends no position")
check(callbacks.startCharge(2, NET, "thermite").reason == "tour_robbed", "no charge on an open van")
do
    local lootOf = sentTo(-1, "te_transport:client:vehicleBreached")[3]
    local id = next(lootOf)
    place(2, lootOf[id].coords)
    world.jobs[2] = { name = "unemployed", grade = 0 }
    local pay = exports.te_bridge.addMoney
    exports.te_bridge.addMoney = function(...)   -- a second call while the first one is being paid
        exports.te_bridge.addMoney = pay
        check(callbacks.tryCollectLoot(2, NET, id).reason == "loot_gone", "the same pile twice at once: only one gets it")
        return pay(...)
    end
    check(callbacks.tryCollectLoot(2, NET, id).ok and world.black[2] == lootOf[id].value, "paid once")

    -- no black money (QBCore): the item
    world.noBlack = true
    local ids = {}
    for other in pairs(lootOf) do if other ~= id then ids[#ids + 1] = other end end
    local function collect(n) place(2, lootOf[ids[n]].coords) return callbacks.tryCollectLoot(2, NET, ids[n]) end
    check(collect(1).ok and world.loot.item == "markedbills" and world.loot.count == 1
        and world.loot.metadata.worth == lootOf[ids[1]].value and world.loot.metadata.description == nil,
        "one piece of marked bills carries the value of the pile")
    world.inventory = "ox_inventory"
    check(collect(2).ok and world.loot.metadata.description:sub(1, 1) == "$", "ox_inventory: the value is readable on the piece")
    Config.LootItemMode = "amount"
    check(lootOf[ids[3]].value > 120 and collect(3).reason == "loot_no_room", "as many pieces as money: too heavy an item is refused")
    lootOf[ids[3]].value = 50
    check(collect(3).ok and world.loot.count == 50 and world.loot.metadata == nil, "and a light one is counted")
    Config.LootItemMode = "worth"
end

-- robbery with a case in the hands
start()
toStation(1, "l1")
callbacks.tryLoadStation(1, NET, "l1")
place(2, world.peds[1].at)
check(charge(2, "thermite").ok and #world.alerts == 1, "thermite rings the police once it burns")
timers()
check(ActiveSessions[NET].case == nil and tour().robbed and sentTo(1, "te_transport:client:caseReturned")[1] == "case_robbed",
    "robbed: the case in the hands belongs to the loot")
check(callbacks.tryLoadStation(1, NET, "l2").reason == "tour_robbed", "no more cases after a robbery")
place(1, Config.SpawnPoint)
world.entities[100].at = Config.SpawnPoint
check(callbacks.tryReturnVehicle(1, NET).ok and paid == 0, "a robbed van can be returned, nothing is paid")
local lootId = next(sentTo(-1, "te_transport:client:vehicleBreached")[3])
local loot = sentTo(-1, "te_transport:client:vehicleBreached")[3][lootId]
place(2, loot.coords)
check(callbacks.tryCollectLoot(2, NET, lootId).ok and not callbacks.tryCollectLoot(2, NET, lootId).ok,
    "the loot is still there after the return, once")
check(sentTo(2, "te_transport:client:securedMoney")[1] == loot.value and callbacks.getSecuredMoney(2) == loot.value
    and callbacks.getSecuredMoney(1) == 0, "the guard's client knows that he has something to hand in, nobody else's")
do
    local c = Config.DeliveryPoints[2].coords
    place(2, c)
    check(callbacks.tryTurnInSecuredMoney(2).ok and sentTo(2, "te_transport:client:securedMoney")[1] == 0
        and callbacks.tryTurnInSecuredMoney(2).reason == "no_secured_money", "handed in: nothing left, the option goes")

    -- the booking fails while the player changes his character
    SecuredMoney.c2 = 500
    local getPlayer = TE.getPlayer
    local other = false
    TE.getPlayer = function(src) local p = getPlayer(src) if p and other then p.identifier = "other" end return p end
    PayCompany = function() other = true return false end
    check(callbacks.tryTurnInSecuredMoney(2).reason == "delivery_payout_failed" and SecuredMoney.c2 == 500
        and SecuredMoney.other == nil and sentTo(2, "te_transport:client:securedMoney")[1] == 0,
        "the booking failed: the money stays with the character it belongs to, the new one is told nothing")
    TE.getPlayer = getPlayer
end

-- ---- what the guard's client knows ----
do
    local source = assert(io.open("te_transport/client/main.lua")):read("a")
    local part = source:match("(local securedMoney = 0.-)\nif TE%.isLoaded")
    local on, answer, during = {}, nil, nil
    local env = { tonumber = tonumber, CreateThread = function(fn) fn() end,
        RegisterNetEvent = function(name, fn) on[name] = fn end, AddEventHandler = function(name, fn) on[name] = fn end,
        TE = { callback = { await = function() if during then during() end return answer end } } }
    local amount = assert(load(part .. "\nreturn function() return securedMoney end", "client", "t", env))()
    answer = 300 on["te_bridge:playerLoaded"]()
    check(amount() == 300, "after a character change the client asks for the amount")
    answer = nil on["te_bridge:playerLoaded"]()
    check(amount() == 300, "no answer in time: the known amount stays")
    answer = 0 during = function() on["te_transport:client:securedMoney"](700) end
    on["te_bridge:playerLoaded"]()
    check(amount() == 700, "an answer overtaken by a newer message is dropped")
    on["te_bridge:playerUnloaded"]()
    check(amount() == 0, "logged out: nothing to offer")
end

start()
toStation(1, "l1")
callbacks.tryLoadStation(1, NET, "l1")
DeleteEntity(100)
check(next(ActiveSessions) == nil and next(DriverSessions) == nil and sentTo(1, "te_transport:client:sessionEnded")[2] == "vehicle_gone"
    and sentTo(1, "te_transport:client:caseReturned")[1] == "tour_ended_case", "the van was deleted: the tour ends, nobody stays blocked")

start()
fire("onResourceStop", 0, "te_transport")
check(not world.entities[100], "resource stop: the van goes with the tour")
check(world.note and world.note.src == 1 and world.note.text == "tour_ended_restart", "and the driver is told")

-- ---- options after the van streams out and in ----
do
    local bag, existing, options, added = nil, {}, {}, 0
    threads = {}
    local now = 0
    function GetGameTimer() now = now + 100 return now end
    function AddStateBagChangeHandler(_, _, fn) bag = fn end
    function DoesEntityExist(id) return existing[id] ~= nil end
    local streamed = 0
    function GetEntityFromStateBagName() return streamed end
    function Entity(id) return { state = existing[id] } end
    function ApplyVehicleRobustness() end
    exports = { te_bridge = { addTargetEntity = function(_, entity, list) options[entity] = list added = added + 1 end } }
    dofile("te_transport/client/vehicle.lua")

    local me, carried, security = 1, nil, true
    AddVehicleOptions(function(netId)
        return {
            { name = "store", canInteract = function(e) return C.mayStore(TourOf(e), carried, netId) end },
            { name = "take", canInteract = function(e) return C.mayTake(TourOf(e), carried, security) end },
            { name = "return", canInteract = function(e) return C.mayReturn(TourOf(e), me) end },
        }
    end)
    AddVehicleOptions(function() return { { name = "thermite", canInteract = function() return true end } } end)
    local function offered(entity)
        local names = {}
        for _, o in ipairs(options[entity] or {}) do if o.canInteract(entity) then names[#names + 1] = o.name end end
        return table.concat(names, " ")
    end

    local state = { te_transport_tour = { driver = 1, trunk = 1, level = 1 } }
    streamed = 11 existing[11] = state
    bag("entity:1000", nil, true) run()
    check(offered(11) == "take thermite", "first stream-in: trunk and robbery options")

    existing[11] = nil streamed = 0
    bag("entity:1000", nil, true) run()
    streamed = 12 existing[12] = state   -- the vehicle appears a moment after its bag
    run() run()
    check(offered(12) == "take thermite", "a new handle after coming back has all options")
    bag("entity:1000", nil, true) run()
    check(#options[12] == 4, "the bag again: replaced, not doubled")

    carried = { netId = 1000 }
    check(offered(12) == "store thermite", "with the case in the hands: store")
    carried = nil state.te_transport_tour = { driver = 1, trunk = 0, level = 1, delivered = true }
    check(offered(12) == "return thermite", "after the delivery: return, without registering again")
    me, security = 2, false state.te_transport_tour = { driver = 1, trunk = 1, level = 1 }
    check(offered(12) == "thermite", "a stranger only sees the robbery options")
    security = true
    check(offered(12) == "take thermite", "joined the job late: the trunk opens without a new stream-in")
    local before = added
    bag("entity:1001", nil, true) streamed = 0 existing = {}
    for _ = 1, 100 do run() end
    check(added == before and #threads == 0, "a vehicle that never appears: given up, no endless loop")
end

-- ---- who is offered a charge ----
do
    local build, answer, asked, job, now = nil, { thermite = true, c4 = false }, 0, { name = "unemployed" }, 100000
    threads = {}
    local bridge = setmetatable({}, { __index = function() return function() end end })
    exports = { te_bridge = bridge }
    AddVehicleOptions = function(fn) build = fn end
    IsSecurityClient = function() return false end
    AddEventHandler, RegisterNetEvent, AddStateBagChangeHandler = function() end, function() end, function() end
    GetGameTimer = function() return now end
    TE.getJob = function() return job end
    TE.callback.await = function() asked = asked + 1 return answer end
    dofile("te_transport/client/robbery.lua")
    local function offered()
        local names = {}
        for _, o in ipairs(build(NET)) do if o.canInteract() then names[#names + 1] = o.name:match("place_(.+)$") end end
        run()
        return table.concat(names, " ")
    end
    offered()
    check(offered() == "thermite" and asked == 1, "only what the player carries is offered, asked once")
    now, answer = now + 3000, { thermite = true, c4 = true }
    offered()
    check(offered() == "thermite c4" and asked == 2, "an item bought meanwhile appears")
    job = { name = Config.Job.Name, grade = 0 }
    check(offered() == "", "nobody of the company is offered to blow up the own van")
end

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
