-- Bookings. Every movement of money goes through Ledger.move: the source is debited only when it covers the amount,
-- the target is credited only after that, and a failed credit refunds the source. Between two accounts of this
-- table both changes are one UPDATE statement, so they happen together or not at all. The personal account is the
-- framework's bank money: it is booked through te_bridge, a credit for an offline owner waits in
-- te_banking_credit_queue until the next login.
--
-- Sides: { kind = "cash", src } | { kind = "account", account } | { kind = "system" }

Ledger = {}

local bridge = exports.te_bridge
local EXPECT_MS = 10000

-- ---- expected framework events ----
-- A bank change made here comes back as te_bridge:transaction; it must not be booked a second time as external.

local expected = {}

local function expect(src, direction, amount, booking)
    expected[src] = expected[src] or {}
    table.insert(expected[src], { direction = direction, amount = amount, at = GetGameTimer(), booking = booking })
end

local function consume(src, direction, amount)
    local list = expected[src]
    if not list then return nil end
    local now = GetGameTimer()
    for i = #list, 1, -1 do
        local e = list[i]
        if now - e.at > EXPECT_MS then
            table.remove(list, i)
        elseif e.direction == direction and e.amount == amount then
            table.remove(list, i)
            return e
        end
    end
    return nil
end

AddEventHandler("playerDropped", function() expected[source] = nil end)

-- ---- sides ----

local function ownerSource(account) return Bank.sourceOf(account.personal_of) end

local function isOwnStore(account)
    return account.kind ~= "personal" and not (account.kind == "business" and Accounts.businessStore() == "bridge")
end

local function lockId(side)
    if side.kind == "cash" then return "cash:" .. tostring(side.src) end
    if side.kind == "account" then return side.account.id end
    return nil
end

local function frameworkMoney(src, account, reason, fn)
    local ok, done = pcall(function() return bridge[fn](bridge, src, account, reason.amount, reason.text) end)
    return ok and done == true
end

local function outcome(ok)
    if ok then return true end
    return false, "failed"
end

--- The player may have switched the character while the database answered; the cash is the first one's.
local function sameCharacter(side) return side.character ~= nil and Bank.characterId(side.src) == side.character end

--- The mirror of an offline owner's balance. The money itself has moved by then, so a failing query must not count as
--- a failed booking: the next login sets the mirror anyway.
local function shiftMirror(account, delta)
    local ok, err = pcall(Db.update, "UPDATE te_banking_accounts SET balance = balance + ? WHERE id = ?", { delta, account.id })
    if not ok then Log.error("mirror of account %s not updated: %s", tostring(account.id), tostring(err)) end
end

--- Takes the amount from a side. Returns true or false + why (funds, offline, failed).
local function debit(side, amount, text)
    if side.kind == "system" then return true end
    if side.kind == "cash" then
        if not sameCharacter(side) then return false, "failed" end
        local money = Bank.money(side.src)
        if not money or (tonumber(money.cash) or 0) < amount then return false, "funds" end
        return outcome(frameworkMoney(side.src, "cash", { amount = amount, text = text }, "removeMoney"))
    end
    local account = side.account
    if account.kind == "personal" then
        local src = ownerSource(account)
        if not src then
            -- the framework keeps an offline character's money in its own table; only te_bridge may change it
            local ok, done = pcall(function()
                return bridge:removeOfflineMoney(account.personal_of, "bank", amount, text)
            end)
            if not ok then return false, "offline" end
            if done ~= true then
                if type(done) == "table" and done.error == "funds" then return false, "funds" end
                return false, "offline"
            end
            shiftMirror(account, -amount)
            return true
        end
        local money = Bank.money(src)
        if not money or (tonumber(money.bank) or 0) < amount then return false, "funds" end
        expect(src, "out", amount)
        if not frameworkMoney(src, "bank", { amount = amount, text = text }, "removeMoney") then
            consume(src, "out", amount)
            return false, "failed"
        end
        side.src = src
        return true
    end
    if isOwnStore(account) then
        if Db.update("UPDATE te_banking_accounts SET balance = balance - ? WHERE id = ? AND balance >= ? " ..
            "AND closed_at IS NULL",
            { amount, account.id, amount }) ~= 1 then
            return false, "funds"
        end
        return true
    end
    local ok, done = pcall(function() return bridge:removeSocietyMoney(account.job, amount) end)
    if ok and done == true then return true end
    return false, "funds"
end

--- Gives the amount to a side. Returns true (queued = true when it waits for the owner's login) or false + why.
local function credit(side, amount, text)
    if side.kind == "system" then return true end
    if side.kind == "cash" then
        if not sameCharacter(side) then return false, "failed" end
        return outcome(frameworkMoney(side.src, "cash", { amount = amount, text = text }, "addMoney"))
    end
    local account = side.account
    if account.kind == "personal" then
        local src = ownerSource(account)
        if src then
            expect(src, "in", amount)
            if frameworkMoney(src, "bank", { amount = amount, text = text }, "addMoney") then
                side.src = src
                return true
            end
            consume(src, "in", amount)
            return false, "failed"
        end
        Db.insert("INSERT INTO te_banking_credit_queue (character_id, amount, reason, booking_id, created_at) " ..
            "VALUES (?, ?, ?, NULL, ?)", { account.personal_of, amount, text, os.time() })
        shiftMirror(account, amount)
        return true, nil, true
    end
    if isOwnStore(account) then
        return outcome(Db.update("UPDATE te_banking_accounts SET balance = balance + ? WHERE id = ? AND closed_at IS NULL",
            { amount, account.id }) == 1)
    end
    local ok, done = pcall(function() return bridge:addSocietyMoney(account.job, amount) end)
    return outcome(ok and done == true)
end

--- The balance of a side after a booking, for the statement.
local function balanceOf(side)
    if side.kind ~= "account" then return nil end
    local account = side.account
    if account.kind == "personal" then
        local src = side.src or ownerSource(account)
        if src then
            Accounts.syncPersonal(src, account)
            return account.balance
        end
    elseif not isOwnStore(account) then
        return Accounts.balance(account)
    end
    return tonumber(Db.scalar("SELECT balance FROM te_banking_accounts WHERE id = ?", { account.id }))
end

local function accountId(side) return side.kind == "account" and side.account.id or nil end

local function writeBooking(from, to, amount, text, opts)
    local id = Db.insert("INSERT INTO te_banking_bookings (from_account, to_account, amount, kind, reason, counterpart, " ..
        "from_balance, to_balance, actor, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        { accountId(from), accountId(to), amount, opts.kind, text, BankLogic.text(opts.counterpart, 64),
            balanceOf(from), balanceOf(to), opts.actor and tostring(opts.actor) or nil, os.time() })
    if to.kind == "account" and to.account.kind == "personal" and not to.src then
        Db.update("UPDATE te_banking_credit_queue SET booking_id = ? WHERE booking_id IS NULL AND character_id = ? " ..
            "ORDER BY id DESC LIMIT 1", { id, to.account.personal_of })
    end
    return id
end

--- Books `amount` from one side to the other. opts = { from, to, amount, kind, reason, counterpart, actor }.
--- Returns true, booking id or false, why (amount, same, funds, offline, failed, busy).
function Ledger.move(opts)
    local amount = BankLogic.amount(opts.amount)
    if not amount then return false, "amount" end
    local from, to = opts.from, opts.to
    if accountId(from) and accountId(from) == accountId(to) then return false, "same" end
    local text = BankLogic.text(opts.reason, 128) or TE.locale("kind_" .. tostring(opts.kind))
    return Bank.withLocks({ lockId(from), lockId(to) }, function()
        local both = from.kind == "account" and to.kind == "account" and isOwnStore(from.account) and isOwnStore(to.account)
        if both then
            local changed = Db.update("UPDATE te_banking_accounts a JOIN te_banking_accounts b ON b.id = ? " ..
                "SET a.balance = a.balance - ?, b.balance = b.balance + ? WHERE a.id = ? AND a.balance >= ? " ..
                "AND a.closed_at IS NULL AND b.closed_at IS NULL",
                { to.account.id, amount, amount, from.account.id, amount })
            if changed ~= 2 then
                -- one of them may have been dissolved while this booking waited for its lock
                if not Accounts.byId(from.account.id) or not Accounts.byId(to.account.id) then return false, "no_account" end
                return false, "funds"
            end
        else
            local ok, why = debit(from, amount, text)
            if not ok then return false, why end
            local ran, credited, failure = pcall(credit, to, amount, text)
            if not ran then Log.error("credit failed: %s", tostring(credited)) end
            if not ran or not credited then
                if not ran then failure = nil end
                local refundRan, refunded = pcall(credit, from, amount, TE.locale("refund"))
                if not refundRan or not refunded then
                    Log.event("RefundFailed", "error", opts.actor, { amount = amount, kind = opts.kind,
                        from = accountId(from), to = accountId(to) })
                end
                return false, failure or "failed"
            end
        end
        -- the money has moved: a statement line that cannot be written must not report the booking as failed, or an
        -- invoice stays open and a player pays twice
        local written, id = pcall(writeBooking, from, to, amount, text, opts)
        if not written then
            Log.error("booking of %s moved but not written to the statement: %s", tostring(amount), tostring(id))
            id = nil
        end
        TriggerEvent("te_banking:booked", { id = id, from = accountId(from), to = accountId(to), amount = amount,
            kind = opts.kind })
        Actions.changed(accountId(from), accountId(to))
        return true, id
    end)
end

function Ledger.account(account) return { kind = "account", account = account } end
function Ledger.cash(src) return { kind = "cash", src = src, character = Bank.characterId(src) } end
Ledger.SYSTEM = { kind = "system" }

-- ---- credits waiting for an offline owner ----

--- Pays out the queued credits of a character that just logged in, one after the other.
function Ledger.applyQueue(src, characterId)
    for _, q in ipairs(Db.query("SELECT id, amount, reason FROM te_banking_credit_queue WHERE character_id = ? ORDER BY id",
        { characterId })) do
        if Db.update("DELETE FROM te_banking_credit_queue WHERE id = ?", { q.id }) == 1 then
            -- a player who switched the character meanwhile must not receive the money of the first one
            local same = Bank.characterId(src) == characterId
            if same then expect(src, "in", q.amount) end
            if not same or not frameworkMoney(src, "bank", { amount = q.amount, text = q.reason or TE.locale("kind_transfer") }, "addMoney") then
                consume(src, "in", q.amount)
                -- back into the queue for the next login; when that fails too, only the log knows what is owed
                local kept = pcall(Db.insert, "INSERT INTO te_banking_credit_queue (character_id, amount, reason, created_at) " ..
                    "VALUES (?, ?, ?, ?)", { characterId, q.amount, q.reason, os.time() })
                Log.event(kept and "QueuedCreditFailed" or "QueuedCreditLost", kept and "warn" or "error", characterId,
                    { amount = q.amount, reason = q.reason })
                return
            end
        end
    end
    Accounts.syncPersonal(src)
end

-- ---- bookings that did not come from the bank ----

local recent = {}  -- [src] = { { id, direction, amount, at } } external bookings of the last seconds

local function remember(src, entry)
    recent[src] = recent[src] or {}
    local list = recent[src]
    list[#list + 1] = entry
    if #list > 10 then table.remove(list, 1) end
end

local function findRecent(src, direction, amount)
    local now = GetGameTimer()
    for i = #(recent[src] or {}), 1, -1 do
        local e = recent[src][i]
        if now - e.at <= EXPECT_MS and e.direction == direction and e.amount == amount then
            table.remove(recent[src], i)
            return e
        end
    end
    return nil
end

AddEventHandler("playerDropped", function() recent[source] = nil end)

local function insertOutside(account, direction, amount, kind, reason, counterpart, actor)
    return Db.insert("INSERT INTO te_banking_bookings (from_account, to_account, amount, kind, reason, counterpart, " ..
        "from_balance, to_balance, actor, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
        { direction == "out" and account.id or nil, direction == "in" and account.id or nil, amount, kind,
            BankLogic.text(reason, 128), BankLogic.text(counterpart, 64),
            direction == "out" and account.balance or nil, direction == "in" and account.balance or nil,
            actor, os.time() })
end

local syncing = {}

--- Mirror update after bank changes, bundled: several changes within 250 ms read the framework once.
local function syncSoon(src)
    if syncing[src] then return end
    syncing[src] = true
    SetTimeout(250, function()
        syncing[src] = nil
        local account = Accounts.syncPersonal(src)
        if account then Actions.changed(account.id) end
    end)
end

-- The money flow of te_bridge (area banking): every bank change of a player, from any script.
--- Statement text for a booking whose origin is only a technical id: the operator's text, else the translated one.
local function otherText()
    local own = Settings.get().reasonFallback
    if type(own) == "string" and own ~= "" then return own end
    return TE.locale("booking_other")
end

-- Who only passes the money on is no other side of a booking.
local MESSENGERS = { ["qb-core"] = true, qbx_core = true, es_extended = true, te_bridge = true, unknown = true }

local function otherSide(resource) return not MESSENGERS[resource] and resource or nil end

AddEventHandler("te_bridge:transaction", function(entry)
    if not Bank.ready or type(entry) ~= "table" or entry.account ~= "bank" or not entry.source then return end
    local src, amount, direction = entry.source, math.tointeger(entry.amount), entry.direction
    if not amount or amount <= 0 then return end
    if consume(src, direction, amount) then
        syncSoon(src)
        return
    end
    local account = Accounts.personalOf(entry.character or Bank.characterId(src))
    if not account then return end
    Accounts.syncPersonal(src, account)
    local reason, fallback = BankLogic.reasonText(Settings.get().reasons, entry.resource, entry.reason, otherText())
    -- The statement must not show the raw id behind a fallback text; operators find it in the log.
    if fallback then
        Log.event("ExternalBooking", "info", src, { resource = entry.resource, reason = entry.reason, amount = amount,
            direction = direction })
    end
    local id = insertOutside(account, direction, amount, "external", reason, not fallback and otherSide(entry.resource) or nil, nil)
    remember(src, { id = id, direction = direction, amount = amount, at = GetGameTimer() })
    Actions.changed(account.id)
end)

--- A script names a bank movement of a player itself (salary, shop …). When te_bridge already reported it, that
--- booking gets this reason and kind; otherwise the booking is written now and the later report is skipped.
--- data = { source, direction = in|out, amount, kind?, reason?, counterpart? } → booking id or nil.
function Ledger.record(data, resource)
    if type(data) ~= "table" then return nil end
    local src = tonumber(data.source)
    local amount = BankLogic.amount(data.amount)
    local direction = data.direction == "out" and "out" or "in"
    if not src or not amount then return nil end
    local kind = data.kind == "salary" and "salary" or "external"
    local reason, fallback = BankLogic.text(data.reason, 128), false
    if not reason then reason, fallback = BankLogic.reasonText(Settings.get().reasons, resource, nil, otherText()) end
    local counterpart = BankLogic.text(data.counterpart, 64) or (not fallback and otherSide(resource) or nil)
    if fallback then Log.event("ExternalBooking", "info", src, { resource = resource, amount = amount, direction = direction }) end
    local found = findRecent(src, direction, amount)
    if found then
        Db.update("UPDATE te_banking_bookings SET kind = ?, reason = ?, counterpart = ? WHERE id = ?",
            { kind, reason, counterpart, found.id })
        return found.id
    end
    local account = Accounts.personalOf(Bank.characterId(src))
    if not account then return nil end
    local id = insertOutside(account, direction, amount, kind, reason, counterpart, nil)
    expect(src, direction, amount, id)
    return id
end
