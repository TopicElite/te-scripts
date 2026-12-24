-- Further jobs of a multijob script as the te_ resources read them (te_bridge/imports/lib.lua: TE.multijobEntry,
-- TE.heldJobs) outside of FiveM. The list comes from the real Qbox provider (integrations/areas/multijob.lua), so a
-- second job held there opens the apps of that job. Start from the repository root:
-- lua5.3 src/test/lua/multijob_entries_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

-- The Qbox provider, taken from the area file with a small registry.
local provider
local qbxJobs = { CIT1 = { police = 2, mechanic = 1 }, CIT2 = { police = 0 } }
Integrations = {
    IS_SERVER = false,
    area = function() end,
    provide = function(_, def) provider = def end,
}
local qbxCore = {
    GetPlayerByCitizenId = function(_, id) return qbxJobs[id] and { PlayerData = { jobs = qbxJobs[id] } } or nil end,
    GetOfflinePlayer = function() return nil end,
}
exports = { qbx_core = qbxCore }
dofile("te_bridge/integrations/areas/multijob.lua")
assert(provider and provider.id == "qbx_core", "qbx provider loaded")

-- lib.lua on the server of a te_ resource; getMultijobs answers with what the provider lists.
local multijobs = {}
local bridgeExports = {
    getMultijobs = function(_, identifier) return multijobs[identifier] end,
}
exports = setmetatable({ te_bridge = bridgeExports, qbx_core = qbxCore }, { __call = function() end })
json = { decode = function(raw) return raw end }
GetCurrentResourceName = function() return "te_test" end
IsDuplicityVersion = function() return true end
LoadResourceFile = function() return nil end
RegisterNetEvent, AddEventHandler, TriggerEvent, TriggerClientEvent = function() end, function() end, function() end, function() end
CreateThread = function() end
GetResourceState = function() return "started" end
GetResourceMetadata = function() return nil end
GetRegisteredCommands = function() return {} end
StartFindKvp = function() return -1 end
local realPrint = print
print = function() end
dofile("te_bridge/imports/lib.lua")
print = realPrint
dofile("te_phone/server/apprules.lua")

multijobs.CIT1 = provider.getJobs("CIT1")
check(multijobs.CIT1[1].job == "mechanic" and multijobs.CIT1[1].name == nil,
    "qbx provider: entries say job and grade")

-- normal case: the framework job is police, the second job mechanic counts as well
local held = TE.heldJobs({ name = "police", grade = 2 }, "CIT1")
check(held.police == 2 and held.mechanic == 1, "heldJobs: framework job and the second job of Qbox")
local mechanicApp = { jobs = { mechanic = 1 } }
check(PhoneAppRules.visible(false, nil, mechanicApp, nil, held), "an app of the second job opens")
check(PhoneAppRules.visible(false, nil, { jobs = { mechanic = 2 } }, nil, held) == false,
    "an app above the grade of the second job stays closed")

-- refused: a job not held does not open its app
multijobs.CIT2 = provider.getJobs("CIT2")
local other = TE.heldJobs({ name = "police", grade = 0 }, "CIT2")
check(other.mechanic == nil and PhoneAppRules.visible(false, nil, mechanicApp, nil, other) == false,
    "an app of a job not held stays closed")

-- older multijob scripts name the keys differently
check(select(1, TE.multijobEntry({ name = "taxi", grade = 3 })) == "taxi", "entry: name")
local name, grade = TE.multijobEntry({ jobname = "taxi", rank = "2" })
check(name == "taxi" and grade == 2, "entry: jobname and rank")
check(TE.multijobEntry({ grade = 1 }) == nil and TE.multijobEntry("taxi") == nil and TE.multijobEntry({ job = "" }) == nil,
    "entry: without a name nothing")

-- the higher grade wins, broken entries and no multijob script change nothing
multijobs.CIT3 = { { job = "police", grade = 4 }, { job = "police", grade = 1 }, "broken", { grade = 9 } }
local twice = TE.heldJobs({ name = "police", grade = 2 }, "CIT3")
check(twice.police == 4 and next(twice, next(twice)) == nil, "heldJobs: a job listed twice counts with the higher grade")
local alone = TE.heldJobs({ name = "police", grade = 1 }, "NOBODY")
check(alone.police == 1 and next(alone, next(alone)) == nil, "heldJobs: without a multijob script only the framework job")
bridgeExports.getMultijobs = function() error("stopped") end
check(TE.heldJobs({ name = "police", grade = 1 }, "CIT1").police == 1, "heldJobs: a failing export keeps the framework job")
check(next(TE.heldJobs(nil, nil)) == nil, "heldJobs: no job, no character, nothing")

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
