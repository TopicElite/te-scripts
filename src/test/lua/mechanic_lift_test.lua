-- te_mechanic's lift (server/workshop/stations.lua): a car that left, vanished or came back out of a garage does not
-- keep the lift occupied, and only the car that is really on it loses its marker.
-- Start from the repository root: lua5.3 src/test/lua/mechanic_lift_test.lua
-- luacheck: ignore 111 112 113

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

Log = setmetatable({}, { __index = function() return function() end end })
TE = { callback = { registerCb = function() end } }
GlobalState = {}

local cars = {}
function vector3(x, y, z) return setmetatable({ x = x, y = y, z = z }, {
    __sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end,
    __len = function(v) return math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) end,
}) end
function NetworkGetEntityFromNetworkId(netId)
    for id, car in pairs(cars) do if car.netId == netId then return id end end
    return 0
end
function DoesEntityExist(id) return cars[id] ~= nil end
function GetEntityModel(id) return cars[id].model end
function GetVehicleNumberPlateText(id) return cars[id].plate end
function GetEntityCoords(id) return cars[id].at end
function GetVehicleType() return "automobile" end
function GetPlayers() return {} end
function Entity(id)
    local bag = cars[id].bag
    return { state = setmetatable({ set = function(_, key, value) bag[key] = value end }, { __index = bag }) }
end

dofile("te_mechanic/shared/const.lua")
Config = { VehicleDistance = 4.0, Workshops = { mechanic = {
    stations = { { type = Const.Station.LIFT, coords = { x = 0.0, y = 0.0, z = 30.0, w = 90.0 } } } } } }
Classes = { stationAcceptsReported = function() return true end, stationAcceptsType = function() return true end }
LiftKinds = { maxHeight = function() return 2.0 end }
Permissions = { isOnDuty = function() return true end }
TE.getPlayer = function() return { job = { name = "mechanic" } } end
dofile("te_mechanic/server/workshop/stations.lua")

local BAG = Const.StateBag.LIFT
local KEY = Const.LiftKey("mechanic", 1)
local function car(id, netId, plate, x)
    cars[id] = { netId = netId, plate = plate, model = 7, at = vector3(x or 1.0, 0.0, 30.5), bag = {} }
end

car(10, 100, "TE 1")
check(Stations.place(1, 1, 100, 0) and cars[10].bag[BAG] == KEY, "picked up")
cars[10].at = vector3(1.0, 0.0, 32.4)
check(Stations.setHeight(1, 1, 1.5), "raised: still on the lift")
car(11, 101, "TE 2")
check(select(2, Stations.place(1, 1, 101, 0)) == "lift.occupied", "a second car: occupied")

-- The car left without "Release".
cars[10].at = vector3(60.0, 0.0, 30.5)
check(select(2, Stations.setHeight(1, 1, 1.0)) == "lift.no_vehicle", "car gone: no height for an empty lift")
check(GlobalState[BAG][KEY] == nil and cars[10].bag[BAG] == nil, "car gone: lift empty, marker off")
cars[10].at = vector3(1.0, 0.0, 30.5)
check(Stations.place(1, 1, 100, 0), "it comes back and is picked up again")

-- Parked and taken out again: same plate and model, the net id reused, no marker.
cars[10] = nil
car(12, 100, "TE 1")
check(Stations.place(1, 1, 100, 0) and cars[12].bag[BAG] == KEY, "out of the garage with the same net id: picked up again")

-- The sweep.
Stations.sweep()
check(GlobalState[BAG][KEY] ~= nil, "sweep: a loaded lift stays")
cars[12] = nil
Stations.sweep()
check(GlobalState[BAG][KEY] == nil, "sweep: a despawned car frees the lift")

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
