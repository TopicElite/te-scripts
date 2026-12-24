-- Using the radio item opens the window of te_radio exactly once, with the real server and client files and stubs for
-- the game; deleting a saved frequency says so when it did not work.
-- Start from the repository root: lua5.3 src/test/lua/te_radio_item_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

local function nothing() end

--- Loads the files of one side. Every native the test does not care about is a function without an effect.
local function side(files, exportsTable, extra)
    local env = setmetatable({ handlers = {}, callbacks = {}, pages = {}, printed = {} }, {
        __index = function(_, key) return _G[key] or nothing end,
    })
    env.exports = setmetatable({ te_bridge = setmetatable({}, { __index = function(_, name)
        return function(_, ...) if exportsTable[name] then return exportsTable[name](...) end end
    end }) }, { __call = nothing })
    env.print = function(line) env.printed[#env.printed + 1] = line end
    env.json = { encode = function() return "[]" end, decode = function() return {} end }
    env.TE = {
        locale = function(key) return key end,
        callback = { register = function(name, fn) env.callbacks[name] = fn end },
        command = nothing, keybind = nothing, onUiTheme = nothing, waitForBridge = nothing, onCache = nothing,
        notify = nothing, getJob = nothing, isLoaded = function() return false end, cache = {},
        commandName = function(name) return name end,
    }
    env.RegisterNetEvent = function(name, fn) if fn then env.handlers[name] = fn end end
    env.AddEventHandler = env.RegisterNetEvent
    env.RegisterNUICallback = function(name, fn) env.pages[name] = fn end
    -- threads run up to their first wait
    env.CreateThread = function(fn) coroutine.wrap(fn)() end
    env.Wait = function() coroutine.yield() end
    env.LoadResourceFile = function(_, path)
        local file = io.open("te_radio/" .. path)
        local text = file and file:read("a")
        if file then file:close() end
        return text
    end
    env.GetCurrentResourceName = function() return "te_radio" end
    for key, value in pairs(extra or {}) do env[key] = value end
    env.TE.setLocale = function(code) return code end
    env.Config = dofile("te_radio/config.default.lua")
    for _, path in ipairs(files) do assert(loadfile("te_radio/" .. path, "t", env))() end
    return env
end

-- ---- server: the item is registered through te_bridge ----

local registered, sent = {}, {}
local serverBridge = { registerUsableItem = function(item, fn) registered[item] = fn return true end }
local onServer = { TriggerClientEvent = function(name, src) sent[#sent + 1] = name .. " " .. src end }
side({ "shared/rules.lua", "server/main.lua" }, serverBridge, onServer)
check(type(registered.radio) == "function", "the item radio is made usable through te_bridge")
if registered.radio then registered.radio(7) end
check(sent[1] == "te_radio:useItem 7" and #sent == 1, "using it reaches that player once")

local server = side({ "shared/rules.lua", "server/main.lua" }, { registerUsableItem = function() return false end }, onServer)
check(table.concat(server.printed):find("/radiomenu", 1, true) ~= nil, "refused by the framework: the console names /radiomenu")

-- without a character there is no profile to write
local ok, why = server.callbacks.deletePreset(7, "911.0")
check(ok == false and why == "player_not_found", "deletePreset without a character fails with a reason")

-- ---- client: two uses while the item check runs open one window ----

local opened, asked, waiting = 0, 0, {}
local client = side({ "shared/rules.lua", "client/main.lua" }, {}, {
    GetResourceKvpString = function() return nil end,
    GetPlayerServerId = function() return 1 end,
    SendNUIMessage = function(message) if message.action == "openDevice" then opened = opened + 1 end end,
})
client.TE.callback.await = function(name)
    if name == "hasRadio" then
        asked = asked + 1
        waiting[#waiting + 1] = coroutine.running()
        return coroutine.yield()
    end
end
local use = client.handlers["te_radio:useItem"]
coroutine.wrap(use)()
coroutine.wrap(use)()
check(asked == 1, "a second use while the check runs asks nothing")
for _, co in ipairs(waiting) do coroutine.resume(co, true) end
check(opened == 1, "one window")
coroutine.wrap(use)()
check(opened == 1 and asked == 1, "using it with the window open changes nothing")

-- ---- client: deleting a saved frequency ----

local messages = {}
client.TE.notify = function(text, kind) messages[#messages + 1] = kind .. " " .. text end
client.TE.callback.await = function(name) if name == "deletePreset" then return nil end end
client.pages.deletePreset({ frequency = "911.0" }, nothing)
check(messages[1] == "error failed", "no answer: a message")
client.TE.callback.await = function(name) if name == "deletePreset" then return false, "player_not_found" end end
client.pages.deletePreset({ frequency = "911.0" }, nothing)
check(messages[2] == "error player_not_found", "refused: the reason")

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
