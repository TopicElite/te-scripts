-- Invoices: issued from an account the player may invoice from, paid from the account they were sent to. The
-- status goes open → paying → paid exactly once: the UPDATE that claims an invoice only matches while it is open,
-- so two payments (or a payment and a garnishment) never both book. Overdue invoices of some jobs are collected
-- automatically, every overdue invoice costs the debtor credit score once a day. An invoice without a due date
-- (due_at = 0, only from other scripts) is never overdue: never collected, penalised or garnished.

Invoices = {}

local action, fail, okWith = Actions.action, Actions.fail, Actions.okWith
local DAY = 86400

local COLUMNS = "i.id, i.issuer_account, i.recipient_account, i.issuer_character, i.issuer_job, i.amount, i.open_amount, " ..
    "i.reason, i.due_at, i.status, i.locked, i.no_collect, i.created_at, i.settled_at, ia.iban AS issuer_iban, " ..
    "ia.label AS issuer_label, ra.iban AS recipient_iban, ra.label AS recipient_label"
local FROM = "FROM te_banking_invoices i JOIN te_banking_accounts ia ON ia.id = i.issuer_account " ..
    "JOIN te_banking_accounts ra ON ra.id = i.recipient_account"

function Invoices.get(id)
    id = math.tointeger(tonumber(id))
    return id and Db.single(("SELECT %s %s WHERE i.id = ?"):format(COLUMNS, FROM), { id }) or nil
end

local function settings() return Settings.get().invoices end

--- Whether an open, overdue invoice of the issuing job is collected automatically right now.
function Invoices.collects(invoice, now)
    local s = settings()
    if invoice.no_collect == 1 or invoice.no_collect == true then return false end
    if (tonumber(invoice.due_at) or 0) <= 0 then return false end
    if not invoice.issuer_job or not BankLogic.listed(s.autoCollectJobs, invoice.issuer_job) then return false end
    return invoice.created_at >= (now or os.time()) - (tonumber(s.legacyDays) or 14) * DAY
end

local function notifyIssuer(invoice, key, kind, ...)
    if invoice.issuer_job then
        for _, src in ipairs(TE.getPlayers()) do
            for _, job in ipairs(Bank.jobs(src)) do
                if job.name == invoice.issuer_job then Bank.notify(src, key, kind, ...) break end
            end
        end
    else
        Bank.notify(Bank.sourceOf(invoice.issuer_character), key, kind, ...)
    end
end

local function notifyRecipient(account, key, kind, ...)
    for _, src in ipairs(Actions.holders(account)) do Bank.notify(src, key, kind, ...) end
end

--- Creates an invoice. data = { from = account row, to = account row, amount, reason, due = "YYYY-MM-DD", an epoch
--- (the end of that day counts) or 0 (no due date, only with noDue = true), locked?, noCollect?, character? (issuing character) } → id or nil, why.
function Invoices.create(data)
    local s = settings()
    local amount = BankLogic.amount(data.amount, Actions.maxAmount())
    if not amount then return nil, "amount" end
    if not data.from or not data.to then return nil, "no_target" end
    if data.from.id == data.to.id then return nil, "same" end
    local now = os.time()
    local due = 0
    if not (data.noDue and data.due == 0) then
        due = BankLogic.dueAt(data.due, now, s.maxDays)
        if not due then return nil, "due" end
    end
    local job = data.from.kind == "business" and data.from.job or nil
    local locked = data.locked == true or (job ~= nil and BankLogic.listed(s.lockedJobs, job))
    local id = Db.insert("INSERT INTO te_banking_invoices (issuer_account, recipient_account, issuer_character, issuer_job, " ..
        "amount, open_amount, reason, due_at, status, locked, no_collect, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, " ..
        "'open', ?, ?, ?)", { data.from.id, data.to.id, data.character, job, amount, amount,
            BankLogic.text(data.reason, 128), due, locked and 1 or 0, data.noCollect and 1 or 0, now })
    if not id then return nil, "failed" end
    local collects = due > 0 and not data.noCollect and job ~= nil and BankLogic.listed(s.autoCollectJobs, job)
    if collects then
        notifyRecipient(data.to, "notify_invoice_auto", "info", amount, data.from.label)
    else
        notifyRecipient(data.to, "notify_invoice", "info", amount, data.from.label)
    end
    Log.event("InvoiceCreated", "info", data.character, { id = id, from = data.from.iban, to = data.to.iban,
        amount = amount, locked = locked })
    return id
end

--- Pays the open rest of an invoice from its recipient account. kind = invoice | collect | garnish (amount then
--- capped by the caller). Returns true or false, why.
function Invoices.settle(invoice, amount, kind, actor)
    amount = BankLogic.amount(amount or invoice.open_amount)
    if not amount or amount > invoice.open_amount then return false, "amount" end
    local full = amount == invoice.open_amount
    if Db.update("UPDATE te_banking_invoices SET status = 'paying' WHERE id = ? AND status = 'open' AND open_amount = ?",
        { invoice.id, invoice.open_amount }) ~= 1 then
        return false, "not_open"
    end
    local from, to = Accounts.byId(invoice.recipient_account), Accounts.byId(invoice.issuer_account)
    if not from or not to then
        Db.update("UPDATE te_banking_invoices SET status = 'open' WHERE id = ?", { invoice.id })
        return false, "no_account"
    end
    local ok, why = Ledger.move({ from = Ledger.account(from), to = Ledger.account(to), amount = amount, kind = kind,
        reason = TE.locale("invoice_reason", invoice.id, invoice.reason or ""), counterpart = to.iban, actor = actor })
    if not ok then
        Db.update("UPDATE te_banking_invoices SET status = 'open' WHERE id = ?", { invoice.id })
        return false, why
    end
    Db.update("UPDATE te_banking_invoices SET status = ?, open_amount = open_amount - ?, settled_at = ? WHERE id = ?",
        { full and "paid" or "open", amount, full and os.time() or nil, invoice.id })
    if full then Score.add(from.id, Settings.get().score.invoicePaid) end
    return true, full
end

-- ---- actions ----

local STATUS = { open = true, paid = true, declined = true, recalled = true }

--- Whether one of the jobs may recall open invoices of the issuing job.
local function mayRecall(jobs, issuerJob)
    local min = BankLogic.mapped(settings().recallGrade, issuerJob)
    for _, job in ipairs(jobs) do
        if job.name == issuerJob and (job.boss or (min and job.grade >= min)) then return true end
    end
    return false
end

action("invoices", { remote = true, fn = function(src, p)
    local jobs = Bank.jobs(src)
    local rights, conditions, params = {}, {}, {}
    local function either(condition, ...)
        conditions[#conditions + 1] = condition
        for _, value in ipairs({ ... }) do params[#params + 1] = value end
    end
    for _, account in ipairs(Accounts.listFor(src)) do
        local r = Accounts.access(src, account)
        if r.view then
            rights[account.id] = r
            either("i.recipient_account = ? OR i.issuer_account = ?", account.id, account.id)
        elseif mayRecall(jobs, account.job) then
            either("i.issuer_account = ?", account.id)
        else
            either("(i.issuer_account = ? AND i.issuer_character = ?)", account.id, Bank.characterId(src))
        end
    end
    if #conditions == 0 then return okWith({ invoices = {} }) end
    params[#params + 1] = os.time() - (tonumber(settings().historyDays) or 30) * DAY
    local rows = Db.query(("SELECT %s %s WHERE (%s) AND (i.status = 'open' OR i.created_at >= ?) " ..
        "ORDER BY i.id DESC LIMIT 200"):format(COLUMNS, FROM, table.concat(conditions, " OR ")), params)
    local now = os.time()
    for _, inv in ipairs(rows) do
        local incoming = rights[inv.recipient_account] ~= nil
        inv.incoming = incoming
        inv.due_date = inv.due_at > 0 and BankLogic.dateText(inv.due_at) or nil
        inv.overdue = inv.status == "open" and inv.due_at > 0 and inv.due_at < now
        local r = rights[inv.recipient_account] or {}
        inv.canPay = incoming and inv.status == "open" and r.payInvoices == true
        inv.canDecline = inv.canPay and not (inv.locked == 1 or inv.locked == true)
        inv.canRecall = false
        if inv.status == "open" and not incoming then
            if inv.issuer_job then
                inv.canRecall = mayRecall(jobs, inv.issuer_job)
            else
                inv.canRecall = inv.issuer_character == Bank.characterId(src)
            end
        end
        inv.autoCollect = inv.status == "open" and Invoices.collects(inv, now)
    end
    if STATUS[p.status] then
        local filtered = {}
        for _, inv in ipairs(rows) do
            if inv.status == p.status or (p.status == "open" and inv.overdue) then filtered[#filtered + 1] = inv end
        end
        rows = filtered
    end
    return okWith({ invoices = rows })
end })

action("invoiceCreate", { money = true, remote = true, fn = function(src, p)
    local from, why = Actions.accountFor(src, p.account, "invoice")
    if not from then return fail(why) end
    local to = Accounts.byIban(p.iban)
    if not to then return fail("no_target") end
    local id, err = Invoices.create({ from = from, to = to, amount = p.amount, reason = p.reason, due = p.due,
        character = Bank.characterId(src) })
    if not id then return fail(err) end
    local collects = from.kind == "business" and BankLogic.listed(settings().autoCollectJobs, from.job)
    return okWith({ id = id, autoCollect = collects })
end })

action("invoicePay", { money = true, remote = true, fn = function(src, p)
    local invoice = Invoices.get(p.id)
    if not invoice or invoice.status ~= "open" then return fail("not_open") end
    local account, why = Actions.accountFor(src, invoice.recipient_account, "payInvoices")
    if not account then return fail(why) end
    local ok, err = Invoices.settle(invoice, invoice.open_amount, "invoice", Bank.characterId(src))
    if not ok then return fail(err) end
    notifyIssuer(invoice, "notify_invoice_paid", "success", tostring(invoice.id), invoice.open_amount)
    Log.event("InvoicePaid", "info", src, { id = invoice.id, amount = invoice.open_amount })
    return okWith()
end })

action("invoiceDecline", { remote = true, fn = function(src, p)
    local invoice = Invoices.get(p.id)
    if not invoice or invoice.status ~= "open" then return fail("not_open") end
    if invoice.locked == 1 or invoice.locked == true then return fail("locked_invoice") end
    local account, why = Actions.accountFor(src, invoice.recipient_account, "payInvoices")
    if not account then return fail(why) end
    if Db.update("UPDATE te_banking_invoices SET status = 'declined', settled_at = ? WHERE id = ? AND status = 'open'",
        { os.time(), invoice.id }) ~= 1 then
        return fail("not_open")
    end
    notifyIssuer(invoice, "notify_invoice_declined", "error", tostring(invoice.id))
    Log.event("InvoiceDeclined", "info", src, { id = invoice.id })
    return okWith()
end })

action("invoiceRecall", { remote = true, fn = function(src, p)
    local invoice = Invoices.get(p.id)
    if not invoice or invoice.status ~= "open" then return fail("not_open") end
    local allowed
    if invoice.issuer_job then
        allowed = mayRecall(Bank.jobs(src), invoice.issuer_job)
    else
        allowed = invoice.issuer_character == Bank.characterId(src)
    end
    if not allowed then
        Log.suspicious("AccessDenied", src, { invoice = invoice.id, right = "recall" })
        return fail("no_right")
    end
    if Db.update("UPDATE te_banking_invoices SET status = 'recalled', settled_at = ? WHERE id = ? AND status = 'open'",
        { os.time(), invoice.id }) ~= 1 then
        return fail("not_open")
    end
    local recipient = Accounts.byId(invoice.recipient_account)
    if recipient then notifyRecipient(recipient, "notify_invoice_recalled", "info", tostring(invoice.id)) end
    Log.event("InvoiceRecalled", "info", src, { id = invoice.id })
    return okWith()
end })

-- ---- automatic collection and overdue penalty ----

--- Collects one invoice if it is open and covered; true when it was paid.
function Invoices.collect(id)
    local invoice = Invoices.get(id)
    if not invoice or invoice.status ~= "open" then return false, "not_open" end
    local ok, why = Invoices.settle(invoice, invoice.open_amount, "invoice", "system")
    if not ok then return false, why end
    local recipient = Accounts.byId(invoice.recipient_account)
    if recipient then notifyRecipient(recipient, "notify_invoice_collected", "info", tostring(invoice.id), invoice.open_amount) end
    notifyIssuer(invoice, "notify_invoice_paid", "success", tostring(invoice.id), invoice.open_amount)
    Log.event("InvoiceCollected", "info", nil, { id = invoice.id, amount = invoice.open_amount })
    return true
end

function Invoices.tick()
    if not Bank.ready then return end
    local now = os.time()
    local s = settings()
    local jobs = {}
    for _, job in ipairs(s.autoCollectJobs or {}) do jobs[#jobs + 1] = BankLogic.jobKey(job) end
    if #jobs > 0 then
        -- the minimum term counts from the creation: an invoice due the same evening still leaves the debtor time
        local params = { now, now - (tonumber(s.legacyDays) or 14) * DAY, now - (tonumber(s.autoCollectMinDays) or 0) * DAY }
        for _, j in ipairs(jobs) do params[#params + 1] = j end
        for _, inv in ipairs(Db.query(("SELECT id FROM te_banking_invoices WHERE status = 'open' AND no_collect = 0 AND " ..
            "due_at > 0 AND due_at < ? AND created_at >= ? AND created_at <= ? AND issuer_job IN (%s) ORDER BY due_at LIMIT 100")
            :format(("?,"):rep(#jobs):sub(1, -2)), params)) do
            Invoices.collect(inv.id)
        end
    end
    local today = BankLogic.day(now)
    local penalty = tonumber(Settings.get().score.overduePerDay) or 0
    for _, inv in ipairs(Db.query("SELECT id, recipient_account FROM te_banking_invoices WHERE status = 'open' AND " ..
        "due_at > 0 AND due_at < ? AND (penalty_day IS NULL OR penalty_day < ?) LIMIT 500", { BankLogic.dayStart(now), today })) do
        if Db.update("UPDATE te_banking_invoices SET penalty_day = ? WHERE id = ? AND (penalty_day IS NULL OR penalty_day < ?)",
            { today, inv.id, today }) == 1 then
            Score.add(inv.recipient_account, penalty)
        end
    end
end

CreateThread(function()
    while true do
        Wait(math.max(1, tonumber(settings().autoCollectMinutes) or 30) * 60000)
        Invoices.tick()
    end
end)

-- An invoice still "paying" after a restart stopped between claim and result; its money may already have moved, so
-- it is left for the operator instead of being reopened (reopening could charge twice).
AddEventHandler("te_banking:ready", function()
    local stuck = Db.query("SELECT id FROM te_banking_invoices WHERE status = 'paying'", {})
    if stuck and #stuck > 0 then
        local ids = {}
        for i, row in ipairs(stuck) do ids[i] = tostring(row.id) end
        Log.warn("invoices left in status 'paying' (check the statement, then set status): %s", table.concat(ids, ", "))
    end
end)
