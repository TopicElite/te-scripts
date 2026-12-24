-- Catalogue and Tebex packages of te_coinshop from the config, outside of FiveM: checks of the entries and when a
-- table may be filled. Start from the repository root: lua5.3 src/test/lua/te_coinshop_seed_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_coinshop/server/seed.lua")
local S = CoinshopSeed

-- the default config is plain data and brings nothing to seed
local source = assert(io.open("te_coinshop/config.default.lua")):read("a")
local config = load(source, "config.default.lua", "t", {})()
check(type(config.catalog) == "table" and #config.catalog == 0, "default config: empty catalog")
check(type(config.packages) == "table" and #config.packages == 0, "default config: empty packages")

-- vehicles
local item = S.item({ model = "zentorno", price = 2500 })
check(item and item.label == "zentorno" and item.stock == -1 and item.discount == 0 and item.testdrive and item.enabled,
    "item: defaults, label from the model")
check(S.item({ model = "bad model", price = 1 }) == nil, "item: model with a space refused")
check(S.item({ model = string.rep("a", 41), price = 1 }) == nil, "item: model longer than 40 refused")
check(S.item({ model = "t20", price = -1 }) == nil, "item: negative price refused")
check(S.item({ model = "t20", price = 1.5 }) == nil, "item: fractional price refused")
check(S.item({ model = "t20", price = 1, discount = 101 }) == nil, "item: discount over 100 refused")
check(S.item({ model = "t20", price = 1, stock = -2 }) == nil, "item: stock below -1 refused")
check(S.item({ model = "t20", price = 1, image = "http://x.example/a.png" }) == nil, "item: plain http image refused")
check(S.item({ model = "t20", price = 1, image = "https://cdn.example/a.png" }).image == "https://cdn.example/a.png",
    "item: https image kept")
check(S.item({ model = "t20", price = 1, testdrive = false }).testdrive == false, "item: testdrive off")

-- categories
local cats, problems = S.catalog({
    { label = "Sports", items = { { model = "zentorno", price = 1 }, { model = "", price = 1 } } },
    { label = "" },
    { label = "Empty" },
})
check(#cats == 2 and #cats[1].items == 1 and #cats[2].items == 0, "catalog: bad vehicle and bad category skipped")
check(#problems == 2, "catalog: one problem per skipped entry")
check(select(1, S.catalog(nil)) and #S.catalog(nil) == 0, "catalog: nil gives nothing")

-- packages
local rows, packageProblems = S.packages({
    { id = 6123456, label = "1000 coins", coins = 1000 },
    { id = 6123456, label = "again", coins = 5 },
    { id = 0, label = "zero", coins = 5 },
    { id = 7, label = "no coins", coins = 0 },
    { id = 8, label = "off", coins = 10, enabled = false },
})
check(#rows == 2 and rows[1].id == 6123456 and rows[2].enabled == false, "packages: valid ones kept, enabled flag")
check(#packageProblems == 3, "packages: duplicate id, id 0 and 0 coins refused")

-- when to seed
check(S.shouldSeed(0, 3), "seed: empty table, config has entries")
check(not S.shouldSeed(1, 3), "seed: table holds rows, the file is not read")
check(not S.shouldSeed(0, 0), "seed: nothing in the config")

if failures > 0 then
    io.write(("%d check(s) failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
