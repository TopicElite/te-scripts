-- te_economy/server/write.lua with MySQL stubbed: a save against a state the admin no longer sees is a conflict, one
-- against a value nobody touched since is written although other values changed.
-- Start from the repository root: lua5.3 src/test/lua/te_economy_write_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_economy/server/keys.lua")
dofile("te_economy/server/rules.lua")

-- revision 5: fee.a changed in 5, fee.b in 2, the multiplier of fee in 4
local revision = 5
local changes = {
    { revision = 2, kind = "price", key = "fee.b" },
    { revision = 4, kind = "multiplier", key = "fee" },
    { revision = 5, kind = "price", key = "fee.a" },
}
local written = 0
local function scalar(query, params)
    if query:find("FROM te_economy_state", 1, true) then return revision end
    if query:find("FROM te_economy_change", 1, true) then
        for _, c in ipairs(changes) do
            if c.kind == params[1] and c.key == params[2] and c.revision > params[3] then return 1 end
        end
        return nil
    end
    return 1
end
local function single(query)
    if query:find("te_economy_category", 1, true) then return { multiplier = 1, min_multiplier = 0.5, max_multiplier = 2 } end
    return { key = "x", category = "fee", label = "x", base_value = 100, unit = "usd", min_value = 0, max_value = 1000, resource = "r" }
end
MySQL = {
    scalar = { await = scalar }, single = { await = single },
    query = { await = function(query)
        if query:find("FROM te_economy_change", 1, true) then
            return { { id = 3, revision = 5, kind = "price", key = "fee.a", old_value = 50, new_value = 100 } }
        end
        return {}
    end },
    transaction = { await = function() written = written + 1 return true end },
}
TeEconomy = { CATEGORY_ENSURE = "INSERT", Load = function() end, Cut = function(text) return text end, UNITS = {},
    Effective = function() return 0 end }
dofile("te_economy/server/write.lua")

local function price(key, base)
    return TeEconomy.Apply({ { kind = "price", key = key, value = 111 } }, "game:Max", "test comment", { base = base })
end

local result, why = price("fee.a", 3)
check(result == nil and why == "conflict" and written == 0, "price changed after the state the admin saw: conflict, nothing written")
check(price("fee.a", 5) == 6 and written == 1, "the same price against the current state is written")
check(price("fee.b", 3) == 6, "another price changed meanwhile: no conflict")
check(price("fee.a", nil) == 6, "without a base (console) nothing is compared")
result, why = TeEconomy.Apply({ { kind = "price", key = "fee.a" } }, "game:Max", "test comment", { base = 4 })
check(result == nil and why == "conflict", "back to the start value: same check")
result, why = TeEconomy.Apply({ { kind = "multiplier", key = "fee", value = 1.5 } }, "game:Max", "test comment", { base = 3 })
check(result == nil and why == "conflict", "multiplier: same check")
check(TeEconomy.Apply({ { kind = "multiplier", key = "fee", value = 1.5 } }, "game:Max", "test comment", { base = 4 }) == 6,
    "multiplier: untouched since, written")
result, why = TeEconomy.Rollback(2, "game:Max", "test comment", 4)
check(result == nil and why == "conflict", "rollback: any newer revision is a conflict, it would be taken back unseen")
check(TeEconomy.Rollback(4, "game:Max", "test comment", 5) == 6, "rollback against the current state")
check(TeEconomy.MenuData().revision == 5, "the menu gets the revision of the database, not of the last load")

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
