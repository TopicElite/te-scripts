-- The window of te_crafting closes by itself when the player is no longer at the workbench (te_crafting/client/nui.lua).
-- Start from the repository root: lua5.3 src/test/lua/tecrafting_window_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end

local function noop() end
function vector3(x, y, z)
    return setmetatable({ x = x, y = y, z = z }, {
        __sub = function(a, b) return vector3(a.x - b.x, a.y - b.y, a.z - b.z) end,
        __len = function(a) return math.sqrt(a.x ^ 2 + a.y ^ 2 + a.z ^ 2) end,
    })
end

local BENCH = { x = 10.0, y = 0.0, z = 0.0 }
local at, dead, threads, closed, callbacks = vector3(10.5, 0.0, 0.0), false, {}, 0, {}

Config = { locale = "en", range = { open = 3.0 } }
json = { decode = function() return {} end }
TE = {
    locale = function(key) return key end, notify = noop, onUiTheme = noop, sendUiTheme = noop,
    callback = { await = function() return true, {} end },
    nui = { open = noop, send = noop, close = function() closed = closed + 1 end },
}
function LoadResourceFile() return "{}" end
function GetCurrentResourceName() return "te_crafting" end
function RegisterNUICallback(name, fn) callbacks[name] = fn end
AddEventHandler, SetNuiFocus = noop, noop
function PlayerPedId() return 1 end
function IsEntityDead() return dead end
function GetEntityCoords() return at end
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() coroutine.yield() end

local function round()
    for _, t in ipairs(threads) do if coroutine.status(t) == "suspended" then assert(coroutine.resume(t)) end end
end
local function running()
    local n = 0
    for _, t in ipairs(threads) do if coroutine.status(t) == "suspended" then n = n + 1 end end
    return n
end

dofile("te_crafting/client/nui.lua")

Ui.open("bench", BENCH)
round()
check(closed == 0, "at the workbench: the window stays open")
at = vector3(500.0, 0.0, 0.0)
round()
check(closed == 1 and running() == 0, "teleported away: the window closes and nothing keeps running")

at = vector3(10.5, 0.0, 0.0)
Ui.open("bench", BENCH)
round()
callbacks.close({}, noop)
Ui.open("bench", BENCH)
round()
check(running() == 1, "closed and opened again: only one watch runs")
dead = true
round()
check(closed == 3 and running() == 0, "dead: the window closes")

os.exit(failures == 0 and 0 or 1)
