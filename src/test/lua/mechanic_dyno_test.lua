-- te_mechanic's dyno (client/stations/dyno.lua): believable figures over the whole range of cars, and an upgrade
-- shows with exactly its share.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_dyno_test.lua
-- luacheck: ignore 111 112 113

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local file = assert(io.open("te_mechanic/config/config.default.lua"))
local factor = tonumber(file:read("a"):match("powerFactor = ([%d.]+)"))
file:close()
check(factor ~= nil, "the factor stands in the default config")

function vector3(x, y, z) return { x = x, y = y, z = z } end
function AddEventHandler() end
Config = { Models = {}, Dyno = { powerFactor = factor } }

local car
function GetVehicleAcceleration() return car.force end
function GetVehicleHandlingFloat(_, _, field) return field == "fMass" and car.mass or car.stock end
dofile("te_mechanic/client/stations/dyno.lua")

local function measure(mass, stock, force)
    car = { mass = mass, stock = stock, force = force or stock }
    return Dyno.power(1)
end

-- Mass and drive force of the game's own handling.
for _, case in ipairs({ { "blista", 1200, 0.23, 150, 250 }, { "sultan", 1400, 0.26, 270, 370 },
    { "buffalo2", 1650, 0.29, 400, 520 }, { "zentorno", 1500, 0.354, 580, 700 } }) do
    local value = measure(case[2], case[3])
    check(value >= case[4] and value <= case[5], case[1] .. ": " .. value)
end

local stock, tuned = measure(1500, 0.354), measure(1500, 0.354, 0.4248)
check(math.abs(tuned / stock - 1.2) < 0.01, "20 % more drive force: 20 % more power")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
