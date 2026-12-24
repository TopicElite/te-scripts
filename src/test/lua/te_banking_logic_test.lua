-- Rules of te_banking outside of FiveM: shared/logic.lua is plain Lua, the defaults are plain data.
-- Start from the repository root: lua5.3 src/test/lua/te_banking_logic_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_banking/shared/logic.lua")
local L = BankLogic
local defaults = dofile("te_banking/config/config.default.lua")

-- amounts
check(L.amount("250") == 250 and L.amount(0) == nil and L.amount(-5) == nil and L.amount(1.5) == nil
    and L.amount("x") == nil and L.amount(0 / 0) == nil and L.amount(math.huge) == nil, "amount: whole and above 0")
check(L.amount(100, 99) == nil and L.amount(99, 99) == 99, "amount: upper limit")

-- account numbers
check(L.cleanIban(" te 12-ab ") == "TE12-AB" and L.cleanIban("TE!1") == nil and L.cleanIban("AB") == nil,
    "iban: cleaned, only A-Z 0-9 -")
check(L.customIban("MY-BANK", 6, 20) == "MY-BANK" and L.customIban("-BANKX", 6, 20) == nil
    and L.customIban("SHORT", 6, 20) == nil and L.customIban(("A"):rep(21), 6, 20) == nil, "iban: chosen number rules")
local seq = 0
local function counter() seq = seq + 1 return seq end
local iban = L.randomIban("TE", 8, counter)
check(#iban == 10 and iban:sub(1, 2) == "TE" and not iban:find("[^A-Z0-9]"), "iban: random with prefix")
check(L.businessIban("TB", " Police ") == "TBPOLICE" and L.jobKey(" Police ") == "police", "iban: business from job, any case")

-- credit score
check(L.clampScore(1200) == 1000 and L.clampScore(-3) == 0, "score: 0 to 1000")
local grades = defaults.settings.score.grades
check(L.grade(950, grades) == "A+" and L.grade(800, grades) == "A" and L.grade(10, grades) == "F", "score: grades")
check(L.depositBonusDue(nil, 100, 60) and not L.depositBonusDue(100, 200, 60) and L.depositBonusDue(100, 3700, 60),
    "score: deposit bonus cooldown")

-- rights on business accounts
local business = { default = { view = "boss", deposit = "boss", withdraw = "boss", invoice = 0, payInvoices = "boss" },
    jobs = { police = { view = 3, deposit = 0, withdraw = "boss" } } }
local r = L.businessRights(business, "POLICE", 1, false)
check(r.deposit and r.view and not r.withdraw and r.invoice, "rights: per job, depositing grants view")
r = L.businessRights(business, "police", 4, false)
check(r.view and not r.withdraw and not r.payInvoices, "rights: grade, boss-only stays closed")
r = L.businessRights(business, "mechanic", 0, true)
check(r.view and r.withdraw and r.payInvoices, "rights: boss gets the default rights")
r = L.businessRights(business, "mechanic", 2, false)
check(r.invoice and not r.view and not r.withdraw, "rights: sending invoices does not open balance and statement")
business.without = { "Unemployed" }
r = L.businessRights(business, "unemployed", 0, true)
check(not r.view and not r.invoice, "rights: a job that is no business has none")
check(L.listed({ "Police", "ambulance" }, "police") and not L.listed({ "doj" }, "police"), "jobs: listed in any case")
check(L.mapped({ Police = 2 }, "police") == 2 and L.mapped({}, "police") == nil, "jobs: mapped grade")

-- PIN
check(L.validPin("1234", "0000") and not L.validPin("0000", "0000") and not L.validPin("12a4", "0000")
    and not L.validPin("12345", "0000"), "pin: four digits, not the start PIN")
local calls = 0
local pin = L.randomPin("0000", function() calls = calls + 1 return calls == 1 and 1 or 1235 end)
check(pin == "1234", "pin: start PIN is never generated")

-- due dates, penalty, standing orders
local DAY = 86400
local now = os.time({ year = 2026, month = 12, day = 22, hour = 1 })
local tonight = os.time({ year = 2026, month = 12, day = 22, hour = 23, min = 59, sec = 59 })
check(L.dueAt("2026-12-22", now, 90) == tonight and L.dueAt(L.dayStart(now), now, 90) == tonight and L.dueAt(tonight, now, 90) == tonight,
    "invoice: due on a day means the end of that day")
check(L.dueAt("2027-03-22", now, 90) and not L.dueAt("2027-03-23", now, 90) and not L.dueAt("2026-12-21", now, 90)
    and not L.dueAt(now - DAY, now, 90), "invoice: due today to maxDays")
check(L.dateText(L.dueAt("2027-01-31", now, 90)) == "2027-01-31" and not L.dueAt("2027-02-30", now, 90)
    and not L.dueAt(nil, now, 90) and not L.dueAt(1e300, now, 90), "invoice: only real dates")
local today = L.day(now)
check(L.day(tonight) == today and L.day(tonight + 1) == today + 1, "invoice: a day ends at midnight of the server")
check(L.penaltyDue(tonight - DAY, nil, now) and not L.penaltyDue(tonight - DAY, today, now)
    and L.penaltyDue(tonight - DAY, today - 1, now) and not L.penaltyDue(tonight, nil, now), "invoice: penalty once a day when overdue")
check(L.nextRun(now - 10 * DAY, 7, now) == now + 4 * DAY and L.nextRun(now, 1, now) == now + DAY,
    "orders: next run after now in whole intervals")
check(L.interval(1) == 1 and L.interval(365) == 365 and L.interval(0) == nil and L.interval(366) == nil, "orders: interval")

-- garnishment
check(L.garnishAmount("full", 500, 300, 0, 0) == 300 and L.garnishAmount("full", 500, 900, 0, 0) == 500,
    "garnish: full up to invoice and balance")
check(L.garnishAmount("partial", 500, 1200, 1000, 0) == 200 and L.garnishAmount("partial", 500, 800, 1000, 0) == 0,
    "garnish: partial above the protected amount")
check(L.garnishAmount("free", 500, 300, 0, 400) == 300 and L.garnishAmount("free", 500, 900, 0, 50) == 50,
    "garnish: free capped by invoice and balance")
check(L.garnishAmount("other", 500, 900, 0, 50) == 0, "garnish: unknown mode takes nothing")

-- live settings
local s, problems = L.settings(defaults.settings, nil)
check(#problems == 0 and #s.branches == #defaults.settings.branches and s.priceSource == "auto", "settings: defaults are valid")
s, problems = L.settings(defaults.settings, { fees = { card = 50 }, business = { jobs = { mechanic = { withdraw = 2 } } },
    reasons = { myshop = "Shop" } })
check(#problems == 0 and s.fees.card == 50 and s.fees.pinChange == defaults.settings.fees.pinChange
    and s.business.jobs.mechanic.withdraw == 2 and s.reasons.myshop == "Shop", "settings: revision merged key by key")
s, problems = L.settings(defaults.settings, { fees = { card = "cheap" }, unknown = 1, priceSource = "x" })
check(#problems == 3 and s.fees.card == defaults.settings.fees.card and s.priceSource == "auto",
    "settings: wrong values keep the default and are named")
s, problems = L.settings(defaults.settings, { invoices = { autoCollectMinDays = 14 } })
check(#problems == 1 and s.invoices.autoCollectMinDays == 1, "settings: a minimum term beyond the collection window is refused")
s, problems = L.settings(defaults.settings, { branches = { { id = "a", coords = { x = 1, y = 2, z = 3 } }, { id = "b" } } })
check(#s.branches == 1 and s.branches[1].label == "a" and #problems == 1, "settings: invalid branches are dropped")

-- bank employees behind the counter
s = L.settings(defaults.settings, nil)
local allTellers = true
for _, b in ipairs(s.branches) do
    local t = b.teller
    -- behind the counter: the customer point lies 1-3 m in front of the employee, in his heading
    local fx, fy = -math.sin(math.rad(t and t.h or 0)), math.cos(math.rad(t and t.h or 0))
    local dx, dy = b.coords.x - (t and t.x or 0), b.coords.y - (t and t.y or 0)
    local ahead = dx * fx + dy * fy
    if not t or ahead < 1.0 or ahead > 3.0 or math.abs(dx * fy - dy * fx) > 1.2 then
        allTellers = false
        io.write("     teller of " .. b.id .. " is not behind the counter\n")
    end
end
check(allTellers, "settings: every default branch has an employee facing its customer point")
check(s.teller.enabled == true and s.teller.model == "ig_bankman", "settings: employees on by default")
check(L.teller({ x = 1, y = 2 }) == nil and L.teller({ x = 1, y = 2, z = 3, h = 370 }).h == 10, "teller: needs x/y/z, heading wraps")
s = L.settings(defaults.settings, { teller = { enabled = false } })
check(s.teller.enabled == false and s.teller.model == "ig_bankman", "settings: employees can be turned off")

-- reasons of outside bookings
local map = { ["qb-core"] = "Bank", salary = "Salary" }
check(L.reasonText(map, "qb-core", "salary") == "Salary" and L.reasonText(map, "qb-core", "shop") == "Bank · shop"
    and L.reasonText(map, "myres", "fuel") == "fuel" and L.reasonText(map, "myres", nil) == "myres", "reasons: mapped text")
check(L.reasonText(map, "myres", "fuel_station", "Other booking") == "Other booking"
    and L.reasonText(map, "myres", "Fuel at the pump", "Other booking") == "Fuel at the pump"
    and L.reasonText(map, "qb-core", "salary", "Other booking") == "Salary", "reasons: a bare id becomes the fallback")
check(select(2, L.reasonText(map, "myres", "fuel_station", "Other booking")) == true
    and select(2, L.reasonText(map, "qb-core", "salary", "Other booking")) == false, "reasons: tells when the fallback was used")

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
