-- An action of the page whose server callback never answers must fail with a text, not look like a success, in every
-- resource with Nui.Handle; a refusal without a reason has to say something as well.
-- Start from the repository root: lua5.3 src/test/lua/te_nui_answers_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

for _, resource in ipairs({ "te_wildlife", "te_humanelabs", "te_carsteal" }) do
    -- Anything the file calls at load that does not matter here is a function without an effect.
    local callbacks, messages = {}, {}
    local env = setmetatable({}, { __index = function(_, key) return _G[key] or function() end end })
    env.TE = { locale = function(key) return "text:" .. key end, sendUiTheme = function() end, onUiTheme = function() end,
        notify = function(text) messages[#messages + 1] = text end }
    env.L = env.TE.locale
    env.Config = {}
    env.print = function() end
    env.json = { decode = function() return {} end, encode = function() return "{}" end }
    env.exports = { te_bridge = { notify = function(_, data) messages[#messages + 1] = data.text end } }
    env.RegisterNUICallback = function(name, fn) callbacks[name] = fn end
    env.CreateThread = function() end
    for _, file in ipairs({ "framework", "nui" }) do
        assert(loadfile(("%s/client/core/%s.lua"):format(resource, file), "t", env))()
    end

    local function call(handler)
        local answer
        env.Nui.Handle("test", handler)
        callbacks.test({}, function(result) answer = result end)
        return answer
    end
    local answer = call(function() return nil end)
    check(answer.ok == false and answer.error == "text:failed", resource .. ": no answer fails with a text")
    answer = call(function() error("broken") end)
    check(answer.ok == false and answer.error == "text:failed", resource .. ": an error fails with a text")
    check(call(function() return { ok = true, value = 1 } end).value == 1, resource .. ": an answer goes through")

    env.NotifyReason({ ok = true })
    check(#messages == 0, resource .. ": no message for a success")
    env.NotifyReason({ ok = false })
    env.NotifyReason(nil)
    check(messages[1] == "text:failed" and messages[2] == "text:failed", resource .. ": refusal without a reason, no answer")
end

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
