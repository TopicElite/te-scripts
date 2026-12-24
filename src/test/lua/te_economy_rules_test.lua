-- te_economy's write rules on their own: comment, author, value and multiplier ranges, what a rollback restores
-- and the rate limit of the game menu.
-- Start from the repository root: lua5.3 src/test/lua/te_economy_rules_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_economy/server/rules.lua")
local R = EconomyRules

check(R.comment("  price fix \n") == "price fix", "comment: trimmed, control characters become spaces")
check(select(2, R.comment("ab")) == "comment_missing" and select(2, R.comment(nil)) == "comment_missing"
    and select(2, R.comment("   ")) == "comment_missing", "comment: shorter than 3 characters or missing is refused")
check(select(2, R.comment(("x"):rep(256))) == "comment_too_long" and R.comment(("ä"):rep(255)) ~= nil,
    "comment: 255 characters count as characters, not bytes")
check(select(2, R.comment("ab\255cd")) == "comment_invalid", "comment: invalid UTF-8 is refused")

check(R.author("game", "Max") == "game:Max" and R.author("console") == "console", "author: origin and name")
local long = R.author("game", ("ü"):rep(40))
check(#long <= 64 and utf8.len(long) ~= nil, "author: cut to 64 bytes on a character boundary")

check(R.value("12.345", { unit = "usd" }) == 12.35 and R.value(7, {}) == 7, "value: rounded to cents")
check(select(2, R.value("abc", {})) == "value_invalid" and select(2, R.value(0 / 0, {})) == "value_invalid"
    and select(2, R.value(math.huge, {})) == "value_invalid", "value: no number, NaN and infinity are refused")
local _, code, min, max = R.value(5000, { unit = "usd", min = 100, max = 1000 })
check(code == "value_range" and min == 100 and max == 1000, "value: outside min/max of the seed, with the range")
check(select(2, R.value(-1, { unit = "usd" })) == "value_range" and R.value(-1, { unit = "ratio" }) == -1,
    "value: money is never negative, other units may be")

check(R.multiplier("1.2345", {}) == 1.235 and select(2, R.multiplier(0, { min = 0 })) == "value_range"
    and select(2, R.multiplier(9, {})) == "value_range" and R.multiplier(8, { max = 10 }) == 8,
    "multiplier: three decimals, above 0, inside the category's range")

check(R.same(1, 1.0001) and R.same(nil, nil) and not R.same(nil, 0) and not R.same(1, 1.01), "same: DECIMAL precision")

local changes = {
    { id = 1, revision = 3, kind = "price", key = "a.x", old_value = 10, new_value = 20 },
    { id = 2, revision = 4, kind = "price", key = "a.x", old_value = 20, new_value = 30 },
    { id = 3, revision = 4, kind = "multiplier", key = "a", old_value = 1, new_value = 2 },
    { id = 4, revision = 5, kind = "price", key = "b.y", old_value = nil, new_value = 5 },
    { id = 5, revision = 5, kind = "multiplier", key = "a", old_value = 2, new_value = 1 },
    { id = 6, revision = 2, kind = "price", key = "c.z", old_value = 1, new_value = 2 },
}
local plan = R.rollbackPlan(changes, 2)
check(#plan == 2 and plan[1].kind == "price" and plan[1].key == "a.x" and plan[1].value == 10
    and plan[2].key == "b.y" and plan[2].value == nil,
    "rollback: each key back to its value at the target, nil = no own price, unchanged in sum left out")
check(#R.rollbackPlan(changes, 3) == 2 and R.rollbackPlan(changes, 3)[1].value == 20, "rollback: from a later target")
check(#R.rollbackPlan(changes, 5) == 0, "rollback: nothing after the newest revision")

local limit = R.limiter({ gap = 1000, window = 10000, max = 3 })
check(limit.allow(1, 0) and not limit.allow(1, 500) and limit.allow(2, 500), "limiter: a gap per caller")
check(limit.allow(1, 1500) and limit.allow(1, 3000) and not limit.allow(1, 4500), "limiter: at most max in the window")
check(limit.allow(1, 10500), "limiter: the window moves on")
limit.forget(1)
check(limit.allow(1, 10600), "limiter: forget clears a caller")

if failures > 0 then
    io.write(failures .. " failure(s)\n")
    os.exit(1)
end
io.write("all passed\n")
