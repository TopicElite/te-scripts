-- Input of the te_creatorcode commands outside of FiveM (same rules as the panel's creator codes).
-- Start from the repository root: lua5.3 src/test/lua/te_creatorcode_codes_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_creatorcode/server/codes.lua")
local C = CreatorCodes

local entry = C.parseAdd({ " MrStreamer ", "MrStreamer", "123456789012345678", "2" })
check(entry and entry.code == "mrstreamer" and entry.twitch == "MrStreamer" and entry.discordId == "123456789012345678"
    and entry.tier == 2, "add: code trimmed and lowercased, tier as number")
check(C.parseAdd({ "abc", "abc", "discord:123456789", "1" }).discordId == "123456789", "add: discord: prefix taken off")
check(C.parseAdd({ "abc", "abc", "<@123456789>", "1" }).discordId == "123456789", "add: Discord mention accepted")

local function problem(args) return select(2, C.parseAdd(args)) end
check(problem({ "abc", "abc", "123456789" }) == "cmd_usage_add", "add: three arguments → usage")
check(problem({ "a", "abc", "123456789", "1" }) == "cmd_bad_code", "add: one character refused")
check(problem({ "a-b", "abc", "123456789", "1" }) == "cmd_bad_code", "add: dash refused")
check(problem({ string.rep("a", 51), "abc", "123456789", "1" }) == "cmd_bad_code", "add: longer than 50 refused")
check(problem({ "abc", string.rep("x", 101), "123456789", "1" }) == "cmd_bad_twitch", "add: Twitch name over 100 refused")
check(problem({ "abc", "abc", "1234", "1" }) == "cmd_bad_discord", "add: Discord id too short refused")
check(problem({ "abc", "abc", "12345abc", "1" }) == "cmd_bad_discord", "add: Discord id with letters refused")
check(problem({ "abc", "abc", "123456789", "0" }) == "cmd_bad_tier", "add: tier 0 refused")
check(problem({ "abc", "abc", "123456789", "4" }) == "cmd_bad_tier", "add: tier 4 refused")
check(problem({ "abc", "abc", "123456789", "1.5" }) == "cmd_bad_tier", "add: fractional tier refused")
check(problem({ "abc", "abc", "123456789", "x" }) == "cmd_bad_tier", "add: tier not a number refused")
check(C.normalize("  ABC ") == "abc", "normalize: like the redeeming in the game")

if failures > 0 then
    io.write(("%d check(s) failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
