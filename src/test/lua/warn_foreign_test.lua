-- TE.warnForeign (te_bridge/imports/lib.lua) outside of FiveM: one console line per running script that works against
-- the resource, in both start orders, none for a script that is only installed.
-- Start from the repository root: lua5.3 src/test/lua/warn_foreign_test.lua

local failures = 0
local function check(ok, what)
    if not ok then
        failures = failures + 1
        io.write("FAILED: " .. what .. "\n")
    end
end

local states, handlers, lines
local realPrint = print

local function start(resource, running)
    TE, Config = nil, {}
    states, handlers, lines = running, {}, {}
    exports = { te_bridge = {} }
    json = { decode = function() return {} end }
    GetCurrentResourceName = function() return resource end
    IsDuplicityVersion = function() return true end
    LoadResourceFile = function() return nil end
    GetResourceMetadata = function() return nil end
    RegisterNetEvent = function() end
    AddEventHandler = function(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
    CreateThread = function() end
    GetResourceState = function(name) return states[name] or "missing" end
    StartFindKvp = function() return -1 end
    dofile("te_bridge/imports/lib.lua")
    print = function(text) lines[#lines + 1] = text end
end
local function resourceStarts(name)
    states[name] = "started"
    for _, fn in ipairs(handlers.onServerResourceStart or {}) do fn(name) end
end
local function named(name)
    local count = 0
    for _, line in ipairs(lines) do if line:find(name .. " is running as well", 1, true) then count = count + 1 end end
    return count
end

start("te_x", { ["other-a"] = "started", ["other-b"] = "stopped", ["other-off"] = "started" })
local on = false
TE.warnForeign({
    { resource = "other-a", effect = "It breaks A." },
    { resource = "other-b", effect = "It breaks B.", advice = "Drop B." },
    { resource = "other-off", effect = "It breaks C.", when = function() return on end },
})
check(#lines == 1 and named("other-a") == 1, "already running: named at once, installed or switched off: silent")
check(lines[1]:find("[te_x] WARNING", 1, true) and lines[1]:find("It breaks A. Use only one of them: stop other-a.", 1, true),
    "the line says who, what and what to do")
resourceStarts("other-b")
check(#lines == 2 and lines[2]:find("It breaks B. Drop B.", 1, true), "started later: named then")
resourceStarts("other-b")
resourceStarts("other-a")
check(#lines == 2, "a restart of the other script does not repeat it")
resourceStarts("something-else")
check(#lines == 2, "any other resource: silent")
on = true
resourceStarts("other-off")
check(#lines == 3, "`when` counts at the moment of the start")

-- the lists of the resources
for _, case in ipairs({
    { "te_garage", "te_garage/server/foreign.lua",
        { "qb-vehiclekeys", "qbx_vehiclekeys", "esx_vehiclelock", "qb-garages", "qbx_garages", "esx_garage" } },
    { "te_mechanic", "te_mechanic/server/core/foreign.lua", { "qb-mechanicjob", "qbx_mechanicjob", "esx_mechanicjob" } },
}) do
    local resource, file, names = case[1], case[2], case[3]
    start(resource, {})
    dofile(file)
    check(#lines == 0, resource .. ": alone it says nothing")
    for _, name in ipairs(names) do resourceStarts(name) end
    check(#lines == #names, resource .. ": every rival named when it starts later")

    local running = {}
    for _, name in ipairs(names) do running[name] = "started" end
    start(resource, running)
    dofile(file)
    check(#lines == #names, resource .. ": every rival named when it was there first")
    for _, name in ipairs(names) do check(named(name) == 1, resource .. ": " .. name .. " once") end
end

print = realPrint
if failures > 0 then os.exit(1) end
print("warn_foreign_test: ok")
