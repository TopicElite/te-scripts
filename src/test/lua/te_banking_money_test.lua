-- The server of te_banking on in-memory tables (te_banking_fakedb.lua) and a stubbed te_bridge: refused requests, the
-- normal case next to each of them, and many random actions at once with failing calls in between, after which all
-- money must still be there. Start from the repository root: lua5.3 src/test/lua/te_banking_money_test.lua

local FakeDb = dofile("src/test/lua/te_banking_fakedb.lua")

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end

local DAY = 86400
local realTime = os.time
local clock = realTime({ year = 2026, month = 12, day = 22, hour = 15 })
function os.time(t) if t then return realTime(t) end return clock end

-- ---- a small scheduler: every database call may let the others run ----

local threads, ticks, turn = {}, 0, 0
local chaos = { on = false }
local function spawn(fn) threads[#threads + 1] = coroutine.create(fn) end
local function pause() if coroutine.isyieldable() then coroutine.yield() end end
local function run()
    while threads[1] do
        ticks = ticks + 10
        turn = turn + 1
        -- taking turns, so requests sent together really overlap
        local i = chaos.on and math.random(#threads) or turn % #threads + 1
        local t = threads[i]
        local ok, err = coroutine.resume(t)
        if not ok then error(debug.traceback(t, tostring(err))) end
        if coroutine.status(t) == "dead" then table.remove(threads, i) end
    end
end

-- ---- the game ----

local handlers, background = {}, {}
local players, offline, society = {}, {}, {}
local logs, notes, opened, changed = {}, {}, {}, {}
source = 0
function GetCurrentResourceName() return "te_banking" end
function GetInvokingResource() return "a_script" end
function GetGameTimer() return ticks end
function CreateThread(fn) background[#background + 1] = fn end
function Wait() pause() end
function SetTimeout(_, fn) spawn(fn) end
function AddEventHandler(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
function RegisterNetEvent(name, fn) AddEventHandler(name, fn) end
function TriggerEvent(name, ...) for _, fn in ipairs(handlers[name] or {}) do fn(...) end end
function TriggerClientEvent(name, src)
    if name == "te_banking:client:opened" then opened[src] = true end
    if name == "te_banking:client:changed" then changed[src] = (changed[src] or 0) + 1 end
end
function GetPlayerPed(src) return players[src] and src or 0 end
function GetEntityCoords(ped) return players[ped].coords end
function vector3(x, y, z) return { x = x, y = y, z = z } end
function print() end
GlobalState = {}

local broken = { addMoney = 0, removeMoney = 0, addItem = false }
local bridge = {}
function bridge.getCharacterId(_, src) return players[src] and players[src].id end
function bridge.getCharacterName(_, src) return players[src] and players[src].name end
function bridge.getSourceByCharacterId(_, id) for src, p in pairs(players) do if p.id == id then return src end end end
function bridge.getMoney(_, src) return players[src] and { cash = players[src].cash, bank = players[src].bank } end
function bridge.getJob(_, src) return players[src] and players[src].job end
function bridge.getMultijobs() return {} end
function bridge.getJobs() return { { name = "police", label = "LSPD" }, { name = "mechanic", label = "Mechanic" } } end
function bridge.getCharacterNames(_, ids)
    local out = {}
    for _, id in ipairs(ids) do if offline[id] then out[id] = "somebody" end end
    return out
end
local function change(src, account, amount, direction)
    local p = players[src]
    if not p then return false end
    p[account] = p[account] + amount
    if account == "bank" then
        TriggerEvent("te_bridge:transaction", { source = src, character = p.id, account = "bank",
            direction = direction, amount = math.abs(amount), resource = "te_banking" })
    end
    return true
end
function bridge.addMoney(_, src, account, amount)
    if math.random() < broken.addMoney then return false end
    return change(src, account, amount, "in")
end
function bridge.removeMoney(_, src, account, amount)
    if math.random() < broken.removeMoney then return false end
    return change(src, account, -amount, "out")
end
function bridge.removeOfflineMoney(_, id, _, amount)
    pause()
    if bridge:getSourceByCharacterId(id) then return { error = "online" } end
    if not offline[id] or offline[id] < amount then return { error = "funds" } end
    offline[id] = offline[id] - amount
    return true
end
function bridge.getIntegration(_, area) return area == "society" and society.id or "te_banking" end
function bridge.getItemCount(_, src, item) return players[src] and players[src].items[item] or 0 end
function bridge.canCarryItem() return true end
function bridge.addItem(_, src, item)
    if broken.addItem then return false end
    players[src].items[item] = (players[src].items[item] or 0) + 1
    return true
end
function bridge.log(_, event, level) logs[#logs + 1] = level .. ":" .. event end
function bridge.getPrice() return nil end
local own = {}
exports = setmetatable({ te_bridge = setmetatable(bridge, { __index = function() return function() end end }) },
    { __call = function(_, name, fn) own[name] = fn end })

local callbacks = {}
TE = {
    callback = { register = function(name, fn) callbacks[name] = fn end },
    locale = function(key) return key end,
    notify = function(src, text) notes[#notes + 1] = { src, text } end,
    command = function() end,
    getPlayers = function() local l = {} for src in pairs(players) do l[#l + 1] = src end return l end,
}

-- ---- the database ----

local TABLES = { "te_banking_accounts", "te_banking_members", "te_banking_bookings", "te_banking_invoices",
    "te_banking_orders", "te_banking_garnish_queue", "te_banking_credit_queue" }
local db = FakeDb.new(TABLES, {
    te_banking_accounts = { { "iban" }, { "personal_of" }, { "job" } },
    te_banking_members = { { "account_id", "character_id" } },
    te_banking_garnish_queue = { { "invoice_id" } },
}, {
    te_banking_accounts = { balance = 0, score = 500, pin_failures = 0, card = 0 },
    te_banking_invoices = { status = "open", locked = 0, no_collect = 0 },
    te_banking_orders = { active = 1, failures = 0 },
})
local failInsert = {}   -- [part of the statement] = probability
local function query(sql, params)
    for _ = 1, chaos.on and math.random(0, 3) or 1 do pause() end
    for part, chance in pairs(failInsert) do
        if sql:find(part, 1, true) and math.random() < chance then error("database gone", 0) end
    end
    return db.exec(sql, params)
end
local function first(sql, params) return query(sql, params)[1] end
MySQL = {
    query = { await = query }, insert = { await = query }, update = { await = query }, single = { await = first },
    scalar = { await = function(sql, params)
        local row = first(sql, params)
        if not row then return nil end
        local _, value = next(row)
        return value
    end },
}

dofile("te_banking/shared/logic.lua")
Config = dofile("te_banking/config/config.default.lua")
Config.actionCooldown = 0
-- score.lua of the bank asks the database for one column at a time, which is all the engine needs
for _, file in ipairs({ "core", "settings", "accounts", "score", "ledger", "actions", "invoices", "orders", "garnish", "api",
    "main" }) do
    dofile("te_banking/server/" .. file .. ".lua")
end
background = {}
Bank.ready = true
Settings.load()

-- ---- helpers ----

local AT = vector3(149.9, -1040.5, 29.4)
local function join(src, id, cash, bank, job)
    players[src] = { id = id, name = "Name " .. id, cash = cash, bank = offline[id] or bank, coords = AT, items = {},
        job = job or { name = "unemployed", grade = 0 } }
    offline[id] = nil
    TriggerEvent("te_bridge:characterLoaded", src)
end
local function leave(src)
    offline[players[src].id] = players[src].bank
    source = src
    TriggerEvent("playerDropped")
    players[src] = nil
end
local function wait(fn)
    local out
    spawn(function() out = table.pack(fn()) end)
    run()
    return table.unpack(out, 1, out.n)
end
local function act(src, name, payload) return wait(function() return Actions.run(src, name, payload, false) end) end
local function account(where, value)
    for _, a in ipairs(db.tables.te_banking_accounts) do if a[where] == value then return a end end
end
local function set(name, value) Settings.get()[name] = value end

--- Everything there is: cash and bank of all characters, money on accounts of the bank, credits still to be paid out.
--- cash of a character that left stays with it (kept by the test).
local pockets = {}
local function total()
    local sum = 0
    for _, p in pairs(players) do sum = sum + p.cash + p.bank end
    for _, n in pairs(offline) do sum = sum + n end
    for _, n in pairs(pockets) do sum = sum + n end
    for _, a in ipairs(db.tables.te_banking_accounts) do if a.kind ~= "personal" then sum = sum + a.balance end end
    for _, q in ipairs(db.tables.te_banking_credit_queue) do sum = sum + q.amount end
    return sum
end

wait(function() join(1, "AAA11111", 5000, 60000) join(2, "BBB22222", 1000, 500, { name = "police", grade = 1 }) end)
wait(function() callbacks["te_banking:openBranch"](1, "legion") callbacks["te_banking:openBranch"](2, "legion") end)
local a, b = account("personal_of", "AAA11111"), account("personal_of", "BBB22222")

-- ---- amounts ----

local before = total()
for _, amount in ipairs({ -5, 0, 1.5, 0 / 0, math.huge, -math.huge, 1e18, "abc", {}, true }) do
    local d = act(1, "deposit", { account = a.id, amount = amount })
    local w = act(1, "withdraw", { account = a.id, amount = amount })
    local t = act(1, "transfer", { account = a.id, iban = b.iban, amount = amount })
    if d.ok or w.ok or t.ok then check(false, "amount refused: " .. tostring(amount)) end
end
check(total() == before and players[1].cash == 5000, "negative, fractional, huge and other amounts move nothing")
check(act(1, "transfer", { account = a.id, iban = a.iban, amount = 10 }).error == "same", "transfer to the own account refused")
check(act(1, "deposit", { account = a.id, amount = 100 }).ok and players[1].cash == 4900 and players[1].bank == 60100,
    "a normal deposit works")
check(act(1, "transfer", { account = a.id, iban = b.iban, amount = 50 }).ok and players[2].bank == 550, "a normal transfer works")
act(1, "overview") act(2, "overview") changed = {}
act(1, "transfer", { account = a.id, iban = b.iban, amount = 5 })
check(changed[2] == 1, "the open window of the receiver hears about the money once: " .. tostring(changed[2]))
act(2, "transfer", { account = b.id, iban = a.iban, amount = 5 })
do
    local before = changed[2]
    bridge.addMoney(nil, 2, "bank", 7, "salary") run()
    check(changed[2] == before + 1 and act(2, "overview").accounts[1].balance == players[2].bank, "and about money of another script")
    bridge.removeMoney(nil, 2, "bank", 7, "salary") run()
    act(1, "history", { account = a.id })
    Actions.close(2) changed = {}
    act(1, "transfer", { account = a.id, iban = b.iban, amount = 5 })
    check(not changed[2], "a closed window hears nothing")
    callbacks["te_banking:openBranch"](2, "legion")
    act(2, "transfer", { account = b.id, iban = a.iban, amount = 5 })
    act(1, "transfer", { account = a.id, iban = b.iban, amount = 50 })
    act(2, "transfer", { account = b.id, iban = a.iban, amount = 50 })
    act(1, "transfer", { account = a.id, iban = b.iban, amount = 50 })
end
local function latest(src) return wait(function() return own.ProviderTransactions(src, 10) end)[1] end
local sent, received = latest(1), latest(2)
check(sent.id == received.id and sent.direction == "out" and sent.counterpart == b.iban, "the sender sees the receiver's IBAN in the history")
check(received.direction == "in" and received.counterpart == a.iban, "and the receiver the sender's")
wait(function() return own.AddMoney(b.iban, 5, "gift", "Lottery") end)
check(latest(2).counterpart == "Lottery", "money from outside the bank keeps the name its script gave")
wait(function() return own.RemoveMoney(b.iban, 5, "gift back", "Lottery") end)
do
    -- after the first wait of an export the game names the resource that resumed it
    local plain, asked = GetInvokingResource, false
    GetInvokingResource = function() -- luacheck: ignore 122
        if asked then return "oxmysql" end
        asked = true
        return "te_transport"
    end
    wait(function() return own.AddMoney(b.iban, 5, "gift") end)
    check(latest(2).counterpart == "te_transport", "without a name the calling resource counts, not the database: " .. tostring(latest(2).counterpart))
    GetInvokingResource = plain -- luacheck: ignore 122
    wait(function() return own.RemoveMoney(b.iban, 5, "gift back") end)
end
check(act(1, "withdraw", { account = b.id, amount = 10 }).error == "no_right", "somebody else's account is closed")

-- ---- two withdrawals at once ----

act(1, "sharedCreate", { label = "Flat" })
local shared = account("label", "Flat")
act(1, "sharedInvite", { account = shared.id, target = 2 })
act(1, "deposit", { account = shared.id, amount = 1000 })
before = total()
local results = {}
for i, src in ipairs({ 1, 2, 1, 2 }) do
    spawn(function() results[i] = Actions.run(src, "withdraw", { account = shared.id, amount = 700 }, false).ok end)
end
run()
local won = 0
for _, ok in pairs(results) do if ok then won = won + 1 end end
check(won == 1 and shared.balance == 300 and total() == before, "four withdrawals at once: only the covered one")

-- ---- dissolving while money is on its way ----

before = total()
local intact = true
for offset = 0, 14 do     -- every moment of the dissolving once
    local id = act(1, "sharedCreate", { label = "Short" }).id
    local short = account("id", id)
    act(1, "deposit", { account = id, amount = 10 })
    before = total()
    spawn(function() Actions.run(1, "sharedDissolve", { account = id }, false) end)
    spawn(function()
        for _ = 1, offset do pause() end
        Actions.run(2, "transfer", { account = b.id, iban = short.iban, amount = 20 }, false)
    end)
    run()
    if total() ~= before or (short.closed_at and short.balance ~= 0) then intact = false end
    if not short.closed_at then act(1, "sharedDissolve", { account = id }) end
end
check(intact, "no money lands on a dissolved account")
act(1, "sharedDissolve", { account = shared.id })
check(shared.closed_at ~= nil and act(2, "transfer", { account = b.id, iban = shared.iban, amount = 1 }).error == "no_target",
    "a dissolved account takes nothing any more")

-- ---- services: paid only when delivered ----

before = players[1].bank
broken.addItem = true
check(not act(1, "buyCard").ok and players[1].bank == before, "a card that could not be handed out is refunded")
broken.addItem = false
check(act(1, "buyCard").ok and players[1].bank == before - 100 and players[1].items.bank_card == 1, "a card is bought once")
failInsert["INSERT INTO te_banking_members"] = 1
before = players[1].bank
local count = #db.tables.te_banking_accounts
check(not act(1, "sharedCreate", { label = "X" }).ok and players[1].bank == before and #db.tables.te_banking_accounts == count,
    "a shared account that could not be opened costs nothing and leaves nothing")
failInsert = {}

-- ---- account numbers ----

offline["CCC33333"] = 900
check(act(1, "setIban", { iban = "bbb22222" }).error == "iban_taken", "the character id of an online player is no account number")
check(act(1, "setIban", { iban = "CCC33333" }).error == "iban_taken", "nor that of a character without an account")
check(act(1, "setIban", { iban = "TBPOLICE" }).error == "iban_taken", "nor the number of a job's account")
check(act(1, "setIban", { iban = "AAA11111" }).ok, "the own character id is allowed")
check(act(1, "setIban", { iban = "MY-BANK-1" }).ok and a.iban == "MY-BANK-1", "a free number works")
a.iban = "BBB22222"
check(wait(function() return own.GetIban("BBB22222") end) == b.iban and wait(function()
    own.AddMoney("BBB22222", 5, "wage") return players[2].bank end) == b.balance and b.balance ~= nil,
    "a script that pays to a character id reaches the character, whatever numbers others chose")
a.iban = "MY-BANK-1"

-- ---- invoices ----

local today = os.date("%Y-%m-%d", clock)
local dayStart = BankLogic.dayStart(clock)
check(BankLogic.dueAt(today, clock, 90) == BankLogic.dayEnd(clock) and BankLogic.dueAt(dayStart, clock, 90) == BankLogic.dayEnd(clock),
    "due today means the end of today")
check(not BankLogic.dueAt("2026-12-21", clock, 90) and not BankLogic.dueAt("2026-02-31", clock, 90)
    and not BankLogic.dueAt("2027-12-22", clock, 90) and not BankLogic.dueAt(0 / 0, clock, 90)
    and not BankLogic.dueAt({}, clock, 90), "due: past, impossible, too late and other values refused")
check(BankLogic.dueAt("2027-03-22", clock, 90) ~= nil, "due: the last allowed day")

local police = wait(function() return Accounts.ensureBusiness("police") end)
local made = act(2, "invoiceCreate", { account = police.id, iban = a.iban, amount = 300, due = dayStart, reason = "Fine" })
check(made.ok, "the police may send an invoice due today")
local function listed(src, id)
    for _, entry in ipairs(act(src, "overview").accounts) do if entry.id == id then return entry end end
end
local function sees(src)
    local found = {}
    for _, inv in ipairs(act(src, "invoices", {}).invoices) do found[inv.id] = inv end
    return found
end
local colleague = act(2, "invoiceCreate", { account = police.id, iban = a.iban, amount = 5, due = dayStart, reason = "Other" }).id
for _, inv in ipairs(db.tables.te_banking_invoices) do if inv.id == colleague then inv.issuer_character = "somebody" end end
local entry = listed(2, police.id)
check(entry and entry.rights.invoice and entry.balance == nil and entry.score == nil, "an officer sends invoices without seeing the balance")
check(#act(2, "history", { account = police.id }).rows == 0, "nor the bookings")
check(#wait(function() return own.ProviderAccounts(2) end) == 1, "nor through te_bridge")
check(sees(2)[made.id] and not sees(2)[colleague], "of the invoices of the job only the own ones")
players[2].job.grade = 2
check(sees(2)[colleague] and sees(2)[colleague].canRecall and not sees(2)[colleague].incoming, "with the grade to recall all of them")
players[2].job.boss = true
check(listed(2, police.id).balance == 0, "the boss sees the balance")
players[2].job.grade, players[2].job.boss = 1, nil
check(#act(1, "overview").accounts == 1, "no account for a job that is no business")
act(1, "invoiceDecline", { id = colleague })
for _, inv in ipairs(db.tables.te_banking_invoices) do if inv.id == colleague then inv.status = "recalled" end end
before = players[1].bank
wait(Invoices.tick)
check(players[1].bank == before, "it is not collected on the same day")
clock = clock + 12 * 3600
wait(Invoices.tick)
check(players[1].bank == before, "nor right after midnight: the minimum term from its creation counts")
clock = clock + 13 * 3600
for _ = 1, 3 do spawn(Invoices.tick) end
run()
check(players[1].bank == before - 300 and account("job", "police").balance == 300, "a day later it is collected, once")

Settings.get().business.jobs.police = { invoice = 3 }
count = #db.tables.te_banking_invoices
local id = wait(function() return own.ProviderInvoice({ target = 1, sender = 2, society = "police", amount = 10, label = "x" }) end)
check(id == false and #db.tables.te_banking_invoices == count, "an app cannot send invoices of a job without the right")
check(wait(function() return own.ProviderInvoice({ target = 1, sender = 1, society = "police", amount = 10 }) end) == false,
    "nor somebody outside of the job")
players[2].job.grade = 3
check(wait(function() return own.ProviderInvoice({ target = 1, sender = 2, society = "police", amount = 10 }) end) ~= false,
    "with the grade it works")
check(wait(function() return own.ProviderInvoice({ target = 1, society = "police", amount = 10 }) end) ~= false,
    "a script without a sender bills for the job")
check(wait(function() return own.ProviderInvoice({ target = 1, sender = 2, amount = 10 }) end) ~= false,
    "a private invoice needs no job")
Settings.get().business.jobs.police = nil

made = act(2, "invoiceCreate", { account = b.id, iban = a.iban, amount = 200, due = os.date("%Y-%m-%d", clock) })
before = players[1].bank
for i = 1, 3 do spawn(function() results[i] = Actions.run(1, "invoicePay", { id = made.id }, false).ok end) end
run()
check(players[1].bank == before - 200, "an invoice paid three times at once is charged once")
made = act(2, "invoiceCreate", { account = b.id, iban = a.iban, amount = 200, due = os.date("%Y-%m-%d", clock) })
failInsert["INSERT INTO te_banking_bookings"] = 1
before = players[1].bank
act(1, "invoicePay", { id = made.id })
failInsert = {}
act(1, "invoicePay", { id = made.id })
check(players[1].bank == before - 200, "a statement line that fails does not leave the paid invoice open")

-- ---- standing orders ----

act(1, "orderCreate", { account = a.id, iban = b.iban, amount = 25, label = "Rent", interval = 1 })
before = players[1].bank
clock = clock + DAY + 60
for _ = 1, 3 do spawn(Orders.tick) end
run()
check(players[1].bank == before - 25, "an order runs once per due date, also with overlapping checks")
clock = clock + 5 * DAY
wait(Orders.tick)
check(players[1].bank == before - 50, "days the server was off are not charged later")
local order = db.tables.te_banking_orders[1]
order.amount = 9000000
local paused = true
for offset = 0, 14 do
    order.active, order.failures = 1, 0
    clock = clock + DAY
    spawn(Orders.tick)
    spawn(function()
        for _ = 1, offset do pause() end
        Actions.run(1, "orderToggle", { id = order.id, active = false }, false)
    end)
    run()
    if order.active ~= 0 then paused = false end
end
check(paused, "an order paused during a failing run stays paused")
db.tables.te_banking_orders = {}

-- ---- PIN and ATM ----

wait(function() Pin.set(a, "4711") end)
local answers = {}
for i = 1, 40 do spawn(function() answers[i] = own.CheckPin(1, ("%04d"):format(i)) end) end
run()
local wrong = 0
for _, state in ipairs(answers) do if state == "wrong" then wrong = wrong + 1 end end
check(wrong <= 2 and wait(function() return own.CheckPin(1, "4711") end) == "locked", "forty PINs at once are three attempts")
clock = clock + 601
check(wait(function() return own.CheckPin(1, "0001") end) == "wrong" and wait(function() return own.CheckPin(1, "4711") end) == "ok",
    "after the lock one mistake and the right PIN")
local atm = Settings.get().atm
local function atPin(coords, pin) return wait(function() return callbacks["te_banking:atmPin"](1, coords, pin) end) end
players[1].items = {}
atm.cardRequired = true
check(atPin(AT, "4711").error == "no_card", "the PIN alone does not replace the card")
players[1].items.bank_card = 1
check(atPin(AT, "4711").ok, "card and PIN open the ATM")
check(atPin(vector3(0, 0, 0), "4711").error == "too_far" and atPin("x", "4711").error == "too_far", "an ATM out of reach stays closed")
atm.locations = { { x = 10, y = 10, z = 10 } }
check(atPin(AT, "4711").error == "too_far", "with a list of ATMs, a place without one is refused")
atm.locations = { { x = AT.x + 1, y = AT.y, z = AT.z } }
check(atPin(AT, "4711").ok, "and the listed one works")
atm.locations = {}

-- ---- garnishment ----

Settings.get().garnish.job = "police"
made = act(2, "invoiceCreate", { account = b.id, iban = a.iban, amount = 400, due = os.date("%Y-%m-%d", clock) })
check(act(2, "garnishExecute", { id = made.id, mode = "full" }).error == "not_open", "garnishment waits for the due date")
clock = clock + DAY
before = total()
for _ = 1, 3 do spawn(function() Actions.run(2, "garnishExecute", { id = made.id, mode = "free", wanted = -100 }, false) end) end
spawn(function() Actions.run(2, "garnishExecute", { id = made.id, mode = "full" }, false) end)
spawn(function() Actions.run(1, "invoicePay", { id = made.id }, false) end)
run()
check(total() == before, "garnishment and payment at once: nothing created or lost")
check(act(1, "garnishExecute", { id = made.id, mode = "full" }).error == "no_right", "garnishment only by the job")

-- ---- noise: one log line, not hundreds ----

logs, ticks = {}, ticks + 60000
for _ = 1, 50 do act(1, "withdraw", { account = b.id, amount = 10 }) end
count = 0
for _, line in ipairs(logs) do if line == "warn:AccessDenied" then count = count + 1 end end
check(count == 1, "repeated refused requests write one warning")

-- ---- random actions at once ----

-- a fixed order of events by default; another number as argument tries another one
local seed = tonumber(arg and arg[1]) or 20261222
math.randomseed(seed)
local ids = {}
local fees = 0
local move = Ledger.move
function Ledger.move(o)
    local ok, why = move(o)
    if ok and o.from.kind == "system" then fees = fees - o.amount end
    if ok and o.to.kind == "system" then fees = fees + o.amount end
    return ok, why
end
wait(function() join(3, "DDD44444", 3000, 3000, { name = "police", grade = 4, boss = true }) join(4, "EEE55555", 200, 9000) end)
set("sharedAccountsPerPlayer", 5)
for src = 1, 4 do wait(function() Actions.open(src, "branch", AT) end) end
for src = 1, 3 do ids[#ids + 1] = act(src, "sharedCreate", { label = "S" .. src }).id end
act(1, "sharedInvite", { account = ids[1], target = 4 })
act(3, "sharedInvite", { account = ids[3], target = 1 })

--- Mostly an account the player may use, otherwise any.
local function mine(src)
    if math.random() < 0.3 then return db.tables.te_banking_accounts[math.random(#db.tables.te_banking_accounts)] end
    local list = {}
    for _, m in ipairs(db.tables.te_banking_members) do
        if m.character_id == players[src].id then list[#list + 1] = account("id", m.account_id) end
    end
    list[#list + 1] = account("personal_of", players[src].id)
    if players[src].job.boss then list[#list + 1] = account("job", "police") end
    return list[math.random(#list)]
end
local function anyAccount() return db.tables.te_banking_accounts[math.random(#db.tables.te_banking_accounts)] end
local function anyId(name) local list = db.tables[name] return list[1] and list[math.random(#list)].id or 1 end
local function amount() return ({ 1, 7, 50, 333, 1000, 5000, 100000, -3, 2.5 })[math.random(9)] end
local MODES = { "full", "partial", "free" }
local random = {
    function(s) Actions.run(s, "deposit", { account = mine(s).id, amount = amount() }) end,
    function(s) Actions.run(s, "withdraw", { account = mine(s).id, amount = amount() }) end,
    function(s) Actions.run(s, "transfer", { account = mine(s).id, iban = anyAccount().iban, amount = amount() }) end,
    function(s) Actions.run(s, "invoiceCreate", { account = mine(s).id, iban = anyAccount().iban, amount = amount(),
        due = os.date("%Y-%m-%d", clock + math.random(0, 3) * DAY) }) end,
    function(s) Actions.run(s, "invoicePay", { id = anyId("te_banking_invoices") }) end,
    function(s) Actions.run(s, "invoiceDecline", { id = anyId("te_banking_invoices") }) end,
    function(s) Actions.run(s, "garnishExecute", { id = anyId("te_banking_invoices"), mode = MODES[math.random(3)],
        protected = math.random(0, 500), wanted = amount() }) end,
    function(s) Actions.run(s, "orderCreate", { account = mine(s).id, iban = anyAccount().iban, amount = amount(),
        label = "o", interval = 1 }) end,
    function(s) Actions.run(s, "orderToggle", { id = anyId("te_banking_orders"), active = math.random(2) == 1 }) end,
    function(s) Actions.run(s, "sharedCreate", { label = "R" .. math.random(99) }) end,
    function(s) Actions.run(s, "sharedDissolve", { account = mine(s).id }) end,
    function(s) Actions.run(s, "setPin", { pin = "1111", repeatPin = "1111" }) end,
    function(s) Actions.run(s, "buyCard", {}) end,
    function() Orders.tick() end,
    function() Invoices.tick() end,
    function(s) own.ProviderTransfer(s, anyAccount().iban, amount(), "app") end,
}
local start, worst = total() + fees, nil
chaos.on = true
local away = {}
for round = 1, 600 do
    broken.addMoney, broken.removeMoney = round % 5 == 0 and 0.2 or 0, round % 7 == 0 and 0.2 or 0
    broken.addItem = round % 3 == 0
    failInsert = round % 4 == 0 and { ["INSERT INTO te_banking_bookings"] = 0.3, ["INSERT INTO te_banking_members"] = 0.5,
        ["INSERT INTO te_banking_credit_queue"] = 0.2 } or {}
    clock = clock + math.random(0, DAY // 2)
    for _ = 1, 12 do
        local fn, src = random[math.random(#random)], math.random(4)
        spawn(function() fn(players[src] and src or 1) end)
    end
    -- a player leaves and comes back between the bookings of the others
    local src = math.random(2, 4)
    if players[src] then
        spawn(function()
            pause()
            local p = players[src]
            away[src], pockets[p.id] = p, p.cash
            leave(src)
        end)
    elseif away[src] then
        spawn(function()
            local p = away[src]
            pockets[p.id] = nil
            join(src, p.id, p.cash, 0, p.job)
            Actions.open(src, "branch", AT)
        end)
    end
    -- a refund or a queued credit that fails twice in a row is the one case nothing can repair here; it is logged as an error
    local lostBefore = #logs
    run()
    local lost = false
    for i = lostBefore + 1, #logs do if logs[i] == "error:RefundFailed" or logs[i] == "error:QueuedCreditLost" then lost = true end end
    local now = total() + fees
    if now ~= start and not lost then worst = worst or ("round " .. round .. ": " .. now - start) end
    start = now
end
check(worst == nil, "600 rounds of random actions: no money created or lost" .. (worst and (" - " .. worst .. ", seed " .. seed) or ""))
local negative = false
for _, x in ipairs(db.tables.te_banking_accounts) do if x.kind ~= "personal" and x.balance < 0 then negative = true end end
for _, p in pairs(players) do if p.cash < 0 or p.bank < 0 then negative = true end end
check(not negative, "no account and no pocket below zero")
check(#db.tables.te_banking_bookings > 200, "and the actions really booked: " .. #db.tables.te_banking_bookings .. " lines")

if failures > 0 then
    io.write(("%d checks failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
