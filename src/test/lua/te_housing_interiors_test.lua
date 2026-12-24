-- The interior templates of te_housing against the interiors of the unmodified GTA map: every point has to lie
-- inside the interior the template names. A wrong sign or the street entrance instead of the flat fails here.
-- Start from the repository root: lua5.3 src/test/lua/te_housing_interiors_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

local HOUSE_FLOORS = 12     -- metres a point may lie above or below the origin of its interior
local REACH = 27            -- metres from the origin, the largest template interior measures about 26

-- Origins of the interiors in the game's own map data.
local PENTHOUSE_A = { -787.8, 334.9, 215.8 }
local PENTHOUSE_B = { -773.2, 322.8, 194.9 }
local PENTHOUSE_C = { -787.8, 334.9, 186.1 }
local ECLIPSE = { -778.5, 331.3, 210.4 }
local DEL_PERRO = { -1468.0, -529.9, 62.3 }
local TINSEL = { -609.6, 51.3, 96.6 }
local INTEGRITY = { -22.6, -590.1, 78.4 }
local WILD_OATS = { -166.4, 481.5, 136.2 }
local HILLCREST = { -855.0, 673.7, 151.5 }
local ARCADIUS = { -139.5, -629.1, 167.8 }
local MAZE_BANK = { -73.8, -819.0, 242.4 }
local LOM_BANK = { -1573.8, -571.0, 107.5 }
local MAZE_WEST = { -1384.6, -478.3, 71.0 }

local ORIGIN = {
    default = { 342.8, -997.4, -100.0 },
    modern_1 = PENTHOUSE_A, modern_2 = PENTHOUSE_C, modern_3 = PENTHOUSE_B, modern_4 = DEL_PERRO,
    modern_5 = ECLIPSE, modern_6 = TINSEL, house_1 = WILD_OATS, house_2 = { 372.7, 405.5, 144.5 },
    eclipse_penthouse = PENTHOUSE_A, eclipse_suite = PENTHOUSE_B, eclipse_tower_3 = ECLIPSE,
    richard_deluxe = DEL_PERRO, integrity_way = INTEGRITY, integrity_28 = INTEGRITY,
    richard_majestic = { -914.9, -374.9, 112.7 }, tinsel_towers = TINSEL,
    vinewood_mansion = WILD_OATS, wild_oats = WILD_OATS, stilt_house_1 = HILLCREST, hillcrest_2874 = HILLCREST,
    conker_2044 = { 328.6, 425.9, 148.0 }, mad_wayne = { -1286.4, 431.8, 96.5 }, mad_wayne_house = { 1400.0, 1148.3, 114.4 },
    arcadius_office = ARCADIUS, maze_bank_office = MAZE_BANK, lom_bank_office = LOM_BANK, maze_west_office = MAZE_WEST,
    ["Executive Rich"] = MAZE_WEST, ["Executive Rich2"] = LOM_BANK, ["Executive Rich3"] = MAZE_BANK,
}

local function points(interior)
    local list = { door = interior.door, wardrobe = interior.wardrobe, menu = interior.menu, plant = interior.plant,
        power = interior.power }
    for _, kind in ipairs({ "robbery", "damage" }) do
        for i, p in ipairs(interior[kind] or {}) do list[kind .. " " .. i] = p end
    end
    return list
end

for _, interior in ipairs(dofile("te_housing/config/config.default.lua").Interiors) do
    local origin = ORIGIN[interior.id]
    local bad = not origin and "no origin in this test" or nil
    for name, p in pairs(origin and points(interior) or {}) do
        local distance = math.sqrt((p.x - origin[1]) ^ 2 + (p.y - origin[2]) ^ 2)
        if distance > REACH or math.abs(p.z - origin[3]) > HOUSE_FLOORS then
            bad = ("%s is %.0f m away, %.0f m in height"):format(name, distance, p.z - origin[3])
        end
    end
    check(not bad, interior.id .. ": every point inside its interior" .. (bad and (" - " .. bad) or ""))
end

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
