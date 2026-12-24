-- te_garage/server/home.lua outside of FiveM: which garages offer a stored vehicle on a server that ran another
-- garage script (garage_id NULL or unknown), and the SQL around the stored state per framework.
-- Start from the repository root: lua5.3 src/test/lua/garage_home_test.lua

local fx = dofile("src/test/lua/fx_exports.lua")   -- calls between resources lose what FiveM loses
local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

dofile("te_garage/server/home.lua")

local garages = {
    car_park     = { kind = 'public',  type = 'car',  coords = { x = 0,    y = 0,    z = 0 } },
    city         = { kind = 'public',  type = 'car',  coords = { x = 1000, y = 0,    z = 0 } },
    port         = { kind = 'public',  type = 'boat', coords = { x = 50,   y = 50,   z = 0 } },
    airport      = { kind = 'public',  type = 'air',  coords = { x = 9,    y = 9,    z = 0 } },
    police       = { kind = 'job',     type = 'car',  jobs = { police = 0 }, coords = { x = 5, y = 5, z = 0 } },
    impound_city = { kind = 'impound', type = 'car',  coords = { x = 2, y = 2, z = 0 } },
    house_42     = { kind = 'house',   type = 'car',  coords = { x = 3, y = 3, z = 0 } },
    workshop_1   = { kind = 'custody', type = 'car',  coords = { x = 4, y = 4, z = 0 } },
}
local function get(id) return garages[id] end
local ctx = { get = get, legacy = {}, defaults = { car = '', boat = '', air = '' } }

local function offeredAt(row, c)
    local out = {}
    for id, g in pairs(garages) do
        if GarageHome.offers(row, id, g, c or ctx) then out[#out + 1] = id end
    end
    table.sort(out)
    return table.concat(out, ",")
end

-- Type rule (ESX stores 'vehicle' or nothing for cars).
check(GarageHome.typeMatches('vehicle', 'car') and GarageHome.typeMatches(nil, 'car') and GarageHome.typeMatches('', 'car'),
    "vehicle / nil / '' count as car")
check(not GarageHome.typeMatches('boat', 'car') and not GarageHome.typeMatches('vehicle', 'boat'), "a boat is no car")
check(GarageHome.typeOf('vehicle') == 'car' and GarageHome.typeOf('air') == 'air', "typeOf")

-- A vehicle with a valid garage_id lives there and nowhere else.
local homed = { owner = 'char1', type = 'car', garage_id = 'city' }
check(GarageHome.of(homed, get) == 'city', "garage_id that names a garage is the home")
check(offeredAt(homed) == "city", "a homed vehicle is offered only in its garage")
check(offeredAt({ owner = 'char1', type = 'car', garage_id = 'house_42' }) == "house_42", "house garage keeps its vehicle")

-- te_coinshop without a garage setting: garage and garage_id both NULL.
local coinshop = { owner = 'char1', type = 'car', garage_id = nil, legacy_garage = nil }
check(GarageHome.of(coinshop, get) == nil, "coin shop purchase: no home")
check(offeredAt(coinshop) == "car_park,city", "coin shop purchase: offered at every public car garage, not house/custody/job/impound")

-- qb-vehicleshop purchase: garage = 'pillboxgarage', garage_id NULL.
local shop = { owner = 'char1', type = 'car', garage_id = nil, legacy_garage = 'pillboxgarage' }
check(GarageHome.of(shop, get) == nil, "qb-vehicleshop: unknown old name without a mapping has no home")
check(offeredAt(shop) == "car_park,city", "qb-vehicleshop: offered at every public car garage")
local mapped = { get = get, legacy = { pillboxgarage = 'car_park' }, defaults = {} }
check(GarageHome.of(shop, get, mapped.legacy) == 'car_park', "qb-vehicleshop: legacyGarages maps pillboxgarage -> car_park")
check(offeredAt(shop, mapped) == "car_park", "qb-vehicleshop with the mapping: only car_park")

-- The old column names a te_garage id itself.
check(GarageHome.of({ type = 'car', legacy_garage = 'city' }, get) == 'city', "old column with a te_garage id is the home")
check(GarageHome.of({ type = 'car', legacy_garage = 'police' }, get) == nil, "old column never points to a job garage")
check(GarageHome.of({ type = 'car', legacy_garage = 'house_42' }, get) == nil, "old column never points to a house garage")
check(GarageHome.of({ type = 'boat', legacy_garage = 'city' }, get) == nil, "old column to a garage of the wrong type: no home")
check(GarageHome.of({ type = 'car', legacy_garage = 'x' }, get, { x = 'police' }) == nil, "mapping to a job garage is ignored")

-- garage_id beats the old column; an unknown garage_id falls through.
check(GarageHome.of({ type = 'car', garage_id = 'city', legacy_garage = 'car_park' }, get) == 'city', "garage_id wins")
local unknown = { owner = 'char1', type = 'car', garage_id = 'removed_garage' }
check(GarageHome.of(unknown, get) == nil, "garage_id no longer configured: no home")
check(offeredAt(unknown) == "car_park,city", "unknown garage_id: every public car garage")
check(GarageHome.of({ type = 'car', garage_id = 'gone', legacy_garage = 'city' }, get) == 'city',
    "unknown garage_id, old column still valid: the old one")

-- Types.
check(offeredAt({ owner = 'char1', type = 'boat' }) == "port", "homeless boat: only boat garages")
check(offeredAt({ owner = 'char1', type = 'air' }) == "airport", "homeless aircraft: only air garages")
check(offeredAt({ owner = 'char1', type = 'vehicle' }) == "car_park,city", "ESX 'vehicle' counts as car")

-- Job vehicles never leak into public garages.
check(offeredAt({ owner = 'job:police', type = 'car' }) == "police", "homeless fleet vehicle: its faction's job garage only")
check(offeredAt({ owner = 'job:ambulance', type = 'car' }) == "", "fleet of a faction without a garage: nowhere")
check(offeredAt({ owner = 'char1', type = 'car', legacy_job = 'police' }) == "", "ESX society vehicle: no public garage")
check(offeredAt({ owner = 'char1', type = 'car', legacy_job = 'civ' }) == "car_park,city", "ESX 'civ' is an ordinary car")

-- Default garage.
local fixed = { get = get, legacy = {}, defaults = { car = 'city', boat = '', air = 'nope' } }
check(offeredAt(coinshop, fixed) == "city", "defaultGarage.car: only there")
check(offeredAt({ owner = 'char1', type = 'boat' }, fixed) == "port", "empty default for boats: every boat garage")
check(offeredAt({ owner = 'char1', type = 'air' }, fixed) == "airport", "unknown default id: every public garage")
check(GarageHome.defaultFor('car', get, { car = 'port' }) == nil, "default garage of the wrong type is ignored")
check(GarageHome.defaultFor('car', get, { car = 'police' }) == nil, "a job garage is no default")
check(offeredAt(homed, fixed) == "city" and offeredAt({ owner = 'c', type = 'car', garage_id = 'car_park' }, fixed) == "car_park",
    "the default does not move homed vehicles")

-- Which garages pick in Lua.
check(GarageHome.takesHomeless(garages.car_park) and GarageHome.takesHomeless(garages.police), "public and job garages")
check(not GarageHome.takesHomeless(garages.house_42) and not GarageHome.takesHomeless(garages.workshop_1)
    and not GarageHome.takesHomeless(garages.impound_city), "house, custody and impound keep the garage_id filter")

-- Waypoint: the nearest garage that offers the vehicle.
local id = GarageHome.nearest(coinshop, garages, { x = 900, y = 0 }, ctx)
check(id == 'city', "nearest public garage from near city")
id = GarageHome.nearest(coinshop, garages, { x = 10, y = 0 }, ctx)
check(id == 'car_park', "nearest public garage from near car_park")
check(GarageHome.nearest({ owner = 'job:ambulance', type = 'car' }, garages, { x = 0, y = 0 }, ctx) == nil, "nothing offers it: nil")

-- Fee of a record-less impounded vehicle.
check(GarageHome.legacyFee({ legacy_fee = 1250 }) == 1250, "depotprice is used")
check(GarageHome.legacyFee({ legacy_fee = 0 }) == nil and GarageHome.legacyFee({}) == nil, "no depotprice: default rate")

-- SELECT expressions per framework.
local function has(cols) return function(c) return cols[c] == true end end
local QB_COLS = { garage = true, depotprice = true }
local ESX_COLS = { parking = true, job = true }
check(GarageHome.legacySelect(has(QB_COLS), 'v') == 'v.`garage` AS legacy_garage', "qbcore/qbox: garage column")
check(GarageHome.legacySelect(has(ESX_COLS)) == '`parking` AS legacy_garage', "esx: parking column")
check(GarageHome.legacySelect(has({})) == 'NULL AS legacy_garage', "no old column: NULL")
check(GarageHome.depotSelect(has(QB_COLS), 'v') == 'v.`depotprice` AS legacy_fee'
    and GarageHome.depotSelect(has(ESX_COLS)) == 'NULL AS legacy_fee', "depotprice only where it exists")
check(GarageHome.jobSelect(has(ESX_COLS), 'v') == 'v.`job` AS legacy_job'
    and GarageHome.jobSelect(has(QB_COLS)) == 'NULL AS legacy_job', "job only where it exists")
local QB_MODEL = { garage = true, depotprice = true, vehicle = true }
check(GarageHome.extraSelect(has(QB_MODEL), 'v', { model = 'vehicle', props = 'mods' })
    == 'v.`garage` AS legacy_garage, v.`depotprice` AS legacy_fee, NULL AS legacy_job, v.`vehicle` AS legacy_model',
    "extraSelect for qbcore, with the spawn name column")
check(GarageHome.modelSelect(has({ vehicle = true }), nil, nil, 'vehicle') == 'NULL AS legacy_model'
    and GarageHome.modelSelect(has({ vehicle = true }), nil, 'vehicle', 'vehicle') == 'NULL AS legacy_model',
    "esx: its props column `vehicle` is never read as a model")

-- SQL around the stored state through the real VehicleDb, per framework.
GetResourceState = function() return "started" end
GetCurrentResourceName = function() return "te_garage" end
GetGameTimer = function() return 0 end
CreateThread = function(fn) fn() end
Wait = function() end
local bridgeSchema
exports = fx.exports({ te_bridge = { getVehicleSchema = function() return bridgeSchema end } })
MySQL = { query = function() end, update = function() end }

local SCHEMAS = {
    esx    = { table = "owned_vehicles",  owner = "owner",     plate = "plate", props = "vehicle", stored = "stored" },
    qbcore = { table = "player_vehicles", owner = "citizenid", plate = "plate", props = "mods",    stored = "state" },
    qbox   = { table = "player_vehicles", owner = "citizenid", plate = "plate", props = "mods",    stored = "state" },
}
for name, schema in pairs(SCHEMAS) do
    bridgeSchema = schema
    dofile("te_bridge/imports/vehicledb.lua")
    local t, s = schema.table, schema.stored
    local reset = VehicleDb.sql(GarageHome.SQL.reset:format(500))
    check(reset == ("UPDATE `%s` SET `%s` = 1 WHERE `%s` = 0 AND NOT EXISTS (SELECT 1 FROM impound_records r WHERE r.plate = `%s`.plate) LIMIT 500")
        :format(t, s, s, t), name .. ": reset parks every out vehicle without a record, also without garage_id")
    check(not reset:find("garage_id", 1, true), name .. ": reset no longer needs a garage_id")
    check(VehicleDb.sql(GarageHome.SQL.impoundBack)
        == ("UPDATE `%s` v JOIN impound_records r ON r.plate = v.plate SET v.`%s` = 2 WHERE v.`%s` = 0"):format(t, s, s),
        name .. ": officer-taken impound vehicles go back to the lot")
    local sql, params = GarageHome.takeOut("ABC 123", "city", 1)
    check(VehicleDb.sql(sql) == ("UPDATE `%s` SET `%s` = 0, garage_id = ? WHERE plate = ? AND `%s` = 1"):format(t, s, s)
        and params[1] == "city" and params[2] == "ABC 123", name .. ": take-out from a garage writes garage_id atomically")
    sql, params = GarageHome.takeOut("ABC 123", "impound_city", 2)
    check(VehicleDb.sql(sql) == ("UPDATE `%s` SET `%s` = 0 WHERE plate = ? AND `%s` = 2"):format(t, s, s)
        and #params == 1, name .. ": release from the impound leaves garage_id alone")
end

-- describe: the place readers outside te_garage show (te_bridge getOwnedVehicles)
local function where(v, c) return GarageHome.describe(v, c or ctx, garages) or {} end
local d = where({ type = 'car', status = 'stored', garage = 'city' })
check(d.garage == 'city' and d.any == nil, "describe: garage_id names the home")
d = where({ type = 'car', status = 'stored', garage = nil, legacyGarage = 'car_park' })
check(d.garage == 'car_park', "describe: the framework's column names a public garage")
d = where({ type = 'car', status = 'stored', garage = nil, legacyGarage = 'pillboxgarage' })
check(d.garage == nil and d.any == 'garage', "describe: unknown old garage = any public garage")
d = where({ type = 'car', status = 'stored', legacyGarage = 'pillboxgarage' },
    { get = get, legacy = { pillboxgarage = 'city' }, defaults = {} })
check(d.garage == 'city', "describe: legacyGarages maps the old name")
d = where({ type = 'car', status = 'stored' }, { get = get, legacy = {}, defaults = { car = 'city' } })
check(d.garage == 'city', "describe: defaultGarage for a vehicle without a home")
check(GarageHome.describe({ type = 'car', status = 'stored', legacyJob = 'police' }, ctx, garages) == nil,
    "describe: an old ESX society vehicle gets no place")
check(where({ type = 'car', status = 'stored', legacyJob = 'civ' }).any == 'garage', "describe: job 'civ' is a private car")
d = where({ type = 'car', status = 'impound', impoundGarage = 'impound_city' })
check(d.garage == 'impound_city', "describe: impound lot on record")
d = where({ type = 'car', status = 'impound' })
check(d.garage == 'impound_city', "describe: no record, only one lot of the type: that lot")
d = where({ type = 'boat', status = 'impound' })
check(d.any == 'impound', "describe: no lot of the type: any impound lot")
garages.impound_sandy = { kind = 'impound', type = 'car' }
check(where({ type = 'car', status = 'impound' }).any == 'impound', "describe: several lots: any impound lot")
garages.impound_sandy = nil
check(GarageHome.describe({ type = 'car', status = 'out' }, ctx, garages) == nil, "describe: out on the road: nothing")

if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all ok\n")
