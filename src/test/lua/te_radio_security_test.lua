-- Frequencies of te_radio have one written form, and a lock counts for everybody outside the group: the real server and
-- rules files with a stubbed game and voice script.
-- Start from the repository root: lua5.3 src/test/lua/te_radio_security_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end

local function noop() end
local handlers, callbacks, calls, sent, stored = {}, {}, {}, {}, nil
local jobs = { [1] = "police", [2] = "ambulance", [3] = "taxi", [4] = "police" }
local clock = 0
local bags = {}

Config = dofile("te_radio/config.default.lua")
GetCurrentResourceName = function() return "te_radio" end
GetGameTimer = function() clock = clock + 1000 return clock end
GetPlayers = function() return { "1", "2", "3", "4" } end
GetPlayerName = function(src) return "Player " .. src end
Player = function(src)
    bags[src] = bags[src] or {}
    return { state = setmetatable({ set = function(_, key, value) bags[src][key] = value end }, { __index = bags[src] }) }
end
TriggerClientEvent = function(name, src, ...) sent[#sent + 1] = { name = name, src = src, args = { ... } } end
AddEventHandler = function(name, fn) handlers[name] = fn end
RegisterNetEvent = function(name, fn) handlers[name] = fn end
CreateThread, Wait = noop, noop
json = { encode = function(v) stored = v return "stored" end, decode = function() return stored end }
MySQL = { single = { await = function() return stored and { presets = "stored" } or {} end }, query = { await = noop } }
Schema = { await = function() return true end }
TE = { locale = function(key) return key end, notify = noop, callback = { register = function(name, fn) callbacks[name] = fn end } }
exports = setmetatable({ te_bridge = setmetatable({
    getJob = function(_, src) return { name = jobs[src] } end, getIntegration = function() return "pma-voice" end,
    getRadioPermittedRanges = function(_, src) return src == 3 and { { from = "950.0", to = "950.0" } } or {} end,
    getCharacterId = function(_, src) return "char" .. src end, getItemCount = function() return 1 end,
}, { __index = function(_, name) return function(_, ...)
    calls[#calls + 1] = name .. " " .. table.concat({ ... } and (function(t) for i, v in ipairs(t) do t[i] = tostring(v) end return t end)({ ... }), " ")
end end }) }, { __call = noop })
dofile("te_radio/shared/rules.lua")
dofile("te_radio/server/main.lua")

-- ---- one form ----
for text, want in pairs({ ["123.4"] = "123.4", ["123.40"] = "123.4", ["123.400"] = "123.4", ["0123.4"] = "123.4", [" 123.4 "] = "123.4",
    ["123"] = "123.0", ["123."] = "123.0", ["911.0"] = "911.0", ["123.456"] = "123.456", ["0.5"] = "0.5" }) do
    check(Rules.frequency(text) == want, ("%q is %s"):format(text, want))
end
for _, text in ipairs({ "", "0", "0.0", "abc", "1e3", "0x7B", "-5", "12,5", "123.4001", "1234567", "1.2.3" }) do
    check(Rules.frequency(text) == nil, ("%q is no frequency"):format(text))
end
check(Rules.frequency(nil) == nil and Rules.frequency(123.5) == "123.5", "nothing and numbers")

-- ---- locking ----
local function find(entry) for i, c in ipairs(calls) do if c == entry then return i end end end

local ok, frequency = callbacks.blockFrequency(1, "123.4")
check(ok == true and frequency == "123.4", "the group locks a frequency")
local permit, lock = find("setRadioRangePermitted 1 true 123.4 123.4"), find("setRadioRangeSecured true 123.4 123.4")
check(permit and lock and permit < lock, "its members have the permit before the lock takes the others out")
check(find("setRadioRangePermitted 4 true 123.4 123.4") and not find("setRadioRangePermitted 2 true 123.4 123.4"), "only its members")
local left = {}
for _, m in ipairs(sent) do if m.name == "te_radio:leaveFrequency" then left[m.src] = m.args[1] end end
check(left[2] == "123.4" and left[3] == "123.4" and not left[1] and not left[4], "everybody else is told to leave it")

calls = {}
for _, other in ipairs({ "123.4", "123.40", "0123.4", "123.400" }) do
    local again, why = callbacks.blockFrequency(2, other)
    check(again == false and why == "frequency_already_blocked", ("another group cannot lock it as %s"):format(other))
end
check(#calls == 0, "and gets no permit by trying")
check(callbacks.blockFrequency(2, "0911.00") == false and callbacks.blockFrequency(2, "2000.50") == false, "fixed ranges stay fixed in every form")
check(callbacks.unblockFrequency(2, "123.40") == false, "another group cannot lift it")
check(callbacks.unblockFrequency(4, "123.40") == true and find("setRadioRangeSecured false 123.4 123.4") ~= nil, "a member lifts it, in any form")
check(callbacks.blockFrequency(2, "123.40") == true, "then it is free for others")

calls = {}
handlers.onResourceStop("te_radio")
check(find("setRadioRangeSecured false 123.4 123.4") ~= nil, "locks end with the resource")

-- ---- joining: also with voice scripts that enforce nothing ----
callbacks.unblockFrequency(2, "123.4")
callbacks.blockFrequency(1, "123.4")
local may = callbacks.mayUseFrequency
check(may(1, "123.40") and may(4, "123.4") and not may(2, "123.40") and not may(3, "0123.4"), "a locked frequency only for the group")
check(may(1, "911.0") and not may(3, "911.0") and may(3, "105.5"), "a secured one only for its faction, an open one for everybody")
check(may(3, "950.0") and not may(2, "abc"), "a permit from another script counts, nonsense does not")
sent = {}
handlers["te_bridge:voice:radioFrequency"](2, 1, "123.4")
check(#sent == 1 and sent[1].name == "te_radio:leaveFrequency" and sent[1].src == 2, "whoever gets in another way is told to leave")
sent = {}
handlers["te_bridge:voice:radioFrequency"](4, 1, "123.4")
check(#sent == 0, "a member stays")

-- ---- saved frequencies ----
callbacks.savePreset(3, "Work", "150.50")
check(stored and stored[1].frequency == "150.5", "saved in the one form")
callbacks.savePreset(3, "Work 2", "150.5")
check(#stored == 1 and stored[1].label == "Work 2", "the same frequency is not saved twice")
check(callbacks.deletePreset(3, "0150.5") == true and #stored == 0, "and deleted in any form")
check(callbacks.setRadioName(3, "~r~Chief\n<b>") == true and bags[3].radioName == "rChiefb", "a radio name without colour codes and control characters")

if failures > 0 then
    io.write(("%d checks failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
