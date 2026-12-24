-- What a player does in the bank window. Every action runs here with its own checks: an open session near a branch
-- or ATM (or a remote session of a phone/tablet script, which allows fewer actions), the rights on the account,
-- whole amounts within the limit, and a cooldown for money actions.

Actions = {}
Sessions = {}

local bridge = exports.te_bridge
local SESSION_REACH = 10.0
local registry = {}

--- name → { fn(src, payload, session), money = cooldown applies, remote = allowed from a phone/tablet }
local function action(name, def) registry[name] = def end

local function fail(code) return { ok = false, error = code } end
local function okWith(t)
    t = t or {}
    t.ok = true
    return t
end

local function maxAmount() return tonumber(Config.maxAmount) or 10000000 end

-- ---- sessions ----

function Actions.open(src, via, origin)
    Sessions[src] = { via = via, origin = origin, at = os.time() }
    TriggerClientEvent("te_banking:client:opened", src)
end

function Actions.close(src) Sessions[src] = nil end

--- The session of a player, nil when none is open or the player walked away from where it was opened.
local function session(src)
    local s = Sessions[src]
    if not s then return nil end
    if s.origin then
        local coords = Bank.coords(src)
        if not coords or Bank.distance(coords, s.origin) > SESSION_REACH then
            Sessions[src] = nil
            TriggerClientEvent("te_banking:client:forceClose", src)
            return nil
        end
    end
    return s
end

AddEventHandler("playerDropped", function() Sessions[source] = nil end)

local CHANGED_AFTER_MS = 300

--- Money moved on these accounts: every open window that shows one of them reads its balances again. Several bookings
--- in a row tell a window once.
function Actions.changed(...)
    for _, id in pairs({ ... }) do
        for src, s in pairs(Sessions) do
            if s.shown and s.shown[id] and not s.telling then
                s.telling = true
                SetTimeout(CHANGED_AFTER_MS, function()
                    s.telling = nil
                    if Sessions[src] == s then TriggerClientEvent("te_banking:client:changed", src) end
                end)
            end
        end
    end
end

--- Runs one action for a player; the result is a table { ok, error?, ... } for the bank window.
function Actions.run(src, name, payload, remote)
    local def = registry[name]
    if not src or not def or not Bank.ready then return fail("unknown") end
    payload = type(payload) == "table" and payload or {}
    local s
    if remote then
        if not def.remote then return fail("not_remote") end
        s = { via = "remote" }
    else
        s = session(src)
        if not s then return fail("no_session") end
    end
    if def.money and not Bank.cooldown(src) then return fail("cooldown") end
    local ok, result = pcall(def.fn, src, payload, s)
    if not ok then
        Log.error("action %s failed: %s", name, tostring(result))
        return fail("failed")
    end
    return result
end

-- ---- helpers ----

local function accountFor(src, id, right)
    local account = Accounts.byId(math.tointeger(tonumber(id)))
    if not account then return nil, "no_account" end
    local rights = Accounts.access(src, account)
    if not rights[right] then
        Log.suspicious("AccessDenied", src, { account = account.id, right = right })
        return nil, "no_right"
    end
    return account, nil, rights
end

local function personal(src)
    return Accounts.ensurePersonal(Bank.characterId(src), Bank.characterName(src))
end

--- Online players that should hear about money arriving on an account.
function Actions.holders(account)
    if account.kind == "personal" then
        local src = Bank.sourceOf(account.personal_of)
        return src and { src } or {}
    end
    if account.kind == "shared" then
        local list = {}
        for _, m in ipairs(Db.query("SELECT character_id FROM te_banking_members WHERE account_id = ?", { account.id })) do
            local src = Bank.sourceOf(m.character_id)
            if src then list[#list + 1] = src end
        end
        return list
    end
    return {}
end

--- Sells a service: charges its fee from the personal account, then runs give(fee); a service that fails or returns
--- false is refunded. Returns true, fee or false + why (locked, funds …, or what give returned as second value).
local function sell(src, key, give)
    local fee = Settings.fee(key)
    if not fee then return false, "locked" end
    local account = personal(src)
    if not account then return false, "no_account" end
    if fee > 0 then
        local ok, why = Ledger.move({ from = Ledger.account(account), to = Ledger.SYSTEM, amount = fee, kind = "fee",
            reason = TE.locale("fee_" .. key), actor = Bank.characterId(src) })
        if not ok then return false, why end
    end
    local ran, given, why = pcall(give, fee)
    if ran and given then return true, fee end
    if not ran then Log.error("service %s failed: %s", key, tostring(given)) end
    if fee > 0 and not Ledger.move({ from = Ledger.SYSTEM, to = Ledger.account(account), amount = fee, kind = "fee",
        reason = TE.locale("refund") }) then
        Log.event("RefundFailed", "error", src, { amount = fee, kind = "fee", to = account.id })
    end
    return false, ran and why or "failed"
end

-- ---- overview ----

action("overview", { remote = true, fn = function(src, _, s)
    local list, shown = {}, {}
    for _, account in ipairs(Accounts.listFor(src)) do
        list[#list + 1] = Accounts.view(src, account)
        shown[account.id] = true
    end
    s.shown = shown
    local money = Bank.money(src) or {}
    local set = Settings.get()
    local characterId = Bank.characterId(src)
    local openInvoices = 0
    local ids = {}
    for _, a in ipairs(list) do if a.rights.payInvoices then ids[#ids + 1] = a.id end end
    if #ids > 0 then
        openInvoices = tonumber(Db.scalar(("SELECT COUNT(*) FROM te_banking_invoices WHERE status = 'open' AND " ..
            "recipient_account IN (%s)"):format(("?,"):rep(#ids):sub(1, -2)), ids)) or 0
    end
    return okWith({
        bankName = set.bankName,
        name = Bank.characterName(src),
        cash = tonumber(money.cash) or 0,
        accounts = list,
        openInvoices = openInvoices,
        garnish = Garnish.allowed(src),
        fees = { sharedAccount = Settings.fee("sharedAccount"), ibanChange = Settings.fee("ibanChange"),
            pinChange = Settings.fee("pinChange"), card = Settings.fee("card") },
        ibanMin = Config.iban.customMin, ibanMax = Config.iban.customMax,
        sharedLimit = set.sharedAccountsPerPlayer,
        maxAmount = maxAmount(),
        maxDueDays = set.invoices.maxDays,
        character = characterId,
    })
end })

-- ---- statement ----

local KIND_FILTER = { transfer = { "transfer", "order", "invoice", "garnish" } }

action("history", { remote = true, fn = function(src, p)
    local ids = {}
    local requested = math.tointeger(tonumber(p.account))
    for _, account in ipairs(Accounts.listFor(src)) do
        if (not requested or requested == account.id) and Accounts.access(src, account).view then ids[#ids + 1] = account.id end
    end
    if #ids == 0 then return okWith({ rows = {}, more = false }) end
    local marks = ("?,"):rep(#ids):sub(1, -2)
    local where = { ("(b.from_account IN (%s) OR b.to_account IN (%s))"):format(marks, marks) }
    local params = {}
    for _, id in ipairs(ids) do params[#params + 1] = id end
    for _, id in ipairs(ids) do params[#params + 1] = id end
    if p.filter == "in" then
        where[#where + 1] = ("b.to_account IN (%s)"):format(marks)
        for _, id in ipairs(ids) do params[#params + 1] = id end
    elseif p.filter == "out" then
        where[#where + 1] = ("b.from_account IN (%s)"):format(marks)
        for _, id in ipairs(ids) do params[#params + 1] = id end
    elseif KIND_FILTER[p.filter] then
        local kinds = KIND_FILTER[p.filter]
        where[#where + 1] = ("b.kind IN (%s)"):format(("?,"):rep(#kinds):sub(1, -2))
        for _, k in ipairs(kinds) do params[#params + 1] = k end
    end
    local search = BankLogic.text(p.search, 40)
    if search then
        where[#where + 1] = "(b.reason LIKE ? OR fa.iban LIKE ? OR ta.iban LIKE ?)"
        local like = "%" .. search:gsub("[%%_\\]", "\\%0") .. "%"
        params[#params + 1], params[#params + 2], params[#params + 3] = like, like, like
    end
    local before = math.tointeger(tonumber(p.before))
    if before then
        where[#where + 1] = "b.id < ?"
        params[#params + 1] = before
    end
    local limit = 50
    params[#params + 1] = limit + 1
    local rows = Db.query(("SELECT b.id, b.from_account, b.to_account, b.amount, b.kind, b.reason, b.counterpart, " ..
        "b.from_balance, b.to_balance, b.created_at, fa.iban AS from_iban, fa.label AS from_label, ta.iban AS to_iban, " ..
        "ta.label AS to_label FROM te_banking_bookings b LEFT JOIN te_banking_accounts fa ON fa.id = b.from_account " ..
        "LEFT JOIN te_banking_accounts ta ON ta.id = b.to_account WHERE %s ORDER BY b.id DESC LIMIT ?")
        :format(table.concat(where, " AND ")), params)
    local more = #rows > limit
    if more then rows[#rows] = nil end
    return okWith({ rows = rows, more = more })
end })

-- ---- money ----

action("deposit", { money = true, fn = function(src, p, s)
    if s.via == "remote" then return fail("not_remote") end
    local amount = BankLogic.amount(p.amount, maxAmount())
    if not amount then return fail("amount") end
    local account, why = accountFor(src, p.account, "deposit")
    if not account then return fail(why) end
    local ok, err = Ledger.move({ from = Ledger.cash(src), to = Ledger.account(account), amount = amount, kind = "deposit",
        actor = Bank.characterId(src) })
    if not ok then return fail(err) end
    Score.deposit(account)
    Log.event("Deposit", "info", src, { account = account.iban, amount = amount })
    return okWith()
end })

action("withdraw", { money = true, fn = function(src, p, s)
    if s.via == "remote" then return fail("not_remote") end
    local amount = BankLogic.amount(p.amount, maxAmount())
    if not amount then return fail("amount") end
    local account, why = accountFor(src, p.account, "withdraw")
    if not account then return fail(why) end
    local ok, err = Ledger.move({ from = Ledger.account(account), to = Ledger.cash(src), amount = amount, kind = "withdraw",
        actor = Bank.characterId(src) })
    if not ok then return fail(err) end
    Log.event("Withdraw", "info", src, { account = account.iban, amount = amount })
    return okWith()
end })

--- A transfer between two accounts, shared by the bank window, the exports and standing orders.
function Actions.transfer(src, from, to, amount, reason, kind)
    if to.id == from.id then return false, "same" end
    local ok, err = Ledger.move({ from = Ledger.account(from), to = Ledger.account(to), amount = amount,
        kind = kind or "transfer", reason = reason, counterpart = from.iban, actor = src and Bank.characterId(src) })
    if not ok then return false, err end
    for _, holder in ipairs(Actions.holders(to)) do
        Bank.notify(holder, "notify_received", "success", amount, from.label)
    end
    return true
end

action("transfer", { money = true, remote = true, fn = function(src, p)
    local amount = BankLogic.amount(p.amount, maxAmount())
    if not amount then return fail("amount") end
    local from, why = accountFor(src, p.account, "withdraw")
    if not from then return fail(why) end
    local to = Accounts.byIban(p.iban)
    if not to then return fail("no_target") end
    local reason = BankLogic.text(p.reason, 100)
    local ok, err = Actions.transfer(src, from, to, amount, reason)
    if not ok then return fail(err) end
    Score.add(from.id, Settings.get().score.transfer)
    Log.event("Transfer", "info", src, { from = from.iban, to = to.iban, amount = amount, reason = reason })
    return okWith()
end })

action("lookup", { remote = true, fn = function(_, p)
    local account = Accounts.byIban(p.iban)
    if not account then return fail("no_target") end
    return okWith({ label = account.label, score = account.score,
        grade = BankLogic.grade(account.score, Settings.get().score.grades) })
end })

-- The player picker: the server checks the distance between both players itself.
action("pick", { fn = function(src, p)
    local target = math.tointeger(tonumber(p.target))
    if not target or target == src then return fail("no_target") end
    local a, b = Bank.coords(src), Bank.coords(target)
    if not a or not b or Bank.distance(a, b) > (tonumber(Config.pickerRange) or 5.0) + 1.0 then
        Log.suspicious("PickTooFar", src, { target = target })
        return fail("too_far")
    end
    local account = Accounts.ensurePersonal(Bank.characterId(target), Bank.characterName(target))
    if not account then return fail("no_target") end
    return okWith({ iban = account.iban })
end })

-- ---- personal settings ----

action("setIban", { money = true, fn = function(src, p)
    local account = personal(src)
    if not account then return fail("no_account") end
    local iban = BankLogic.customIban(p.iban, Config.iban.customMin, Config.iban.customMax)
    if not iban then return fail("iban_invalid") end
    if Db.scalar("SELECT 1 FROM te_banking_accounts WHERE iban = ?", { iban })
        or Accounts.reservedIban(iban, Bank.characterId(src)) then
        return fail("iban_taken")
    end
    local ok, fee = sell(src, "ibanChange", function()
        -- the unique key decides between two players who want the same number at once
        local changed = pcall(Db.update, "UPDATE te_banking_accounts SET iban = ? WHERE id = ?", { iban, account.id })
        return changed, "iban_taken"
    end)
    if not ok then return fail(fee) end
    Log.event("IbanChanged", "info", src, { old = account.iban, new = iban, fee = fee })
    return okWith({ iban = iban })
end })

action("setPin", { money = true, fn = function(src, p)
    if p.pin ~= p.repeatPin then return fail("pin_mismatch") end
    if not BankLogic.validPin(p.pin, Config.pin.default) then return fail("pin_invalid") end
    local account = personal(src)
    if not account then return fail("no_account") end
    local ok, fee = sell(src, "pinChange", function()
        Pin.set(account, p.pin)
        return true
    end)
    if not ok then return fail(fee) end
    Log.event("PinChanged", "info", src, { fee = fee })
    return okWith()
end })

action("buyCard", { money = true, fn = function(src)
    local account = personal(src)
    if not account then return fail("no_account") end
    local item = Settings.get().atm.cardItem
    local okCount, count = pcall(function() return bridge:getItemCount(src, item) end)
    if okCount and (tonumber(count) or 0) > 0 then return fail("card_owned") end
    local okCarry, carry = pcall(function() return bridge:canCarryItem(src, item, 1) end)
    if okCarry and carry == false then return fail("no_space") end
    local ok, fee = sell(src, "card", function()
        return bridge:addItem(src, item, 1, { iban = account.iban, holder = account.label }) ~= false
    end)
    if not ok then return fail(fee) end
    Db.update("UPDATE te_banking_accounts SET card = 1 WHERE id = ?", { account.id })
    Log.event("CardBought", "info", src, { fee = fee })
    return okWith()
end })

-- ---- shared accounts ----

--- Shared accounts that count against the limit of a character: all memberships or only the opened ones.
local function sharedCount(characterId)
    local onlyOwned = Settings.get().sharedAccountsCountMemberships == false
    return tonumber(Db.scalar("SELECT COUNT(*) FROM te_banking_members m JOIN te_banking_accounts a ON a.id = " ..
        "m.account_id WHERE m.character_id = ? AND a.kind = 'shared' AND a.closed_at IS NULL" ..
        (onlyOwned and " AND m.role = 'owner'" or ""), { characterId })) or 0
end

action("sharedCreate", { money = true, fn = function(src, p)
    local label = BankLogic.text(p.label, 40)
    if not label then return fail("label") end
    local characterId = Bank.characterId(src)
    if sharedCount(characterId) >= Settings.get().sharedAccountsPerPlayer then return fail("limit") end
    local iban
    for _ = 1, 25 do
        local candidate = BankLogic.randomIban(Config.iban.sharedPrefix, Config.iban.randomLength)
        if not Db.scalar("SELECT 1 FROM te_banking_accounts WHERE iban = ?", { candidate }) then iban = candidate break end
    end
    if not iban then return fail("failed") end
    local id
    local ok, fee = sell(src, "sharedAccount", function()
        id = Db.insert("INSERT INTO te_banking_accounts (iban, kind, label, owner, balance, score, created_at) " ..
            "VALUES (?, 'shared', ?, ?, 0, ?, ?)", { iban, label, characterId,
                BankLogic.clampScore(Settings.get().score.start), os.time() })
        local joined, err = pcall(Db.insert, "INSERT INTO te_banking_members (account_id, character_id, name, role, " ..
            "joined_at) VALUES (?, ?, ?, 'owner', ?)", { id, characterId, Bank.characterName(src), os.time() })
        if not joined then
            Db.update("DELETE FROM te_banking_accounts WHERE id = ?", { id })
            error(err, 0)
        end
        return true
    end)
    if not ok then return fail(fee) end
    Log.event("SharedCreated", "info", src, { iban = iban, label = label, fee = fee })
    return okWith({ id = id })
end })

action("sharedMembers", { fn = function(src, p)
    local account, why = accountFor(src, p.account, "view")
    if not account or account.kind ~= "shared" then return fail(why or "no_account") end
    local members = Db.query("SELECT character_id, name, role, joined_at FROM te_banking_members WHERE account_id = ? " ..
        "ORDER BY role = 'owner' DESC, joined_at", { account.id })
    return okWith({ members = members })
end })

local function ownerOf(src, id)
    local account, why, rights = accountFor(src, id, "view")
    if not account or account.kind ~= "shared" then return nil, why or "no_account" end
    if not rights.owner then return nil, "no_right" end
    return account
end

action("sharedInvite", { fn = function(src, p)
    local account, why = ownerOf(src, p.account)
    if not account then return fail(why) end
    local target = math.tointeger(tonumber(p.target))
    if not target or target == src then return fail("no_target") end
    local characterId = Bank.characterId(target)
    if not characterId then return fail("no_target") end
    if Db.scalar("SELECT 1 FROM te_banking_members WHERE account_id = ? AND character_id = ?", { account.id, characterId }) then
        return fail("member")
    end
    if Settings.get().sharedAccountsCountMemberships ~= false
        and sharedCount(characterId) >= Settings.get().sharedAccountsPerPlayer then
        return fail("target_limit")
    end
    Db.insert("INSERT INTO te_banking_members (account_id, character_id, name, role, joined_at) VALUES (?, ?, ?, 'member', ?)",
        { account.id, characterId, Bank.characterName(target), os.time() })
    Bank.notify(target, "notify_invited", "info", account.label)
    Log.event("SharedInvite", "info", src, { iban = account.iban, member = characterId })
    return okWith()
end })

action("sharedRemove", { fn = function(src, p)
    local account, why = ownerOf(src, p.account)
    if not account then return fail(why) end
    local characterId = BankLogic.text(p.character, 64)
    if not characterId or characterId == Bank.characterId(src) then return fail("no_target") end
    if Db.update("DELETE FROM te_banking_members WHERE account_id = ? AND character_id = ? AND role <> 'owner'",
        { account.id, characterId }) ~= 1 then
        return fail("no_target")
    end
    Log.event("SharedRemove", "info", src, { iban = account.iban, member = characterId })
    return okWith()
end })

action("sharedLeave", { fn = function(src, p)
    local account, why, rights = accountFor(src, p.account, "view")
    if not account or account.kind ~= "shared" then return fail(why or "no_account") end
    if rights.owner then return fail("owner_cannot_leave") end
    Db.update("DELETE FROM te_banking_members WHERE account_id = ? AND character_id = ?", { account.id, Bank.characterId(src) })
    Log.event("SharedLeave", "info", src, { iban = account.iban })
    return okWith()
end })

action("sharedDissolve", { money = true, fn = function(src, p)
    local account, why = ownerOf(src, p.account)
    if not account then return fail(why) end
    local own = personal(src)
    if not own then return fail("no_account") end
    local rest = tonumber(Db.scalar("SELECT balance FROM te_banking_accounts WHERE id = ?", { account.id })) or 0
    if rest > 0 then
        local ok, err = Ledger.move({ from = Ledger.account(account), to = Ledger.account(own), amount = rest,
            kind = "transfer", reason = TE.locale("dissolve_reason", account.label), actor = Bank.characterId(src) })
        if not ok then return fail(err) end
    end
    -- under the account's lock: a booking on its way would otherwise land in, or be refunded to, a closed account
    local closed = Bank.withLocks({ account.id }, function()
        return Db.update("UPDATE te_banking_accounts SET closed_at = ? WHERE id = ? AND balance = 0 AND closed_at IS NULL",
            { os.time(), account.id }) == 1
    end)
    if not closed then return fail("not_empty") end
    Db.update("DELETE FROM te_banking_members WHERE account_id = ?", { account.id })
    Db.update("UPDATE te_banking_orders SET active = 0 WHERE from_account = ? OR to_account = ?", { account.id, account.id })
    Log.event("SharedDissolved", "info", src, { iban = account.iban, rest = rest })
    return okWith()
end })

Actions.action = action
Actions.fail = fail
Actions.okWith = okWith
Actions.accountFor = accountFor
Actions.personal = personal
Actions.maxAmount = maxAmount
