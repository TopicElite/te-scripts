-- Accounts: personal (one per character, its balance mirrors the framework's bank money, the framework wins),
-- shared (owner + members) and business (one per job). Access is decided here and nowhere else.

Accounts = {}

local bridge = exports.te_bridge
local function columns(p)
    return (("%sid, %siban, %skind, %slabel, %sowner, %spersonal_of, %sjob, %sbalance, %sscore, %scard, %sclosed_at, " ..
        "%spin_first"):gsub("%%s", p))
end
local COLUMNS = columns("")

local function row(where, params)
    return Db.single(("SELECT %s FROM te_banking_accounts WHERE %s LIMIT 1"):format(COLUMNS, where), params)
end

function Accounts.byId(id) return id and row("id = ? AND closed_at IS NULL", { id }) or nil end
function Accounts.byIban(iban)
    iban = BankLogic.cleanIban(iban)
    return iban and row("iban = ? AND closed_at IS NULL", { iban }) or nil
end
function Accounts.personalOf(characterId)
    return characterId and row("personal_of = ?", { characterId }) or nil
end

--- A free account number from `make()`; nil after many tries (prefix too short for the number of accounts).
local function freeIban(make)
    for _ = 1, 25 do
        local iban = make()
        if not Db.scalar("SELECT 1 FROM te_banking_accounts WHERE iban = ?", { iban }) then return iban end
    end
    return nil
end

--- Whether a number a player wants would name somebody else: other scripts pass a character id where an account
--- number may stand too, and the number of a job's account is known in advance.
function Accounts.reservedIban(iban, characterId)
    local own = characterId and tostring(characterId):upper()
    if iban == own then return false end
    if Db.scalar("SELECT 1 FROM te_banking_accounts WHERE personal_of = ?", { iban }) then return true end
    local ok, names = pcall(function() return bridge:getCharacterNames({ iban }) end)
    if ok and type(names) == "table" and next(names) ~= nil then return true end
    local okJobs, jobs = pcall(function() return bridge:getJobs() end)
    for key, def in pairs(okJobs and type(jobs) == "table" and jobs or {}) do
        local name = type(def) == "table" and def.name or key
        if BankLogic.businessIban(Config.iban.businessPrefix, name) == iban then return true end
    end
    return false
end

--- Where business money lives: "own" (this table) or "bridge" (the society script te_bridge chose, e.g. a
--- management resource of QBCore/Qbox). te_banking is the society provider itself unless the operator named another.
function Accounts.businessStore()
    local ok, id = pcall(function() return bridge:getIntegration("society") end)
    if not ok or id == nil or id == "te_banking" then return "own" end
    return "bridge"
end

-- ---- personal ----

local function personalLabel(name) return TE.locale("personal_label", name or "?") end

--- The personal account of a character, created on first use with a random number and PIN.
function Accounts.ensurePersonal(characterId, name)
    if not characterId then return nil end
    local account = Accounts.personalOf(characterId)
    if account then
        if name and account.label ~= personalLabel(name) then
            Db.update("UPDATE te_banking_accounts SET label = ? WHERE id = ?", { personalLabel(name), account.id })
            account.label = personalLabel(name)
        end
        return account
    end
    local iban = freeIban(function() return BankLogic.randomIban(Config.iban.personalPrefix, Config.iban.randomLength) end)
    if not iban then
        Log.error("no free account number left for prefix %s", tostring(Config.iban.personalPrefix))
        return nil
    end
    local pin = BankLogic.randomPin(Config.pin.default)
    local salt = BankLogic.randomIban("", 12)
    local s = Settings.get()
    local ok = pcall(Db.insert, "INSERT INTO te_banking_accounts (iban, kind, label, owner, personal_of, balance, score, " ..
        "pin_salt, pin_hash, pin_first, created_at) VALUES (?, 'personal', ?, ?, ?, 0, ?, ?, SHA2(CONCAT(?, ?), 256), ?, ?)",
        { iban, personalLabel(name), characterId, characterId, BankLogic.clampScore(s.score.start), salt, salt, pin, pin,
            os.time() })
    if not ok then Log.warn("personal account of %s not created (created twice at once?)", characterId) end
    return Accounts.personalOf(characterId)
end

--- Sets the mirror of a personal account to the framework's bank money of its online owner.
function Accounts.syncPersonal(src, account)
    account = account or Accounts.personalOf(Bank.characterId(src))
    local money = Bank.money(src)
    local bank = money and tonumber(money.bank)
    bank = bank and math.floor(bank)
    if not account or not bank or bank == account.balance then return account end
    Db.update("UPDATE te_banking_accounts SET balance = ? WHERE id = ?", { math.max(0, bank), account.id })
    account.balance = math.max(0, bank)
    return account
end

-- ---- business ----

function Accounts.ensureBusiness(job)
    local key = BankLogic.jobKey(job)
    if not key then return nil end
    local account = row("job = ?", { key })
    if account then return account end
    local iban = BankLogic.businessIban(Config.iban.businessPrefix, key)
    if Db.scalar("SELECT 1 FROM te_banking_accounts WHERE iban = ?", { iban }) then
        iban = freeIban(function() return BankLogic.randomIban(Config.iban.businessPrefix, Config.iban.randomLength) end)
    end
    local label = key
    local ok, jobs = pcall(function() return bridge:getJobs() end)
    if ok and type(jobs) == "table" then
        for name, def in pairs(jobs) do
            local jobName = type(def) == "table" and (def.name or name) or name
            if BankLogic.jobKey(jobName) == key and type(def) == "table" and def.label then label = def.label end
        end
    end
    pcall(Db.insert, "INSERT INTO te_banking_accounts (iban, kind, label, job, balance, score, created_at) " ..
        "VALUES (?, 'business', ?, ?, 0, ?, ?)", { iban, tostring(label):sub(1, 64), key,
        BankLogic.clampScore(Settings.get().score.start), os.time() })
    return row("job = ?", { key })
end

--- The balance of an account as it is right now: business money from the society script in "bridge" mode.
function Accounts.balance(account)
    if account.kind == "business" and Accounts.businessStore() == "bridge" then
        local ok, money = pcall(function() return bridge:getSocietyMoney(account.job) end)
        money = ok and math.tointeger(tonumber(money)) or nil
        if money and money ~= account.balance then
            Db.update("UPDATE te_banking_accounts SET balance = ? WHERE id = ?", { money, account.id })
            account.balance = money
        end
    end
    return account.balance
end

-- ---- access ----

local ALL = { view = true, deposit = true, withdraw = true, invoice = true, payInvoices = true, manage = true }
local NONE = {}

--- What the player may do with the account: view, deposit, withdraw (also transfer and orders), invoice,
--- payInvoices, manage (settings). Always a table.
function Accounts.access(src, account)
    if not account or account.closed_at then return NONE end
    local characterId = Bank.characterId(src)
    if not characterId then return NONE end
    if account.kind == "personal" then
        return account.personal_of == characterId and ALL or NONE
    end
    if account.kind == "shared" then
        local role = Db.scalar("SELECT role FROM te_banking_members WHERE account_id = ? AND character_id = ?",
            { account.id, characterId })
        if not role then return NONE end
        return { view = true, deposit = true, withdraw = true, invoice = true, payInvoices = true,
            manage = role == "owner", owner = role == "owner" }
    end
    if account.kind == "business" then
        for _, job in ipairs(Bank.jobs(src)) do
            if job.name == account.job then
                return BankLogic.businessRights(Settings.get().business, job.name, job.grade, job.boss)
            end
        end
    end
    return NONE
end

--- Every account the player may use, personal first. With only the right `invoice` an account is in the list too:
--- check rights.view before showing balance or bookings.
function Accounts.listFor(src)
    local characterId = Bank.characterId(src)
    if not characterId then return {} end
    local list = {}
    local personal = Accounts.ensurePersonal(characterId, Bank.characterName(src))
    if personal then list[#list + 1] = Accounts.syncPersonal(src, personal) end
    for _, a in ipairs(Db.query(("SELECT %s FROM te_banking_accounts a JOIN te_banking_members m ON m.account_id = a.id " ..
        "WHERE m.character_id = ? AND a.closed_at IS NULL ORDER BY a.id"):format(columns("a.")), { characterId })) do
        list[#list + 1] = a
    end
    for _, job in ipairs(Bank.jobs(src)) do
        local rights = BankLogic.businessRights(Settings.get().business, job.name, job.grade, job.boss)
        if rights.view or rights.invoice then
            local account = Accounts.ensureBusiness(job.name)
            if account then
                Accounts.balance(account)
                list[#list + 1] = account
            end
        end
    end
    return list
end

--- The account as the bank window shows it; without the right to view it no balance and no score.
function Accounts.view(src, account, rights)
    rights = rights or Accounts.access(src, account)
    local grades = Settings.get().score.grades
    return {
        id = account.id,
        iban = account.iban,
        kind = account.kind,
        label = account.label,
        balance = rights.view and account.balance or nil,
        score = rights.view and account.score or nil,
        grade = rights.view and BankLogic.grade(account.score, grades) or nil,
        card = account.card == 1 or account.card == true,
        rights = rights,
    }
end

-- Keep the personal account and its label in step with the character.
AddEventHandler("te_bridge:characterLoaded", function(src)
    if not Bank.ready then return end
    local characterId = Bank.characterId(src)
    local account = Accounts.ensurePersonal(characterId, Bank.characterName(src))
    if account then Accounts.syncPersonal(src, account) end
    TriggerEvent("te_banking:characterReady", src, characterId, account)
end)
