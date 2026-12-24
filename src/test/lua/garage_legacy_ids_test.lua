-- Old German garage ids of te_garage outside of FiveM: which ones move to the English ids and the UPDATE for it.
-- An id the operator still has in Config.Garages stays theirs.
-- Start from the repository root: lua5.3 src/test/lua/garage_legacy_ids_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_garage/server/legacy_ids.lua")

local function find(plan, from)
    for _, p in ipairs(plan) do
        if p.from == from then return p end
    end
    return nil
end

local mapped = 0
for _ in pairs(GarageLegacyIds.MAP) do mapped = mapped + 1 end
check(mapped == 13, "thirteen old ids are known")

-- The shipped example only has the English ids: every old id moves.
local example = { airport = {}, city = {}, port = {}, car_park = {} }
local plan = GarageLegacyIds.plan(example)
check(#plan == mapped, "example garages: every old id moves")
check(find(plan, "flughafen") and find(plan, "flughafen").to == "airport", "flughafen -> airport")
check(find(plan, "stadt").to == "city" and find(plan, "parkhaus").to == "car_park", "stadt -> city, parkhaus -> car_park")
check(plan[1].from < plan[2].from, "plan is sorted")

-- A panel-generated or own file still using an old id: that one stays, the others move.
local own = { flughafen = { label = "Airport" }, city = {} }
plan = GarageLegacyIds.plan(own)
check(find(plan, "flughafen") == nil, "old id still in Config.Garages stays untouched")
check(#plan == mapped - 1 and find(plan, "stadt") ~= nil, "the other old ids still move")

-- Every old id configured: nothing to do, no statement.
local all = {}
for from in pairs(GarageLegacyIds.MAP) do all[from] = {} end
plan = GarageLegacyIds.plan(all)
check(#plan == 0, "all old ids configured: nothing moves")
check(GarageLegacyIds.statement("`owned_vehicles`", plan) == nil, "empty plan: no statement")
check(#GarageLegacyIds.plan(nil) == 0 and #GarageLegacyIds.plan({}) == 0, "no garages at all: nothing moves")
check(#GarageLegacyIds.plan(example, true) == 0, "a garage file failed to load: nothing moves")

-- The statement: one UPDATE, values only as parameters, IGNORE only when asked.
plan = { { from = "hafen", to = "port" }, { from = "stadt", to = "city" } }
local sql, params = GarageLegacyIds.statement("`owned_vehicles`", plan)
check(sql == "UPDATE `owned_vehicles` SET `garage_id` = CASE `garage_id` WHEN ? THEN ? WHEN ? THEN ? END"
    .. " WHERE `garage_id` IN (?, ?)", "UPDATE with CASE and IN")
check(table.concat(params, ",") == "hafen,port,stadt,city,hafen,stadt", "parameters in order")
sql = GarageLegacyIds.statement("`te_garage_hall_slots`", plan, true)
check(sql:sub(1, 14) == "UPDATE IGNORE ", "keyed tables use UPDATE IGNORE")
check(not sql:find("hafen", 1, true), "no value inside the SQL text")

if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all passed\n")
