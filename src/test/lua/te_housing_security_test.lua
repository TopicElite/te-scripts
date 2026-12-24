-- Rules of the te_housing server outside of FiveM, with the real server files and a stubbed game and database: contract
-- offers, leaving a house, deleting and evicting, prices the player confirmed, one paid change per house at a time.
-- Start from the repository root: lua5.3 src/test/lua/te_housing_security_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end

local function noop() end
local AGENCY, DOOR, FAR = { x = -716.4, y = 261.2, z = 84.14 }, { x = 500.0, y = 500.0, z = -30.0 }, { x = 5000.0, y = 0.0, z = 0.0 }
local ENTER = { x = 100.0, y = 100.0, z = 30.0 }

local game, handlers, callbacks, commands

local function vec(x, y, z)
    return setmetatable({ x = x, y = y, z = z }, {
        __sub = function(a, b) return vec(a.x - b.x, a.y - b.y, a.z - b.z) end,
        __len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end,
    })
end
vec3, vector3, vector4 = vec, vec, vec

local encoded = {}
json = {
    encode = function(value) encoded[#encoded + 1] = value return "json:" .. #encoded end,
    decode = function(text) return encoded[tonumber(tostring(text):match("^json:(%d+)$"))] end,
}

local function texts(prefix)
    return setmetatable({}, { __index = function(_, key) return prefix .. "." .. tostring(key) end })
end
Lang = setmetatable({}, { __index = function(_, section) return texts(section) end })

function GetCurrentResourceName() return "te_housing" end
function GetGameTimer() return game.now end
function GetResourceState() return "missing" end
function GetPlayerPed(src) return src end
function GetEntityCoords(ped) local p = game.at[ped] or FAR return vec(p.x, p.y, p.z) end
function GetPlayerRoutingBucket(src) return game.bucket[src] or 0 end
function SetPlayerRoutingBucket(src, bucket) game.bucket[src] = bucket end
function TriggerClientEvent(name, target, ...) game.sent[#game.sent + 1] = { name = name, target = target, args = { ... } } end
TriggerLatentClientEvent = noop
function RegisterNetEvent(name, fn) handlers[name] = fn end
function AddEventHandler(name, fn) if name == "playerDropped" then return end handlers[name] = fn end
SetTimeout = noop
function CreateThread(fn) if game.collect then game.threads[#game.threads + 1] = coroutine.create(fn) end end
function Wait() if coroutine.isyieldable() then coroutine.yield() end end
function joaat() return 1 end
exports = setmetatable({ te_bridge = setmetatable({
    getInventoryItems = function(_, name) return table.unpack(game.stash[name] or { false, "unknown_stash" }) end,
    createTemporaryStash = function(_, def) game.stash.temp = { def.items or {} } return "temp" end,
    addStashItem = function(_, name, item, count)
        if game.closed[name] then return false, "open" end
        local list = game.stash[name][1]
        list[#list + 1] = { name = item, count = count, slot = #list + 1 }
        return true
    end,
    removeStashItem = function(_, name, item) for i, e in ipairs(game.stash[name][1]) do
        if e.name == item then table.remove(game.stash[name][1], i) return true end
    end end,
    getInventorySystem = function() return "qb-inventory" end,
    getInventoryFeatures = function() return game.features or { stashes = true } end,
    closeStashForPlayer = function(_, src, name) game.closedFor[#game.closedFor + 1] = src .. name return true end,
    clearStash = function(_, name) game.cleared[#game.cleared + 1] = name end,
    addSocietyMoney = function(_, _, amount, reason) game.society, game.reason = game.society + amount, reason return true end,
    removeSocietyMoney = function(_, _, amount, reason) game.society, game.reason = game.society - amount, reason return true end,
    getIntegration = function() return "te_banking" end,
}, { __index = function() return function() return true end end }) }, { __call = noop })

TE = { callback = { register = function(name, fn) callbacks[name] = fn end },
    command = function(name, a, b) commands[name] = b or a end, commandName = function(n) return n end,
    locale = function(key) return key end }

local function boot()
    game = { now = 100000, at = {}, bucket = {}, sent = {}, stash = {}, cleared = {}, money = {}, society = 0, notes = {},
        queries = {}, transactions = {}, jobs = {}, admin = {}, warnings = 0, offline = {}, closed = {}, threads = {}, closedFor = {}, yieldOnUpdate = false }
    handlers, callbacks, commands = {}, {}, {}
    Config = dofile("te_housing/config/config.default.lua")
    Config.Shells.find = function() return nil end
    Log = { Info = noop, Debug = noop, Box = noop, Error = noop, Warn = function() game.warnings = game.warnings + 1 end }
    Audit = { Log = noop, Money = tostring, Code = tostring, When = tostring }
    FW = {
        GetIdentifier = function(src) if game.offline[src] or not src then return nil end return "char" .. src end,
        GetName = function(src) return "Name " .. src end,
        GetSource = function(id) local s = tonumber((tostring(id):gsub("char", ""))) return s and not game.offline[s] and s or nil end,
        GetPlayers = function() return {} end, OnPlayerLoaded = noop, OnJobChange = noop,
        GetJob = function(src) return game.jobs[src] end, HasJob = function() return false end,
        GetMoney = function(src) return game.money[src] or 0 end,
        RemoveMoney = function(src, _, n) if (game.money[src] or 0) < n then return false end game.money[src] = game.money[src] - n return true end,
        AddMoney = function(src, _, n) game.money[src] = (game.money[src] or 0) + n return true end,
        IsDead = function(src) return game.dead == src end, IsRestrained = function() return false end,
        GetOfflineName = noop,
    }
    Notify = function(n) game.notes[n.target] = n.description end
    local function wait() if game.yieldOnUpdate and coroutine.isyieldable() then coroutine.yield() end end
    DB = {
        Query = function() return {} end, Single = noop, Async = noop, IsReady = function() return true end,
        Scalar = function() return game.missingRow and 0 or 1 end,
        Insert = function() wait() game.inserts = (game.inserts or 0) + 1 return game.inserts end,
        Update = function(q) wait() game.queries[#game.queries + 1] = q return game.updateFails and 0 or 1 end,
        Transaction = function(list) if game.transactionFails then return false end game.transactions[#game.transactions + 1] = list return true end,
    }
    Economy = { Keys = { sell = "sell", provision = "provision", warehouseSecond = "second" },
        Price = function(key) return game.prices and game.prices[key] or ({ sell = 50, provision = 30 })[key] or 1000 end,
        AlarmKey = function(n) return "alarm" .. n end, WarehouseKey = function() return "upgrade" end,
        GarageFloorKey = function() return "floor" end, GarageKey = function() return "hall" end,
        GarageShareKey = function() return "share" end, FurnitureKey = function(m) return "prop:" .. m end }
    Upkeep = { Fresh = function() return {} end, Encode = function() return "{}" end, HasPower = function() return true end, Visit = noop }
    Address = { Offer = noop, Refresh = noop }
    Util = { matches = function() return true end, contains = function(list, value) for _, v in ipairs(list or {}) do if v == value then return true end end return false end }
    Shells, Names = { Points = function() return {} end }, nil
    for _, file in ipairs({ "core/security", "house/houses", "agency/plot", "furniture/props", "house/spots", "furniture/camera",
        "core/money", "house/main", "agency/admin", "agency/creator", "house/posts", "house/settings", "robbery/loot", "house/warehouse",
        "agency/agent", "house/garage" }) do
        dofile("te_housing/server/" .. file .. ".lua")
    end
    StopRobbery = function(houseId) game.stopped = houseId end
    Housing.Log, Housing.IsAdmin = noop, function(src) return game.admin[src] == true end
    HousingReady = true
    AllHouses["7"] = { house_id = "7", enter = ENTER, door = DOOR, interior_id = "default" }
    AllHouses["8"] = { house_id = "8", enter = ENTER, door = DOOR, interior_id = "default" }
    game.jobs[1] = { name = Config.Agents.job, grade = 1 }
    game.at[1] = AGENCY
    game.money[2] = 1000000
end

local function event(name, src, ...)
    source = src   -- luacheck: ignore 111
    handlers["te_housing:" .. name](...)
end

local function last(name)
    for i = #game.sent, 1, -1 do if game.sent[i].name == "te_housing:" .. name then return game.sent[i].args end end
end

local function own(houseId, src, more)
    Houses[houseId] = { house_id = houseId, owner = "char" .. src, ownerName = "Name " .. src, type = "bought", kaution = 1000,
        keys = {}, posts = {}, spots = {}, settings = {}, slots = 10, alarm = 0, interiorId = "default" }
    for k, v in pairs(more or {}) do Houses[houseId][k] = v end
end

local function offer(kind, contract, houseId)
    event("agent:prepare", 1, 2, { id = houseId or "7" }, kind)
    contract.houseid = houseId or "7"
    event("agent:offer", 1, contract)
    return last("contract:offer") and last("contract:offer")[1]
end

-- ---- contracts ----
boot()
local sent = offer("bought", { kaution = 5000, rentprice = 99999, duration = 3 })
check(sent and sent.total == 5000 and sent.rentPrice == 0, "purchase: a rent the client adds is ignored, the buyer sees the total")
event("contract:respond", 2, "7", true, sent.id)
check(game.money[2] == 995000 and Houses["7"] and Houses["7"].owner == "char2", "purchase: exactly the shown price is charged")
check(game.society == 1500, "purchase: the office gets its share of the price")
check(game.reason == Lang.booking.commission:format("7"), "purchase: the statement of the office names the commission and the house")

boot()
sent = offer("rented", { kaution = 2000, rentprice = 500, duration = 10 })
check(sent.total == 2500, "rental: deposit and first rent make the total")
event("contract:respond", 2, "7", true, sent.id)
check(game.money[2] == 997500 and game.society == 2500 and Houses["7"].type == "rented", "rental: works as before")

boot()
local first = offer("bought", { kaution = 100 })
local second = offer("bought", { kaution = 900000 })
event("contract:respond", 2, "7", true, first.id)
check(game.money[2] == 1000000 and not Houses["7"], "an answer to a replaced offer does not sign the new one")
event("contract:respond", 2, "7", false, first.id)
event("contract:respond", 2, "7", true, second.id)
check(game.money[2] == 100000, "the current offer can still be signed")

boot()
Config.Agents.limits.price = { min = 1000, max = 50000 }
check(offer("bought", { kaution = 999 }) == nil and offer("bought", { kaution = 50001 }) == nil
    and offer("bought", { kaution = 0 / 0 }) == nil, "a price outside the limits is refused")
check(offer("bought", { kaution = 50000 }) ~= nil, "a price at the limit is fine")

boot()
game.at[1] = FAR
check(offer("bought", { kaution = 5000 }) == nil and game.notes[1] == "agent.not_at_agency", "contracts only at the counter")

boot()
sent = offer("bought", { kaution = 5000 })
game.yieldOnUpdate = true
local a = coroutine.create(function() event("contract:respond", 2, "7", true, sent.id) end)
local b = coroutine.create(function() event("contract:respond", 2, "7", true, sent.id) end)
coroutine.resume(a) coroutine.resume(b) coroutine.resume(a) coroutine.resume(b)
check(game.money[2] == 995000 and game.inserts == 1, "signing twice in one moment charges once")

boot()
own("8", 2) own("9", 2)
sent = nil
event("agent:prepare", 1, 2, { id = "7" }, "bought")
event("agent:offer", 1, { houseid = "7", kaution = 5000 })
check(last("contract:offer") == nil, "a customer at the limit of houses gets no offer")
boot()
sent = offer("bought", { kaution = 5000 })
own("8", 2) own("9", 2)
event("contract:respond", 2, "7", true, sent.id)
check(game.money[2] == 1000000 and not Houses["7"], "the limit of houses counts again when signing")

boot()
game.prices = { sell = 90, provision = 80 }
sent = offer("bought", { kaution = 1000 })
event("contract:respond", 2, "7", true, sent.id)
check(game.society == 100, "commission and resale never add up to more than the price")

-- ---- leaving ----
boot()
own("7", 2)
Housing.SetInside(2, "7")
check(game.bucket[2] == Housing.Bucket("7"), "inside: the world of the house")
game.at[2] = DOOR
event("house:leave", 2)
check(game.bucket[2] == 0 and PlayerInHouse.char2 == nil, "at the exit: out")
game.bucket[2] = 42
event("house:leave", 2)
check(game.bucket[2] == 42, "not in a house: the world of another script is left alone")
event("houses:request", 2)
check(game.bucket[2] == 42, "asking for the houses does not end it either")

boot()
own("7", 2)
Housing.SetInside(2, "7")
game.dead, game.at[2] = 2, { x = 520.0, y = 500.0, z = -30.0 }
event("house:leave", 2)
check(game.bucket[2] == 0, "dead somewhere in the house: out")
Housing.SetInside(2, "7")
game.offline[2] = true
event("house:leave", 2)
check(game.bucket[2] == 0 and PlayerInHouse.char2 == nil, "while te_bridge restarts nobody is locked in")

boot()
own("7", 2)
PlayerInHouse.char2 = "7"
event("houses:request", 2)
check(game.bucket[2] == Housing.Bucket("7"), "after a reconnect or restart the player is put back into the house")
event("house:leave", 2)
check(game.bucket[2] == 0, "and gets out")
Housing.SetInside(2, "7")
game.bucket[2] = 42
event("house:leave", 2)
check(game.bucket[2] == 42 and PlayerInHouse.char2 == nil, "taken out by another script: signed off, its world stays")

boot()
own("7", 3)
Housing.SetInside(2, "7")
ActiveRobbers["7"] = 2
game.at[2] = { x = 540.0, y = 500.0, z = -30.0 }
event("house:leave", 2)
check(game.bucket[2] == 0 and game.warnings == 1 and game.stopped == "7", "a burglar far from the exit gets out, with one warning")

-- ---- taken out by another script ----
local watchers
local function bootWatched()
    local plain = CreateThread
    watchers = {}
    CreateThread = function(fn) watchers[#watchers + 1] = coroutine.create(fn) end
    boot()
    CreateThread = plain
end
--- One round of the endless loops of the server files.
local function round(seconds)
    local time = os.time
    os.time = function(...) return ... and time(...) or time() + seconds end -- luacheck: ignore 122
    for _, w in ipairs(watchers) do if coroutine.status(w) == "suspended" then coroutine.resume(w) end end
    os.time = time -- luacheck: ignore 122
end

for _, bucket in ipairs({ 0, "house" }) do
    bootWatched()
    own("7", 2)
    game.at[2] = DOOR
    Housing.SetInside(2, "7")
    round(0)
    game.bucket[2] = 0
    round(0)
    check(game.bucket[2] == Housing.Bucket("7"), "in the house with the wrong world: put back")
    game.at[2] = FAR
    game.bucket[2] = bucket == "house" and Housing.Bucket("7") or bucket
    round(5)
    check(PlayerInHouse.char2 == "7" and last("house:taken") == nil, "right after entering the restore teleport may still be on its way")
    round(60)
    check(PlayerInHouse.char2 == nil and game.bucket[2] == 0 and last("house:taken")[1] == "7",
        "spawned elsewhere (world: " .. bucket .. "): outside for the server and the client")
    game.at[2] = DOOR
    round(120)
    check(PlayerInHouse.char2 == "7" and game.bucket[2] == Housing.Bucket("7") and last("house:restore") ~= nil,
        "a slow spawn selection brings him back to where he logged out: inside again")
end

bootWatched()
own("7", 2)
Housing.SetInside(2, "7")
round(0)
game.offline[2] = true
round(60)
check(PlayerInHouse.char2 == "7" and game.bucket[2] == 0 and last("house:taken")[1] == "7",
    "logged out to the character selection: the entry stays, world and client are free")
local told = #game.sent
round(62)
check(#game.sent == told, "logged out: said once")
game.offline[2] = nil
Housing.RestorePlayer(2)
check(PlayerInHouse.char2 == "7" and game.bucket[2] == Housing.Bucket("7"), "back with the same character: inside again")

bootWatched()
own("7", 3)
Housing.SetInside(2, "7")
ActiveRobbers["7"] = 2
round(0)
round(60)
check(game.stopped == "7", "a burglar taken out ends the burglary")

-- ---- garages of te_garage ----
boot()
local garages = {}
exports.te_garage = {
    RegisterGarage = function(_, id, def) garages[id] = def.coords return true end,
    UnregisterGarage = function(_, id) garages[id] = nil return true end,
}
local state = GetResourceState
GetResourceState = function(name) return name == "te_garage" and "started" or "missing" end
Housing.ApplyCatalog("7", { garage = { x = 1.0, y = 2.0, z = 3.0, h = 0.0 } })
check(garages.house_7 and garages.house_7.x == 1.0, "a house that gets a garage is known to te_garage at once")
Housing.ApplyCatalog("7", { garage = { x = 9.0, y = 2.0, z = 3.0, h = 0.0 } })
check(garages.house_7.x == 9.0, "a moved garage as well")
Housing.ApplyCatalog("7", { image = "x" })
check(garages.house_7.x == 9.0, "other changes leave it alone")
Housing.RemoveObject("7")
check(garages.house_7 == nil, "and a removed house takes it along")
GetResourceState = state

-- ---- losing the right to the stash ----
boot()
own("7", 2, { keys = { { identifier = "char3", perms = { warehouse = true }, access = "key" }, { identifier = "char4", perms = {}, access = "key" } } })
game.at[2], game.at[3] = DOOR, DOOR
Housing.SetInside(3, "7")
event("key:update", 2, "7", "char3", { warehouse = true, build = true })
check(#game.closedFor == 0, "another right changed: the stash stays open")
event("key:update", 2, "7", "char3", { build = true })
check(#game.closedFor == 2 and game.closedFor[1] == "3" .. Config.Warehouse.stashPrefix .. "7", "right to the stash taken: an open stash closes")
game.closedFor = {}
event("key:remove", 2, "7", "char3")
check(#game.closedFor == 2, "key taken: an open stash closes")

-- ---- deleting ----
boot()
own("7", 2)
local STASH = Config.Warehouse.stashPrefix .. "7"
game.stash[STASH] = { { { name = "gold", count = 3, slot = 1 } } }
game.stash[STASH .. "_2"] = { false, "busy" }
for _ = 1, 3 do Housing.Delete("7", "x") end
check(Houses["7"] and #game.transactions == 0 and #game.cleared == 0, "a stash that cannot be read: nothing deleted, no backup however often")
game.stash[STASH .. "_2"] = { false, "unknown_stash" }
game.transactionFails = true
check(Housing.Delete("7", "x") == false and Houses["7"] and #game.cleared == 0, "database refuses: nothing changed")
game.transactionFails = false
check(Housing.Delete("7", "x") == true and not Houses["7"], "with false and the reason for a stash never bought it works")
check(#game.transactions == 1 and #game.transactions[1] == 2 and game.transactions[1][1].query:find("INSERT", 1, true)
    and game.transactions[1][2].query:find("DELETE", 1, true), "backup and deletion are one step")
check(Housing.Delete("7", "x") == false and #game.transactions == 1, "a second call backs nothing up again")
boot()
own("7", 2)
game.stash[STASH], game.stash[STASH .. "_2"] = { {} }, { nil, "unknown_stash" }
check(Housing.Delete("7") == true, "nil and the reason is understood as well")

boot()
own("7", 2, { type = "rented", kaution = 700 })
game.stash[STASH] = { {} }
game.admin[5] = true
commands.deletehouse(5, { "7" })
check(Houses["7"] and last("remove:ask")[2] == "delete" and last("remove:ask")[3] == "Name 2", "deletehouse asks first and names the resident")
event("remove:confirm", 5, "7", false)
check(Houses["7"] and AllHouses["7"], "declined: nothing happens")
commands.deletehouse(5, { "7" })
Housing.SetInside(2, "7")
event("remove:confirm", 5, "7", true)
check(not Houses["7"] and not AllHouses["7"] and game.bucket[2] == 0, "deletehouse removes tenancy and house, whoever is inside stands outside")
check(game.money[2] == 1000700, "the tenant gets the deposit back")
event("remove:confirm", 5, "7", true)
commands.deletehouse(5, { "7" })
check(game.notes[5] == "common.no_house", "a second time: the house does not exist")
own("8", 2)
commands.evicthouse(5, { "8" })
event("remove:confirm", 5, "8", true)
check(not Houses["8"] and AllHouses["8"], "evicthouse keeps the house")
commands.evicthouse(5, { "8" })
check(game.notes[5] == "creator.evict_empty", "evicthouse on an empty house says so")
own("8", 2)
commands.evicthouse(5, { "8" })
own("8", 3)
event("remove:confirm", 5, "8", true)
check(Houses["8"] ~= nil, "another resident by now: not done")
commands.evicthouse(6, { "8" })
event("remove:confirm", 6, "8", true)
check(Houses["8"] ~= nil and game.notes[6] == "common.no_permission", "without the right: nothing")

-- ---- the rest of a burglary ----
local STASH7 = Config.Warehouse.stashPrefix .. "7"
local function pieces(name)
    local n = 0
    local list = game.stash[name] and game.stash[name][1]
    for _, e in ipairs(type(list) == "table" and list or {}) do n = n + e.count end
    return n
end
local function tick()
    for _, t in ipairs(game.threads) do if coroutine.status(t) == "suspended" then assert(coroutine.resume(t)) end end
end

--- A burglary with three pieces of the victim in the loot stash (the table of the open ones is local to the file).
local function burgled()
    boot()
    own("7", 3)
    game.stash[STASH7] = { {} }
    game.stash[STASH7 .. "_2"] = { false, "unknown_stash" }
    for i = 1, 40 do
        local name, value = debug.getupvalue(Housing.CleanupRobberyStash, i)
        if name == "robberyStash" then
            value["7"] = { stashId = "temp", manifest = { { name = "gold", count = 3 } }, src = 2 }
        end
    end
    game.stash.temp = { { { name = "gold", count = 3, slot = 1 } } }
    game.collect = true
end

burgled()
game.stash.temp = { { { name = "gold", count = 1, slot = 1 } } }
Housing.CleanupRobberyStash("7")
check(pieces(STASH7) == 1 and #game.threads == 0, "burglary over: what is left goes back at once, what was taken not")

for _, form in ipairs({ false, "nil" }) do
    burgled()
    game.stash.temp = { form ~= "nil" and form or nil, "unknown_stash" }
    Housing.CleanupRobberyStash("7")
    check(pieces(STASH7) == 3, "loot stash really gone (" .. tostring(form) .. "): everything back to the victim")
end

burgled()
game.stash.temp = { false, "open" }
Housing.CleanupRobberyStash("7")
tick() tick()
check(pieces(STASH7) == 0 and game.closedFor[1] == "2temp", "burglar still has it open: nothing given back yet, their inventory is closed")
game.yieldOnUpdate = true
local deletion = coroutine.create(function() return Housing.Delete("7", "x") end)
coroutine.resume(deletion)
check(Houses["7"] and #game.transactions == 0, "meanwhile the house is not deleted")
game.stash.temp = { { { name = "gold", count = 2, slot = 1 } } }
tick() tick() tick()
check(pieces(STASH7) == 2, "closed: exactly what is left goes back, once")
while coroutine.status(deletion) == "suspended" do coroutine.resume(deletion) end
check(not Houses["7"] and #game.transactions == 1, "then the deletion goes on and backs it up")

burgled()
game.closed[STASH7] = true
Housing.CleanupRobberyStash("7")
tick()
game.stash.temp = { { { name = "gold", count = 3, slot = 1 } } }
game.closed[STASH7] = nil
tick() tick()
check(pieces(STASH7) == 3, "stash of the victim open: given back later, not twice")

burgled()
game.stash.temp = { false, "open" }
Housing.CleanupRobberyStash("7")
for _ = 1, 70 do tick() end
check(pieces(STASH7) == 0 and Housing.AwaitLootReturned("7", 0), "never readable: given up without giving anything back")

-- ---- confirmed prices, one at a time ----
boot()
own("7", 2)
event("warehouse:upgrade", 2, "7", 1)
event("warehouse:upgrade", 2, "7", 1, 999)
check(game.money[2] == 1000000 and Houses["7"].slots == 10, "upgrade: no confirmed price or another one, nothing booked")
game.now = game.now + 10000
event("warehouse:upgrade", 2, "7", 1, 1000)
check(game.money[2] == 999000 and Houses["7"].slots > 10, "upgrade: the confirmed price is charged")

boot()
own("7", 2, { keys = { { identifier = "char3", access = "key", perms = { settings = true } } } })
game.money[3] = 5000
game.yieldOnUpdate = true
a = coroutine.create(function() event("settings:alarmUpgrade", 2, "7", 1000) end)
b = coroutine.create(function() event("settings:alarmUpgrade", 3, "7", 1000) end)
coroutine.resume(a) coroutine.resume(b) coroutine.resume(a)
check(Houses["7"].alarm == 1 and game.money[2] == 999000 and game.money[3] == 5000 and game.notes[3] == "common.house_busy",
    "two residents in one moment: one stage, one payment")
game.yieldOnUpdate = false
game.now = game.now + 10000
event("settings:alarmUpgrade", 3, "7", 1000)
check(Houses["7"].alarm == 2 and game.money[3] == 4000, "afterwards the other one can go on")

boot()
own("7", 2)
event("contract:stop", 2, "7", 999)
check(Houses["7"] ~= nil, "selling: another payout than confirmed, the house stays")
game.now = game.now + 10000
event("contract:stop", 2, "7", 500)
check(not Houses["7"] and game.money[2] == 1000500, "selling: the confirmed payout")

-- ---- inventory that lets clients open a stash by name ----
local CASES = {
    { "refused by the inventory: no warning", { stashes = true, serverOnly = true }, 0 },
    { "unknown: no warning", { stashes = true }, 0 },
    { "not refused: one warning", { stashes = true, serverOnly = false }, 1 },
}
for _, case in ipairs(CASES) do
    boot()
    game.warnings, game.collect, game.features = 0, true, { stashes = false }
    dofile("te_housing/server/house/warehouse.lua")
    local function step() for _, thread in ipairs(game.threads) do if coroutine.status(thread) ~= "dead" then assert(coroutine.resume(thread)) end end end
    step()
    game.features = case[2]   -- the inventory started later
    for _ = 1, 40 do step() end
    check(game.warnings == case[3], "house stashes, " .. case[1])
end

-- ---- camera, mail, creator ----
boot()
own("7", 2)
PlayerInHouse.char2, game.bucket[2] = "7", 42
check(callbacks["camera:start"](2, "7") == false and game.bucket[2] == 42, "cameras do not take anybody out of another world")

own("7", 2, { posts = { { id = 1, message = "private" } } })
check(#callbacks["posts:list"](2, "7") == 1 and #callbacks["posts:list"](3, "7") == 0, "mail only for residents")
game.at[3] = ENTER
event("post:create", 3, "7", "document", { message = "x", link = "javascript:alert(1)" })
check(Houses["7"].posts[2] and Houses["7"].posts[2].link == Config.DefaultImageLink, "mail: only web links")

game.admin[5] = true
local object = { house_id = "20", interior_id = "default", enter = ENTER, door = DOOR, menu = DOOR, wardrobe = DOOR, risk = "low" }
event("creator:create", 5, object)
check(AllHouses["20"] and AllHouses["20"].door.x == 500.0, "creator: a complete object is stored")
object.house_id, object.door = "21", { x = "a", y = 1, z = 2 }
event("creator:create", 5, object)
object.door = nil
event("creator:create", 5, object)
check(AllHouses["21"] == nil, "creator: broken or missing points are refused")

if failures > 0 then
    io.write(("%d checks failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
