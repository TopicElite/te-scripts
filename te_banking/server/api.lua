-- Exports for other resources. Most scripts reach the bank through te_bridge (areas banking, society, billing),
-- whose te_banking providers call the Provider*/Business*/…Invoice exports below. An export across resources
-- hands back only its first value, so results with a reason are tables.

local function cleanSrc(src) return math.tointeger(tonumber(src)) end

local function personalOfSource(src)
    src = cleanSrc(src)
    if not src then return nil end
    return Accounts.ensurePersonal(Bank.characterId(src), Bank.characterName(src))
end

--- Account of an IBAN, of a server id (personal) or of "job:<name>".
local function resolve(ref)
    if type(ref) == "number" then return personalOfSource(ref) end
    if type(ref) ~= "string" then return nil end
    local job = ref:match("^job:(.+)$")
    if job then return Accounts.ensureBusiness(job) end
    -- the character first: an account number is chosen by a player, a character id is not
    return Accounts.personalOf(ref) or Accounts.byIban(ref)
end

-- GetInvokingResource() names the caller only until the first wait (a database query); afterwards it is oxmysql. An export
-- that books reads it first.
local function ready(fn)
    return function(...)
        if not Bank.ready then return nil end
        return fn(...)
    end
end

local function accountInfo(account)
    if not account then return nil end
    return { iban = account.iban, kind = account.kind, label = account.label, balance = Accounts.balance(account),
        score = account.score, grade = BankLogic.grade(account.score, Settings.get().score.grades) }
end

exports("EnsureAccount", ready(function(src)
    local account = personalOfSource(src)
    return account and account.iban or nil
end))

exports("GetIban", ready(function(ref)
    local account = type(ref) == "number" and personalOfSource(ref) or Accounts.personalOf(ref)
    return account and account.iban or nil
end))

exports("GetJobIban", ready(function(job)
    local account = Accounts.ensureBusiness(job)
    return account and account.iban or nil
end))

exports("GetAccount", ready(function(ref) return accountInfo(resolve(ref)) end))

exports("GetBalance", ready(function(ref)
    local account = resolve(ref)
    if not account then return nil end
    if account.kind == "personal" then
        local src = Bank.sourceOf(account.personal_of)
        if src then Accounts.syncPersonal(src, account) end
    end
    return Accounts.balance(account)
end))

--- Money from outside (system) to an account, e.g. a payout of a job script.
exports("AddMoney", ready(function(ref, amount, reason, counterpart)
    local caller = GetInvokingResource()
    local account = resolve(ref)
    if not account then return false end
    return Ledger.move({ from = Ledger.SYSTEM, to = Ledger.account(account), amount = amount, kind = "external",
        reason = reason, counterpart = counterpart or caller }) == true
end))

--- Money from an account to outside; false when it does not cover the amount.
exports("RemoveMoney", ready(function(ref, amount, reason, counterpart)
    local caller = GetInvokingResource()
    local account = resolve(ref)
    if not account then return false end
    return Ledger.move({ from = Ledger.account(account), to = Ledger.SYSTEM, amount = amount, kind = "external",
        reason = reason, counterpart = counterpart or caller }) == true
end))

--- { ok = true } or { ok = false, error = amount|same|funds|offline|no_target|failed }
exports("Transfer", ready(function(fromRef, toRef, amount, reason)
    local from, to = resolve(fromRef), resolve(toRef)
    if not from or not to then return { ok = false, error = "no_target" } end
    if not BankLogic.amount(amount) then return { ok = false, error = "amount" } end
    local ok, why = Actions.transfer(nil, from, to, math.tointeger(tonumber(amount)), reason)
    return { ok = ok == true, error = not ok and why or nil }
end))

-- ---- business accounts (also the te_bridge area society) ----

exports("AddBusinessMoney", ready(function(job, amount, reason, counterpart)
    local caller = GetInvokingResource()
    local account = Accounts.ensureBusiness(job)
    if not account then return false end
    return Ledger.move({ from = Ledger.SYSTEM, to = Ledger.account(account), amount = amount, kind = "external",
        reason = reason, counterpart = counterpart or caller }) == true
end))

exports("RemoveBusinessMoney", ready(function(job, amount, reason, counterpart)
    local caller = GetInvokingResource()
    local account = Accounts.ensureBusiness(job)
    if not account then return false end
    return Ledger.move({ from = Ledger.account(account), to = Ledger.SYSTEM, amount = amount, kind = "external",
        reason = reason, counterpart = counterpart or caller }) == true
end))

exports("GetBusinessMoney", ready(function(job)
    local account = Accounts.ensureBusiness(job)
    return account and Accounts.balance(account) or nil
end))

-- ---- bookings, salary ----

exports("RecordBooking", ready(function(data) return Ledger.record(data, GetInvokingResource()) end))

exports("ReportSalary", ready(function(src, amount, job)
    local caller = GetInvokingResource()
    src = cleanSrc(src)
    local value = BankLogic.amount(amount)
    if not src or not value then return nil end
    local id = Ledger.record({ source = src, direction = "in", amount = value, kind = "salary",
        reason = TE.locale("salary_reason", job or "") }, caller)
    local s = Settings.get().score
    local account = Accounts.personalOf(Bank.characterId(src))
    if id and account and value >= (tonumber(s.salaryMin) or 0) then Score.add(account.id, s.salary) end
    return id
end))

-- ---- invoices (also the te_bridge area billing) ----

--- Due date of an invoice from another script: an epoch, else days from now, else none (0) unless the operator gives
--- such invoices a default term (invoices.missingDueDays).
local function dueOf(due, days)
    if type(due) == "string" and due:find("-", 2, true) then return due end
    due = math.tointeger(tonumber(due))
    if due and due > 0 then return due end
    days = math.tointeger(tonumber(days)) or math.tointeger(tonumber(Settings.get().invoices.missingDueDays)) or 0
    if days > 0 then return os.time() + days * 86400 end
    return 0
end

--- data = { from = IBAN | "job:<name>", job = name (instead of from), to = IBAN | server id | character id, target =
--- server id, amount, reason, days = 1..maxDays or due = "YYYY-MM-DD" or an epoch within that day (neither: no due date, or invoices.missingDueDays
--- days when that is above 0), locked = true, noCollect = true, character = issuing character id } → invoice id or nil.
exports("CreateInvoice", ready(function(data)
    if type(data) ~= "table" then return nil end
    local from = data.job and Accounts.ensureBusiness(data.job) or resolve(data.from)
    local to = resolve(data.target and cleanSrc(data.target) or data.to)
    local id = Invoices.create({ from = from, to = to, amount = data.amount, reason = data.reason,
        due = dueOf(data.due, data.days), noDue = true, locked = data.locked == true, noCollect = data.noCollect == true,
        character = data.character })
    return id
end))

exports("CollectInvoice", ready(function(id) return Invoices.collect(id) == true end))

-- ---- PIN, rights ----

exports("CheckPin", ready(function(src, pin)
    local account = personalOfSource(src)
    return account and Pin.check(cleanSrc(src), account, pin) or nil
end))

exports("SetPin", ready(function(src, pin)
    local account = personalOfSource(src)
    if not account or not BankLogic.validPin(pin, Config.pin.default) then return false end
    Pin.set(account, pin)
    return true
end))

exports("IsJusticeAllowed", ready(function(src) return Garnish.allowed(cleanSrc(src)) end))
exports("GetRecallGrade", ready(function(job) return BankLogic.mapped(Settings.get().invoices.recallGrade, job) end))

-- ---- acting for a player (phone or tablet banking) ----

exports("GetBankData", ready(function(src) return Actions.run(cleanSrc(src), "overview", {}, true) end))
exports("Act", ready(function(src, name, payload) return Actions.run(cleanSrc(src), name, payload, true) end))

exports("OpenBank", ready(function(src)
    src = cleanSrc(src)
    if not src or not Bank.characterId(src) then return false end
    Actions.open(src, "remote", nil)
    return true
end))
exports("IsBankOpen", function(src) return Sessions[cleanSrc(src)] ~= nil end)
--- Lets the client export OpenBank of this player open the window once from anywhere within `seconds` (default 30).
exports("AllowClientOpen", ready(function(src, seconds)
    src = cleanSrc(src)
    if not src then return false end
    Bank.releaseClientOpen(src, seconds)
    return true
end))

-- ---- providers for te_bridge ----

exports("ProviderAccounts", ready(function(src)
    local list = {}
    src = cleanSrc(src)
    for _, account in ipairs(Accounts.listFor(src)) do
        if Accounts.access(src, account).view then
            list[#list + 1] = { id = tostring(account.id), number = account.iban, type = account.kind,
                label = account.label, balance = account.balance }
        end
    end
    return list
end))

exports("ProviderAccountNumber", ready(function(src)
    local account = personalOfSource(src)
    return account and account.iban or nil
end))

exports("FindAccount", ready(function(iban)
    local account = Accounts.byIban(iban)
    return account and account.kind == "personal" and Bank.sourceOf(account.personal_of) or nil
end))

--- target = server id or IBAN; { ok, error } with te_bridge's reason codes.
exports("ProviderTransfer", ready(function(src, target, amount, reason)
    src = cleanSrc(src)
    local from = personalOfSource(src)
    local to = type(target) == "number" and personalOfSource(target) or Accounts.byIban(target)
    if not from then return { ok = false, error = "no_character" } end
    if not to then return { ok = false, error = "offline" } end
    if to.id == from.id then return { ok = false, error = "self" } end
    local value = BankLogic.amount(amount, Actions.maxAmount())
    if not value then return { ok = false, error = "amount" } end
    local ok, why = Actions.transfer(src, from, to, value, reason)
    if ok then return { ok = true } end
    return { ok = false, error = why == "funds" and "funds" or "failed" }
end))

exports("ProviderTransactions", ready(function(src, limit)
    local account = personalOfSource(src)
    if not account then return {} end
    local rows = Db.query("SELECT b.id, b.from_account, b.to_account, b.amount, b.reason, b.counterpart, b.created_at, " ..
        "fa.iban AS from_iban, ta.iban AS to_iban FROM te_banking_bookings b " ..
        "LEFT JOIN te_banking_accounts fa ON fa.id = b.from_account LEFT JOIN te_banking_accounts ta ON ta.id = b.to_account " ..
        "WHERE b.from_account = ? OR b.to_account = ? ORDER BY b.id DESC LIMIT ?",
        { account.id, account.id, math.max(1, math.min(200, math.tointeger(tonumber(limit)) or 50)) })
    local out = {}
    for _, r in ipairs(rows) do
        local incoming = r.to_account == account.id
        local other, iban = r.to_account, r.to_iban
        if incoming then other, iban = r.from_account, r.from_iban end
        -- one line serves both sides: the stored counterpart fits only where the other side is no account of the bank
        if not other then iban = r.counterpart end
        out[#out + 1] = { id = r.id, direction = incoming and "in" or "out", amount = r.amount,
            reason = r.reason, counterpart = iban, time = r.created_at }
    end
    return out
end))

exports("ProviderInvoice", ready(function(data)
    if type(data) ~= "table" then return false end
    local from = data.society and Accounts.ensureBusiness(data.society) or personalOfSource(data.sender)
    local to = personalOfSource(data.target)
    -- a player behind it (a phone or tablet app) needs the same right as in the bank window; a script that bills for a
    -- job by itself names no sender
    local sender = cleanSrc(data.sender)
    if sender and from and not Accounts.access(sender, from).invoice then
        Log.suspicious("AccessDenied", sender, { account = from.id, right = "invoice" })
        return false
    end
    return Invoices.create({ from = from, to = to, amount = data.amount, reason = data.label,
        due = dueOf(data.due, data.days), noDue = true,
        character = sender and Bank.characterId(sender) or nil }) or false
end))

exports("ProviderInvoices", ready(function(src)
    local result = Actions.run(cleanSrc(src), "invoices", {}, true)
    local out = {}
    for _, inv in ipairs(result.ok and result.invoices or {}) do
        if inv.incoming then
            out[#out + 1] = { id = inv.id, label = inv.reason or "", amount = inv.open_amount, society = inv.issuer_job,
                status = inv.status == "open" and "pending" or inv.status, created = inv.created_at }
        end
    end
    return out
end))

exports("ProviderPayInvoice", ready(function(src, id)
    local result = Actions.run(cleanSrc(src), "invoicePay", { id = id }, true)
    return result.ok == true
end))
