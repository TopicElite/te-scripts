-- The suggestions of the te_hud chat (te_hud/client/chat/chat.lua) outside of FiveM: after a restart the ones other
-- scripts sent earlier come back from te_bridge, each command once.
-- Start from the repository root: lua5.3 src/test/lua/tehud_suggestions_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    print((ok and "ok   " or "FAILED: ") .. what)
end

local handlers, exported, events, sent, foreign, kept
local function noop() end

local function start(options)
    options = options or {}
    handlers, exported, events, sent = {}, {}, {}, {}
    foreign = options.foreign
    kept = options.kept or {}
    Config = { Chat = { enabled = "auto", foreign = { "chat" } } }
    TE = {
        locale = function(key) return key end, keybind = noop, keyCommands = function() return {} end,
        chatSuggestions = function() return kept end,
    }
    local listeners = {}
    Hud = {
        ready = true, cinema = false, sendDisabled = noop, onServer = noop, focus = noop,
        on = function(name, fn) listeners[name] = fn end, send = function(m) sent[#sent + 1] = m end,
        hasFocus = function() return false end, flagged = function() return false end,
    }
    GetCurrentResourceName = function() return "te_hud" end
    GetResourceState = function(name) return name == foreign and "started" or "missing" end
    GetRegisteredCommands = function() return {} end
    SetTextChatEnabled, TriggerServerEvent, RegisterNUICallback = noop, noop, noop
    SetTimeout = function(_, fn) fn() end
    SendNUIMessage = function(m) sent[#sent + 1] = m end
    AddEventHandler = function(name, fn) handlers[name] = fn end
    RegisterNetEvent = function(name, fn) handlers[name] = fn end
    TriggerEvent = function(name, ...)
        events[#events + 1] = name
        if handlers[name] then handlers[name](...) end
    end
    exports = setmetatable({}, { __call = function(_, name, fn) exported[name] = fn end })
    dofile("te_hud/client/chat/chat.lua")
end

local function synced()
    local list = {}
    for _, message in ipairs(sent) do
        if message.op == "sync" then list = message.suggestions end
    end
    local byName, count = {}, 0
    for _, entry in ipairs(list) do byName[entry.name] = entry; count = count + 1 end
    return byName, count
end

local EARLIER = { { name = "/givecash", help = "Give cash", params = { { name = "id", help = "player id" } } }, { name = "/tp", help = "Teleport" } }

start({ kept = EARLIER })
local list, count = synced()
check(count == 2 and list["/givecash"].params[1].name == "id" and list["/tp"].help == "Teleport", "restart: the earlier suggestions are there with help and params")

handlers["chat:addSuggestion"]("/tp", "Newer")
handlers["onClientResourceStart"]("other")
sent = {}
foreign = "chat"
handlers["onClientResourceStart"]("chat")
foreign = nil
handlers["onClientResourceStop"]("chat")
list, count = synced()
check(count == 2 and list["/tp"].help == "Newer", "chat off and on again: no doubles, the newer text stays")

events = {}
exported.addSuggestion("/own", "Own")
exported.removeSuggestion("/own")
check(events[1] == "chat:addSuggestion" and events[2] == "chat:removeSuggestion", "the exports go out as events, so te_bridge keeps them as well")
check(sent[#sent].op == "unsuggest" and sent[#sent].name == "/own", "and reach the own list")

start({ kept = EARLIER, foreign = "chat" })
exported.addSuggestion("/own", "Own")
check(#events == 0, "another chat runs: the exports show nothing there")

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
print("all checks passed")
