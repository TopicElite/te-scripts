-- Settings of te_garage and te_mechanic outside of FiveM: config/config.default.lua loads as plain data, the
-- operator's config/config.lua is merged by te_bridge (loadConfig with the maps replaced as a whole), and
-- shared/config.lua of each resource turns points into vectors, model references into model names and empty
-- labels into texts.
-- Start from the repository root: lua5.3 src/test/lua/vehicle_config_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

local VECTOR = {}
function vector3(x, y, z) return setmetatable({ kind = 3, x = x, y = y, z = z }, VECTOR) end
function vector4(x, y, z, w) return setmetatable({ kind = 4, x = x, y = y, z = z, w = w }, VECTOR) end
local function isVector(v, kind) return getmetatable(v) == VECTOR and v.kind == kind end

local printed = {}
print = function(...) printed[#printed + 1] = table.concat({ ... }, " ") end -- luacheck: ignore 121

local current
local overrides = {}
local bridgeRunning = true
function GetCurrentResourceName() return current end
function IsDuplicityVersion() return true end
function LoadResourceFile(resource, path)
    local key = resource .. "/" .. path
    if overrides[key] ~= nil then return overrides[key] or nil end
    if path == "config/config.lua" then return nil end -- never the operator's file of this checkout
    local file = io.open(key, "r")
    if not file then return nil end
    local source = file:read("*a")
    file:close()
    return source
end

local registered = {}
exports = setmetatable({}, { -- luacheck: ignore 111
    __call = function(_, name, fn) registered[name] = fn end,
    __index = function()
        return setmetatable({}, { __index = function(_, name)
            return function(_, ...)
                if not bridgeRunning then error("No such export " .. name) end
                return registered[name](...)
            end
        end })
    end,
})

current = "te_bridge"
dofile("te_bridge/shared/config.lua")

TE = { setLocale = function(lang) TE.lang = lang; return lang end, languageCode = function(code) return code end,
    locale = function(key) return "text:" .. key end }

local function boot(resource, files)
    printed = {}
    Config, L = nil, nil
    current = resource
    for _, file in ipairs(files) do dofile(resource .. "/" .. file) end
end

local function strings(t, found, path)
    for key, value in pairs(t) do
        local name = path .. "." .. tostring(key)
        if type(value) == "table" and getmetatable(value) ~= VECTOR then
            strings(value, found, name)
        elseif type(value) == "string" and value:sub(1, 1) == "@" then
            found[#found + 1] = name
        end
    end
    return found
end

-- ======================================================================
-- te_garage
-- ======================================================================

overrides["te_garage/config/garages.lua"] = false -- never the operator's file of this checkout
boot("te_garage", { "shared/config.lua", "shared/garages.lua" })
check(#printed == 0, "te_garage: defaults load without a warning")
check(Config.Locale == "en" and TE.lang == "en" and L == TE.locale, "te_garage: language set, L is TE.locale")
check(Config.BlipCategoryLabels[105] == "text:blip_category_garages", "te_garage: empty blip category label from locales")
check(Config.Lockpick.door.label == "text:target_lockpick", "te_garage: empty lock pick label from locales")
check(isVector(Config.Halls.types.eclipse.entry, 4) and isVector(Config.Halls.types.office.entry, 4),
    "te_garage: hall points are vector4")
check(Config.Halls.types.office.style.price == 60000 and Config.Halls.assign.motel_pink_cage == "garage10",
    "te_garage: hall styles and assignments as before")
check(next(Config.Garages) ~= nil and isVector(Config.Garages.car_park.coords, 3),
    "te_garage: without garages.lua the shipped garages.default.lua adds Config.Garages")

-- config/garages.lua is the operator's (panel or by hand) and is not shipped: it wins over the example,
-- garages.local.lua runs afterwards, a broken garages.lua does not bring the example back.
overrides["te_garage/config/garages.lua"] = [[Config = Config or {}
Config.Garages = { mine = { label = 'Mine', type = 'car', kind = 'public', coords = vector3(1, 2, 3), spawn = {} } }]]
boot("te_garage", { "shared/config.lua", "shared/garages.lua" })
check(Config.Garages.mine ~= nil and Config.Garages.car_park == nil and #printed == 0,
    "te_garage: garages.lua replaces the example garages")
overrides["te_garage/config/garages.local.lua"] = "Config.Garages.extra = { label = 'Extra' }"
boot("te_garage", { "shared/config.lua", "shared/garages.lua" })
check(Config.Garages.mine ~= nil and Config.Garages.extra ~= nil, "te_garage: garages.local.lua runs after garages.lua")
overrides["te_garage/config/garages.local.lua"] = false
overrides["te_garage/config/garages.lua"] = "Config.Garages = {"
boot("te_garage", { "shared/config.lua", "shared/garages.lua" })
check(next(Config.Garages) == nil and #printed == 1 and printed[1]:find("config/garages.lua is ignored", 1, true),
    "te_garage: a broken garages.lua is reported and does not fall back to the example")
overrides["te_garage/config/garages.lua"] = nil

overrides["te_garage/config/config.lua"] = [[return {
    Debug = true,
    ImpoundFee = { car = 600 },
    BlipCategoryLabels = { [106] = 'Impound' },
    GaragePeds = { overrides = { stadt = { coords = { x = 1.0, y = 2.0, z = 3.0, w = 90.0 } } } },
    Halls = { assign = { my_garage = 'eclipse' }, types = { eclipse = { floors = 2 } } },
}]]
boot("te_garage", { "shared/config.lua" })
check(Config.Debug == true and Config.ImpoundFee.car == 600 and Config.ImpoundFee.boat == 750,
    "te_garage: the operator's file merges key by key")
check(Config.BlipCategoryLabels[106] == "Impound" and Config.BlipCategoryLabels[105] == nil,
    "te_garage: BlipCategoryLabels replaced as a whole")
check(isVector(Config.GaragePeds.overrides.stadt.coords, 4), "te_garage: ped overrides of the operator, points as vectors")
check(Config.Halls.assign.my_garage == "eclipse" and Config.Halls.assign.motel_pink_cage == nil,
    "te_garage: Halls.assign replaced as a whole")
check(Config.Halls.types.eclipse.floors == 2 and Config.Halls.types.eclipse.label == "Eclipse Blvd"
    and Config.Halls.types.garage10 ~= nil, "te_garage: hall types merge key by key")
check(#printed == 0, "te_garage: no warning for these overrides")
overrides["te_garage/config/config.lua"] = nil

bridgeRunning = false
boot("te_garage", { "shared/config.lua" })
check(Config.Halls ~= nil and isVector(Config.Halls.types.eclipse.entry, 4), "te_garage: without te_bridge the defaults apply")
bridgeRunning = true

-- ======================================================================
-- te_mechanic
-- ======================================================================

boot("te_mechanic", { "shared/config.lua" })
check(#printed == 0, "te_mechanic: defaults load without a warning")
check(#strings(Config, {}, "Config") == 0, "te_mechanic: every '@<key>' is a model name")
check(Config.Decor.station.paintbooth.model == Config.Models.painter and Config.Tablet.model == Config.Models.prop_cs_tablet,
    "te_mechanic: model references resolved")
local mechanic = Config.Workshops.mechanic
check(mechanic and Config.Workshops.bennys == nil and Config.Workshops.peters == nil and Config.Workshops.deadframe == nil,
    "te_mechanic: only the default workshop on the plain map, the others are examples")
check(isVector(mechanic.counter, 4) and isVector(mechanic.stations[1].coords, 4) and isVector(mechanic.custody.spawn[1], 4)
    and isVector(mechanic.storage.tires, 3), "te_mechanic: relative workshop points become vectors")
local a = mechanic.anchor
local lift = mechanic.stations[1].coords
local rad = math.rad(a.w)
check(math.abs(lift.x - (a.x + 10.0 * math.sin(rad))) < 1e-6 and math.abs(lift.y - (a.y - 10.0 * math.cos(rad))) < 1e-6
    and lift.z == a.z and math.abs(lift.w - (a.w + 90.0) % 360.0) < 1e-6, "te_mechanic: forward -10 lies behind the anchor")
local cart = mechanic.toolCarts[1]
check(math.abs(cart.x - (a.x + 4.0 * math.cos(rad) + 7.25 * math.sin(rad))) < 1e-6, "te_mechanic: right lies to the right")
local kinds = {}
for _, station in ipairs(mechanic.stations) do kinds[station.type] = true end
check(kinds.lift and kinds.paintbooth and kinds.dyno and kinds.aircraft, "te_mechanic: every station type in the default")
check(mechanic.stations[4].prop.case == Config.Models.bikers_blift, "te_mechanic: bike lift model")
local turned = WorkshopAnchor({ anchor = { x = 0.0, y = 0.0, z = 5.0, w = 90.0 }, p = { forward = 2.0, up = 1.0, turn = 0.0 } })
check(math.abs(turned.p.x + 2.0) < 1e-6 and math.abs(turned.p.y) < 1e-6 and turned.p.z == 6.0 and turned.p.w == 90.0,
    "te_mechanic: heading 90 looks west")
dofile("te_mechanic/shared/const.lua")
local function flat(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) end
local catalogProblems = {}
for id, workshop in pairs(Config.Workshops) do
    for index, point in ipairs(Const.CatalogPoints(workshop)) do
        local station, stationIndex = Const.CatalogStation(workshop, point)
        local name = id .. ".catalog[" .. index .. "]"
        if not station or station.type ~= "lift" then
            catalogProblems[#catalogProblems + 1] = name .. " has no lift"
        else
            for other, candidate in ipairs(workshop.stations) do
                if other ~= stationIndex and flat(candidate.coords, station.coords) <= Config.VehicleDistance then
                    catalogProblems[#catalogProblems + 1] = name .. " also reaches station " .. other
                end
                if other ~= stationIndex and flat(candidate.coords, point) <= flat(station.coords, point) + 1.0 then
                    catalogProblems[#catalogProblems + 1] = name .. " is not clearly nearest to its lift"
                end
            end
        end
    end
end
check(#Const.CatalogPoints(mechanic) > 0 and #catalogProblems == 0,
    "te_mechanic: every catalog point reaches its lift and only that one " .. table.concat(catalogProblems, ", "))
local garageEnv = { vector3 = vector3, vector4 = vector4 }
assert(load(assert(io.open("te_garage/config/garages.default.lua")):read("*a"), "garages", "t", garageEnv))()
local garages = garageEnv.Config.Garages
local missingGarages = {}
local function needGarage(id, what) if id ~= nil and not garages[id] then missingGarages[#missingGarages + 1] = what .. "=" .. tostring(id) end end
needGarage(Config.Custody.returnGarage, "Custody.returnGarage")
for id, workshop in pairs(Config.Workshops) do
    needGarage(workshop.custody and workshop.custody.returnGarage, id .. ".custody.returnGarage")
end
check(#missingGarages == 0, "te_mechanic: every garage of the default config is a te_garage example garage "
    .. table.concat(missingGarages, ", "))
local example = assert(load(assert(io.open("te_mechanic/config/workshops.example.lua")):read("*a"), "example", "t", {}))()
check(example.Workshops.bennys and example.Workshops.peters and example.Workshops.deadframe,
    "te_mechanic: the old workshops are in the example file")
check(Config.Services.cosmetic ~= nil and Config.Services.illegal ~= nil and Config.Work.zones ~= nil,
    "te_mechanic: services and work zones in their tables")
check(Config.Crash.byClass[0] ~= nil and Config.Crash.byClass[21] ~= nil, "te_mechanic: class 0 kept")

overrides["te_mechanic/config/config.lua"] = [[return {
    Locale = 'de',
    Models = { painter = 'my_booth' },
    Pricing = { workshopShare = 70, vehicleValues = { mycar = 12345 } },
    Workshops = { mine = { label = 'Mine', kind = 'legal', classes = 'all', duty = 0,
        counter = { x = 1.0, y = 2.0, z = 3.0, w = 0.0 }, stations = {}, toolCarts = {}, storage = {},
        custody = { spawn = { x = 1.0, y = 2.0, z = 3.0, w = 0.0 } } } },
}]]
boot("te_mechanic", { "shared/config.lua" })
check(Config.Locale == "de" and Config.Pricing.workshopShare == 70 and Config.Pricing.base ~= nil,
    "te_mechanic: the operator's file merges key by key")
check(Config.Decor.station.paintbooth.model == "my_booth", "te_mechanic: a changed model follows at every use")
check(Config.Workshops.mine and Config.Workshops.bennys == nil and isVector(Config.Workshops.mine.counter, 4),
    "te_mechanic: Workshops replaced as a whole")
check(Config.Pricing.vehicleValues.mycar == 12345 and Config.Pricing.vehicleValues.adder == nil,
    "te_mechanic: Pricing.vehicleValues replaced as a whole")
check(#printed == 0, "te_mechanic: no warning for these overrides")
overrides["te_mechanic/config/config.lua"] = nil

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
