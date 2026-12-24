-- client/window.lua of te_banking, and client/main.lua on top of it with FiveM stubbed: keypad and bank window with
-- the "opened" event before and after the PIN answer, and every way a window can end.
-- Start from the repository root: lua5.3 src/test/lua/te_banking_window_test.lua

local fx = dofile("src/test/lua/fx_exports.lua")   -- calls between resources lose what FiveM loses
local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end

-- ---- client/main.lua with a stubbed game ----

local function noop() end
local game                                  -- the running stub, new for every case
local callable = setmetatable({}, { __index = function() return noop end })
exports = fx.exports(setmetatable({ te_bridge = callable }, { __call = function(_, name, fn) game.exports[name] = fn end }))
GlobalState = {}
Config = { locale = "en", pickerRange = 5.0 }
function CreateThread(fn) game.threads[#game.threads + 1] = coroutine.create(fn) end
function Wait() if coroutine.isyieldable() then coroutine.yield() end end
SetTimeout = noop
function GetGameTimer() return game.now end
function GetCurrentResourceName() return "te_banking" end
function RegisterNetEvent(name, fn) game.events[name] = fn end
function AddEventHandler(name, fn) game.events[name] = fn end
AddStateBagChangeHandler = noop
function RegisterNUICallback(name, fn) game.nui[name] = fn end
function TriggerServerEvent(name) game.sent[#game.sent + 1] = name end
TriggerEvent = noop
function SetNuiFocus(on) game.focus = on end
function IsNuiFocused() return game.focus end
function IsPauseMenuActive() return false end
function PlayerPedId() return 1 end
function IsEntityDead() return game.dead end
function GetEntityCoords() return { x = 0, y = 0, z = 0 } end
TaskPlayAnim, RemoveAnimDict = noop, noop
function DisableControlAction() end
function IsControlJustPressed() return false end
IsDisabledControlJustPressed = IsControlJustPressed
function GetGameplayCamRot() return { z = 0 } end
function GetActivePlayers() return {} end
function vector2(x, y) return { x = x, y = y } end
-- what the page shows: the same rules as web/app.js
function SendNUIMessage(m)
    if m.action == "open" then game.page, game.visible = "bank", true
    elseif m.action == "keypad" then game.page, game.visible = "keypad", true
    elseif m.action == "close" then game.page, game.visible = nil, true
    elseif m.action == "hide" then game.visible = false
    elseif m.action == "show" then game.visible = true end
end
TE = { prompt = { show = function() return true end, hide = function() end },
    cache = {}, onUiTheme = noop, sendUiTheme = function() if game.themeFails then error("te_bridge gone") end end,
    locale = function(key) return key end, notify = function(text) game.note = text end,
    requestAnimDict = function() return nil end, waitForBridge = function() return false end,
    callback = { await = function(name, ...) return game.server[name](...) end },
}

-- TE.nui of te_bridge in short (its own test: nui_ready_test.lua). game.loading = the page has not reported yet.
TE.nui = {
    isReady = function() return not game.loading end,
    send = function(message) if not game.loading then SendNUIMessage(message) end end,
    open = function(message, opts)
        if game.loading then game.waiting = { message = message, onTimeout = opts.onTimeout } return false end
        pcall(TE.sendUiTheme)
        SendNUIMessage(message)
        SetNuiFocus(true)
        return true
    end,
    close = function(message)
        game.waiting = nil
        SetNuiFocus(false)
        if message and not game.loading then SendNUIMessage(message) end
    end,
}

local function start()
    game = { exports = {}, threads = {}, events = {}, nui = {}, sent = {}, server = {}, now = 10000, focus = false,
        visible = true, dead = false }
    dofile("te_banking/client/window.lua")
    dofile("te_banking/client/main.lua")
    game.server["te_banking:openClient"] = function() game.events["te_banking:client:opened"]() return true end
end

local function tick(ms)
    game.now = game.now + (ms or 1000)
    for _, t in ipairs(game.threads) do
        if coroutine.status(t) == "suspended" then assert(coroutine.resume(t)) end
    end
end

local function opened() game.events["te_banking:client:opened"]() end

--- The invariant behind every case: open means visible with focus, closed means no page and no focus.
local function consistent()
    if game.exports.IsOpen() then return game.page == "bank" and game.visible and game.focus end
    return game.page ~= "bank" and (game.page == "keypad") == game.focus
end

--- Opens the keypad the way the ATM target does: main.lua hands openAtm to addTargetModels.
local function atKeypad()
    start()
    local use
    exports.te_bridge = setmetatable({ addTargetModels = function(_, _, _, options) use = options[1].onSelect end },
        { __index = function() return noop end })
    dofile("te_banking/client/window.lua")
    dofile("te_banking/client/main.lua")
    TE.waitForBridge = function() return true end
    GlobalState.teBanking = { branches = {}, atm = { models = { "prop_atm_01" } } }
    tick()
    game.server["te_banking:atm"] = function() return { ok = true, open = false, lockedMinutes = 0 } end
    use(1)
    return use
end

local function answer(result) return function() return result end end
local function pin() local got; game.nui.pin({ pin = "1234" }, function(r) got = r end) return got end
local function canOpen() return game.exports.OpenBank() == true and game.exports.IsOpen() and consistent() end

atKeypad()
check(game.page == "keypad" and game.focus, "ATM: keypad with focus")
game.server["te_banking:atmPin"] = function() opened() return { ok = true } end
check(pin().ok and game.exports.IsOpen() and consistent(), "event before the PIN answer: the bank stays open")
game.nui.close({}, noop)
check(not game.exports.IsOpen() and consistent() and game.sent[1] == "te_banking:server:close",
    "closing the window ends the session")
check(canOpen(), "after that the bank opens again")

atKeypad()
game.server["te_banking:atmPin"] = answer({ ok = true })
pin()
check(game.page == nil and consistent(), "PIN answer before the event: only the keypad is gone")
opened()
check(game.exports.IsOpen() and consistent(), "the later event opens the bank")

atKeypad()
game.server["te_banking:atmPin"] = answer({ ok = false, error = "pin_wrong" })
check(pin().error == "pin_wrong" and game.page == "keypad" and consistent(), "wrong PIN: the keypad stays")
game.server["te_banking:atmPin"] = answer(nil)
check(pin().error == "failed" and game.page == "keypad" and consistent(), "no answer in time: the keypad stays usable")
opened()
check(game.exports.IsOpen() and consistent(), "an opening after the timeout still shows the bank")

local use = atKeypad()
game.nui.keypadClose({}, noop)
check(game.page == nil and consistent() and #game.sent == 0, "cancel at the keypad: nothing left, no session to end")
use(1)
check(game.page == "keypad", "the ATM can be used again after a cancel")

atKeypad()
opened()
game.nui.keypadClose({}, noop)
check(game.exports.IsOpen() and consistent(), "a cancel that crosses the opening leaves the window alone")

use = atKeypad()
game.nui.keypadClose({}, noop)
game.server["te_banking:atm"] = function() opened() return { ok = true, open = false } end
use(1)
check(game.page == "bank" and consistent(), "an ATM answer does not put the keypad over an open bank")

use = atKeypad()
game.nui.keypadClose({}, noop)
game.server["te_banking:atm"] = answer({ ok = false, error = "no_card" })
use(1)
check(game.note == "err_no_card" and consistent(), "the ATM refuses: message, nothing open")
check(canOpen(), "a refusal does not block the bank")

atKeypad()
game.dead = true
tick()
check(game.page == nil and consistent(), "death closes the keypad")
game.dead = false
opened()
tick()
check(game.exports.IsOpen() and consistent(), "alive again: the bank opens")
game.dead = true
tick()
check(not game.exports.IsOpen() and consistent(), "death closes the bank")

start()
opened()
game.events["te_banking:client:forceClose"]()
check(not game.exports.IsOpen() and consistent() and #game.sent == 0, "server refusal closes without an answer back")

start()
game.themeFails = true
opened()
check(game.exports.IsOpen() and consistent(), "a missing theme does not keep the window away")

start()
game.loading = true
opened()
check(game.exports.IsOpen() and game.focus == false and game.page == nil, "page still loading: the bank waits without focus")
game.now = game.now + 5000
check(game.exports.OpenBank() == false and game.exports.IsOpen() and #game.sent == 0,
    "a waiting window is not given up as lost by a second try")
local waited = game.waiting
game.loading, game.waiting = false, nil
SendNUIMessage(waited.message)
SetNuiFocus(true)
check(consistent(), "page loaded: the bank is visible with focus")

start()
game.loading = true
opened()
game.waiting.onTimeout()
check(not game.exports.IsOpen() and game.focus == false and game.sent[1] == "te_banking:server:close",
    "the page never loads: the state goes back and the server session ends")
game.loading = false
check(canOpen(), "after that the bank opens again")

start()
opened()
game.focus, game.page = false, nil      -- another resource took the focus, or the page is gone
game.now = game.now + 5000
check(canOpen(), "a lost window does not block the bank")

start()
opened()
game.now = game.now + 5000
check(game.exports.OpenBank() == false and game.exports.IsOpen(), "a visible window is not opened twice")

start()
opened()
local picked
local picker = coroutine.create(function() game.nui.pick({}, function(r) picked = r end) end)
coroutine.resume(picker)
check(game.visible == false and game.focus == false, "player picker: window hidden, no focus")
game.events["te_banking:client:forceClose"]()
coroutine.resume(picker)
check(picked and picked.error == "cancelled" and not game.exports.IsOpen() and consistent(),
    "closed during the picker: the picker ends, nothing stays open")
opened()
check(game.exports.IsOpen() and consistent(), "the next window is visible")

start()
opened()
game.events.onResourceStop("te_banking")
check(game.focus == false, "resource stop gives the focus back")

if failures > 0 then
    io.write(("%d checks failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
