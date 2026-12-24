-- Own ped or te_banking's teller at the delivery points of te_transport, outside of FiveM.
-- Start from the repository root: lua5.3 src/test/lua/te_transport_peds_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_transport/shared/peds.lua")
local P = TransportPeds

local transport = dofile("te_transport/config.default.lua")
local banking = dofile("te_banking/config/config.default.lua")
local points = transport.DeliveryPoints

local function kinds(steps)
    local out = {}
    for _, s in ipairs(steps) do out[#out + 1] = s.kind .. ":" .. s.id end
    return table.concat(out, " ")
end

-- the shipped defaults: te_banking's tellers as te_banking reports them
local tellers, entity = {}, 100
for _, branch in ipairs(banking.settings.branches) do
    entity = entity + 1
    tellers[branch.id] = { entity = entity, x = branch.teller.x, y = branch.teller.y, z = branch.teller.z, h = branch.teller.h }
end
local plan = P.plan(points, tellers)
local shared = 0
for _ in pairs(plan) do shared = shared + 1 end
check(shared == 6 and plan.fleeca_legion == tellers.legion.entity and plan.blaine_savings == tellers.paleto.entity,
    "defaults: six delivery points share te_banking's teller")
check(plan.pacific == nil, "defaults: Pacific Standard (different counter) keeps its own ped")

check(next(P.plan(points, nil)) == nil and next(P.plan(points, {})) == nil, "without te_banking or tellers: every point has an own ped")

local near = { { id = "a", coords = { x = 0, y = 0, z = 0 } }, { id = "b", coords = { x = 10, y = 0, z = 0 } } }
check(P.plan(near, { t = { entity = 7, x = 2.9, y = 0, z = 0 } }).a == 7, "a teller within 3 m is shared")
check(P.plan(near, { t = { entity = 7, x = 3.2, y = 0, z = 0 } }).a == nil, "a teller further than 3 m is not")
check(P.plan(near, { t = { entity = 7 } }).a == nil and P.plan(near, { t = "x" }).a == nil, "broken entries are ignored")
local two = P.plan(near, { t1 = { entity = 7, x = 1, y = 0, z = 0 }, t2 = { entity = 8, x = 0.5, y = 0, z = 0 } })
check(two.a == 8 and two.b == nil, "two tellers at one point: the closer one")

-- start without te_banking: every point spawns its own ped
local state = { own = {}, shared = {} }
check(kinds(P.steps(near, {}, state)) == "spawn:a spawn:b", "start without te_banking: own peds")
state.own = { a = 1, b = 2 }
check(#P.steps(near, {}, state) == 0, "nothing changed, nothing to do")

-- te_banking starts later: the own ped goes before the options move onto the teller
local steps = P.steps(near, { a = 7 }, state)
check(kinds(steps) == "deleteOwn:a share:a" and steps[1].entity == 1 and steps[2].entity == 7,
    "te_banking starts after te_transport: own ped deleted, then shared")
state = { own = { b = 2 }, shared = { a = 7 } }

-- te_banking rebuilds (new revision): the options move from the old ped to the new one, no own ped in between
check(kinds(P.steps(near, { a = 9 }, state)) == "unshare:a share:a", "a rebuild of te_banking moves the options to the new teller")
check(#P.steps(near, { a = 7 }, state) == 0, "the same teller again: nothing to do")

-- te_banking stops (or its tellers are switched off): our options leave the teller, the own ped comes back
check(kinds(P.steps(near, {}, state)) == "unshare:a spawn:a", "te_banking stops: unshared, own ped again")

-- te_banking already runs when te_transport starts: no own ped where a teller stands
check(kinds(P.steps(near, { a = 7 }, { own = {}, shared = {} })) == "share:a spawn:b",
    "te_transport starts after te_banking: shared at once, own ped only where no teller stands")

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
