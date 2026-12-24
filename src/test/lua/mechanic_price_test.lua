-- te_mechanic's catalog price and the charged amount come from the same rule: Billing.quote (the catalog total and
-- the order price) must equal Billing.outstanding (the invoice) for a customer, an employee (purchase price), a
-- regular customer with a discount, and with the rush surcharge.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_price_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

Log = setmetatable({}, { __index = function() return function() end end }) -- luacheck: ignore 111
function L(key) return key end -- luacheck: ignore 111
function HasLocale() return false end -- luacheck: ignore 111

local source = assert(io.open("te_mechanic/config/config.default.lua")):read("*a")
Config = assert(load(source, "config", "t", {}))() -- luacheck: ignore 111

dofile("te_mechanic/shared/const.lua")
dofile("te_mechanic/shared/variant.lua")
dofile("te_mechanic/shared/classes.lua")
dofile("te_mechanic/shared/pricing.lua")
Tuning = { Feature = { CONTROLUNIT = "controlunit", NEON = "neon" } } -- luacheck: ignore 111
dofile("te_mechanic/shared/order.lua")
dofile("te_mechanic/server/workshop/billing.lua")

-- A few services with and without parts, from the default settings.
local candidates = {}
for _, group in pairs(Config.Services) do
    for id, service in pairs(group) do
        if (service.price or 0) > 0 and not service.variants and not service.perUnit then
            candidates[#candidates + 1] = id
        end
    end
end
table.sort(candidates)
local services = { table.unpack(candidates, 1, 4) }
check(#services == 4, "four services from the defaults: " .. table.concat(services, ", "))

local customerDiscount
Billing.discountFor = function() return customerDiscount end

local function invoice(rush)
    local steps = Order.buildSteps(services, {}, 0)
    for _, step in ipairs(steps) do step.state = Const.StepState.DONE end
    local order = { customer = "char1:abc", workshop = "mechanic", plate = "TE 1", rush = rush and 1 or 0, steps = steps }
    return Billing.outstanding(order, 80000, 0)
end

for _, case in ipairs({
    { name = "customer", discount = nil },
    { name = "employee", discount = "employee" },
    { name = "regular customer", discount = "regular" },
    { name = "agreed rate", discount = 15 },
}) do
    for _, rush in ipairs({ false, true }) do
        customerDiscount = case.discount
        local total, quote = Billing.quote("char1:abc", "mechanic", "TE 1", services, 80000, 0, rush)
        local charged = invoice(rush)
        check(total == charged, ("%s%s: preview %s = charged %s"):format(case.name, rush and " with rush" or "",
            tostring(total), tostring(charged)))
        if case.discount then
            check(quote.retail > total, case.name .. ": the normal price is shown above the reduced one")
        end
    end
end

customerDiscount = "employee"
local _, quote = Billing.quote("char1:abc", "mechanic", "TE 1", services, 80000, 0, false)
check(quote.atCost == true and quote.discountKind == "employee", "employee: marked as purchase price")

-- The estimate (Billing.depositFor) and the bill have to name the same sum, also for a towed car: the fee has no service.
Billing.fleetJobOf = function() return nil end
for _, case in ipairs({
    { name = "customer", discount = nil },
    { name = "employee", discount = "employee" },
    { name = "regular customer", discount = "regular" },
    { name = "employee with a granted discount", discount = "employee", granted = 100 },
}) do
    customerDiscount = case.discount
    local steps = Order.buildSteps(services, {}, 0)
    for _, step in ipairs(steps) do step.state = Const.StepState.DONE end
    table.insert(steps, 1, Order.towStep(2500))
    local order = { customer = "char1:abc", workshop = "mechanic", plate = "TE 1", rush = 0, steps = steps,
        discount = case.granted }

    local _, estimate = Billing.depositFor(order, 80000, 0)
    local bill = Billing.outstanding(order, 80000, 0)
    check(estimate == bill, ("%s, towed: estimate %s = bill %s"):format(case.name, estimate, bill))

    if not case.granted then
        local created = Billing.quote("char1:abc", "mechanic", "TE 1", services, 80000, 0, false, 2500)
        check(created == estimate, case.name .. ", towed: the price of the order is the estimate")

        -- A deposit is money paid, not work that gets cheaper: together it is what he agreed to.
        order.deposit = 200
        check(Billing.outstanding(order, 80000, 0) + 200 == estimate, case.name .. ": deposit and bill add up to the estimate")
        order.approved, order.price = estimate, estimate
        Repository = { approved = function(o) return o.approved end } -- luacheck: ignore 111
        check(Billing.chargeable(order, Billing.outstanding(order, 80000, 0)) == estimate - 200,
            case.name .. ": the agreed estimate can be billed")
    end
end

customerDiscount = nil
local towOnly = { customer = "char1:abc", workshop = "mechanic", plate = "TE 1", rush = 0, steps = { Order.towStep(2500) } }
for _, due in ipairs({ true, false }) do
    Config.Pricing.towingFeeOnDecline = due
    local _, estimate = Billing.depositFor(towOnly, 80000, 0)
    check(estimate == (due and 2500 or 0) and estimate == Billing.outstanding(towOnly, 80000, 0),
        "only towed, fee without repair " .. (due and "due" or "waived") .. ": " .. estimate)
end

-- The order names the chameleon paint, whichever game build numbered it.
local chameleon = { variants = Variant.Kind.CHAMELEON }
check(Variant.describe(chameleon, { color = 228 }) == "variant.chameleon_6", "chameleon 228 is paint 6")
check(Variant.describe(chameleon, { color = 161 }) == "variant.chameleon_1", "chameleon 161 is paint 1 on older builds")
check(Variant.describe(chameleon, { color = 200 }) == "variant.chameleon_index", "an unknown index keeps its number")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
