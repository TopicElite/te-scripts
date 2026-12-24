-- The real store, impound, release and key paths of te_garage and the theft check of te_carsteal, on
-- stubbed natives: each refusal next to the normal case that must still pass.
-- Start from the repository root: lua5.3 src/test/lua/garage_park_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

-- ── world ────────────────────────────────────────────────────────────
local world, players, now = {}, {}, 1000000
local handlers, bagHandlers, exported = {}, {}, {}
local notes, warns = {}, 0

local vec = {}
vec.__index = vec
vec.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, vec) end
vec.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
local function v3(x, y, z) return setmetatable({ x = x, y = y, z = z }, vec) end

local function vehicle(id, plate, model, at)
    world[id] = { plate = plate, model = model, at = at or v3(0, 0, 0), state = {} }
    return id
end

function DoesEntityExist(e) return world[e] ~= nil end
-- like FXServer: a native on a vehicle that is gone raises an error
local function ent(e) return assert(world[e], "invalid entity " .. tostring(e)) end
function NetworkGetEntityFromNetworkId(id) return world[id] and id or 0 end
function NetworkGetNetworkIdFromEntity(e) return e end
function NetworkGetEntityOwner() return 1 end
function GetVehicleNumberPlateText(e) return ent(e).plate end
function GetEntityModel(e) return ent(e).model end
function GetEntityCoords(e) return e >= 9000 and players[e - 9000].at or ent(e).at end
function GetEntityVelocity() return v3(0, 0, 0) end
function GetVehicleEngineHealth(e) return ent(e) and 900.0 end
function GetVehicleBodyHealth(e) return ent(e) and 800.0 end
function SetVehicleDoorsLocked() end
function DeleteEntity(e) world[e] = nil end
function GetAllVehicles() local o = {} for e in pairs(world) do o[#o + 1] = e end return o end
function GetPlayerPed(src) return players[src] and src + 9000 or 0 end
function GetVehiclePedIsIn(ped) return players[ped - 9000].seat or 0 end
function GetPedInVehicleSeat(e) for id, p in pairs(players) do if p.seat == e then return id + 9000 end end return 0 end
function GetPlayers() local o = {} for id in pairs(players) do o[#o + 1] = tostring(id) end return o end
function GetPlayerName(src) return "player" .. tostring(src) end
function GetGameTimer() return now end
function GetCurrentResourceName() return "te_garage" end
function GetResourceState() return "missing" end
function GetEntityFromStateBagName(bag) return tonumber(bag:match("%d+")) or 0 end
function joaat(s) local h = 0 for i = 1, #s do h = (h * 31 + s:byte(i)) % 4294967296 end return h end
function Entity(e)
    local bag = ent(e).state
    return { state = setmetatable({ set = function(_, k, v)
        bag[k] = v
        for _, h in ipairs(bagHandlers[k] or {}) do h("entity:" .. e, k, v) end
    end }, { __index = bag }) }
end
function AddStateBagChangeHandler(key, _, fn) bagHandlers[key] = bagHandlers[key] or {} table.insert(bagHandlers[key], fn) end
local removedHandlers = {}
function AddEventHandler(name, fn) if name == "entityRemoved" then table.insert(removedHandlers, fn) end end
function RegisterNetEvent(name, fn) if fn then handlers[name] = fn end end
function TriggerClientEvent(name, target, a) if name == "te_garage:notify" then notes[#notes + 1] = { target, a } end end

-- Threads and timers wait in a list, the test runs them when it wants the time to pass.
local threads = {}
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function SetTimeout(_, fn) CreateThread(fn) end
function Wait(ms) coroutine.yield(ms) end
Citizen = { Await = function(p) while p.value == nil do coroutine.yield(0) end return p.value end }
promise = { new = function() return { resolve = function(self, value) self.value = value end } end }
local longWait = {}
local function run(deadlinePassed)
    local list = threads
    threads = {}
    for _, co in ipairs(list) do
        if longWait[co] and not deadlinePassed then
            threads[#threads + 1] = co
        else
            local ok, ms = coroutine.resume(co)
            assert(ok, ms)
            longWait[co] = (tonumber(ms) or 0) >= 10000 or nil
            if coroutine.status(co) ~= "dead" then threads[#threads + 1] = co end
        end
    end
end

exports = setmetatable({}, { __call = function(_, name, fn)
    assert(exported[name] == nil, "export registered twice: " .. name)
    exported[name] = fn
end })
json = { encode = function(t) return t end, decode = function(t) return t end }
VehicleDb = { sql = function(s) return s end, schema = function() return {} end }

-- ── database ─────────────────────────────────────────────────────────
local rows, updates, holdDelete, beforeAnswer = {}, {}, nil, nil
local updateHits = 1
MySQL = {
    single = function(_, params, cb)
        if beforeAnswer then beforeAnswer() end
        cb(rows[params[1]:upper()])
    end,
    scalar = function(_, params, cb) local r = rows[params[1]] cb(r and r.type) end,
    query = function(_, _, cb) if cb then cb({}) end end,
    update = function(sql, params, cb)
        if sql:find("DELETE FROM impound_records", 1, true) then holdDelete = cb return end
        updates[#updates + 1] = { sql = sql, params = params }
        if cb then cb(updateHits) end
    end,
}

-- ── te_garage ────────────────────────────────────────────────────────
local jobs = { police = true }
TE = {
    getPlayer = function(src) return players[src] and players[src].x end,
    callback = { registerCb = function() end },
}
L = function(k) return k end
Config = {
    ImpoundReasonMinLen = 1, SpawnOwnerPollMs = 1, ParkMaxSpeed = 5.0, ParkProtectMs = 5000,
    Garages = {
        square = { kind = "public", type = "car", at = v3(0, 0, 0) },
        lot = { kind = "impound", type = "car", at = v3(0, 0, 0) },
        shop = { kind = "custody", type = "car", at = v3(0, 0, 0) },
    },
}
Permissions = {
    CanManageImpound = function(job) return jobs[job.name] == true end,
    CanImpound = function(job) return jobs[job.name] == true end,
}
local function quiet() end
Garage = {
    VALID_NATIVE_TYPES = {}, Log = quiet,
    Logger = { Debug = quiet, Info = quiet, Error = quiet, Warn = function() warns = warns + 1 end },
    Get = function(id) return Config.Garages[id] end,
    CanAccess = function(x, g) return g.kind ~= "custody" or x.job.name == "mechanic" end,
    AtGarage = function(_, g, pos) return #(pos - g.at) < 25 end,
    OwnsVehicle = function(x, row) return row.owner == x.identifier end,
    GarageAcceptsVehicle = function() return true end,
    IsFleet = function() return false end,
    TypeMatches = function() return true end,
    JobFromOwner = function(o) return o:match("^job:(.+)$") end,
    ModelHash = function(h) return tonumber(h) and math.floor(h) % 4294967296 or nil end,
    MergeParkProps = function(stored) return stored end,
    NativeTypeFromEntity = function() return nil end,
    CleanModelName = function() return nil end,
    HasColumn = function() return false end,
    HasImpoundColumn = function() return false end,
    OnColumnsReady = quiet, StockChanged = quiet, SetViewer = quiet,
}
GarageHome = { SQL = {} }

dofile("te_garage/shared/keys.lua")
dofile("te_garage/server/checks.lua")
dofile("te_garage/server/spawn.lua")
dofile("te_garage/server/keys.lua")
dofile("te_garage/server/impound.lua")
dofile("te_garage/server/main.lua")

local entityToPlate
for i = 1, 5 do
    local name, value = debug.getupvalue(GaragePlateOfEntity, i)
    if name == "entityToPlate" then entityToPlate = value end
end
assert(entityToPlate, "tracking table not found")

local deleted
Garage.DeleteWorldVehicle = function(plate) deleted = plate return 1, {} end
GarageEnsureImpoundRecord = quiet

local function track(plate, e)
    ActiveVehicles[plate] = { entity = e, netId = e, src = 1, unparkedAt = now - 60000, prepared = true }
    entityToPlate[e] = plate
end

local function reset()
    for _, e in ipairs({ 50, 60 }) do for _, h in ipairs(removedHandlers) do h(e) end end
    for k in pairs(world) do world[k] = nil end
    for k in pairs(ActiveVehicles) do ActiveVehicles[k] = nil end
    for k in pairs(entityToPlate) do entityToPlate[k] = nil end
    rows, updates, notes, warns, deleted, beforeAnswer = {}, {}, {}, 0, nil, nil
    local function player(id, job)
        return { at = v3(0, 0, 0), x = { source = id, identifier = "char1:" .. id, job = { name = job, grade = 0 } } }
    end
    players = { [1] = player("own", "none"), [2] = player("mech", "mechanic"), [3] = player("cop", "police") }
    rows["OWN 1"] = { owner = "char1:own", type = "car", stored = 0, vehicle = { model = 10 } }
    rows["OTHER 1"] = { owner = "char1:other", type = "car", stored = 0, vehicle = { model = 10 } }
end

local function park(src, garageId, netId, plate)
    players[src].seat = netId
    source = src
    handlers["te_garage:park"]({ garageId = garageId, netId = netId, plate = plate, props = {} })
    return #updates == 1, notes[#notes] and notes[#notes][2]
end

-- normal cases
reset() vehicle(50, "RANDOM", 10) track("OWN 1", 50)
check(park(1, "square", 50, "OWN 1") and deleted == "OWN 1", "own vehicle, server still sees the spawn plate: stored")
reset() vehicle(50, " OWN 1  ", 10)
check(park(1, "square", 50, "own 1"), "own vehicle not taken out through te_garage: stored by its plate")
reset() vehicle(50, "OWN 1", 10) track("OWN 1", 77)
check(park(1, "square", 50, "OWN 1"), "an old tracking entry without its vehicle does not block storing")
reset() vehicle(50, "OWN 1", 10 - 4294967296) track("OWN 1", 50)
check(park(1, "square", 50, "OWN 1"), "signed and unsigned model hash are the same model")
reset() vehicle(50, "OWN 1", 10) rows["OWN 1"].vehicle = {}
check(park(1, "square", 50, "OWN 1"), "a row without a stored model: stored")

-- a restart parked the row, the vehicle still stands in the world with its driver
reset() vehicle(50, "OWN 1", 10) rows["OWN 1"].stored = 1
check(park(1, "square", 50, "OWN 1") and not world[50] and deleted == nil, "copy left by a restart: stored, only this copy removed")
check(updates[1].sql:find("AND {stored} = 1", 1, true) and not updates[1].sql:find("engine", 1, true),
    "copy left by a restart: only while the row is parked, its condition is not taken over")
reset() vehicle(50, "OWN 1", 10) rows["OWN 1"].stored = 1 rows["OWN 1"].owner = "char1:other"
check(not park(1, "square", 50, "OWN 1") and world[50], "copy left by a restart: refused for somebody else")
reset() vehicle(50, "OWN 1", 10) rows["OWN 1"].stored = 1 updateHits = 0
check(select(2, park(1, "square", 50, "OWN 1")) == "not_out" and world[50], "row taken out again meanwhile: nothing removed")
updateHits = 1

-- plate and vehicle do not belong together
reset() vehicle(50, "OTHER 1", 10) track("OTHER 1", 50) vehicle(60, "OWN 1", 10) track("OWN 1", 60)
local stored, note = park(1, "square", 50, "OWN 1")
check(not stored and note == "park_wrong_vehicle" and warns == 1 and world[60],
    "own plate while sitting in another car: refused, the own car stays")
for _, garage in ipairs({ "shop", "lot" }) do
    reset() vehicle(50, "OWN 1", 10) track("OWN 1", 50) vehicle(60, "OTHER 1", 10) track("OTHER 1", 60)
    stored, note = park(garage == "shop" and 2 or 3, garage, 50, "OTHER 1")
    check(not stored and note == "park_wrong_vehicle" and deleted == nil, garage .. ": plate of another car refused, nothing deleted")
    reset() vehicle(50, "OTHER 1", 10) vehicle(60, "OTHER 1", 10) track("OTHER 1", 60)
    check(not park(garage == "shop" and 2 or 3, garage, 50, "OTHER 1"), garage .. ": same plate text, the real car is tracked: refused")
end
reset() vehicle(50, "OWN 1", 11)
stored, note = park(1, "square", 50, "OWN 1")
check(not stored and note == "park_wrong_vehicle", "same plate on another model: refused")
reset() vehicle(50, "OWN 1", 10) track("OWN 1", 50)
beforeAnswer = function() world[50] = nil end
check(not park(1, "square", 50, "OWN 1"), "vehicle gone while the database answers: refused without an error")

-- custody and impound
reset() vehicle(50, "OTHER 1", 10) track("OTHER 1", 50) GarageKeysSet(50, { ["char:char1:other"] = true })
stored, note = park(2, "shop", 50, "OTHER 1")
check(not stored and note == "park_no_key", "custody: mechanic without a key refused")
GarageKeysSet(50, { ["char:char1:other"] = true, ["char:char1:mech"] = true })
check(park(2, "shop", 50, "OTHER 1"), "custody: mechanic with a key from the customer allowed")
reset() vehicle(50, "OTHER 1", 10) track("OTHER 1", 50) GarageKeysSet(50, { ["job:mechanic"] = true })
check(park(2, "shop", 50, "OTHER 1"), "custody: mechanic with the workshop key of a taken-out car allowed")
reset() vehicle(50, "OTHER 1", 10) world[50].state.keys = { ["char:char1:mech"] = true }
check(not park(2, "shop", 50, "OTHER 1"), "custody: a key only in the state bag does not count")
reset() vehicle(50, "OTHER 1", 10) track("OTHER 1", 50)
check(park(3, "lot", 50, "OTHER 1") and updates[1].params[1] == 2, "impound: the manager stores somebody else's car he drives")

-- /impound
local function impound(netId, plate)
    source = 3
    handlers["te_garage:impound"]({ netId = netId, plate = plate, reason = "parked badly", permanent = true, garageId = "lot" })
    return updates[1] ~= nil
end
reset() vehicle(50, "RANDOM", 10) track("OTHER 1", 50)
check(impound(50, "OTHER 1"), "/impound: a freshly taken-out car under its real plate")
reset() vehicle(50, "OTHER 1", 10)
check(impound(50, "OTHER 1"), "/impound: a car te_garage does not track, by its plate")
reset() vehicle(50, "OTHER 1", 10) vehicle(60, "OTHER 1", 10, v3(900, 0, 0)) track("OTHER 1", 60)
check(not impound(50, "OTHER 1") and world[60], "/impound: the same plate text on another car refused")

-- key exports
reset() vehicle(50, "OTHER 1", 10) GarageKeysSet(50, { ["job:mechanic"] = true })
check(exported.HasVehicleKey(50, "char1:mech", "mechanic") and not exported.HasVehicleKey(50, "char1:mech"),
    "HasVehicleKey: the job counts when it is given")

-- /removekey protects the owner by the tracked plate
reset() vehicle(50, "CHANGED", 10) track("OWN 1", 50)
GarageKeysSet(50, { ["char:char1:own"] = true, ["char:char1:mech"] = true })
source = 2
handlers["te_garage:keys:remove"](50, 1)
check(exported.HasVehicleKey(50, "char1:own") and notes[1][2] == "cant_remove_owner",
    "/removekey: the owner keeps the key although the plate text changed")
source = 1
handlers["te_garage:keys:remove"](50, 2)
check(not exported.HasVehicleKey(50, "char1:mech"), "/removekey: another key can be removed")

-- release at the impound; addMoney lets other threads run, like a framework that waits
local function release(answerLate, affected)
    threads, holdDelete = {}, nil
    local money, result = 500, nil
    local x = {
        removeMoney = function(n) money = money - n return true end,
        addMoney = function(n)
            if coroutine.isyieldable() then coroutine.yield(0) end
            money = money + n
        end,
    }
    Garage.ImpoundReleaseCommit(x, "OWN 1", 200, false, function(ok, charged) result = { ok = ok, charged = charged } end)
    local answer = holdDelete
    run()                                   -- both threads start; the deadline waits
    if not answerLate then CreateThread(function() answer(affected) end) run() end
    run(true)                               -- the deadline, while addMoney of an answer may still wait
    if answerLate then CreateThread(function() answer(affected) end) end
    for _ = 1, 5 do run(true) end
    return money, result
end
local money, res = release(false, 1)
check(money == 300 and res.ok and res.charged, "release: charged once")
money, res = release(false, 0)
check(money == 500 and res.ok and not res.charged, "release: record gone meanwhile, refunded once")
for _, affected in ipairs({ 0, 1 }) do
    money, res = release(true, affected)
    check(money == 500 and not res.ok, "release: answer after the deadline (" .. affected .. " rows), refunded exactly once")
end

-- no cash: the fee comes from the bank account, and a refund goes back there
do
    threads, holdDelete = {}, nil
    local cash, bank, result = 50, 500, nil
    local reasons = {}
    local x = {
        getMoney = function() return cash end,
        getAccount = function() return { money = bank } end,
        removeMoney = function(n) if cash < n then return false end cash = cash - n return true end,
        addMoney = function(n) cash = cash + n end,
        removeAccountMoney = function(_, n, reason) bank = bank - n reasons.fee = reason return true end,
        addAccountMoney = function(_, n, reason) bank = bank + n reasons.refund = reason end,
    }
    Garage.ImpoundReleaseCommit(x, "OWN 1", 200, false, function(ok, charged) result = { ok = ok, charged = charged } end)
    local answer = holdDelete
    run()
    CreateThread(function() answer(1) end) run()
    for _ = 1, 5 do run(true) end
    check(result.ok and result.charged and cash == 50 and bank == 300, "release without cash: paid from the bank account")
    Garage.ImpoundReleaseUndo(x, "OWN 1", 200, nil)
    check(cash == 50 and bank == 500, "the spawn failed: refunded to the bank account")
    check(type(reasons.fee) == "string" and reasons.fee ~= "" and type(reasons.refund) == "string" and reasons.refund ~= "",
        "both bank bookings carry a reason for the account statement")
    bank = 100
    Garage.ImpoundReleaseCommit(x, "OWN 1", 200, false, function(ok, _, reason) result = { ok = ok, reason = reason } end)
    check(not result.ok and result.reason == "no_money" and cash == 50 and bank == 100, "neither covers the fee: nothing taken")
end

-- ── te_carsteal: when does a target count as stolen ──────────────────
bagHandlers, threads = {}, {}
Orders, Tracker = {}, { OnTaken = quiet, Stop = quiet }
Report, Notify = { Log = quiet }, quiet
Config.Yards, Config.Hints = { { label = "yard", coords = v3(0, 0, 0) } }, { check = 1 }
FW = { GetIdentifier = function() return "char1:own" end, GetPlayers = function() return {} end }
local hasKey
local bridge = { hasKey = function(_, ...) return hasKey(...) end }
exports = setmetatable({ te_bridge = bridge }, { __call = quiet })
dofile("te_carsteal/server/orders.lua")

local byNet
for i = 1, 20 do
    local name, value = debug.getupvalue(Orders.ByNet, i)
    if name == "byNet" then byNet = value end
end
local function steal(answer, atWheel)
    reset() vehicle(50, "TARGET", 10)
    players[1].seat = atWheel and 50 or nil
    hasKey = answer
    byNet[50] = { stage = "hunt", src = 1, identifier = "char1:own", yard = 1, netId = 50, secured = true,
        plate = "TARGET", hint = 3, hints = {}, endsAt = os.time() + 60 }
    Entity(50).state:set("keys", { ["char:char1:own"] = true }, true)
    return byNet[50].stage == "taken"
end
check(steal(function() return true end, true), "carsteal: hot-wired, the key script confirms: stolen")
check(not steal(function() return false end, true), "carsteal: key only in the state bag: not stolen")
check(steal(function() return nil end, true), "carsteal: key script cannot tell, thief at the wheel: stolen")
check(not steal(function() return nil end, false), "carsteal: key script cannot tell, nobody at the wheel: not stolen")
check(not steal(function() error("no such export") end, false), "carsteal: no answer at all, nobody at the wheel: not stolen")

if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all passed\n")
