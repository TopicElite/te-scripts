-- The row of a vehicle bought in te_coinshop, per framework and garage script, with and without a configured garage:
-- real purchase.lua/bridge.lua of te_coinshop on the real te_bridge files (area garage, addOwnedVehicle). Then the
-- place getOwnedVehicles names for it, from te_garage's describeVehicle or without a garage script.
-- Start from the repository root: lua5.3 src/test/lua/owned_vehicle_garage_test.lua

local fx = dofile("src/test/lua/fx_exports.lua")   -- calls between resources lose what FiveM loses
local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local registered, running, printed, inserted, columns, probes = {}, {}, {}, nil, {}, 0
local selected, ownedRows, described, describeAnswer = nil, {}, nil, nil
local foreign = {
    te_garage = { DescribeVehicle = function(_, vehicle) described = vehicle return describeAnswer end,
        ListGarages = function()
        return { { name = "airport", label = "Airport", type = "car" }, { name = "boat", label = "Boat", type = "boat" },
            { name = "legion_square", label = "Legion Square", type = "car" } }
    end },
    ["qb-garages"] = { getAllGarages = function()
        return { { name = "motelgarage", label = "Motel Parking", type = "public" },
            { name = "apublic", label = "A", type = "public" }, { name = "police", label = "Police", type = "job" } }
    end },
    qbx_garages = { GetGarages = function()
        return { depot = { label = "Depot", type = "depot", vehicleType = "car" },
            ballas = { label = "Ballas", groups = "ballas", vehicleType = "car" },
            intairport = { label = "Hangar", vehicleType = "air" }, beach = { label = "Beach", vehicleType = "car" } }
    end },
    esx_garage = { getGarages = function()
        return { { id = "vespucci_boulevard", label = "Vespucci Boulevard", type = "public" },
            { id = "mrpd", label = "Police", type = "job" } }
    end },
}
exports = fx.exports(setmetatable({}, {
    __call = function(_, name, fn) registered[name] = fx.cross(fn) end,
    __index = function(_, resource)
        if resource == "te_bridge" then
            return setmetatable({}, { __index = function(_, name)
                return function(_, ...) return registered[name](...) end
            end })
        end
        return foreign[resource]
    end,
}))
IsDuplicityVersion = function() return true end
GetResourceState = function(name) return running[name] and "started" or "missing" end
AddEventHandler = function() end
GetHashKey = function(model) return #model end
joaat = GetHashKey
errorPrint = function(...) error(string.format(...)) end
json = { encode = function(t) return t end }
promise = { new = function() return { resolve = function(self, value) self.value = value end } end }
Citizen = { Await = function(p) return p.value end }
SetTimeout = function() end
print = function(text) printed[#printed + 1] = text end
Config = { integrations = {} }

local ESX = { table = "owned_vehicles", owner = "owner", plate = "plate", props = "vehicle", stored = "stored",
    type = "type", storedValue = 1 }
local QB = { table = "player_vehicles", owner = "citizenid", plate = "plate", props = "mods", stored = "state",
    model = "vehicle", hash = "hash", garage = "garage", storedValue = 1 }
local spec, ownerValues
Framework = {
    get = function() return { name = "x", vehicles = spec } end,
    call = function() return ownerValues end,
}
Lookup = { count = function(_, _, _, cb) cb(false) end }
Db = { query = function(sql, params, cb)
    if sql:find("information_schema", 1, true) then
        probes = probes + 1
        local rows = {}
        for _, name in ipairs(columns) do rows[#rows + 1] = { t = spec.table, c = name } end
        return cb(rows)
    end
    if sql:find("^SELECT") then
        selected = sql
        return cb(ownedRows)
    end
    local row, i = {}, 0
    for name in sql:match("%((.-)%) VALUES"):gmatch("`([^`]+)`") do
        i = i + 1
        row[name] = params[i]
    end
    inserted = row
    cb({ affectedRows = 1 })
end }

local function boot(framework, scripts, cols)
    spec, columns, running, printed, inserted, probes = framework, cols, {}, {}, nil, 0
    for _, name in ipairs(scripts) do running[name] = true end
    ownerValues = framework == ESX and { owner = "char1:abc" } or { citizenid = "ABC123", license = "license:x" }
    for _, file in ipairs({ "te_bridge/imports/vehiclelook.lua", "te_bridge/integrations/registry.lua", "te_bridge/integrations/areas/garage.lua",
        "te_bridge/server/api/vehicles.lua", "te_coinshop/server/bridge.lua", "te_coinshop/server/purchase.lua" }) do
        dofile(file)
    end
    registered.getCharacterId = function() return "ABC123" end
    registered.getCharacterName = function() return "Test Person" end
end

L = function(key) return key end
MySQL = { update = { await = function() return 1 end } }
Account = { Balance = function() return 100 end, Remove = function() return true end }
Catalog = { Fresh = function() return { id = 1, model = "adder", label = "Adder", vtype = "car", stock = -1, final = 10 } end }

local function buy(garage)
    Config.garage = garage or ""
    inserted = nil
    return Purchase.Run(1, 1)
end

local QB_COLUMNS = { "license", "citizenid", "vehicle", "hash", "mods", "plate", "garage", "state" }
local QB_TE = { "license", "citizenid", "vehicle", "hash", "mods", "plate", "garage", "state", "garage_id", "type" }
local ESX_COLUMNS = { "owner", "plate", "vehicle", "type", "stored", "parking" }

-- te_garage on QBCore
boot(QB, { "te_garage" }, QB_TE)
local res = buy()
check(res.ok and inserted.garage_id == "legion_square" and inserted.garage == nil and inserted.state == 1
    and inserted.citizenid == "ABC123" and inserted.vehicle == "adder" and inserted.type == "car",
    "te_garage, no setting: stored in the central public garage, in garage_id")
check(res.garage == "Legion Square", "te_garage, no setting: the player reads the label of that garage")
res = buy("airport")
check(inserted.garage_id == "airport" and res.garage == "Airport", "te_garage, setting: that garage, in garage_id")
res = buy("boat")
check(inserted.garage_id == "legion_square" and res.garage == "Legion Square",
    "te_garage, setting names a boat garage: a car goes where a car is listed")

buy("typo")
buy("typo")
check(inserted.garage_id == "typo" and #printed == 1 and printed[1]:find('"typo"', 1, true),
    "te_garage, setting is no public garage: kept, one console line")

-- first start: te_garage adds its column after te_bridge read the table
boot(QB, { "te_garage" }, QB_COLUMNS)
buy("airport")
check(inserted.garage == "airport", "column of te_garage still missing: the framework's column")
columns = QB_TE
buy("airport")
check(inserted.garage_id == "airport" and inserted.garage == nil, "column added later: found without a restart")
local before = probes
buy("airport")
check(probes == before, "column known: the table is not read again")

-- the look: stored once, so preview and every take-out show the same vehicle
local look = inserted.mods
check(look.color1 == 111 and look.color2 == 111 and look.pearlescentColor == 111 and look.wheelColor == 156
    and look.plateIndex == 0 and look.engineHealth == 1000.0 and look.bodyHealth == 1000.0 and look.fuelLevel == 100.0
    and look.model == #"adder" and look.plate == inserted.plate, "bought vehicle: colours and condition are stored")
Config.vehiclePaint = { primary = 0, secondary = 999 }
buy("airport")
local drive = Bridge.Paint()
check(inserted.mods.color1 == 0 and inserted.mods.color2 == 111, "own paint, a number GTA does not have falls back")
for _, field in ipairs({ "color1", "color2", "pearlescentColor", "wheelColor" }) do
    check(inserted.mods[field] == drive[field], "test drive and purchase share " .. field)
end
Config.vehiclePaint = nil
local function add(props)
    registered.addOwnedVehicle(1, { plate = "A1", model = "adder", props = props }, function() end)
    return inserted.mods
end
look = add({ model = 5, plate = "A1" })
check(look.color1 == 111 and look.color2 == 111, "te_bridge: a caller without colours (te_creatorcode) gets the factory paint")
local given = { model = 5, color1 = { 1, 2, 3 }, color2 = 12, pearlescentColor = 7, engineHealth = 400.0, modLivery = 2 }
look = add(given)
check(table.concat(look.color1, ",") == "1,2,3" and look.color2 == 12 and look.pearlescentColor == 7 and look.engineHealth == 400.0
    and look.modLivery == 2 and given.wheelColor == nil, "te_bridge: what the caller names stays, its table is not touched")
check(add(nil).model == "adder" and inserted.mods.color1 == 111, "te_bridge: without props the same")

-- the garage scripts of the frameworks; garage_id is left over from te_garage
boot(QB, { "qb-garages" }, QB_TE)
res = buy()
check(inserted.garage == "motelgarage" and inserted.garage_id == nil and res.garage == "Motel Parking",
    "qb-garages, no setting: a public garage, in garage")
buy("apublic")
check(inserted.garage == "apublic", "qb-garages, setting: that garage")
boot(QB, { "qbx_garages" }, QB_COLUMNS)
res = buy()
check(inserted.garage == "beach" and res.garage == "Beach", "qbx_garages: no depot, no gang garage, no hangar")
boot(ESX, { "esx_garage" }, ESX_COLUMNS)
res = buy()
check(inserted.parking == "vespucci_boulevard" and inserted.stored == 1 and inserted.owner == "char1:abc"
    and res.garage == "Vespucci Boulevard", "esx_garage 2: a public garage, in parking")
buy("mrpd_custom")
check(inserted.parking == "mrpd_custom", "esx_garage, setting unknown to the list: kept")

-- nothing known: no promise about a garage
boot(ESX, {}, ESX_COLUMNS)
res = buy()
buy()
check(res.ok and inserted.parking == nil and res.garage == "" and #printed == 1 and printed[1]:find("garage", 1, true),
    "no garage script, no setting: no garage written, none named, one console line")
res = buy("SanAndreasAvenue")
check(inserted.parking == "SanAndreasAvenue" and res.garage == "SanAndreasAvenue",
    "no list, setting: the setting is written and named")

-- getOwnedVehicles: where the player can collect a vehicle
local function owned()
    local list
    registered.getOwnedVehicles("ABC123", function(result) list = result end)
    return list
end

boot(QB, { "te_garage" }, QB_TE)
ownedRows = { { plate = "OLD1", props = "", stored = 1, garage = nil, legacyGarage = "pillboxgarage" },
    { plate = "OUT1", props = "", stored = 0, garage = nil, legacyGarage = "pillboxgarage" } }
describeAnswer = { place = "Any public garage" }
local list = owned()
check(selected:find("v.`garage_id` AS garage", 1, true) and selected:find("v.`garage` AS legacyGarage", 1, true),
    "te_garage on QBCore: the framework's column is read next to garage_id")
check(list[1].place == "Any public garage" and list[1].garage == nil and described.status == "stored"
    and described.legacyGarage == "pillboxgarage" and described.plate == "OLD1",
    "te_garage, vehicle without garage_id: te_garage names the place, raw columns handed over")
check(list[2].place == nil and described.plate == "OLD1", "a vehicle out on the road is not described")
describeAnswer = { garage = "legion_square", place = "Legion Square" }
list = owned()
check(list[1].garage == "legion_square" and list[1].place == "Legion Square", "te_garage resolves the home garage")
describeAnswer = nil
list = owned()
check(list[1].place == nil, "te_garage without an answer: no place")

boot(QB, {}, QB_COLUMNS)
described = nil
ownedRows = { { plate = "OLD1", props = "", stored = 1, garage = "motelgarage" } }
list = owned()
check(list[1].garage == "motelgarage" and list[1].place == nil and described == nil
    and not selected:find("legacyGarage", 1, true), "no garage script: garage as before, no place")

io.write(failures == 0 and "all good\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
