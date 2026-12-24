-- Prices of te_mechanic outside of FiveM: te_economy is optional. Without it nothing is seeded, no export is
-- called and no service is locked; with it the catalogue values replace the settings and a missing key locks.
-- Start from the repository root: lua5.3 src/test/lua/vehicle_economy_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

local economyState = "missing"
local prices = {}
local calls = {}

function GetResourceState(name)
    if name == "te_economy" then return economyState end
    return "started"
end
function GetCurrentResourceName() return "te_mechanic" end
function AddStateBagChangeHandler() end
function AddEventHandler() end
function CreateThread() end
function SetTimeout() end
function joaat(text) return #text end
GlobalState = {}

local logged = {}
Log = {
    debug = function(fmt, ...) logged[#logged + 1] = "debug " .. fmt:format(...) end,
    info = function(fmt, ...) logged[#logged + 1] = "info " .. fmt:format(...) end,
    warn = function(fmt, ...) logged[#logged + 1] = "warn " .. fmt:format(...) end,
}

exports = { -- luacheck: ignore 111
    te_economy = setmetatable({}, { __index = function(_, name)
        return function(_, ...)
            calls[#calls + 1] = name
            if economyState ~= "started" then error("No such export " .. name .. " in resource te_economy") end
            if name == "Price" then return prices[(...)] end
            if name == "Prices" then return {} end
            return true
        end
    end }),
}

Config = {
    Pricing = {
        referenceValue = 50000, minServicePrice = 10, workshopShare = 20, towingFee = 300,
        deposit = { percent = 10, amount = 0, min = 0, max = 0, minOrder = 0 },
        surcharge = { fallback = 25, rush = 50 },
        discount = { regular = 5 },
    },
    Services = { repair = { engine = { label = "Engine", price = 100 } } },
    Parts = { brake_pad = { label = "Brake pad", buyPrice = 40 } },
}
Pricing = { findService = function(id) return Config.Services.repair[id] end }

dofile("te_mechanic/server/core/economy.lua")

-- te_economy not running
check(Economy.seed() == false, "seed is skipped without te_economy")
Economy.refresh()
check(#calls == 0, "no te_economy export is called without te_economy")
check(Economy.servicePriced("engine") == true, "services stay available without te_economy")
check(Economy.towingFee() == 300, "towing fee from the settings without te_economy")
check(Economy.vehicleValue(1) == nil, "vehicle value falls back to the settings without te_economy")
local skipped = false
for _, line in ipairs(logged) do
    if line:find("warn", 1, true) == 1 then skipped = false; break end
    if line:find("te_economy is not running", 1, true) then skipped = true end
end
check(skipped, "the log says that the settings apply, without a warning")

-- te_economy running with every value
economyState = "started"
prices = {
    ["workshop.vehicle_value.default"] = 60000, ["workshop.min_service_price"] = 15,
    ["workshop.deposit.percent"] = 10, ["workshop.deposit.amount"] = 0, ["workshop.deposit.min"] = 0,
    ["workshop.deposit.max"] = 0, ["workshop.deposit.min_order"] = 0, ["workshop.surcharge.fallback"] = 25,
    ["workshop.surcharge.rush"] = 50, ["workshop.discount.regular"] = 5, ["workshop.workshop_share"] = 20,
    ["workshop.towing"] = 350, ["workshop.service.engine"] = 120, ["workshop.part.brake_pad"] = 45,
}
check(Economy.seed() == true, "seed goes through while te_economy runs")
Economy.refresh()
check(Config.Services.repair.engine.price == 120, "service price from te_economy")
check(Config.Pricing.towingFee == 350, "towing fee from te_economy")
check(Economy.vehicleValue(1) == 60000, "default vehicle value from te_economy")
check(Economy.servicePriced("engine") == true, "priced service is available")

-- te_economy running, but a key is missing there
prices["workshop.service.engine"] = nil
Economy.refresh()
check(Economy.servicePriced("engine") == false, "service without a catalogue value is locked")

-- te_economy stops again: the lock goes away
economyState = "stopped"
Economy.refresh()
check(Economy.servicePriced("engine") == true, "lock lifted after te_economy stopped")

if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all passed\n")
