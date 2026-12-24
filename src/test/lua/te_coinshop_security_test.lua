-- te_coinshop: which vehicle the end of a test drive may delete, vouchers and Tebex ids credited once, wrong codes
-- locked per player, amounts of the coin exports. Real testdrive.lua, redeem.lua and account.lua on a small stand-in.
-- Start from the repository root: lua5.3 src/test/lua/te_coinshop_security_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local now, clock = 1000, 0
local events, handlers, timers, threads, sent = {}, {}, {}, {}, {}
os.time = function() return now end
GetGameTimer = function() return clock end
RegisterNetEvent = function(name, fn) events[name] = fn end
AddEventHandler = function(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
TriggerClientEvent = function(name, src) sent[#sent + 1] = name .. ":" .. tostring(src) end
SetTimeout = function(ms, fn) timers[#timers + 1] = { ms = ms, fn = fn } end
CreateThread = function(fn) threads[#threads + 1] = coroutine.create(fn) end
Wait = function() coroutine.yield() end
local function tick(ms)
    clock = clock + ms
    for i = #threads, 1, -1 do
        assert(coroutine.resume(threads[i]))
        if coroutine.status(threads[i]) == "dead" then table.remove(threads, i) end
    end
end
GetCurrentResourceName = function() return "te_coinshop" end
GetInvokingResource = function() return "other" end
print = function() end
Config = { testDrive = { enabled = true, seconds = 60, buckets = { 700, 800 }, coords = {}, plate = "T", radius = 1 },
    redeem = { cooldown = 0, maxAttempts = 3, lockMinutes = 10 }, tebex = { prefix = "tbx-", cooldown = 0 } }
Bridge = { Paint = function() return {} end, CharacterId = function(src) return ({ "charA", "charB", "charC" })[src] end,
    CharacterName = function() return "N" end, SourceOf = function() end,
    AccountId = function(src) return ({ "license:1", "license:1", "license:2" })[src] end }
LogEvent = function() end

-- ---- test drive ----
local entities, names, playerBucket = {}, { "A", "B", "C" }, {}
joaat = function(model) return ({ adder = -1216765807, t20 = 1663218586 })[model] end
GetPlayerName = function(src) return names[src] end
GetPlayerPed = function(src) return 1000 + src end
GetVehiclePedIsIn = function() return 0 end
GetEntityCoords = function() return { x = 1, y = 2, z = 3 } end
GetEntityHeading = function() return 0 end
GetPlayerRoutingBucket = function(src) return playerBucket[src] or 0 end
SetPlayerRoutingBucket = function(src, bucket) playerBucket[src] = bucket end
SetRoutingBucketPopulationEnabled = function() end
GetAllVehicles = function()
    local list = {}
    for id, e in pairs(entities) do if e.type == 2 then list[#list + 1] = id end end
    return list
end
DoesEntityExist = function(id) return entities[id] ~= nil end
GetEntityType = function(id) return entities[id].type end
GetEntityModel = function(id) return entities[id].model end
GetEntityRoutingBucket = function(id) return entities[id].bucket end
NetworkGetFirstEntityOwner = function(id) return entities[id].owner end
NetworkGetEntityFromNetworkId = function(id) return id end
DeleteEntity = function(id) entities[id] = nil end
Catalog = { byId = { { model = "adder", label = "Adder", testdrive = true } } }
dofile("te_coinshop/server/testdrive.lua")

local ADDER = -1216765807
local function world()
    entities = { [1] = { type = 2, model = ADDER, bucket = 0, owner = 3 }, [2] = { type = 1, model = 5, bucket = 700, owner = 1 },
        [3] = { type = 2, model = 1663218586, bucket = 700, owner = 1 }, [4] = { type = 2, model = ADDER, bucket = 700, owner = 3 } }
end
local function others() return entities[1] and entities[2] and entities[3] and entities[4] and true end

world()
check(TestDrive.Start(1, 1).ok and playerBucket[1] == 700, "test drive starts in an own bucket")
check(events["te_coinshop:testdriveVehicle"] == nil, "no event takes a network id from the client")
tick(500)
entities[10] = { type = 2, model = ADDER & 0xFFFFFFFF, bucket = 700, owner = 1 }   -- the client is slow, then spawns it
tick(500)
source = 1
events["te_coinshop:testdriveStop"]("left")
check(entities[10] == nil and playerBucket[1] == 0 and sent[#sent] == "te_coinshop:testdriveEnd:1", "end: the test vehicle goes, the player is back")
check(others(), "end: another bucket, another type, another model and another creator stay")

world()
TestDrive.Start(1, 1)
tick(500)
events["te_coinshop:testdriveStop"]("left")
check(others(), "end without a vehicle: nothing is deleted")

world()
TestDrive.Start(1, 1)
entities[10] = { type = 2, model = ADDER, bucket = 700, owner = 1 }
tick(500)
entities[10] = { type = 2, model = ADDER, bucket = 0, owner = 3 }   -- handle reused after the vehicle was gone
events["te_coinshop:testdriveStop"]("left")
check(entities[10] ~= nil, "a reused handle is not the test vehicle any more")

world()
TestDrive.Start(1, 1)
entities[10] = { type = 2, model = ADDER, bucket = 700, owner = 1 }
tick(500)
names[1], entities[10].owner = nil, 0
for _, fn in ipairs(handlers.playerDropped) do fn() end
check(entities[10] == nil and others(), "disconnect: the vehicle goes, although its creator is unknown by now")
names[1] = "A"
timers[#timers].fn()
check(others(), "the timer of an ended drive does nothing")

-- ---- coins ----
local accounts, ledger, redeemed, codes = {}, {}, {}, {}
MySQL = {
    scalar = { await = function(sql, v)
        if sql:find("te_coinshop_accounts", 1, true) then return accounts[v[1]] end
        if sql:find("te_coinshop_redeemed", 1, true) then return redeemed[v[1]] and 1 or nil end
        if sql:find("te_coinshop_ledger", 1, true) then
            local n = 0
            for _, row in ipairs(ledger) do if row[4] == "tebex" and row[5] == v[1] then n = n + 1 end end
            return n
        end
        return 0
    end },
    single = { await = function(_, v) return codes[v[1]] end },
    query = { await = function() return { { id = 7, coins = 100 } } end },
    insert = { await = function(sql, v)
        if sql:find("ledger", 1, true) then ledger[#ledger + 1] = v return 1 end
        if redeemed[v[5]] then error("Duplicate entry") end
        redeemed[v[5]] = true
        return 1
    end },
    update = { await = function(sql, v)
        if sql:find("INSERT INTO `te_coinshop_accounts`", 1, true) then
            accounts[v[1]] = (accounts[v[1]] or 0) + v[2]
            return 1
        elseif sql:find("UPDATE `te_coinshop_accounts`", 1, true) then
            if (accounts[v[2]] or 0) < v[3] then return 0 end
            accounts[v[2]] = accounts[v[2]] - v[1]
            return 1
        elseif sql:find("`uses` - 1", 1, true) then
            local c = codes[v[1]]
            if c.uses <= 0 then return 0 end
            c.uses = c.uses - 1
            return 1
        end
        codes[v[1]].uses = codes[v[1]].uses + 1
        return 1
    end },
}
MySQL.scalar.await = MySQL.scalar.await
DB = { Meta = function() return nil end }
json = { decode = function(t) return t end }
promise = { new = function() return { resolve = function(self, v) self.v = v end } end }
Citizen = { Await = function(p) return p.v end }
exports = setmetatable({ te_bridge = { externalRequest = function(_, _, _, cb)
    cb(200, { status = "Complete", packages = { { id = 7, quantity = 2, name = "P" } } })
end } }, { __call = function() end })
dofile("te_coinshop/server/account.lua")
dofile("te_coinshop/server/redeem.lua")

for _, amount in ipairs({ -5, 0, 0.5, 0 / 0, math.huge, "x" }) do
    check(Account.Add("charA", amount, "t") == false and Account.Remove("charA", amount, "t") == false and not accounts.charA,
        "coins: amount " .. tostring(amount) .. " refused")
end
check(Account.Add("charA", 10.9, "t") == true and accounts.charA == 10, "coins: a fraction is cut")
check(Account.Remove("charA", 11, "t") == false and accounts.charA == 10, "coins: more than the balance refused")

codes.GIFT = { code = "GIFT", coins = 50, uses = 10 }
local function redeem(src, code)
    now = now + 1
    return Redeem.Run(src, code)
end
accounts = {}
check(redeem(1, "GIFT").ok and accounts.charA == 50, "voucher: credited")
check(redeem(1, "GIFT").error == "used" and accounts.charA == 50, "voucher: once per character")
check(redeem(2, "GIFT").error == "used" and accounts.charB == nil and codes.GIFT.uses == 9,
    "voucher: another character of the same player gets nothing and uses nothing up")
check(redeem(3, "GIFT").ok and accounts.charC == 50, "voucher: another player gets it")
redeemed["code:old1:charA"] = true
codes.OLD1 = { code = "OLD1", coins = 5, uses = 5 }
check(redeem(1, "OLD1").error == "used", "voucher: a redemption from before counts")

check(redeem(1, "tbx-abc123").ok and accounts.charA == 250, "Tebex: packages of the server's list are credited")
check(redeem(3, "TBX-ABC123").error == "used" and accounts.charC == 50, "Tebex: the same id in other letters is used")

for _ = 1, 3 do redeem(1, "WRONG1") end
check(redeem(1, "WRONG1").error == "locked", "wrong codes lock the player")
source = 1
for _, fn in ipairs(handlers.playerDropped) do fn() end
check(redeem(2, "WRONG1").error == "locked", "a reconnect with another character does not lift the lock")
check(redeem(3, "WRONG1").error == "notfound", "other players are not locked")
now = now + 601
check(redeem(1, "WRONG1").error == "notfound", "the lock ends")

io.write(failures == 0 and "all good\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
