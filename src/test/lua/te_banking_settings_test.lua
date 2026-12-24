-- server/settings.lua of te_banking with FiveM and te_bridge stubbed: the first load always publishes the settings,
-- also when Settings.get() ran before it and there is no config channel.
-- Start from the repository root: lua5.3 src/test/lua/te_banking_settings_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

local threads = {}
function GetCurrentResourceName() return "te_banking" end
function CreateThread(fn) threads[#threads + 1] = fn end
local handlers = {}
function AddEventHandler(name, fn) handlers[name] = fn end
function SetTimeout(_, fn) fn() end
function Wait() error("stop") end
GlobalState = {}
Log = { warn = function() end, info = function() end, error = function() end }

local channel = { data = nil, rev = nil }
local catalogue, seeded = nil, {}
local reports = {}
local stub = { te_bridge = {
    getConfig = function() return channel.data, channel.rev end,
    getPrice = function(_, key) return catalogue and catalogue[key] end,
    reportConfig = function(_, _, _, rev, ok, problem) reports[#reports + 1] = { rev = rev, ok = ok, problem = problem } end,
    publishFileConfig = function() end,
    seedPrices = function(_, entries) for _, e in ipairs(entries) do seeded[e.key] = e.price end end,
} }
setmetatable(stub.te_bridge, { __index = function() return function() end end })
exports = dofile("src/test/lua/fx_exports.lua").exports(stub)   -- calls between resources lose what FiveM loses

dofile("te_banking/shared/logic.lua")
Config = dofile("te_banking/config/config.default.lua")
dofile("te_banking/server/settings.lua")

-- other server files ask early, before the start thread loaded anything
local early = Settings.get()
check(early ~= nil and #early.branches > 0, "get before load: the file values")
check(GlobalState.teBanking == nil, "get before load: nothing published yet")

check(Settings.load() == true, "first load without a channel is taken")
check(GlobalState.teBanking ~= nil and #GlobalState.teBanking.branches > 0,
    "first load publishes the branches for the clients")

check(Settings.load() == false, "a later load without a channel keeps the settings")

channel.data, channel.rev = { bankName = "Other" }, 3
check(Settings.load() == true and GlobalState.teBanking.bankName == "Other", "a channel revision replaces the file")

-- fees: the catalogue behind te_bridge and the file
local fees = Config.settings.fees
local function source(value, extra)
    seeded = {}
    channel.data, channel.rev = { priceSource = value, fees = extra }, channel.rev + 1
    Settings.load()
end
source("auto")
check(Settings.fee("card") == fees.card and Settings.fee("pinChange") == fees.pinChange,
    "auto without a catalogue: the fees of the file")
check(seeded["te_banking:sharedAccount"] == fees.sharedAccount and seeded["te_banking:pinChange"] == fees.pinChange,
    "auto: every fee goes to the catalogue as a starting value")
catalogue = { ["te_banking:card"] = 75, ["te_banking:ibanChange"] = 0 }
check(Settings.fee("card") == 75 and Settings.fee("ibanChange") == 0, "auto: the price of the catalogue wins, also 0")
check(Settings.fee("pinChange") == fees.pinChange, "auto: a key the catalogue does not have keeps the fee of the file")
source("auto", { card = -1 })
check(Settings.fee("card") == nil and seeded["te_banking:card"] == nil, "auto: a fee below 0 locks the service")
seeded = {}
handlers.onResourceStart("te_economy")
check(seeded["te_banking:pinChange"] == fees.pinChange, "te_economy started later: it gets the fees then")
source("bridge")
check(Settings.fee("card") == 75 and Settings.fee("pinChange") == nil, "bridge: a missing price locks the service")
source("config")
check(Settings.fee("card") == fees.card and next(seeded) == nil, "config: only the file, nothing handed over")

-- a refused revision stays reported as refused, also when it is the first thing te_banking loads after a restart
channel.data, channel.rev = { fees = { card = "free" } }, 40
reports = {}
check(Settings.load() == false and #reports == 1 and reports[1].ok == false and #reports[1].problem > 0,
    "a refused revision is reported with its problems")
dofile("te_banking/server/settings.lua")
reports = {}
check(Settings.load() == true and #reports == 1 and reports[1].ok == false and Settings.get().fees.card == fees.card,
    "refused at the first load: the file counts, the report still says refused")

if failures > 0 then
    io.write(failures .. " check(s) failed\n")
    os.exit(1)
end
io.write("all passed\n")
