-- te_garage's server-side checks for requests a client can send at will (te_garage/server/checks.lua):
-- each refusal next to the normal case that must still pass.
-- Start from the repository root: lua5.3 src/test/lua/garage_checks_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

dofile("te_garage/server/checks.lua")
local C = GarageChecks

-- where a player may take out or store
local garage = {
    coords = { x = 100.0, y = 100.0, z = 30.0 },
    spawn = { { x = 120.0, y = 100.0, z = 30.0, w = 90.0 }, { x = 140.0, y = 100.0, z = 30.0, w = 90.0 } },
}
local points = C.points(garage, { x = 90.0, y = 90.0, z = 30.0, w = 0.0 })
check(#points == 4, "points: marker, NPC override and both spawn points")
check(C.near(points, { x = 105.0, y = 100.0, z = 30.0 }, 25.0), "at the marker: allowed")
check(C.near(points, { x = 160.0, y = 100.0, z = 30.0 }, 25.0), "at the far spawn point (long row): allowed")
check(C.near(points, { x = 70.0, y = 75.0, z = 30.0 }, 25.0), "at the NPC standing apart: allowed")
check(not C.near(points, { x = 2000.0, y = -300.0, z = 30.0 }, 25.0), "across the map: refused")
check(not C.near(C.points(nil), { x = 100.0, y = 100.0, z = 30.0 }, 25.0), "unknown garage: refused")
check(not C.near(points, nil, 25.0), "no position: refused")

-- putting a freshly taken-out vehicle back ('ownership' / 'arrival')
local rec = { src = 7, unparkedAt = 1000, prepared = false }
check(C.problemReport(rec, 7, 9000, 27000), "the player who took it out, during preparation: allowed")
local ok, why = C.problemReport(rec, 8, 9000, 27000)
check(not ok and why == "not_spawner", "another player: refused")
ok, why = C.problemReport({ src = 7, unparkedAt = 1000, prepared = true }, 7, 9000, 27000)
check(not ok and why == "prepared", "already prepared (someone is driving it): refused")
ok, why = C.problemReport(rec, 7, 1000 + 60000, 27000)
check(not ok and why == "too_late", "long after taking out: refused")
ok, why = C.problemReport(nil, 7, 9000, 27000)
check(not ok and why == "not_tracked", "not one of ours: refused")
check(C.problemReport(rec, 7, 1000 + 26000, 27000), "a lagging report inside the window: allowed")

-- keys:apiGive
check(C.apiGive({}) == "give", "unsecured vehicle of another script (rental, job): key given")
check(C.apiGive({ managed = true, foreign = true }) == "give", "second occupant of such a vehicle: key given")
check(C.apiGive({ tracked = true }) == "refuse_tracked", "garage vehicle: refused")
check(C.apiGive({ inDb = true }) == "refuse_db", "vehicle from the vehicle table: refused")
check(C.apiGive({ managed = true }) == "refuse_secured", "secured by a server script (car theft target): refused")
check(C.apiGive({ managed = true, holdsKey = true }) == "has_key", "transport van of the own job: nothing to do")

-- state bag guard
check(C.keysWrite({ ["char:a"] = true }, { ["char:a"] = true }) == "keep", "keys as the server set them: kept")
check(C.keysWrite({ ["char:a"] = true }, { ["char:a"] = true, ["char:b"] = true }) == "revert", "added key: put back")
check(C.keysWrite(nil, { ["char:b"] = true }) == "revert", "keys on a vehicle the server never secured: put back")
check(C.keysWrite(nil, nil) == "keep", "cleared and nothing set: kept")
check(C.lockWrite(true, false) == "revert", "unlocking a locked vehicle through the bag: put back")
check(C.lockWrite(false, true) == "accept", "another resource locks its vehicle: accepted")
check(C.lockWrite(nil, false) == "accept", "vehicle without our lock: left alone")

-- condition when storing
local cond = C.parkCondition({ engine = 412.5, body = 600.0, fuel = 23 }, { engine = 1000, body = 1000, fuel = 100 })
check(cond.engine == 412.5 and cond.body == 600.0 and cond.fuel == 23, "client reports it as new: the server's values win")
cond = C.parkCondition({ engine = 1000.0, body = 1000.0 }, { fuel = 64.4 })
check(cond.engine == 1000.0 and cond.fuel == 64, "repaired at a workshop: stored repaired; fuel from the client without a fuel bag")
cond = C.parkCondition({}, { engine = 5000, body = -20, fuel = 400 })
check(cond.engine == 1000 and cond.body == 0 and cond.fuel == 100, "no entity: client values, clamped")
cond = C.parkCondition({}, {})
check(cond.engine == 1000.0 and cond.body == 1000.0 and cond.fuel == 100, "nothing known: defaults")

-- storing while chased
check(not C.chased("unemployed", { { job = "police" } }, {}), "no jobs configured: never blocked")
check(C.chased("unemployed", { { job = "police" } }, { "police" }), "officer close by: blocked")
check(not C.chased("police", { { job = "police" } }, { "police" }), "officer stores next to a colleague: allowed")
check(not C.chased("unemployed", { { job = "mechanic" } }, { "police" }), "other job close by: allowed")

-- lock picking result
check(not C.crackInTime(1000, 1200, 1500), "result 200 ms after the start: refused")
check(C.crackInTime(1000, 4000, 1500), "result after a played minigame: counted")
check(not C.crackInTime(nil, 4000, 1500), "no start: refused")

-- the plate a client sends must belong to the vehicle of its netId
local mine, other = 101, 202
check(C.plateBinding({ plate = "AB 12", entity = mine, entityPlate = "ab 12", serverPlate = "XYZ00000" }),
    "freshly taken out (server still sees the spawn plate): the tracking decides, allowed")
check(C.plateBinding({ plate = "AB12", entity = mine, serverPlate = " ab12 " }),
    "untracked own car with its plate: allowed")
local bound, reason = C.plateBinding({ plate = "VICTIM", entity = mine, entityPlate = "AB12", serverPlate = "AB12" })
check(not bound and reason == "entity_has_other_plate", "own tracked car with somebody else's plate: refused")
bound, reason = C.plateBinding({ plate = "VICTIM", entity = mine, plateEntity = other, serverPlate = "VICTIM" })
check(not bound and reason == "plate_on_other_entity", "plate text copied, the real car is tracked elsewhere: refused")
bound, reason = C.plateBinding({ plate = "VICTIM", entity = mine, serverPlate = "AB12" })
check(not bound and reason == "plate_text_differs", "untracked car with somebody else's plate: refused")
check(not C.plateBinding({ plate = "AB12", entity = nil }), "no vehicle: refused")

-- impound release: one refund at most
local late = C.releaseAnswer(true, true, 0, false)
check(late.ignore and not late.refund, "DELETE answers after the deadline refunded: nothing more")
check(C.releaseAnswer(true, false, 1, false).charged == true, "normal release: charged once")
local gone = C.releaseAnswer(true, false, 0, false)
check(gone.refund and not gone.charged, "record vanished meanwhile: refunded once")
check(C.releaseAnswer(true, false, 0, true).charged == true, "vehicle without a record pays")
check(C.releaseDeadline(true, false) and not C.releaseDeadline(false, false) and not C.releaseDeadline(true, true),
    "deadline refunds only money still held")

if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all passed\n")
