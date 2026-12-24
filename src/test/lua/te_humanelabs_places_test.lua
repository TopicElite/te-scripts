-- The places of te_humanelabs a crew needs before the roller doors are open have to lie outside the lab: beside an
-- outdoor object of the unmodified GTA map and at its height.
-- Start from the repository root: lua5.3 src/test/lua/te_humanelabs_places_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

-- Lamps and the dumpster around the gate and the front of the lab: their origin is on the ground.
local OUTDOOR = {
    { 3642.0, 3746.7, 27.5 }, { 3645.4, 3747.2, 27.5 }, { 3647.4, 3761.0, 27.5 }, { 3616.2, 3769.8, 28.6 },
    { 3594.4, 3752.7, 29.0 }, { 3574.1, 3754.7, 29.0 }, { 3554.2, 3756.5, 29.0 },
}

local config = dofile("te_humanelabs/config.default.lua")

--- Within `reach` metres of an outdoor object and at standing height above its ground.
local function outside(p, reach)
    for _, o in ipairs(OUTDOOR) do
        local height = p.z - o[3]
        if math.sqrt((p.x - o[1]) ^ 2 + (p.y - o[2]) ^ 2) <= reach and height > 0.7 and height < 1.3 then return true end
    end
    return false
end

for i, spot in ipairs(config.Keycard.spots) do check(outside(spot, 3), "keycard spot " .. i .. " is outside") end
check(outside(config.Vent.outside, 3), "the vent grille is outside")
check(outside(config.Cameras.spot, 6), "the power box is outside")
check(not outside(config.Vent.inside, 10), "the other end of the vent is not")
for i, spot in ipairs(config.Guards.spawns) do check(not outside(spot, 10), "security team " .. i .. " comes from the building") end

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
