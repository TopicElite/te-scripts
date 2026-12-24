-- Standing orders. A due order is claimed by moving its next run first (UPDATE matching the old time), so it runs
-- once per due date even when two checks overlap. Not enough money skips the run and tells the owner; after
-- standingOrders.maxFailures missed runs in a row the order pauses.

Orders = {}

local action, fail, okWith = Actions.action, Actions.fail, Actions.okWith
local DAY = 86400

local function owned(src, id)
    local order = Db.single("SELECT id, from_account, to_account, amount, label, interval_days, next_at, active " ..
        "FROM te_banking_orders WHERE id = ?", { math.tointeger(tonumber(id)) })
    if not order then return nil, "no_order" end
    local account, why = Actions.accountFor(src, order.from_account, "withdraw")
    if not account then return nil, why end
    return order
end

action("orders", { remote = true, fn = function(src)
    local ids = {}
    for _, account in ipairs(Accounts.listFor(src)) do
        if Accounts.access(src, account).withdraw then ids[#ids + 1] = account.id end
    end
    if #ids == 0 then return okWith({ orders = {} }) end
    local rows = Db.query(("SELECT o.id, o.from_account, o.amount, o.label, o.interval_days, o.next_at, o.active, " ..
        "o.failures, fa.iban AS from_iban, ta.iban AS to_iban, ta.label AS to_label FROM te_banking_orders o " ..
        "JOIN te_banking_accounts fa ON fa.id = o.from_account LEFT JOIN te_banking_accounts ta ON ta.id = o.to_account " ..
        "WHERE o.from_account IN (%s) ORDER BY o.next_at"):format(("?,"):rep(#ids):sub(1, -2)), ids)
    return okWith({ orders = rows })
end })

action("orderCreate", { money = true, remote = true, fn = function(src, p)
    local from, why = Actions.accountFor(src, p.account, "withdraw")
    if not from then return fail(why) end
    local to = Accounts.byIban(p.iban)
    if not to then return fail("no_target") end
    if to.id == from.id then return fail("same") end
    local amount = BankLogic.amount(p.amount, Actions.maxAmount())
    if not amount then return fail("amount") end
    local interval = BankLogic.interval(p.interval)
    if not interval then return fail("interval") end
    local label = BankLogic.text(p.label, 64)
    if not label then return fail("label") end
    local now = os.time()
    local id = Db.insert("INSERT INTO te_banking_orders (from_account, to_account, amount, label, interval_days, next_at, " ..
        "active, failures, created_by, created_at) VALUES (?, ?, ?, ?, ?, ?, 1, 0, ?, ?)",
        { from.id, to.id, amount, label, interval, now + interval * DAY, Bank.characterId(src), now })
    Log.event("OrderCreated", "info", src, { id = id, from = from.iban, to = to.iban, amount = amount, interval = interval })
    return okWith({ id = id })
end })

action("orderToggle", { remote = true, fn = function(src, p)
    local order, why = owned(src, p.id)
    if not order then return fail(why) end
    local active = p.active == true
    local nextAt = order.next_at
    if active and nextAt <= os.time() then nextAt = BankLogic.nextRun(nextAt, order.interval_days, os.time()) end
    Db.update("UPDATE te_banking_orders SET active = ?, failures = 0, next_at = ? WHERE id = ?",
        { active and 1 or 0, nextAt, order.id })
    Log.event(active and "OrderActivated" or "OrderDeactivated", "info", src, { id = order.id })
    return okWith()
end })

action("orderDelete", { remote = true, fn = function(src, p)
    local order, why = owned(src, p.id)
    if not order then return fail(why) end
    Db.update("DELETE FROM te_banking_orders WHERE id = ?", { order.id })
    Log.event("OrderDeleted", "info", src, { id = order.id })
    return okWith()
end })

local function runOrder(order, now)
    local nextAt = BankLogic.nextRun(order.next_at, order.interval_days, now)
    if Db.update("UPDATE te_banking_orders SET next_at = ? WHERE id = ? AND next_at = ? AND active = 1",
        { nextAt, order.id, order.next_at }) ~= 1 then
        return
    end
    local from, to = Accounts.byId(order.from_account), Accounts.byId(order.to_account)
    if not from or not to then
        Db.update("UPDATE te_banking_orders SET active = 0 WHERE id = ?", { order.id })
        return
    end
    local ok = Actions.transfer(nil, from, to, order.amount, order.label, "order")
    if ok then
        Db.update("UPDATE te_banking_orders SET failures = 0 WHERE id = ?", { order.id })
        Score.add(from.id, Settings.get().score.standingOrder)
        return
    end
    local failures = (tonumber(order.failures) or 0) + 1
    local pause = failures >= (tonumber(Settings.get().standingOrders.maxFailures) or 3)
    Db.update("UPDATE te_banking_orders SET failures = ? WHERE id = ?", { failures, order.id })
    -- never set active again here: the owner may have paused it while the transfer ran
    if pause then Db.update("UPDATE te_banking_orders SET active = 0 WHERE id = ?", { order.id }) end
    for _, holder in ipairs(Actions.holders(from)) do
        Bank.notify(holder, pause and "notify_order_paused" or "notify_order_failed", "error", order.label)
    end
end

function Orders.tick()
    if not Bank.ready then return end
    local now = os.time()
    for _, order in ipairs(Db.query("SELECT id, from_account, to_account, amount, label, interval_days, next_at, failures " ..
        "FROM te_banking_orders WHERE active = 1 AND next_at <= ? ORDER BY next_at LIMIT 100", { now })) do
        runOrder(order, now)
    end
end

CreateThread(function()
    while true do
        Wait(math.max(1, tonumber(Settings.get().standingOrders.checkMinutes) or 10) * 60000)
        Orders.tick()
    end
end)
