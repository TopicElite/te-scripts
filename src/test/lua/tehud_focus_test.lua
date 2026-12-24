-- Focus of te_hud (te_hud/client/core/nui.lua) before and after the page reported 'ready', outside of FiveM.
-- Start from the repository root: lua5.3 src/test/lua/tehud_focus_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    print((ok and "ok   " or "FAILED: ") .. what)
end

local function noop() end
local log, callbacks = {}, {}
Config = { Commands = {} }
GlobalState = {}
TE = { command = noop }
Hud = setmetatable({ settings = {} }, { __index = function() return noop end })
rawset(Hud, "ready", false)
rawset(Hud, "loaded", false)
rawset(Hud, "chatConfig", false)
rawset(Hud, "chatActive", false)
AddStateBagChangeHandler, AddEventHandler, CreateThread = noop, noop, noop
RegisterNUICallback = function(name, fn) callbacks[name] = fn end
SendNUIMessage = function(m) log[#log + 1] = m.action end
SetNuiFocus = function(on, cursor) log[#log + 1] = ("focus:%s:%s"):format(on, cursor) end
SetNuiFocusKeepInput = function(on) log[#log + 1] = "keep:" .. tostring(on) end
dofile("te_hud/client/core/nui.lua")

local function seen() local text = table.concat(log, " ") log = {} return text end
local function has(text, part) return text:find(part, 1, true) ~= nil end

Hud.focus("surface", true, true, true)
Hud.send({ action = "surface" })
check(not has(seen(), "focus:true"), "before ready: no focus, no message")
check(Hud.hasFocus("surface"), "the owner is remembered")
callbacks.ready({}, noop)
check(seen() == "surface focus:true:true keep:true", "ready: the queued window first, then the focus")

Hud.focus("surface", false)
check(seen() == "focus:false:false keep:false", "closed: focus back")
callbacks.ready({}, noop)
check(seen() == "", "ready without an open window takes no focus")
Hud.focus("chat", true, false, false)
check(seen() == "focus:true:false keep:false", "after ready the focus comes at once")

Hud.focus("chat", false)
Hud.ready = false
Hud.focus("radial", true, true, true)
Hud.focus("radial", false)
seen()
callbacks.ready({}, noop)
check(seen() == "", "opened and closed before ready: no focus")

-- Opening the settings window asks the server for the rights again (an ACE granted or taken away while online).
Hud.focus("radial", false)
Hud.ready, Hud.loaded = true, true
IsPauseMenuActive = function() return false end
rawset(Hud, "refreshPresets", function() log[#log + 1] = "rights" end)
seen()
check(Hud.openEdit() == true and has(seen(), "rights"), "opening the settings asks for the rights again")
Hud.closeEdit()
seen()
check(Hud.openEdit() == true and has(seen(), "rights"), "and again on every opening")

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
print("all checks passed")
