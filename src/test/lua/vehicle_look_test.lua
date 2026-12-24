-- The look of a vehicle whose stored props leave it out: te_bridge/imports/vehiclelook.lua on its own, through
-- te_garage's Garage.CompleteLook (list and take-out) and Garage.MergeParkProps (parking), and the fleet look the
-- panel writes (FiveMFleetService.kt). Missing, partial, complete and manipulated values.
-- Start from the repository root: lua5.3 src/test/lua/vehicle_look_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

dofile("te_bridge/imports/vehiclelook.lua")

local function same(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

-- complete: what the server decides
local props = { model = 123, plate = "ABC" }
local filled = VehicleLook.complete(props)
check(table.concat(filled, ",") == "color1,color2,pearlescentColor,plateIndex,wheelColor", "missing: five fields filled")
check(props.color1 == 111 and props.color2 == 111 and props.pearlescentColor == 111 and props.wheelColor == 156
    and props.plateIndex == 0, "missing: metallic white, pearl like the paint, the game's rim colour, plate style 0")
check(#VehicleLook.complete(props) == 0, "complete: a second call changes nothing")

props = { color1 = 27 }
VehicleLook.complete(props)
check(props.color1 == 27 and props.color2 == 27 and props.pearlescentColor == 27, "partial: the other colour follows the one stored")
props = { color2 = 5 }
VehicleLook.complete(props)
check(props.color1 == 5 and props.color2 == 5, "partial: only the secondary stored")
props = { color1 = { 10, 20, 30 } }
VehicleLook.complete(props)
check(same(props.color1, { 10, 20, 30 }) and props.color2 == 111 and props.pearlescentColor == 0,
    "custom colour stays, the rest gets a value")
props = { color1 = 1, color2 = 2, pearlescentColor = 3, wheelColor = 4, plateIndex = 5, extras = { ["1"] = true } }
check(#VehicleLook.complete(props) == 0 and props.color1 == 1 and props.wheelColor == 4, "complete: never overwritten")

-- the same look for a new vehicle in te_bridge and in the panel's fleet
-- (only where the panel's module is part of the checkout; the scripts repository has none)
local kotlinFile = io.open("script-modules/garages/src/main/kotlin/de/topicelite/admin_panel/scriptmodules/garages/FiveMFleetService.kt")
if kotlinFile then
    local panel = kotlinFile:read("a"):match('fleetLookJson = "(.-)"\n')
    kotlinFile:close()
    local fresh = {}
    VehicleLook.complete(fresh)
    local fromPanel = {}
    for key, value in (panel or ""):gsub('\\"', '"'):gmatch('"(%w+)":(%d+)') do fromPanel[key] = tonumber(value) end
    check(panel ~= nil and same(fromPanel, fresh), "the panel's fleet look equals VehicleLook.complete")
end

-- valid: values the game knows
check(VehicleLook.valid("color1", 160) and VehicleLook.valid("color1", { 0, 255, 9 }) and VehicleLook.valid("wheelColor", 156.0),
    "valid paint and wheel colour")
check(not VehicleLook.valid("color1", 161) and not VehicleLook.valid("color1", { 1, 2 }) and not VehicleLook.valid("color1", 1.5)
    and not VehicleLook.valid("color1", "red") and not VehicleLook.valid("color1", { 1, 2, 300 }), "manipulated paint refused")
check(VehicleLook.valid("extras", { ["1"] = true, [2] = 0 }) and not VehicleLook.valid("extras", { ["21"] = true })
    and not VehicleLook.valid("extras", { ["1"] = "yes" }) and not VehicleLook.valid("extras", "all"), "extras: ids 0-20, on/off only")
check(VehicleLook.valid("plateIndex", 12) and not VehicleLook.valid("plateIndex", 13) and not VehicleLook.valid("modLivery", -1)
    and not VehicleLook.valid("modTurbo", true), "plate style, livery, and nothing outside the look")

-- fillFromClient: only where the stored state has none
local target = {}
local copied = VehicleLook.fillFromClient(target, { color1 = 1 },
    { color1 = 99, color2 = 7, extras = { ["1"] = true }, modLivery = 2, modEngine = 3 })
check(table.concat(copied, ",") == "color2,extras,modLivery" and target.color1 == nil and target.modEngine == nil,
    "client fills missing look values, never a stored one, never a mod")
copied = VehicleLook.fillFromClient({}, { modLivery = -1 }, { modLivery = 3 })
check(copied[1] == "modLivery", "-1 counts as no livery")
copied = VehicleLook.fillFromClient({}, {}, { color1 = 500, extras = { ["99"] = true }, plateIndex = "x", modLivery = -2 })
check(#copied == 0, "manipulated client values are refused")

-- te_garage: CompleteLook and MergeParkProps on the real utils.lua
AddEventHandler = function() end
CreateThread = function() end
MySQL = { ready = function() end }
Config = {}
GarageHome = { extraSelect = function() return "" end }
VehicleDb = { schema = function() return {} end }
local encoded = {}
json = {
    decode = function(text)
        local value = encoded[text]
        if value == nil then error("bad json") end
        local copy = {}
        for k, v in pairs(value) do copy[k] = v end
        return copy
    end,
    encode = function(value)
        local key = "json#" .. tostring(#encoded + 1) .. tostring(value)
        encoded[key] = value
        return key
    end,
}
local function stored(value) return json.encode(value) end
RegisterNetEvent = RegisterNetEvent or function() end
dofile("te_garage/server/utils.lua")

local row = { plate = "OLD 1", vehicle = stored({ model = 77, plate = "OLD 1" }) }
local p, changed = Garage.CompleteLook(row)
check(changed and p.color1 == 111 and encoded[row.vehicle].color1 == 111, "old vehicle with only plate and model: look filled, worth storing")
p, changed = Garage.CompleteLook(row)
check(not changed and p.color1 == 111, "after storing: the same look, nothing to store")

row = { plate = "QB 1", vehicle = stored({}), legacy_model = "sultan" }
p, changed = Garage.CompleteLook(row)
check(changed and p.model == "sultan" and p.plate == "QB 1" and p.color1 == 111, "qb-vehicleshop `{}`: model from the column, look filled")
row = { plate = "X", vehicle = stored({}) }
p, changed = Garage.CompleteLook(row)
check(p ~= nil and not changed and p.color1 == nil, "no model anywhere: left alone (the take-out refuses it)")
row = { plate = "X", vehicle = "{broken" }
check(Garage.CompleteLook(row) == nil and row.vehicle == "{broken", "broken JSON: left alone")
row = { plate = "T", vehicle = stored({ model = 1, color1 = 12, color2 = 13, pearlescentColor = 14, wheelColor = 15, plateIndex = 1 }) }
p, changed = Garage.CompleteLook(row)
check(not changed and p.color1 == 12 and p.wheelColor == 15, "complete look: untouched")

local merged, rejected = Garage.MergeParkProps(stored({ model = 1, color1 = 12, color2 = 13, modEngine = 2 }),
    { model = 1, color1 = 40, color2 = 13, modEngine = 3, extras = { ["1"] = true }, modLivery = 1 }, "T")
check(merged.color1 == 12 and merged.modEngine == 2 and same(merged.extras, { ["1"] = true }) and merged.modLivery == 1,
    "parking: stored paint and tuning kept, missing extras and livery filled in")
check(rejected and table.concat(rejected, ",") == "color1,modEngine", "parking: changed paint and tuning reported, filled values not")
merged, rejected = Garage.MergeParkProps(stored({ model = 1, color1 = 12 }), { model = 1, extras = { ["40"] = true }, wheelColor = 999 }, "T")
check(merged.extras == nil and merged.wheelColor == nil and rejected and #rejected == 2, "parking: manipulated fill-ins refused and reported")
merged = Garage.MergeParkProps(stored({ model = 1, extras = { ["1"] = false } }), { model = 1, extras = { ["1"] = true } }, "T")
check(merged.extras["1"] == false, "parking: stored extras are never changed by the client")

io.write(failures == 0 and "all good\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
