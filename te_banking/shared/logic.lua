-- Rules of the bank without natives or database: amounts, account numbers, credit score, rights, garnishment,
-- due dates and the validation of live settings. Both sides load it; src/test/lua runs it in plain Lua.

BankLogic = {}

--- A whole amount above 0 and at most `max`, nil otherwise.
function BankLogic.amount(value, max)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge then return nil end
    n = math.tointeger(n)
    if not n or n <= 0 then return nil end
    if max and n > max then return nil end
    return n
end

--- Trimmed text cut to `length`, nil when empty.
function BankLogic.text(value, length)
    if type(value) ~= "string" then return nil end
    value = value:gsub("[%c]", " "):match("^%s*(.-)%s*$")
    if value == "" then return nil end
    return value:sub(1, length or 255)
end

--- An account number as typed: upper case, spaces removed; nil when it has other characters than A-Z, 0-9 and "-"
--- or is not 4 to 34 characters long.
function BankLogic.cleanIban(value)
    if type(value) ~= "string" then return nil end
    value = value:gsub("%s", ""):upper()
    if #value < 4 or #value > 34 or value:find("[^A-Z0-9%-]") then return nil end
    return value
end

--- A number a player chooses: like cleanIban, within min..max characters, not starting or ending with "-".
function BankLogic.customIban(value, min, max)
    value = BankLogic.cleanIban(value)
    if not value or #value < (min or 6) or #value > (max or 20) then return nil end
    if value:sub(1, 1) == "-" or value:sub(-1) == "-" then return nil end
    return value
end

local ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

--- prefix + `length` random characters; `random(n)` returns 1..n (math.random by default).
function BankLogic.randomIban(prefix, length, random)
    random = random or math.random
    local out = { prefix or "" }
    for _ = 1, math.max(4, length or 8) do
        local i = random(#ALPHABET)
        out[#out + 1] = ALPHABET:sub(i, i)
    end
    return table.concat(out)
end

--- The job name as the bank keys it: trimmed, lower case. Business accounts are found by this key, so a job
--- written in another case never gets a second account.
function BankLogic.jobKey(job)
    if type(job) ~= "string" then return nil end
    job = job:match("^%s*(.-)%s*$"):lower()
    return job ~= "" and job or nil
end

function BankLogic.businessIban(prefix, job)
    local key = BankLogic.jobKey(job)
    if not key then return nil end
    return ((prefix or "") .. key:upper():gsub("[^A-Z0-9]", "")):sub(1, 34)
end

-- ---- credit score ----

function BankLogic.clampScore(n)
    n = math.floor(tonumber(n) or 0)
    return math.max(0, math.min(1000, n))
end

--- The grade of a score: the first entry (from the top) whose min the score reaches.
function BankLogic.grade(score, grades)
    score = tonumber(score) or 0
    local list = {}
    for _, g in ipairs(type(grades) == "table" and grades or {}) do list[#list + 1] = g end
    table.sort(list, function(a, b) return (a.min or 0) > (b.min or 0) end)
    for _, g in ipairs(list) do
        if score >= (tonumber(g.min) or 0) then return g.grade end
    end
    return list[#list] and list[#list].grade or "-"
end

--- Whether a deposit bonus is due again: never given, or the cooldown (minutes) is over.
function BankLogic.depositBonusDue(lastAt, now, cooldownMinutes)
    if not lastAt then return true end
    return now - lastAt >= (tonumber(cooldownMinutes) or 0) * 60
end

-- ---- rights on business accounts ----

local RIGHTS = { "view", "deposit", "withdraw", "invoice", "payInvoices" }
BankLogic.RIGHTS = RIGHTS

--- rule = lowest grade (number) or 'boss'; nil/false = nobody.
function BankLogic.allowed(rule, grade, boss)
    if rule == "boss" then return boss == true end
    local min = tonumber(rule)
    if not min then return false end
    return boss == true or (tonumber(grade) or 0) >= min
end

--- The rights of a member of `job` with `grade` (boss flag from the framework) on its business account; none for a
--- job without a business (business.without). `invoice` alone does not open balance and statement.
function BankLogic.businessRights(business, job, grade, boss)
    business = type(business) == "table" and business or {}
    local key = BankLogic.jobKey(job)
    local rules = key and type(business.jobs) == "table" and business.jobs[key] or nil
    local defaults = type(business.default) == "table" and business.default or {}
    local out = {}
    if BankLogic.listed(business.without, job) then return out end
    for _, right in ipairs(RIGHTS) do
        local rule = rules and rules[right]
        if rule == nil then rule = defaults[right] end
        out[right] = BankLogic.allowed(rule, grade, boss)
    end
    -- whoever moves money of the account may see it
    if out.deposit or out.withdraw or out.payInvoices then out.view = true end
    return out
end

--- Whether `job` is in the list (job names in any case).
function BankLogic.listed(list, job)
    local key = BankLogic.jobKey(job)
    if not key or type(list) ~= "table" then return false end
    for _, entry in ipairs(list) do
        if BankLogic.jobKey(entry) == key then return true end
    end
    return false
end

--- The lowest grade of `job` in a map { job = grade }, nil when not listed.
function BankLogic.mapped(map, job)
    local key = BankLogic.jobKey(job)
    if not key or type(map) ~= "table" then return nil end
    for name, value in pairs(map) do
        if BankLogic.jobKey(name) == key then return tonumber(value) end
    end
    return nil
end

-- ---- PIN ----

--- Exactly four digits and not the start PIN.
function BankLogic.validPin(pin, default)
    if type(pin) ~= "string" or not pin:match("^%d%d%d%d$") then return false end
    return pin ~= default
end

function BankLogic.randomPin(default, random)
    random = random or math.random
    local pin
    repeat
        pin = ("%04d"):format(random(10000) - 1)
    until pin ~= default
    return pin
end

-- ---- invoices ----

local DAY = 86400

-- Days are calendar days in the time zone of the server process; what is stored stays epoch seconds (UTC). Server
-- only: the client has no os library.

local function atClock(epoch, hour, min, sec)
    local d = os.date("*t", epoch)
    return os.time({ year = d.year, month = d.month, day = d.day, hour = hour, min = min, sec = sec })
end

function BankLogic.dayStart(epoch) return atClock(epoch, 0, 0, 0) end
function BankLogic.dayEnd(epoch) return atClock(epoch, 23, 59, 59) end

--- The calendar date of a time as "YYYY-MM-DD", for a page that must not shift it into its own time zone.
function BankLogic.dateText(epoch) return os.date("%Y-%m-%d", epoch) end

--- When an invoice falls due: the last second of the given day, so the day itself is always left to pay. value =
--- "YYYY-MM-DD" or an epoch within that day; nil when it is no date, before today or more than maxDays ahead.
function BankLogic.dueAt(value, now, maxDays)
    local last = now + (tonumber(maxDays) or 90) * DAY
    local due
    local y, m, d = tostring(value):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
    if y then
        due = os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 23, min = 59, sec = 59 })
        -- os.time turns 31 February into March
        if not due or BankLogic.dateText(due) ~= value then return nil end
    else
        local epoch = math.tointeger(tonumber(value))
        if not epoch or epoch < now - 2 * DAY or epoch > last + 2 * DAY then return nil end
        due = BankLogic.dayEnd(epoch)
    end
    if due < now or due > BankLogic.dayEnd(last) then return nil end
    return due
end

--- The number of the calendar day of a time; read at noon, so a change of the clock never moves it.
function BankLogic.day(epoch) return math.floor((BankLogic.dayStart(epoch) + DAY // 2) / DAY) end

--- Whether an overdue invoice gets its daily penalty: due before today and no penalty yet today.
function BankLogic.penaltyDue(due, lastPenaltyDay, now)
    if due >= BankLogic.dayStart(now) then return false end
    return lastPenaltyDay == nil or tonumber(lastPenaltyDay) < BankLogic.day(now)
end

--- The next run of a standing order after `previous`, moved on by whole intervals until it is after `now`.
function BankLogic.nextRun(previous, intervalDays, now)
    local step = math.max(1, math.min(365, math.floor(tonumber(intervalDays) or 1))) * DAY
    local nextAt = (tonumber(previous) or now) + step
    while nextAt <= now do nextAt = nextAt + step end
    return nextAt
end

function BankLogic.interval(days)
    days = math.tointeger(tonumber(days))
    return days and days >= 1 and days <= 365 and days or nil
end

-- ---- garnishment ----

BankLogic.GARNISH_MODES = { full = true, partial = true, free = true }

--- What a garnishment takes: full = up to the open amount as far as the balance goes, partial = the balance above
--- the protected amount, free = the wanted amount; all capped by the open amount and the balance. 0 = nothing.
function BankLogic.garnishAmount(mode, open, balance, protected, wanted)
    open = math.max(0, math.floor(tonumber(open) or 0))
    balance = math.max(0, math.floor(tonumber(balance) or 0))
    local take
    if mode == "full" then
        take = open
    elseif mode == "partial" then
        take = balance - math.max(0, math.floor(tonumber(protected) or 0))
    elseif mode == "free" then
        take = math.floor(tonumber(wanted) or 0)
    else
        return 0
    end
    return math.max(0, math.min(take, open, balance))
end

-- ---- live settings ----

local function isList(t)
    if type(t) ~= "table" then return false end
    local n = 0
    for _ in pairs(t) do n = n + 1 end
    return n == #t
end

local function copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for k, v in pairs(value) do out[k] = copy(v) end
    return out
end
BankLogic.copy = copy

--- `override` merged into a copy of `defaults`: maps key by key, lists and values replaced as a whole. A value of
--- another type than its default is dropped and named in `problems`. Keys without a default are kept when they
--- sit in an open map (business.jobs, reasons, recallGrade).
local OPEN_MAPS = { ["business.jobs"] = true, reasons = true, ["invoices.recallGrade"] = true }

local function merge(defaults, override, path, problems)
    local out = copy(defaults)
    if type(override) ~= "table" then return out end
    for key, value in pairs(override) do
        local here = path == "" and tostring(key) or (path .. "." .. tostring(key))
        local base = defaults[key]
        if base == nil then
            if OPEN_MAPS[path] then
                out[key] = copy(value)
            else
                problems[#problems + 1] = "unknown setting " .. here
            end
        elseif type(base) ~= type(value) and not (type(base) == "number" and tonumber(value)) and
            not (path == "business.default" or path:match("^business%.jobs")) then
            problems[#problems + 1] = ("setting %s: expected %s"):format(here, type(base))
        elseif type(base) == "table" and not isList(base) and not OPEN_MAPS[here] then
            out[key] = merge(base, value, here, problems)
        elseif type(base) == "number" then
            out[key] = tonumber(value)
        else
            out[key] = copy(value)
        end
    end
    return out
end

--- Branch entries that can be used: id, label and coords with x/y/z numbers; others are named in problems.
--- A teller position { x, y, z, h } or nil when missing or not a position.
function BankLogic.teller(t)
    if type(t) ~= "table" then return nil end
    local x, y, z = tonumber(t.x), tonumber(t.y), tonumber(t.z)
    if not (x and y and z) then return nil end
    return { x = x, y = y, z = z, h = (tonumber(t.h) or 0.0) % 360 }
end

local function cleanBranches(list, problems)
    local out, seen = {}, {}
    for i, b in ipairs(type(list) == "table" and list or {}) do
        local c = type(b) == "table" and b.coords
        local id = type(b) == "table" and BankLogic.text(b.id, 32)
        if id and not seen[id] and type(c) == "table" and tonumber(c.x) and tonumber(c.y) and tonumber(c.z) then
            seen[id] = true
            out[#out + 1] = {
                id = id,
                label = BankLogic.text(b.label, 64) or id,
                coords = { x = tonumber(c.x), y = tonumber(c.y), z = tonumber(c.z) },
                radius = math.max(0.5, math.min(10, tonumber(b.radius) or 2.0)),
                teller = BankLogic.teller(b.teller),
            }
        else
            problems[#problems + 1] = ("branch %d is invalid"):format(i)
        end
    end
    return out
end

--- Live settings from the file defaults and a revision (panel or the operator's file): returns the cleaned
--- settings and a list of problems. A revision never removes a required value: what is wrong keeps the default.
function BankLogic.settings(defaults, revision)
    local problems = {}
    local out = merge(defaults or {}, revision, "", problems)
    out.branches = cleanBranches(out.branches, problems)
    out.sharedAccountsPerPlayer = math.max(0, math.floor(tonumber(out.sharedAccountsPerPlayer) or 0))
    if out.priceSource ~= "auto" and out.priceSource ~= "config" and out.priceSource ~= "bridge" then
        problems[#problems + 1] = "priceSource must be auto, config or bridge"
        out.priceSource = "auto"
    end
    local inv = out.invoices
    if type(inv) == "table" then
        inv.autoCollectMinDays = math.max(0, tonumber(inv.autoCollectMinDays) or 0)
        if inv.autoCollectMinDays >= (tonumber(inv.legacyDays) or 14) then
            problems[#problems + 1] = "invoices.autoCollectMinDays must be below invoices.legacyDays"
            inv.autoCollectMinDays = (tonumber(inv.legacyDays) or 14) > 1 and 1 or 0
        end
    end
    if out.garnish and not out.garnish.job then out.garnish.enabled = false end
    local t = type(out.teller) == "table" and out.teller or {}
    out.teller = { enabled = t.enabled ~= false, model = BankLogic.text(t.model, 64) or "ig_bankman",
        scenario = type(t.scenario) == "string" and t.scenario:sub(1, 64) or "" }
    return out, problems
end

--- The readable reason of a booking that did not come from the bank: the text of the resource, else of the
--- reason, else the reason itself. A bare technical id (one word, no mapping) is no reading for a player: it
--- becomes `fallback` when one is given, the id stays only in the log. Second result: true when the fallback was used.
function BankLogic.reasonText(map, resource, reason, fallback)
    map = type(map) == "table" and map or {}
    if reason and map[reason] then return map[reason], false end
    if resource and map[resource] then
        return reason and reason ~= "" and reason ~= resource and (map[resource] .. " · " .. reason) or map[resource], false
    end
    local raw = reason and reason ~= "" and reason or resource or "?"
    if fallback and fallback ~= "" and not raw:find("%s") then return fallback, true end
    return raw, false
end

return BankLogic
