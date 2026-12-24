-- Loot of a burglary in te_housing: where it comes from (residents, random, both), limits and lists, who has to be there,
-- the check of the settings at the start and the way back of everything the burglar leaves. Real te_housing files with
-- a small inventory in memory.
-- Start from the repository root: lua5.3 src/test/lua/te_housing_loot_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end
local function noop() end
math.randomseed(7)

local HOME, SECOND, TEMP = "te_housing_7", "te_housing_7_2", "temp"
local inv, handlers, warnings, threads, online, refuse, opened, onAdd, known

local bridge = setmetatable({
    getItems = function() return known end,
    getInventoryItems = function(_, name)
        if not inv[name] then return false, "unknown_stash" end
        local list = {}
        for _, e in pairs(inv[name]) do
            list[#list + 1] = { name = e.name, count = e.count, slot = e.slot, weight = e.count * (e.each or 0), metadata = e.metadata or {} }
        end
        return list
    end,
    removeStashItem = function(_, name, item, count, _, slot)
        for i, e in ipairs(inv[name] or {}) do
            if e.name == item and e.slot == slot and e.count >= count then
                e.count = e.count - count
                if e.count == 0 then table.remove(inv[name], i) end
                return true
            end
        end
        return false, "not_enough"
    end,
    addStashItem = function(_, name, item, count, metadata)
        if onAdd then onAdd(name, item) end
        if refuse[name] or not inv[name] then return false, "refused" end
        local slot = 0
        for _, e in ipairs(inv[name]) do slot = math.max(slot, e.slot) end
        table.insert(inv[name], { name = item, count = count, slot = slot + 1, metadata = metadata })
        return true
    end,
    createTemporaryStash = function(_, def)
        inv[TEMP] = {}
        for i, e in ipairs(def.items) do inv[TEMP][i] = { name = e[1], count = e[2], slot = i } end
        return TEMP
    end,
    openStashForPlayer = function(_, _, name) opened = name return true end,
}, { __index = function() return function() return true end end })
exports = setmetatable({ te_bridge = bridge }, { __call = noop })

function GetCurrentResourceName() return "te_housing" end
function GetPlayerPed(src) return src end
function TriggerClientEvent() end
function RegisterNetEvent(name, fn) handlers[name] = fn end
function AddEventHandler(name, fn) handlers[name] = fn end
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() if coroutine.isyieldable() then coroutine.yield() end end
TE = { callback = { register = noop } }
Lang = setmetatable({}, { __index = function() return setmetatable({}, { __index = function(_, k) return k end }) end })
dofile("te_housing/shared/util.lua")

local function tick(n)
    for _ = 1, n or 1 do
        for _, t in ipairs(threads) do if coroutine.status(t) == "suspended" then assert(coroutine.resume(t)) end end
    end
end

--- Starts the resource with changes to the default settings; `home` is the content of the first stash.
local function boot(change, home)
    inv, handlers, warnings, threads, refuse, opened, onAdd = { [HOME] = home or {} }, {}, {}, {}, {}, nil, nil
    online, known = { char2 = 2, char3 = 3 }, nil
    Config = dofile("te_housing/config/config.default.lua")
    local interiors = {}
    for _, row in ipairs(Config.Interiors) do interiors[row.id] = row end
    Config.Interiors = interiors
    Config.Shells.find = function() return nil end
    if change then change(Config.Robbery) end
    Log = setmetatable({ Warn = function(_, text, ...) warnings[#warnings + 1] = text:format(...) end },
        { __index = function() return noop end })
    Audit = { Log = noop, Code = tostring }
    Notify = noop
    FW = { GetIdentifier = function(src) return "char" .. src end, GetSource = function(id) return online[id] end,
        IsDead = function() return false end, IsRestrained = function() return false end }
    PlayerInHouse, Upkeep, Economy, Money, Security = {}, {}, {}, {}, {}
    dofile("te_housing/server/house/houses.lua")
    dofile("te_housing/server/robbery/loot.lua")
    dofile("te_housing/server/house/warehouse.lua")
    HousingReady = true
    Spots = { At = function() return true end }
    AllHouses["7"] = { interior_id = "house_1", risk = "high" }
    Houses["7"] = { owner = "char3", keys = {}, slots = 30, spots = {}, interiorId = "house_1", robbing = true }
    ActiveRobbers["7"] = 2
end

local function open() source = 2 handlers["te_housing:warehouse:open"]("7", 1) end
local function finish() ActiveRobbers["7"] = nil Housing.CleanupRobberyStash("7") end
local function pieces(name, item)
    local n, stacks = 0, 0
    for _, e in ipairs(inv[name] or {}) do if not item or e.name == item then n = n + e.count stacks = stacks + 1 end end
    return n, stacks
end
local function stacks(count, each)
    local list = {}
    for i = 1, count do list[i] = { name = "thing" .. i, count = 10, slot = i, each = each } end
    return list
end
local function only(source) return function(rob) rob.stash.source, rob.realLootChance = source, 100 end end
local function real(settings, more)
    return function(rob)
        only("real")(rob)
        for k, v in pairs(settings) do rob.stash.real[k] = v end
        if more then more(rob) end
    end
end
local function virtual(...)
    local tables = { ... }
    return function(rob) rob.stash.source, rob.stash.virtual.tables = "virtual", tables end
end
local function warned(text)
    local n = 0
    for _, line in ipairs(warnings) do if line:find(text, 1, true) then n = n + 1 end end
    return n
end

-- ---- defaults ----
boot(nil, stacks(2000))
check(#warnings == 0, "the default settings have no mistake")
open()
local moved, found = 0, 0
for _, e in ipairs(inv[TEMP]) do
    if e.name:find("^thing") then moved = moved + 1 else found = found + 1 end
end
check(moved > 200 and moved < 400 and pieces(HOME) == 20000 - moved * 10, "default: about 15 % of the stacks, whole ones, moved")
check(found == 2, "default: 30 % of the six lines, each once")
check(opened == TEMP, "the loot stash opens")
finish()
check(pieces(HOME) == 20000 and pieces(HOME, "goldbull") == 0, "nothing taken: everything back, no random loot for the residents")

-- ---- real ----
boot(only("real"), { { name = "gold", count = 3, slot = 1 }, { name = "bread", count = 5, slot = 2 } })
open()
check(pieces(TEMP) == 8 and pieces(HOME) == 0, "real: only the things of the residents, and they are gone there")
open()
check(pieces(TEMP) == 8, "opening again does not fill it again")
inv[TEMP] = { { name = "bread", count = 2, slot = 1 } }
finish()
check(pieces(HOME) == 2 and pieces(HOME, "bread") == 2, "what is left goes back, what was taken not")
finish()
check(pieces(HOME) == 2, "a second clean-up gives nothing twice")

boot(only("real"))
check(Loot.Hint("7", 2) == false, "real, empty stash: no hint")
open()
check(pieces(TEMP) == 0 and opened == TEMP, "real, empty stash: an empty loot stash opens")

boot(real({ block = { "*" } }), stacks(5))
open()
check(pieces(TEMP) == 0 and pieces(HOME) == 50 and Loot.Hint("7", 2) == false, "everything blocked: nothing moves, no hint")

local mixed = function() return { { name = "WEAPON_PISTOL", count = 1, slot = 1 }, { name = "house_key", count = 1, slot = 2 },
    { name = "phone", count = 1, slot = 3 }, { name = "phonebook", count = 1, slot = 4 }, { name = "a-b", count = 1, slot = 5 } } end
boot(real({ block = { "weapon_*", "*key*", "phone" } }), mixed())
open()
check(pieces(TEMP) == 2 and pieces(TEMP, "phonebook") == 1 and pieces(TEMP, "a-b") == 1, "block: patterns, any case, whole names")
boot(real({ allow = { "phone*", "a-b" }, block = { "phone" } }), mixed())
open()
check(pieces(TEMP) == 2 and pieces(TEMP, "phonebook") == 1, "allow: only these, block wins")
boot(real({ allow = { 5 } }), mixed())
open()
check(pieces(TEMP) == 0 and warned("stash.real.allow, entry 1") == 1, "an allow list of broken entries allows nothing")

boot(real({ maxStacks = 3, maxPieces = 4, order = "first" }), stacks(6))
open()
check(pieces(TEMP) == 12 and pieces(TEMP, "thing1") == 4 and pieces(TEMP, "thing3") == 4 and pieces(HOME, "thing1") == 6,
    "first three stacks, four pieces of each, the rest stays")
finish()
check(pieces(HOME) == 60, "and all of it goes back")
boot(real({ maxStacks = 1 }), stacks(6))
local seen, kinds = {}, 0
for _ = 1, 200 do seen[Loot.PickReal("7", 2)[1].name] = true end
for _ in pairs(seen) do kinds = kinds + 1 end
check(kinds == 6, "random order reaches every stack")
boot(real({ minStacks = 2 }, function(rob) rob.realLootChance = 0 end), stacks(6))
check(#Loot.PickReal("7", 2) == 2, "minStacks fills up even when the chance finds nothing")
boot(real({ minStacks = 50 }), stacks(1))
check(#Loot.PickReal("7", 2) == 1, "minStacks above what is there takes what is there")
boot(real({ maxWeight = 2500, order = "first" }), stacks(6, 100))
open()
check(pieces(TEMP) == 25, "maxWeight counts pieces, not only whole stacks")
boot(real({ maxWeight = 5 }), stacks(6, 100))
open()
check(pieces(TEMP) == 0 and pieces(HOME) == 60, "tiny maxWeight: nothing fits")
boot(real({ maxPieces = 10 ^ 9 // 1 | 0 }), { { name = "coin", count = 2000000000, slot = 1 } })
open()
check(pieces(TEMP) == 1000000000 and pieces(HOME) == 1000000000, "huge stacks are split without loss")

boot(real({ stashes = { 1, 2 } }), stacks(1))
inv[SECOND], Houses["7"].spots.slots2 = { { name = "ring", count = 2, slot = 1 } }, 10
open()
check(pieces(TEMP) == 12, "both stashes count")
finish()
check(pieces(HOME) == 10 and pieces(SECOND) == 2 and pieces(SECOND, "ring") == 2, "each thing goes back into its own stash")
boot(real({ stashes = { 1, 2 } }), stacks(1))
open()
check(pieces(TEMP) == 10 and #warnings == 0, "a second stash that was never bought is left out")

-- ---- failures on the way ----
boot(only("real"), stacks(2))
refuse[TEMP] = true
open()
check(pieces(TEMP) == 0 and pieces(HOME) == 20, "loot stash refuses: the things stay with the residents")
boot(only("real"), stacks(2))
refuse[TEMP], refuse[HOME] = true, true
open()
refuse[HOME] = nil
finish()
check(pieces(HOME) == 20, "both refuse: given back with the clean-up, nothing lost")
boot(only("real"), stacks(3))
onAdd = function(name) if name == TEMP then coroutine.yield() end end
local running = coroutine.create(open)
coroutine.resume(running)
open()
finish()
check(not Housing.AwaitLootReturned("7", 0), "while the loot stash is being filled the house counts as not settled")
while coroutine.status(running) == "suspended" do assert(coroutine.resume(running)) end
check(pieces(HOME) == 30 and opened == nil and Housing.AwaitLootReturned("7", 0), "burglary over meanwhile: everything back, once")
boot(only("real"), stacks(3))
onAdd = function(name) if name == TEMP and pieces(TEMP) == 10 then coroutine.yield() end end
running = coroutine.create(open)
coroutine.resume(running)
onAdd = nil
handlers.onResourceStop("te_housing")
check(pieces(HOME) >= 20, "resource stops while it is being filled: what lies in the loot stash goes back")

-- ---- virtual ----
local gem = { name = "gem", min = 2, max = 2 }
boot(virtual({ drawsMin = 3, drawsMax = 3, items = { gem } }), stacks(3))
open()
check(pieces(TEMP, "gem") == 6 and select(2, pieces(TEMP)) == 1 and pieces(HOME) == 30, "virtual: three draws in one stack, the residents lose nothing")
check(Loot.Hint("7", 2) == true, "virtual: the hint always comes")
finish()
check(pieces(HOME) == 30, "virtual: random loot does not end up with the residents")
boot(virtual({ risk = "low", items = { { name = "low", min = 1, max = 1 } } }, { interior = "modern_1", items = { { name = "modern", min = 1, max = 1 } } },
    { interior = "house_1", risk = "high", items = { { name = "rich", min = 1, max = 1 } } }, { items = { gem } }))
check(Loot.DrawVirtual("7")[1][1] == "rich", "the first table that fits interior and risk")
AllHouses["7"].risk = "medium"
check(Loot.DrawVirtual("7")[1][1] == "gem", "otherwise the one without conditions")
boot(virtual({ risk = "low", items = { gem } }))
check(#Loot.DrawVirtual("7") == 2, "no table fits: random loot from items as before")
boot(virtual({ drawsMin = 100, drawsMax = 100, items = { { name = "often", min = 1, max = 1, weight = 90 }, { name = "rare", min = 1, max = 1, weight = 10 } } }))
local often, rare = 0, 0
for _ = 1, 50 do for _, e in ipairs((Loot.DrawVirtual("7"))) do if e[1] == "often" then often = often + e[2] else rare = rare + e[2] end end end
check(often + rare == 5000 and rare > 350 and rare < 650, "weight decides how often a line comes")
boot(virtual({ drawsMin = 0, drawsMax = 0, items = { gem } }))
check(#Loot.DrawVirtual("7") == 0, "no draws: nothing")
boot(virtual({ drawsMin = 1, drawsMax = 1, items = { { name = "gun", min = 1000000, max = 1000000 } } }))
known = { gun = { stack = false } }
local list, slots = Loot.DrawVirtual("7")
check(list[1][2] == 1000000 and slots == 50, "huge amounts of an item that does not stack: slots stay within bounds")
known = { other = {} }
check(#Loot.DrawVirtual("7") == 0, "an item the inventory does not know gives nothing")
do
    local config, tables, part = Config.Robbery.items, Loot.rules.tables, Loot.rules.part
    Config.Robbery.items, Loot.rules.tables, Loot.rules.part = { { type = "money", name = "cash", min = 5, max = 5 } }, {}, 100
    local function cash(items)
        known = items
        local row = Loot.DrawVirtual("7")[1]
        return row and row[1] .. row[2]
    end
    check(cash({ cash = {} }) == "cash5", "cash under its own item name")
    check(cash({ money = {} }) == "money5", "an inventory that calls cash money")
    check(cash({ bread = {} }) == nil, "no cash item at all: nothing")
    check(cash(nil) == "cash5", "an inventory that names no items")
    Config.Robbery.items, Loot.rules.tables, Loot.rules.part = config, tables, part
end

-- ---- mixed ----
boot(function(rob) rob.realLootChance, rob.stash.realChance = 100, 0 end, stacks(3))
open()
check(pieces(HOME) == 30 and pieces(TEMP) > 0, "mixed, realChance 0: only random loot")
boot(function(rob) rob.realLootChance, rob.stash.virtualChance = 100, 0 end, stacks(3))
open()
check(pieces(TEMP) == 30 and select(2, pieces(TEMP)) == 3, "mixed, virtualChance 0: only things of the residents")
boot(function(rob) rob.stash.realChance, rob.realLootChance = 50, 100 end, stacks(1))
local hits = 0
for _ = 1, 1000 do hits = hits + #Loot.PickReal("7", 2) end
check(hits > 400 and hits < 600, "mixed, realChance 50: in about half of the burglaries")

-- ---- who is there ----
boot(real({ residents = "online" }), stacks(1))
check(#Loot.PickReal("7", 2) == 1, "owner online: their things can be found")
online.char3 = nil
check(#Loot.PickReal("7", 2) == 0 and Loot.Hint("7", 2) == false, "owner offline: their things are safe")
Houses["7"].keys = { { identifier = "char2" } }
check(#Loot.PickReal("7", 2) == 0, "a burglar with a key does not count as a resident")
Houses["7"].keys = { { identifier = "char4" } }
online.char4 = 4
check(#Loot.PickReal("7", 2) == 1, "somebody else with a key does")
check(not Loot.ResidentsFit("offline", "7", 2) and Loot.ResidentsFit("any", "7", 2), "offline: refused while somebody is there")
online.char4 = nil
check(Loot.ResidentsFit("offline", "7", 2), "offline: allowed when nobody is there")

-- ---- the burglary itself ----
local notes, dealt, removed, sent
local function burglary(change)
    boot(change, stacks(1))
    notes, dealt, removed, sent = {}, 0, 0, {}
    Notify = function(n) notes[#notes + 1] = n.description end
    TriggerClientEvent = function(name, _, ...) sent[name] = { ... } end
    bridge.getItemCount = function() return 1 end
    bridge.removeItem = function() removed = removed + 1 return true end
    TE.command, DB = noop, { Async = noop }
    Security = { Cooldown = function() return true end }
    FW.GetOnDutyCount = function() return 9 end
    Upkeep = { Condition = function() return 100 end, HasPower = function() return false end }
    Config.Upkeep, Config.Robbery.alarm.always = { condition = { doorEase = 0 } }, false
    Games = { Best = function() return 100 end, Settle = function() return true, 50 end,
        Deal = function(_, def) dealt = dealt + 1 return { id = "r" .. dealt, setup = def.setup } end }
    joaat = function() return 1 end
    vec3 = function(x, y, z) return { x = x, y = y, z = z } end
    dofile("te_housing/server/robbery/robbery.lua")
    Housing.Exists, Housing.NearHouse, Housing.Set = function() return true end, function() return true end, function() return true end
    Housing.Sync, Housing.AlarmChance = noop, function() return 0 end
    ActiveRobbers["7"], Houses["7"].robbing = nil, false
    AllHouses["7"].enter = { x = 0, y = 0, z = 0 }
    AllHouses["7"].robbery = { { x = 0, y = 0, z = 0 }, { x = 1, y = 0, z = 0 } }
end
local function start() source = 2 handlers["te_housing:robbery:start"]("7") end
burglary(function(rob) rob.residents = "online" end)
online.char3 = nil
start()
check(notes[1] == "residents_online" and removed == 0 and dealt == 0, "residents = online, nobody there: refused, the tool stays")
online.char3 = 3
start()
check(dealt == 1 and removed == 1, "with a resident there it starts")
handlers["te_housing:robbery:doorDone"]("7", "r1", { won = true })
check(#sent["te_housing:robbery:started"][2] == 2, "default: every loot spot of the house gets a kind")
burglary(function(rob) rob.lootSpots = false end)
start()
handlers["te_housing:robbery:doorDone"]("7", "r1", { won = true })
check(#sent["te_housing:robbery:started"][2] == 0, "lootSpots = false: no spot to search")

-- ---- mistakes in the settings ----
local function mistake(what, text, change)
    boot(change, stacks(1))
    check(#warnings == 1 and warned(text) == 1, what .. " -> " .. tostring(warnings[1]))
end
mistake("chance above 100", "realLootChance = 150", function(rob) rob.realLootChance = 150 end)
check(Loot.rules.real.chance == 15, "and the default is used")
mistake("chance below 0", "stash.realChance = -1", function(rob) rob.stash.realChance = -1 end)
mistake("unknown source", "stash.source = 'virtal'", function(rob) rob.stash.source = "virtal" end)
check(Loot.rules.source == "virtual", "a typo in the source does not cost the residents anything")
mistake("empty table", "table 1 is empty", virtual({ items = {} }))
mistake("amounts the wrong way round", "line 1 (gem)", virtual({ items = { { name = "gem", min = 3, max = 1 } } }))
mistake("weight 0", "weight must be above 0", virtual({ items = { { name = "gem", min = 1, max = 1, weight = 0 }, gem } }))
mistake("unknown risk", "risk = 'huge'", virtual({ risk = "huge", items = { gem } }))
mistake("too many draws", "drawsMax = 5000", virtual({ drawsMax = 5000, items = { gem } }))
mistake("draws the wrong way round", "drawsMax = 2 is below drawsMin = 4", virtual({ drawsMin = 4, drawsMax = 2, items = { gem } }))
mistake("a third stash", "no stash 3", real({ stashes = { 1, 3 } }))
mistake("minStacks above maxStacks", "minStacks = 5 is above maxStacks = 2", real({ minStacks = 5, maxStacks = 2 }))
mistake("items empty", "items is empty", function(rob) rob.items = {} end)
check(#Loot.DrawVirtual("7") == 0, "and nothing breaks")

boot(function(rob)
    rob.stash.real.block = { "weapon_*", "phnoe" }
    rob.stash.virtual.tables = { { interior = "nowhere", items = { gem, { name = "WEAPON_KNIFE", min = 1, max = 1 } } } }
end)
tick()
check(#warnings == 1 and warned("no house has the interior 'nowhere'") == 1, "an interior no house has")
tick(3)
check(#warnings == 1, "the inventory cannot tell its items yet: no false alarm")
known = { weapon_knife = {}, md_goldring = {}, md_goldearings = {}, md_goldnecklace = {}, md_goldnugget = {} }
tick(3)
check(#warnings == 4 and warned("'goldbull'") == 1 and warned("'gem'") == 1 and warned("'phnoe'") == 1, "one line per unknown item, once")

known = nil
boot(function(rob) rob.stash.virtual.tables = { { items = {} }, { interior = "nowhere", items = { gem } } } end)
tick()
check(warned("table 2: no house has the interior 'nowhere'") == 1, "a skipped table keeps the numbers of the others")

if failures > 0 then io.write(failures .. " failed\n") os.exit(1) end
io.write("all passed\n")
