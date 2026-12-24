-- Rules of te_sellshop outside of FiveM: merchant list, basket, opening hours, jobs, limits, lots and the plan of a
-- sale. Start from the repository root: lua5.3 src/test/lua/te_sellshop_rules_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_sellshop/shared/rules.lua")
local R = SellshopRules

-- the default config is plain data and every merchant in it is valid
local source = assert(io.open("te_sellshop/config/config.default.lua")):read("a")
local config = load(source, "config.default.lua", "t", {})()
local merchants, problems = R.normalizeMerchants(config.merchants)
check(#problems == 0 and #merchants == #config.merchants, "default config: every merchant valid")

local function merchant(extra)
    local m = { id = "m1", label = "Buyer", coords = { 1, 2, 3, 90 }, ped = { model = "a_m_m_business_01" },
        items = { { item = "gold", price = 10 } } }
    for k, v in pairs(extra or {}) do m[k] = v end
    return m
end

local m = R.normalizeMerchant(merchant())
check(m and m.account == "cash" and m.coords.h == 90 and m.enabled, "merchant: defaults, coords from an array")
check(R.normalizeMerchant(merchant({ id = "bad id" })) == nil, "merchant: id with a space refused")
check(R.normalizeMerchant(merchant({ account = "gold" })) == nil, "merchant: unknown account refused")
check(R.normalizeMerchant(merchant({ items = {} })) == nil, "merchant: buys nothing refused")
check(R.normalizeMerchant(merchant({ items = { { item = "gold", price = 1 }, { item = "gold", price = 2 } } })) == nil,
    "merchant: item twice refused")
check(R.normalizeMerchant(merchant({ items = { { item = "gold", price = -1 } } })) == nil, "merchant: negative price refused")
check(R.normalizeMerchant(merchant({ hours = { from = 5, to = 5 } })) == nil, "merchant: hours from = to refused")
check(R.normalizeMerchant(merchant({ limit = { amount = 0 } })) == nil, "merchant: limit 0 refused")
local _, twice = R.normalizeMerchants({ merchant(), merchant() })
check(#twice == 1, "merchants: an id used twice is a problem")
local public = R.publicMerchant(m)
check(public.items == nil and public.jobs == nil and public.label == "Buyer", "public merchant: no prices or rules")

-- basket
local basket = R.cleanBasket({ { item = "gold", amount = 2 }, { item = "gold", amount = 3 }, { item = "iron", amount = 0 } }, 10, 4)
check(basket and basket.gold == 4 and basket.iron == nil, "basket: duplicates added and capped, zero dropped")
check(select(2, R.cleanBasket({ { item = "gold", amount = 1.5 } }, 10, 100)) == "amount", "basket: fraction refused")
check(select(2, R.cleanBasket({ { item = "gold", amount = -1 } }, 10, 100)) == "amount", "basket: negative refused")
check(select(2, R.cleanBasket({ { item = "x y", amount = 1 } }, 10, 100)) == "item", "basket: invalid item refused")
check(select(2, R.cleanBasket({ { item = "a", amount = 1 }, { item = "b", amount = 1 } }, 1, 100)) == "lines", "basket: too many lines")
check(select(2, R.cleanBasket({}, 10, 100)) == "empty", "basket: empty")

-- opening hours and jobs
check(R.isOpen({ from = 8, to = 20 }, 9 * 60) and not R.isOpen({ from = 8, to = 20 }, 21 * 60), "hours: day window")
check(R.isOpen({ from = 22, to = 5 }, 23 * 60) and R.isOpen({ from = 22, to = 5 }, 60) and not R.isOpen({ from = 22, to = 5 }, 12 * 60),
    "hours: window over midnight")
check(R.isOpen({ from = 8, to = 20 }, nil), "hours: unknown minute counts as open")
local rules = R.normalizeMerchant(merchant({ jobs = { allow = { police = 2 }, deny = { "ambulance" } } })).jobs
check(R.jobAllowed(rules, { name = "police", grade = 2 }) and not R.jobAllowed(rules, { name = "police", grade = 1 }),
    "jobs: minimum grade")
check(not R.jobAllowed(rules, { name = "mechanic", grade = 5 }), "jobs: not on the allow list")
local deny = R.normalizeMerchant(merchant({ jobs = { deny = { "police" } } })).jobs
check(not R.jobAllowed(deny, { name = "police", grade = 0 }) and R.jobAllowed(deny, { name = "taxi", grade = 0 }), "jobs: deny list")
check(not R.jobAllowed({ deny = { ballas = true } }, { name = "taxi", grade = 0 }, { name = "ballas", grade = 0 })
    and R.jobAllowed({ deny = { ballas = true } }, { name = "taxi", grade = 0 }, nil), "jobs: a denied gang refuses")
check(R.jobAllowed({ deny = {}, allow = { vagos = 1 } }, { name = "unemployed", grade = 0 }, { name = "vagos", grade = 1 })
    and not R.jobAllowed({ deny = {}, allow = { vagos = 1 } }, { name = "unemployed", grade = 0 }, { name = "vagos", grade = 0 }),
    "jobs: an allowed gang with the grade admits")

-- windows, money, dynamic prices
check(R.windowStart("hour", 7200 + 59) == 7200 and R.windowStart("day", 86400 * 3 + 5) == 86400 * 3, "limit windows")
check(R.money(12.99) == 12 and R.money(-3) == 0, "money: whole units, never negative")
check(R.dynamicFactor(100, { enabled = true, dropPerUnit = 0.01, floor = 0.5 }) == 0.5, "dynamic: floor")
check(R.dynamicFactor(10, { enabled = true, dropPerUnit = 0.01, floor = 0.5 }) == 0.9, "dynamic: drop per piece")
check(R.dynamicFactor(10, { enabled = false }) == 1, "dynamic: off")
check(math.abs(R.decay(8, 60, 60) - 4) < 1e-9, "dynamic: half-life")

-- lots
local slots = {
    { slot = 1, name = "gold", count = 3, metadata = { durability = 50 } },
    { slot = 2, name = "gold", count = 5 },
    { slot = 3, name = "iron", count = 9 },
    { slot = 4, name = "gold", count = 2, metadata = { serial = "X" } },
}
local plain = R.lots("gold", slots, nil, "plain", {})
check(#plain == 1 and plain[1].slot == 2, "lots plain: only slots without metadata")
check(#R.lots("gold", slots, nil, "plain", { durability = true }) == 2, "lots plain: ignored keys do not count")
local worn = R.lots("gold", slots, nil, "durability", {})
check(#worn == 3 and worn[#worn].factor == 0.5, "lots durability: worn pieces last")
local counted = R.lots("gold", nil, 7, "plain", {})
check(#counted == 1 and counted[1].count == 7 and counted[1].slot == nil, "lots: plain count without slots")

-- plan
local plan = R.plan({
    { item = "gold", wanted = 6, unitPrice = 10, lots = worn, itemLeft = nil },
    { item = "iron", wanted = 4, unitPrice = 3, lots = R.lots("iron", slots, nil, "any", {}), itemLeft = 2 },
}, nil)
check(plan.count == 8 and plan.lines[1].count == 6 and plan.lines[2].count == 2, "plan: min of wanted, owned and limit")
check(plan.total == 6 * 10 + 2 * 3, "plan: total from the full-price lots")
local full = R.plan({ { item = "gold", wanted = 5, unitPrice = 10, lots = plain } }, nil)
check(full.total == 50 and #full.lines[1].takes == 1 and full.lines[1].takes[1].slot == 2, "plan: takes the right slot")
local capped = R.plan({
    { item = "a", wanted = 5, unitPrice = 1, lots = { { count = 5, factor = 1 } } },
    { item = "b", wanted = 5, unitPrice = 1, lots = { { count = 5, factor = 1 } } },
}, 7)
check(capped.count == 7 and capped.lines[2].count == 2, "plan: merchant limit shared by the lines")
check(R.plan({ { item = "a", wanted = 5, unitPrice = 1, lots = {} } }, nil).count == 0, "plan: nothing owned, nothing taken")
local mixed = R.plan({ { item = "gold", wanted = 5, unitPrice = 10, lots = worn } }, nil)
check(mixed.total == 5 * 10, "plan: best lots first (full price before worn)")

-- price check
check(R.priceChanged({ gold = 10 }, "gold", 9) and not R.priceChanged({ gold = 10 }, "gold", 10)
    and not R.priceChanged({}, "gold", 9), "price changed only against a shown price")

check(R.ownedAny({ { name = "fish", count = 2, metadata = { serial = "x" } } }, "fish") == true
    and R.ownedAny({ { name = "fish", count = 0 } }, "fish") == false and R.ownedAny(nil, "fish") == false,
    "ownedAny sees the item with or without metadata")

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
