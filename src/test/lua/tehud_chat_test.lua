-- The hint for a command nobody knows (te_hud/server/chat.lua) outside of FiveM: with qb-core, which cancels
-- chatMessage for every '/', with a script that handles the command, and with nobody listening.
-- Start from the repository root: lua5.3 src/test/lua/tehud_chat_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    print((ok and "ok   " or "FAILED: ") .. what)
end

local handlers, sent, listeners, seen, cancelled

local function load(unknown, joins)
    handlers, sent, listeners, seen, cancelled = {}, {}, {}, {}, false
    Config = { Chat = { enabled = true, unknownCommands = unknown, joins = joins } }
    TE = { locale = function(key, ...) return table.concat({ key, ... }, " ") end }
    GetCurrentResourceName = function() return "te_hud" end
    GetPlayerName = function() return "Alex" end
    GetResourceState = function() return "missing" end
    GetRegisteredCommands = function() return {} end
    AddEventHandler = function(name, fn) handlers[name] = fn end
    RegisterNetEvent = AddEventHandler
    TriggerClientEvent = function(_, target, message) sent[#sent + 1] = { target = target, text = message.args[#message.args] } end
    SetTimeout = function() end
    exports = setmetatable({}, { __call = function() end })
    CancelEvent = function() cancelled = true end
    WasEventCanceled = function() return cancelled end
    TriggerEvent = function(name, _, _, text)
        cancelled = false
        if name ~= "chatMessage" then return end
        seen[#seen + 1] = text
        for _, fn in ipairs(listeners) do fn(text) end
    end
    dofile("te_hud/server/chat.lua")
end

local function unknown(command)
    source, sent, seen = 1, {}, {}
    handlers["__cfx_internal:commandFallback"](command)
    return #sent
end

local qbcore = function(text) if text:sub(1, 1) == "/" then CancelEvent() end end
local oldScript = function(text) if text:match("^/heal") then CancelEvent() end end

load("hint")
check(unknown("nope 1 2") == 1 and sent[1].target == 1 and sent[1].text == "chat_unknown nope", "nobody cancels: hint to the player only")
check(#seen == 1, "nobody cancels: no second event")
check(cancelled, "the message of the runtime itself is suppressed")

load("hint")
listeners = { qbcore }
check(unknown("nope") == 1 and sent[1].text == "chat_unknown nope", "qb-core cancels every slash: the hint comes all the same")
check(#seen == 2 and seen[2] == "/", "qb-core: asked once with a bare slash")
check(unknown("again") == 1 and #seen == 1, "qb-core: the answer is remembered")
listeners = { oldScript }
handlers["onResourceStop"]("qb-core")
check(unknown("heal 5") == 0 and #seen == 2, "resources changed: asked again")

load("hint")
listeners = { oldScript }
check(unknown("heal") == 0, "a script takes the command from chatMessage: no hint")
check(unknown("nope") == 1, "the same script, another command: hint")

load("chat")
listeners = { qbcore }
check(unknown("login secret") == 0, "unknownCommands 'chat': a cancelled line never becomes public")
listeners = {}
check(unknown("nope") == 1 and sent[1].target == -1 and sent[1].text == "/nope", "unknownCommands 'chat': otherwise it goes out")

-- ---- joined / left ----
local convars = {}
GetConvarInt = function(name, default) return convars[name] or default end
local function lines(joins)
    load("hint", joins)
    source = 1
    if handlers["playerJoining"] then handlers["playerJoining"]() end
    local joined = #sent
    handlers["playerDropped"]("quit")
    return joined, #sent - joined
end
local joined, left = lines(nil)
check(joined == 0 and left == 0, "joined / left: off without a setting")
joined, left = lines(true)
check(joined == 1 and left == 1 and sent[1].target == -1, "joined / left: on with joins = true")
convars.chat_showJoins = 0
joined, left = lines(true)
check(joined == 0 and left == 1, "joined / left: the convar of the cfx chat still switches one off")

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
print("all checks passed")
