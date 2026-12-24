-- A sale at a te_sellshop merchant with real main.lua, store.lua and rules.lua: paid once per ticket also with two
-- requests at the same time, limits that hold while counters are read, owed money paid once and to its character.
-- Start from the repository root: lua5.3 src/test/lua/te_sellshop_sale_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local jobs = {}
local function spawn(fn, ...)
    local job = { co = coroutine.create(fn), args = table.pack(...) }
    jobs[#jobs + 1] = job
    return job
end
local function run()
    while #jobs > 0 do
        local list = jobs
        jobs = {}
        for _, job in ipairs(list) do
            local out = table.pack(coroutine.resume(job.co, table.unpack(job.args, 1, job.args.n)))
            assert(out[1], out[2])
            job.args = { n = 0 }
            if coroutine.status(job.co) == "dead" then job.result = out[2] else jobs[#jobs + 1] = job end
        end
    end
end
local function call(fn, ...)
    local job = spawn(fn, ...)
    run()
    return job.result
end

local clock, bag, money, current, position, slow = 100000, 0, 0, "A", { x = 1, y = 0, z = 0 }, false
local callbacks, handlers, printed, counterRows, pending = {}, {}, {}, {}, {}
GetGameTimer = function() return clock end
GetCurrentResourceName = function() return "te_sellshop" end
GetPlayerPed = function() return 1 end
GetEntityCoords = function() return position end
AddEventHandler = function(name, fn) handlers[name] = fn end
TriggerEvent, TriggerClientEvent = function() end, function() end
SetTimeout = function() end
local threads = {}
CreateThread = function(fn) threads[#threads + 1] = fn end
json = { encode = function() return "[]" end }
print = function(text) printed[#printed + 1] = text end
local bridge = {
    getCharacterId = function() return current end,
    getItems = function() return { gold = { label = "Gold" } } end,
    getItemCount = function() if slow then coroutine.yield() end return bag end,
    getItemPrice = function() return nil end,
    removeItem = function(_, _, _, n) if bag < n then return false end bag = bag - n return true end,
    addItem = function(_, _, _, n) bag = bag + n return true end,
    addMoney = function(_, _, _, n) money = money + n return true end,
}
exports = setmetatable({ te_bridge = setmetatable(bridge, { __index = function() return function() end end }) },
    { __call = function() end })
TE = { callback = { register = function(name, fn) callbacks[name:gsub("te_sellshop:", "")] = fn end },
    command = function() end, notify = function() end, locale = function(k) return k end }
TESchema = { new = function() return { runStatements = function() return true end } end }
MySQL = {
    query = { await = function(sql, v)
        coroutine.yield()
        local list = {}
        if sql:find("counters", 1, true) then
            for k, amount in pairs(counterRows) do
                local item, window = k:match("^(.*)|(%d+)$")
                list[#list + 1] = { item = item, window_start = tonumber(window), amount = amount }
            end
        else
            for _, row in ipairs(pending) do
                if row.character == v[1] and row.claimed == 0 then list[#list + 1] = row end
            end
        end
        coroutine.yield()
        return list
    end },
    scalar = { await = function() return 1 end },
    insert = function(sql, v)
        if sql:find("counters", 1, true) then
            local k = v[3] .. "|" .. v[4]
            counterRows[k] = (counterRows[k] or 0) + v[5]
        end
    end,
    update = { await = function(sql, v)
        if not v or not pending[v[1]] then return 0 end
        local row = pending[v[1]]
        if sql:find("= 1 WHERE", 1, true) then
            if row.claimed ~= 0 then return 0 end
            row.claimed = 1
        elseif sql:find("= 0 WHERE", 1, true) then row.claimed = 0 else row.claimed = 2 end
        return 1
    end },
}
Config = { cooldown = 0, sellDuration = 3000, serverDistance = 5, maxLines = 10, maxPerLine = 1000,
    metadata = { mode = "any", ignore = {} }, dynamic = { enabled = false } }
SellshopRules = dofile("te_sellshop/shared/rules.lua") or SellshopRules
local merchant, why = SellshopRules.normalizeMerchant({ id = "smith", label = "Smith", coords = { x = 0, y = 0, z = 0 }, ped = { model = "m" }, account = "cash",
    items = { { item = "gold", price = 10, limit = { amount = 15, period = "day" } } } })
assert(merchant, why)
SellshopSource = { onChange = function() end, get = function(id) return id == "smith" and merchant or nil end,
    all = function() return { merchant } end, load = function() end, revision = function() return 1 end }
dofile("te_sellshop/server/store.lua")
dofile("te_sellshop/server/main.lua")
SellshopStore.ready = true

local function prepare(amount, item)
    return call(callbacks.prepare, 1, "smith", { { item = item or "gold", amount = amount } }, nil, nil)
end

bag = 20
local ticket = prepare(10)
check(ticket.ok and ticket.total == 100, "prepare: the server names the price")
check(call(callbacks.sell, 1, ticket.token).code == "too_fast" and money == 0, "before the bar ends: refused")
ticket = prepare(10)
clock = clock + 3000
slow = true
local a, b = spawn(callbacks.sell, 1, ticket.token), spawn(callbacks.sell, 1, ticket.token)
run()
slow = false
check(money == 100 and bag == 10 and a.result.ok ~= b.result.ok, "the same ticket twice at once: sold once")
check(call(callbacks.sell, 1, ticket.token).code == "no_ticket", "and never again")

ticket = prepare(10)
clock = clock + 3000
check(call(callbacks.sell, 1, ticket.token).count == 5 and money == 150, "limit: only the rest of the day")
check(prepare(10).code == "limit_reached", "limit: then nothing")

for _, amount in ipairs({ -5, 1.5, 0 / 0, math.huge, "x" }) do
    check(prepare(amount).ok == false and money == 150, "amount " .. tostring(amount) .. " refused")
end
check(prepare(1, "diamond").code == "unknown_item", "an item the merchant does not buy: refused")
position = { x = 100, y = 0, z = 0 }
check(prepare(1).code == "too_far", "from afar: refused")
position = { x = 1, y = 0, z = 0 }

-- counters read twice at the same time: the slower answer does not bring the old count back
counterRows, current, bag = {}, "B", 30
a = spawn(SellshopStore.loadCounters, "B", "smith")
b = spawn(function()
    SellshopStore.loadCounters("B", "smith")
    SellshopStore.count("B", "smith", "gold", merchant.items[1].limit, 15)
end)
run()
check(SellshopStore.left("B", "smith", "gold", merchant.items[1].limit) == 0, "limit: a second load does not reset it")

-- sales counted before the database answered are added to the stored ones
SellshopStore.ready = false
SellshopStore.count("C", "smith", "gold", merchant.items[1].limit, 4)
SellshopStore.ready = true
counterRows = { ["gold|" .. SellshopRules.windowStart("day", os.time())] = 6 }
check(call(SellshopStore.left, "C", "smith", "gold", merchant.items[1].limit) == 5, "limit: early sales and stored ones count together")

-- owed money
money, threads = 0, {}
pending = { { id = 1, character = "A", account = "cash", amount = 70, claimed = 0 } }
current = "A"
handlers["te_bridge:characterLoaded"](1, { id = "A" })
handlers["te_bridge:characterLoaded"](1, { id = "A" })
for _, fn in ipairs(threads) do spawn(fn) end
run()
check(money == 70 and pending[1].claimed == 2, "owed money: paid once with two logins")
money, threads = 0, {}
pending = { { id = 1, character = "A", account = "cash", amount = 70, claimed = 0 } }
handlers["te_bridge:characterLoaded"](1, { id = "A" })
for _, fn in ipairs(threads) do spawn(fn) end
current = "B"
run()
check(money == 0 and pending[1].claimed == 0, "owed money: not to another character after a switch, it stays owed")

io.write(failures == 0 and "all good\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
