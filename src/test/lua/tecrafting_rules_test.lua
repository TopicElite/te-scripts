-- Rules of te_crafting outside of FiveM: catalog checks, access, order plans, limits, success roll and the queue
-- clock (pause, resume, catch up after downtime).
-- Start from the repository root: lua5.3 src/test/lua/tecrafting_rules_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_crafting/shared/rules.lua")
local R = CraftRules

local raw = {
    limits = { active = 2, total = 3 },
    categories = {
        food = { label = "Food" },
        guns = { label = "Guns", jobs = { "armorer" } },
        ["bad id!"] = { label = "x" },
    },
    recipes = {
        sandwich = {
            category = "food", item = "sandwich", min = 1, max = 5, duration = 10,
            ingredients = { { item = "bread", count = 2 }, { item = "knife", count = 0 } },
            variants = { { id = "single" }, { id = "double", item = "sandwich", count = 2, duration = 15 } },
        },
        pistol = { category = "guns", item = "pistol", duration = 60, chance = 50,
            ingredients = { { item = "steel", count = 3 } } },
        broken = { category = "nope", item = "x", duration = 1 },
        negative = { category = "food", item = "x", duration = 1, ingredients = { { item = "a", count = -1 } } },
        badrange = { category = "food", item = "x", duration = 1, min = 3, max = 2 },
    },
    workbenches = {
        kitchen = { label = "Kitchen", coords = { x = 1, y = 2, z = 3 }, categories = { "food", "ghost" },
            jobs = { chef = 2 }, blockedJobs = { "police" }, noCrime = true, tool = "apron" },
        armory = { coords = { 1, 2, 3 }, categories = { "guns" }, extraRecipes = { "sandwich" }, background = true },
        nowhere = { categories = { "food" } },
    },
}

local catalog, problems = R.cleanCatalog(raw)
local function hasProblem(part)
    for _, p in ipairs(problems) do if p:find(part, 1, true) then return true end end
    return false
end

-- catalog
check(catalog.limits.active == 2 and catalog.limits.total == 3, "limits kept")
check(catalog.categories.food and not catalog.categories["bad id!"], "invalid category id dropped")
check(catalog.recipes.sandwich and #catalog.recipes.sandwich.variants == 2, "recipe with two variants")
check(catalog.recipes.sandwich.variants[1].count == 1 and catalog.recipes.sandwich.variants[1].duration == 10,
    "variant inherits count and duration")
check(catalog.recipes.sandwich.variants[2].count == 2 and catalog.recipes.sandwich.variants[2].duration == 15,
    "variant overrides count and duration")
check(catalog.recipes.pistol.variants[1].id == "default", "recipe without variants gets one default variant")
check(not catalog.recipes.broken and hasProblem("recipe broken"), "unknown category reported")
check(catalog.recipes.negative and #catalog.recipes.negative.ingredients == 0 and hasProblem("ingredient a"),
    "negative ingredient count dropped and reported")
check(not catalog.recipes.badrange and hasProblem("recipe badrange"), "min above max reported")
check(catalog.workbenches.kitchen and #catalog.workbenches.kitchen.categories == 1 and hasProblem("ghost"),
    "unknown category of a workbench reported, rest kept")
check(catalog.workbenches.armory.coords.x == 1 and catalog.workbenches.armory.label == "armory", "list coords and id label")
check(not catalog.workbenches.nowhere and hasProblem("workbench nowhere"), "workbench without coords dropped")
check(catalog.workbenches.kitchen.jobs.chef == 2, "job map with minimum grade")
check(R.jobMap({ "chef", "cook" }).cook == 0, "job list means grade 0")
local fallback = R.cleanCatalog(nil)
check(fallback.limits.active == 5 and fallback.limits.total == 10 and next(fallback.workbenches) == nil, "empty catalog defaults")
check(R.cleanCatalog({ limits = { active = 8, total = 2 } }).limits.total == 8, "total never below active")
check(R.isEmpty({ workbenches = {} }) and not R.isEmpty(raw), "isEmpty")

-- access
local kitchen, armory = catalog.workbenches.kitchen, catalog.workbenches.armory
local chef = { jobs = { { name = "chef", grade = 2 } }, types = {} }
check(R.benchAccess(kitchen, chef) == true, "chef with grade 2 may")
local ok, why = R.benchAccess(kitchen, { jobs = { { name = "chef", grade = 1 } }, types = {} })
check(not ok and why == "job", "grade below minimum refused")
ok, why = R.benchAccess(kitchen, { jobs = { { name = "unemployed", grade = 0 }, { name = "chef", grade = 3 } }, types = {} })
check(ok, "multijob counts")
ok, why = R.benchAccess(kitchen, { jobs = { { name = "chef", grade = 3 }, { name = "police", grade = 0 } }, types = {} })
check(not ok and why == "blocked", "blocked job as multijob refused")
ok, why = R.benchAccess(kitchen, { jobs = { { name = "chef", grade = 3 }, { name = "ballas", grade = 0 } }, types = { ballas = "crime" } })
check(not ok and why == "crime", "crime type refused")
check(R.benchAccess(armory, { jobs = {}, types = {} }) == true, "open workbench without jobs")

-- recipes per workbench
local ids = R.benchRecipes(catalog, armory)
check(#ids == 2 and (ids[1] == "sandwich" or ids[2] == "sandwich"), "own recipe list adds to categories")
local usable = R.usableRecipes(catalog, armory, { jobs = {} })
check(#usable == 1 and usable[1] == "sandwich", "category jobs hide recipes")
check(#R.usableRecipes(catalog, armory, { jobs = { { name = "armorer", grade = 0 } } }) == 2, "category job opens it")

-- plans
local plan, reason = R.plan(catalog, "kitchen", "sandwich", "double", 3, chef)
check(plan and plan.consume.bread == 6 and plan.count == 6 and plan.seconds == 45, "plan multiplies per run")
check(plan and #plan.tools == 2, "tool ingredient and workbench tool are tools")
check(plan and plan.consume.knife == nil, "tool is not consumed")
plan, reason = R.plan(catalog, "kitchen", "sandwich", "double", 6, chef)
check(not plan and reason == "runs", "runs above max refused")
plan, reason = R.plan(catalog, "kitchen", "sandwich", "double", 1.5, chef)
check(not plan and reason == "runs", "fractional runs refused")
plan, reason = R.plan(catalog, "kitchen", "pistol", nil, 1, chef)
check(not plan and reason == "recipe", "recipe of another workbench refused")
plan, reason = R.plan(catalog, "kitchen", "sandwich", "triple", 1, chef)
check(not plan and reason == "variant", "unknown variant refused")
plan, reason = R.plan(catalog, "ghost", "sandwich", nil, 1, chef)
check(not plan and reason == "bench", "unknown workbench refused")
plan = R.plan(catalog, "armory", "pistol", nil, 1, { jobs = { { name = "armorer", grade = 0 } } })
check(plan and plan.variant.id == "default", "single variant chosen without an id")

plan = R.plan(catalog, "kitchen", "sandwich", "single", 2, chef)
local missing = R.missing(plan, { bread = 3, knife = 1, apron = 1 })
check(#missing == 1 and missing[1].item == "bread" and missing[1].need == 4, "missing ingredient listed")
missing = R.missing(plan, { bread = 4, knife = 1 })
check(#missing == 1 and missing[1].item == "apron", "missing tool listed")
check(#R.missing(plan, { bread = 4, knife = 1, apron = 1 }) == 0, "all there")

check(R.maxRuns(catalog.recipes.sandwich, { bread = 7, knife = 1 }) == 3, "max runs from ingredients")
check(R.maxRuns(catalog.recipes.sandwich, { bread = 99, knife = 1 }) == 5, "max runs capped at max")
check(R.maxRuns(catalog.recipes.sandwich, { bread = 7 }) == 0, "max runs 0 without tool")
check(R.maxRuns(catalog.recipes.sandwich, { bread = 7, knife = 1 }, "apron") == 0, "max runs 0 without workbench tool")

-- limits
local limits = { active = 2, total = 3 }
check(R.withinLimits({ { status = "running" } }, limits) == true, "below limits")
ok, why = R.withinLimits({ { status = "running" }, { status = "waiting" } }, limits)
check(not ok and why == "full_active", "active limit")
ok, why = R.withinLimits({ { status = "done" }, { status = "done" }, { status = "running" } }, limits)
check(not ok and why == "full_total", "total limit counts finished orders")

-- roll
check(R.roll(5, 100, function() return 0.99 end) == 5, "100 % never fails")
local seq = { 0.1, 0.9, 0.4, 0.6 }
local i = 0
check(R.roll(4, 50, function() i = i + 1 return seq[i] end) == 2, "roll per run")

-- clock
local function order(id, remaining, background)
    return { id = id, status = "waiting", remaining = remaining, background = background }
end
local done = {}
local function finish(o) done[#done + 1] = o.id end

local q = { order(1, 10), order(2, 5) }
local near = true
local may = function(o) return o.background or near end
R.advance(q, 100, may, finish)
check(q[1].status == "running" and q[1].startedAt == 100 and q[2].status == "waiting", "first order starts")
near = false
R.advance(q, 104, may, finish)
check(q[1].startedAt == nil and q[1].remaining == 6, "leaving range pauses with remaining")
check(R.left(q[1], 500) == 6, "paused clock stands")
R.advance(q, 200, may, finish)
check(q[1].remaining == 6, "still paused away")
near = true
R.advance(q, 300, may, finish)
check(q[1].startedAt == 300, "back in range resumes")
R.advance(q, 306, may, finish)
check(q[1].status == "done" and done[1] == 1, "finishes")
check(q[2].status == "running" and q[2].startedAt == 306, "next starts at the end of the previous")

done = {}
local bg = { order(1, 10, true), order(2, 20, true), order(3, 30, true) }
bg[1].status, bg[1].startedAt = "running", 1000
R.advance(bg, 1035, may, finish)
check(#done == 2 and bg[3].status == "running" and bg[3].startedAt == 1030, "background queue catches up after downtime")
check(R.left(bg[3], 1035) == 25, "remaining of the caught-up order")

done = {}
near = false
local mixed = { order(1, 10, true), order(2, 10, false) }
mixed[1].status, mixed[1].startedAt = "running", 0
R.advance(mixed, 50, may, finish)
check(mixed[1].status == "done" and mixed[2].status == "running" and mixed[2].startedAt == nil and mixed[2].remaining == 10,
    "order of a range workbench waits paused after a background order")

check(R.head({ { status = "done" }, { status = "waiting", id = 9 } }).id == 9, "head skips finished orders")

-- recipe lists, time modes, pickup, marker, image, notices
do
    local c2, p2 = R.cleanCatalog({
        categories = { food = { label = "Food", image = "bread" }, guns = { label = "Guns", jobs = { "armorer" } } },
        recipes = {
            sandwich = { category = "food", item = "sandwich", duration = 10, image = "https://example.org/s.png" },
            soup = { category = "food", item = "soup", duration = 10, image = "not a name!" },
            pistol = { category = "guns", item = "pistol", duration = 60, chance = 50 },
        },
        workbenches = {
            snack = { coords = { x = 1, y = 2, z = 3 }, categories = { "food" }, onlyRecipes = { "soup" },
                extraRecipes = { "pistol" }, time = "offline", collect = "anywhere", marker = true },
            old = { coords = { x = 1, y = 2, z = 3 }, categories = { "food" }, recipes = { "soup" }, time = "later",
                collect = "far", background = true },
        },
    })
    local snack = c2.workbenches.snack
    local list = R.benchRecipes(c2, snack)
    check(#list == 2 and list[1] == "soup" and list[2] == "pistol" or (#list == 2 and list[1] == "pistol"),
        "onlyRecipes limits the categories, extraRecipes adds")
    check(snack.time == "offline" and not snack.background and snack.collect == "anywhere", "time and collect kept")
    check(snack.marker and snack.marker.type == 25 and snack.marker.colour[4] == 140, "marker defaults")
    local old = c2.workbenches.old
    check(old.time == "always" and old.background and old.collect == nil, "background maps to always, bad values fall back")
    check(#R.benchRecipes(c2, old) == 2, "ambiguous recipes list is not used")
    local joined = table.concat(p2, "\n")
    check(joined:find("recipes is ambiguous") and joined:find("time must be") and joined:find("collect must be"),
        "bad bench fields reported")
    check(c2.recipes.sandwich.image == "https://example.org/s.png" and c2.recipes.soup.image == nil, "recipe image checked")
    local notices = R.notices(c2)
    check(#notices == 2 and notices[1]:find("pistol") and notices[2]:find("guns"), "notices name chance and category jobs")
end

if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all passed\n")
