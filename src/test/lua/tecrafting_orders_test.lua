-- Orders of te_crafting against a small database stand-in: real rules, queue, store, main and admin files. Handing an
-- order out, refunds and cancelling happen once, also with two requests or a login at the same time.
-- Start from the repository root: lua5.3 src/test/lua/tecrafting_orders_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

-- ---- scheduler: every database call yields, so requests really overlap ----
local ready = {}
local function spawn(fn, ...)
    local args = table.pack(...)
    local co = coroutine.create(function() return fn(table.unpack(args, 1, args.n)) end)
    local job = { co = co }
    ready[#ready + 1] = job
    return job
end
local function step(job)
    local out = table.pack(coroutine.resume(job.co))
    if not out[1] then error(debug.traceback(job.co, tostring(out[2]))) end
    if coroutine.status(job.co) == "dead" then job.result = table.pack(table.unpack(out, 2, out.n)) return true end
end
local function run()
    local rounds = 0
    while #ready > 0 do
        rounds = rounds + 1
        assert(rounds < 1000, "a request never ended")
        local now = ready
        ready = {}
        for _, job in ipairs(now) do if not step(job) then ready[#ready + 1] = job end end
    end
end
local function await(fn, ...)
    local job = spawn(fn, ...)
    run()
    return table.unpack(job.result, 1, job.result.n)
end

-- ---- database ----
local rows, nextId, orderLoads = {}, 1, 0
local function copy(t)
    local c = {}
    for k, v in pairs(t) do c[k] = v end
    return c
end
local function update(sql, v)
    if sql:find("DELETE", 1, true) then
        local row = rows[v[1]]
        if not row or row.collected ~= v[2] then return 0 end
        rows[v[1]] = nil
        return 1
    elseif sql:find("collected = collected + ?", 1, true) then
        local row = rows[v[2]]
        if not row or row.collected ~= v[3] or row.status ~= "done" or (row.produced or -1) < v[4] then return 0 end
        row.collected = row.collected + v[1]
        return 1
    elseif sql:find("collected = collected - ?", 1, true) then
        rows[v[2]].collected = rows[v[2]].collected - v[1]
        return 1
    end
    error("unknown update " .. sql)
end
MySQL = {
    query = { await = function(sql, v)
        coroutine.yield()
        local list = {}
        if sql:find("character_id = ?", 1, true) then
            orderLoads = orderLoads + 1
            for id = 1, nextId do
                if rows[id] and rows[id].character_id == v[1] then list[#list + 1] = copy(rows[id]) end
            end
        else
            list[1] = rows[v[1]] and copy(rows[v[1]]) or nil
        end
        coroutine.yield()   -- the answer travels: the row can change before the caller sees it
        return list
    end },
    insert = { await = function(_, v)
        coroutine.yield()
        local id = nextId
        nextId = nextId + 1
        rows[id] = { id = id, character_id = v[1], workbench = v[2], recipe = v[3], variant = v[4], item = v[5],
            per_run = v[6], runs = v[7], seconds = v[8], chance = v[9], background = v[10], status = v[11],
            remaining = v[12], started_at = v[13], data = v[14], failed = 0, collected = 0 }
        return id
    end },
    update = { await = function(sql, v)
        coroutine.yield()
        return update(sql, v)
    end },
    transaction = { await = function(queries)
        coroutine.yield()
        for _, q in ipairs(queries) do
            local v = q.values
            local row = rows[v[6]]
            if row and row.status ~= "done" then
                row.status, row.remaining, row.started_at, row.produced, row.failed = v[1], v[2], v[3], v[4], v[5]
            end
        end
        return true
    end },
}

-- ---- FiveM and te_bridge ----
local clock, bag, room, position, current, notes, warned = 1000, {}, 100, { x = 0, y = 0, z = 0 }, "A", {}, {}
local callbacks, exported = {}, {}
json = { encode = function(t) return t end, decode = function(t) return t end }
os.time = function() return clock end
Wait = function() coroutine.yield() end
CreateThread, AddEventHandler, TriggerClientEvent = function() end, function() end, function() end
GetPlayerName = function() return current and "Tester" or nil end
GetPlayerPed = function() return 1 end
GetEntityCoords = function() return position end
GetCurrentResourceName = function() return "te_crafting" end
local function count(item) return bag[item] or 0 end
local bridge = {
    getCharacterId = function() return current end,
    getSourceByCharacterId = function(_, id) return id == current and 1 or nil end,
    getJob = function() return nil end, getMultijobs = function() return nil end, getGang = function() return nil end,
    getJobs = function() return {} end, getItems = function() return {} end, getCharacterName = function() return "T" end,
    getInventory = function()
        local list = {}
        for item, n in pairs(bag) do list[#list + 1] = { name = item, count = n } end
        return list
    end,
    canCarryItem = function(_, _, _, n) return n <= room end,
    addItem = function(_, _, item, n)
        if n > room then return false end
        bag[item] = count(item) + n
        return true
    end,
    removeItem = function(_, _, item, n)
        if count(item) < n then return false end
        bag[item] = count(item) - n
        return true
    end,
}
exports = setmetatable({ te_bridge = bridge }, { __call = function(_, name, fn) exported[name] = fn end })
TE = { callback = { register = function(name, fn) callbacks[name] = fn end }, command = function() end,
    notify = function(_, text) notes[#notes + 1] = text end, locale = function(key) return key end }
Log = { info = function() end, error = function(_, _, data) warned[#warned + 1] = data.message end,
    suspicious = function(_, why) warned[#warned + 1] = why end }
dofile("te_crafting/shared/rules.lua")
Config = { range = { open = 3, work = 10 }, collect = "here", refundOnFail = true, jobTypes = {} }
local catalog = CraftRules.cleanCatalog({
    limits = { active = 5, total = 10 },
    categories = { food = { label = "Food" } },
    recipes = { meal = { category = "food", item = "meal", count = 2, min = 1, max = 10, duration = 10,
        ingredients = { { item = "bread", count = 3 } } } },
    workbenches = { kitchen = { label = "Kitchen", coords = { x = 0, y = 0, z = 0 }, categories = { "food" } } },
})
Catalog = { get = function() return catalog end, onChange = function() end, reload = function() end }

local function boot()
    rows, nextId, orderLoads, bag, room, current = {}, 1, 0, {}, 100, "A"
    clock, position = 1000, { x = 0, y = 0, z = 0 }
    for _, file in ipairs({ "access", "store", "queue", "main", "admin" }) do dofile("te_crafting/server/" .. file .. ".lua") end
    Store.ready = true
end
local function finished(runs, produced)
    rows[nextId] = { id = nextId, character_id = "A", workbench = "kitchen", recipe = "meal", variant = "default",
        item = "meal", per_run = 2, runs = runs, seconds = 10 * runs, chance = 100, background = 0, status = "done",
        remaining = 0, produced = produced, failed = runs - produced / 2, collected = 0,
        data = { coords = { x = 0, y = 0, z = 0 }, consumed = { bread = 3 * runs }, refundOnFail = true, label = "Meal" } }
    nextId = nextId + 1
    return nextId - 1
end

-- ---- normal play ----
boot()
bag.bread = 9
await(Queue.attach, 1, "A")
local variant = catalog.recipes.meal.variants[1].id
local ok = await(callbacks.craft, 1, "kitchen", "meal", variant, 2)
check(ok == true and bag.bread == 3 and rows[1].status == "running", "craft: ingredients taken once, order runs")
clock = clock + 21
await(Queue.advance, "A")
check(rows[1].status == "done" and rows[1].produced == 4, "clock: the order finishes and is stored")
ok = await(callbacks.collect, 1, 1, "kitchen")
check(ok == true and bag.meal == 4 and rows[1] == nil, "collect: everything handed out, the row is gone")

-- ---- pockets full ----
boot()
local id = finished(5, 10)
await(Queue.attach, 1, "A")
room = 6
ok = await(callbacks.collect, 1, id, "kitchen")
check(ok == true and bag.meal == 6 and rows[id].collected == 6, "collect with full pockets: a part, the rest stays")
room = 100
ok = await(callbacks.collect, 1, id, "kitchen")
check(ok == true and bag.meal == 10 and rows[id] == nil, "collect again: the rest and nothing more")

boot()
id = finished(1, 2)
await(Queue.attach, 1, "A")
local add = bridge.addItem
bridge.addItem = function() return false end
ok = await(callbacks.collect, 1, id, "kitchen")
bridge.addItem = add
check(ok == false and rows[id] and rows[id].collected == 0, "inventory refuses: the order stays complete")
check(await(callbacks.collect, 1, id, "kitchen") == true and bag.meal == 2, "and can be collected afterwards")

-- ---- two requests at once ----
boot()
id = finished(2, 4)
await(Queue.attach, 1, "A")
local a, b = spawn(callbacks.collect, 1, id, "kitchen"), spawn(callbacks.collect, 1, id, "kitchen")
run()
check(bag.meal == 4 and a.result[1] == true and b.result[1] == false, "collect twice at once: handed out once")

-- ---- login while the window opens: one queue, one load ----
boot()
id = finished(2, 4)
a, b = spawn(Queue.attach, 1, "A"), spawn(callbacks.open, 1, "kitchen")
run()
check(orderLoads == 1 and #Queue.orders("A") == 1, "login and window at once: the orders are read once")
check(await(callbacks.collect, 1, id, "kitchen") == true and bag.meal == 4, "and can be collected")
check(await(callbacks.collect, 1, id, "kitchen") == false and bag.meal == 4, "once")

-- a copy read before the row changed cannot hand it out again
boot()
id = finished(2, 4)
await(Queue.attach, 1, "A")
local old = Store.load
local stale = await(Store.load, "A")
await(callbacks.collect, 1, id, "kitchen")
Queue.orders("A")[1] = stale[1]
check(await(callbacks.collect, 1, id, "kitchen") == false and bag.meal == 4 and #Queue.orders("A") == 0,
    "an older copy of the queue: refused, the queue is read again")
Store.load = old

-- a running copy cannot finish an order a second time
boot()
bag.bread = 3
await(Queue.attach, 1, "A")
await(callbacks.craft, 1, "kitchen", "meal", variant, 1)
stale = await(Store.load, "A")
clock = clock + 11
await(Queue.advance, "A")
rows[1].produced, rows[1].failed, rows[1].collected = 0, 1, 0
Queue.orders("A")[1] = stale[1]
await(Queue.advance, "A")
check(rows[1].produced == 0, "a finished row is final")

-- ---- logging out and in again while the clock is stored ----
boot()
bag.bread = 3
await(Queue.attach, 1, "A")
await(callbacks.craft, 1, "kitchen", "meal", variant, 1)
clock = clock + 3
await(Queue.detach, 1)
check(Queue.orders("A") == nil and rows[1].started_at == nil and rows[1].remaining == 7, "logout: the clock pauses")
await(Queue.attach, 1, "A")
check(#Queue.orders("A") == 1 and rows[1].status == "running", "login: it goes on")

-- ---- failed runs ----
boot()
id = finished(3, 2)
await(Queue.attach, 1, "A")
await(callbacks.collect, 1, id, "kitchen")
check(bag.meal == 2 and bag.bread == 6 and rows[id] == nil, "failed runs: their ingredients come back once")

-- ---- cancelling ----
boot()
bag.bread = 9
await(Queue.attach, 1, "A")
await(callbacks.craft, 1, "kitchen", "meal", variant, 3)
a, b = spawn(exported.CancelOrder, 1, true, "x"), spawn(exported.CancelOrder, 1, true, "y")
run()
check(bag.bread == 9 and rows[1] == nil and #Queue.orders("A") == 0
    and (a.result[1] == true) ~= (b.result[1] == true), "cancel twice at once: one refund")
boot()
id = finished(5, 10)
await(Queue.attach, 1, "A")
room = 6
await(callbacks.collect, 1, id, "kitchen")
room = 100
check(await(exported.CancelOrder, id, true, "x") == true and bag.meal == 6 and bag.bread == 6,
    "cancel after a part was collected: only the open runs are refunded")
boot()
id = finished(2, 4)
await(Queue.attach, 1, "A")
a, b = spawn(callbacks.collect, 1, id, "kitchen"), spawn(exported.CancelOrder, id, true, "x")
run()
check((count("meal") == 4 and count("bread") == 0) or (count("meal") == 0 and count("bread") == 6),
    "cancel while the owner collects: goods or refund, not both")

-- ---- refused requests ----
boot()
id = finished(1, 2)
await(Queue.attach, 1, "A")
position = { x = 50, y = 0, z = 0 }
check(select(2, await(callbacks.collect, 1, id, "kitchen")) == "far_collect" and count("meal") == 0, "collect from afar: refused")
position = { x = 0, y = 0, z = 0 }
bag.bread = 9
for _, runs in ipairs({ -1, 0, 1.5, 11, 0 / 0, "x" }) do
    check(await(callbacks.craft, 1, "kitchen", "meal", variant, runs) == false and bag.bread == 9, "craft: amount " .. tostring(runs) .. " refused")
end
current = "B"
check(await(callbacks.collect, 1, id, "kitchen") == false and count("meal") == 0, "another character loaded: refused")

io.write(failures == 0 and "all good\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
