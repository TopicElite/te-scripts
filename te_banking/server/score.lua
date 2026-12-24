-- Credit score (0–1000) per account and the PIN of the personal account. The PIN is stored only as a salted
-- SHA-256 the database computes; the first PIN stays readable until it has been used once, so the player can be
-- told it again.

Score = {}

function Score.add(accountId, delta)
    delta = math.tointeger(tonumber(delta)) or 0
    if delta == 0 or not accountId then return end
    Db.update("UPDATE te_banking_accounts SET score = GREATEST(0, LEAST(1000, score + ?)) WHERE id = ?", { delta, accountId })
end

--- The deposit bonus, at most once per cooldown and account.
function Score.deposit(account)
    local s = Settings.get().score
    local now = os.time()
    local since = now - (tonumber(s.depositCooldown) or 60) * 60
    if Db.update("UPDATE te_banking_accounts SET deposit_bonus_at = ?, score = GREATEST(0, LEAST(1000, score + ?)) " ..
        "WHERE id = ? AND (deposit_bonus_at IS NULL OR deposit_bonus_at <= ?)", { now, tonumber(s.deposit) or 0,
            account.id, since }) == 1 then
        return true
    end
    return false
end

Pin = {}

function Pin.set(account, pin)
    local salt = BankLogic.randomIban("", 12)
    Db.update("UPDATE te_banking_accounts SET pin_salt = ?, pin_hash = SHA2(CONCAT(?, ?), 256), pin_first = NULL, " ..
        "pin_failures = 0, pin_locked_until = NULL WHERE id = ?", { salt, salt, pin, account.id })
end

--- Minutes the card of an account stays locked (rounded up), 0 when it is not locked.
function Pin.lockedMinutes(account)
    local untilAt = tonumber(Db.scalar("SELECT pin_locked_until FROM te_banking_accounts WHERE id = ?", { account.id })) or 0
    local left = untilAt - os.time()
    return left > 0 and math.ceil(left / 60) or 0
end

local OPEN = "(pin_locked_until IS NULL OR pin_locked_until <= ?)"

local function lockCard(src, account, now, max)
    if Db.update("UPDATE te_banking_accounts SET pin_failures = 0, pin_locked_until = ? WHERE id = ? AND pin_failures >= ? " ..
        "AND " .. OPEN, { now + (tonumber(Config.pin.lockMinutes) or 10) * 60, account.id, max, now }) == 1 then
        Log.event("PinLocked", "warn", src, { account = account.iban })
    end
end

--- "ok" | "wrong" | "locked" | "default" (still the start PIN of the config) | nil without a PIN. Every attempt is
--- counted before it is compared: phone apps ask without the cooldown of the ATM, and attempts sent at once would
--- otherwise all read the same number of failures.
function Pin.check(src, account, pin)
    local row = Db.single("SELECT pin_hash IS NOT NULL AS has_pin, pin_locked_until, " ..
        "pin_hash = SHA2(CONCAT(pin_salt, ?), 256) AS matches FROM te_banking_accounts WHERE id = ?",
        { tostring(pin or ""), account.id })
    if not row or row.has_pin == 0 or row.has_pin == false then return nil end
    local now = os.time()
    if row.pin_locked_until and row.pin_locked_until > now then return "locked" end
    if type(pin) ~= "string" or not pin:match("^%d%d%d%d$") then return "wrong" end
    local max = math.max(1, tonumber(Config.pin.maxFailures) or 3)
    if Db.update("UPDATE te_banking_accounts SET pin_failures = pin_failures + 1 WHERE id = ? AND pin_failures < ? AND " .. OPEN,
        { account.id, max, now }) ~= 1 then
        lockCard(src, account, now, max)
        return "locked"
    end
    if row.matches == 1 or row.matches == true then
        Db.update("UPDATE te_banking_accounts SET pin_failures = 0, pin_locked_until = NULL, pin_first = NULL WHERE id = ?",
            { account.id })
        return pin == Config.pin.default and "default" or "ok"
    end
    if (tonumber(Db.scalar("SELECT pin_failures FROM te_banking_accounts WHERE id = ?", { account.id })) or 0) >= max then
        lockCard(src, account, now, max)
        return "locked"
    end
    return "wrong"
end
