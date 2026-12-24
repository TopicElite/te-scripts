-- Who sees a te_phone app, outside of FiveM: table te_phone_apps before appAccess of the config before the jobs an
-- app asks for itself. Start from the repository root: lua5.3 src/test/lua/te_phone_apprules_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

dofile("te_phone/server/apprules.lua")
local R = PhoneAppRules

-- the default config is plain data and limits nothing
local source = assert(io.open("te_phone/config.default.lua")):read("a")
local config = load(source, "config.default.lua", "t", {})()
local defaults, defaultProblems = R.access(config.appAccess)
check(next(defaults) == nil and #defaultProblems == 0, "default config: no app limited")

local access, problems = R.access({
    weather = { enabled = false },
    fleeca = { jobs = { police = 0, ambulance = "2", [1] = 3 } },
    ["Bad Id"] = { enabled = false },
    music = true,
})
check(access.weather and access.weather.enabled == false, "access: app turned off")
check(access.fleeca.jobs.police == 0 and access.fleeca.jobs.ambulance == 2, "access: jobs with lowest grade")
check(access.fleeca.jobs[1] == nil, "access: a list entry is no job")
check(access["Bad Id"] == nil and access.music == nil and #problems == 2, "access: bad id and non-table skipped")

local police1 = { police = 1 }
local medic1 = { ambulance = 1 }
check(R.visible(false, nil, nil, nil, {}), "visible: no rule at all")
check(R.visible(true, { enabled = false }, nil, nil, {}), "visible: system app always")
check(not R.visible(false, nil, access.weather, nil, {}), "visible: off in the config")
check(R.visible(false, nil, access.fleeca, nil, police1), "visible: job of the config")
check(not R.visible(false, nil, access.fleeca, nil, medic1), "visible: grade below the config's lowest")
check(R.visible(false, { enabled = true }, access.weather, nil, {}), "visible: table row wins over the config")
check(not R.visible(false, { enabled = true, jobs = { mechanic = 0 } }, access.fleeca, nil, police1),
    "visible: jobs of the table row win")
check(not R.visible(false, nil, nil, { police = 0 }, medic1), "visible: own jobs of the app")
check(not R.visible(false, nil, { enabled = true }, { police = 0 }, medic1), "visible: config rule without jobs keeps own jobs")
check(R.visible(false, { enabled = true, jobs = {} }, nil, { police = 0 }, medic1), "visible: empty jobs in the table open the app")

if failures > 0 then
    io.write(("%d check(s) failed\n"):format(failures))
    os.exit(1)
end
io.write("all checks passed\n")
