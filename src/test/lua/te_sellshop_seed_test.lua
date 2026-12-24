-- server/main.lua of te_sellshop with FiveM and te_bridge stubbed: the item prices reach the price catalogue at the first
-- load and again when te_economy starts later.
-- Start from the repository root: lua5.3 src/test/lua/te_sellshop_seed_test.lua

local fx = dofile("src/test/lua/fx_exports.lua")   -- calls between resources lose what FiveM loses
local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end

local function noop() end
local handlers, onChange, seeded = {}, nil, {}
function GetCurrentResourceName() return "te_sellshop" end
function AddEventHandler(name, fn) handlers[name] = fn end
function SetTimeout(_, fn) fn() end
CreateThread, TriggerClientEvent = noop, noop
exports = fx.exports(setmetatable({ te_bridge = setmetatable({
    seedPrices = function(_, entries) for _, e in ipairs(entries) do seeded[e.key] = e end end,
}, { __index = function() return noop end }) }, { __call = noop }))
TE = { callback = { register = noop }, command = noop }
Config = { priceSource = true }
local merchants = {
    { id = "smith", label = "Smith", items = { { item = "gold", price = 500, label = "Gold bar" }, { item = "stone", price = 0 } } },
    { id = "other", items = { { item = "gold", price = 100 }, { item = "iron", price = 20 } } },
}
SellshopSource = { onChange = function(fn) onChange = fn end, all = function() return merchants end, load = noop }
SellshopRules, SellshopStore = {}, {}
dofile("te_sellshop/server/main.lua")

onChange(merchants, 1)
check(seeded.gold and seeded.gold.price == 500 and seeded.gold.label == "Smith · Gold bar" and seeded.iron.price == 20,
    "first load: every item once, the first merchant's price")
check(seeded.stone == nil, "an item without a price is not handed over")

seeded = {}
handlers.onResourceStart("some_script")
check(next(seeded) == nil, "another resource starts: nothing to do")
handlers.onResourceStart("te_economy")
check(seeded.gold and seeded.iron, "te_economy started later: it gets the prices then")

seeded, Config.priceSource = {}, false
handlers.onResourceStart("te_economy")
check(next(seeded) == nil, "without priceSource nothing is handed over")

if failures > 0 then
    io.write(("%d checks failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
