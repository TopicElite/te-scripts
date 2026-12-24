-- Garnishment of overdue invoices by the justice job (settings.garnish: on/off, job, lowest grade). The debtor's
-- balance is read live. An offline debtor is garnished at once from the last known balance (te_bridge takes the
-- money only when it is there); a framework te_bridge cannot debit offline queues it for the next login, one after
-- the other, so two queued garnishments never read the same balance.

Garnish = {}

local action, fail, okWith = Actions.action, Actions.fail, Actions.okWith

function Garnish.allowed(src)
    local s = Settings.get().garnish
    if not s.enabled then return false end
    for _, job in ipairs(Bank.jobs(src)) do
        if job.name == BankLogic.jobKey(s.job) and (job.boss or job.grade >= (tonumber(s.grade) or 0)) then return true end
    end
    return false
end

--- Balance of the debtor's account right now; for an offline owner the last known balance of the framework.
local function liveBalance(account)
    if account.kind == "personal" then
        local src = Bank.sourceOf(account.personal_of)
        if not src then return tonumber(account.balance) or 0 end
        Accounts.syncPersonal(src, account)
        return account.balance, src
    end
    return Accounts.balance(account)
end

action("garnishList", { fn = function(src)
    if not Garnish.allowed(src) then return fail("no_right") end
    local rows = Db.query("SELECT i.id, i.open_amount, i.amount, i.reason, i.due_at, ia.label AS creditor, " ..
        "ra.id AS account_id, ra.label AS debtor, ra.iban AS debtor_iban, ra.kind AS debtor_kind, ra.personal_of, " ..
        "ra.balance, (SELECT 1 FROM te_banking_garnish_queue q WHERE q.invoice_id = i.id) AS queued " ..
        "FROM te_banking_invoices i JOIN te_banking_accounts ia ON ia.id = i.issuer_account " ..
        "JOIN te_banking_accounts ra ON ra.id = i.recipient_account WHERE i.status = 'open' AND i.due_at > 0 AND i.due_at < ? " ..
        "ORDER BY i.due_at LIMIT 200", { os.time() })
    for _, r in ipairs(rows) do
        r.online = r.debtor_kind ~= "personal" or Bank.sourceOf(r.personal_of) ~= nil
        r.personal_of = nil
        r.due_date = BankLogic.dateText(r.due_at)
        r.queued = r.queued ~= nil
    end
    return okWith({ invoices = rows, protected = Settings.get().garnish.protected })
end })

action("garnishBalance", { fn = function(src, p)
    if not Garnish.allowed(src) then return fail("no_right") end
    local invoice = Invoices.get(p.id)
    if not invoice then return fail("not_open") end
    local account = Accounts.byId(invoice.recipient_account)
    if not account then return fail("no_account") end
    local balance = liveBalance(account)
    return okWith({ balance = balance, online = account.kind ~= "personal" or Bank.sourceOf(account.personal_of) ~= nil })
end })

--- Runs one garnishment. Returns true, amount, complete or false, why.
local function execute(invoice, mode, protected, wanted, officer, officerName)
    local account = Accounts.byId(invoice.recipient_account)
    if not account then return false, "no_account" end
    local balance = liveBalance(account)
    local amount = BankLogic.garnishAmount(mode, invoice.open_amount, balance, protected, wanted)
    if amount <= 0 then return false, "funds" end
    local ok, result = Invoices.settle(invoice, amount, "garnish", officer)
    if not ok then return false, result end
    local complete = result == true
    for _, holder in ipairs(Actions.holders(account)) do
        Bank.notify(holder, "notify_garnished", "error", amount, tostring(invoice.id))
    end
    Log.event("Garnishment", "info", officer, { officer = officerName, invoice = invoice.id, debtor = account.iban,
        creditor = invoice.issuer_iban, amount = amount, mode = mode, protected = protected, complete = complete })
    return true, amount, complete
end

action("garnishExecute", { money = true, fn = function(src, p)
    if not Garnish.allowed(src) then return fail("no_right") end
    local mode = BankLogic.GARNISH_MODES[p.mode] and p.mode or nil
    if not mode then return fail("mode") end
    local invoice = Invoices.get(p.id)
    if not invoice or invoice.status ~= "open" or invoice.due_at <= 0 or invoice.due_at >= os.time() then
        return fail("not_open")
    end
    local protected = math.max(0, math.tointeger(tonumber(p.protected)) or tonumber(Settings.get().garnish.protected) or 0)
    local wanted = math.max(0, math.tointeger(tonumber(p.wanted)) or 0)
    local officer, officerName = Bank.characterId(src), Bank.characterName(src)
    local account = Accounts.byId(invoice.recipient_account)
    local ok, amount, complete = execute(invoice, mode, protected, wanted, officer, officerName)
    if not ok and amount == "offline" and account and account.kind == "personal"
        and not Bank.sourceOf(account.personal_of) then
        ok = pcall(Db.insert, "INSERT INTO te_banking_garnish_queue (invoice_id, debtor, mode, protected, wanted, " ..
            "officer, officer_name, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)", { invoice.id, account.personal_of, mode,
                protected, wanted, officer, officerName, os.time() })
        if not ok then return fail("queued") end
        Log.event("GarnishmentQueued", "info", src, { invoice = invoice.id, mode = mode })
        return okWith({ queued = true })
    end
    if not ok then return fail(amount) end
    return okWith({ amount = amount, complete = complete })
end })

--- Queued garnishments of a debtor who just logged in, oldest first.
function Garnish.applyQueue(src, characterId)
    for _, q in ipairs(Db.query("SELECT invoice_id, mode, protected, wanted, officer, officer_name FROM " ..
        "te_banking_garnish_queue WHERE debtor = ? ORDER BY created_at", { characterId })) do
        if Db.update("DELETE FROM te_banking_garnish_queue WHERE invoice_id = ?", { q.invoice_id }) == 1 then
            local invoice = Invoices.get(q.invoice_id)
            if invoice and invoice.status == "open" then
                local ok, amount = execute(invoice, q.mode, q.protected, q.wanted, q.officer, q.officer_name)
                local officer = Bank.sourceOf(q.officer)
                if officer then
                    Bank.notify(officer, ok and "notify_garnish_done" or "notify_garnish_failed", ok and "success" or "error",
                        tostring(invoice.id), ok and amount or 0)
                end
            end
        end
    end
    Accounts.syncPersonal(src)
end
