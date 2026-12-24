-- The workshop app of te_tablet (server/apps/workshop.lua): the workshops come from te_mechanic, the own config only
-- overrides, a private workshop gives away nothing, and vehicles get a model on every framework. Start from the
-- repository root: lua5.3 src/test/lua/te_tablet_workshop_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
end

local mechanic = { state = "started", shops = {} }
local orders, vehicleRows, owned, asked = {}, {}, {}, {}
local schema = { table = "owned_vehicles", plate = "plate", props = "vehicle" }

function GetResourceState(name) return name == "te_mechanic" and mechanic.state or "missing" end
function SetTimeout() end
promise = { new = function() return { state = 0, resolve = function(self, value) self.state, self.value = 1, value end } end }
Citizen = { Await = function(p) return p.value end }
json = { decode = function() return {} end }
MySQL = { query = { await = function(sql, params)
    asked[#asked + 1] = { sql = sql, params = params }
    return sql:find("te_mechanic_orders", 1, true) and orders or vehicleRows
end } }
exports = {
    te_mechanic = { GetWorkshops = function()
        if not mechanic.shops then error("No such export GetWorkshops") end
        return mechanic.shops
    end,
    DepositKeptOnCancel = function() return mechanic.keeps end,
    CancelOwnOrder = function(_, src, id)
        mechanic.cancelled = { src, id }
        if id == 9 then return false, "Work is already done." end
        return true
    end },
    te_bridge = {
        getOwnedVehicles = function(_, _, cb) cb(owned) end,
        getJobEmployees = function() return { { id = "M1", name = "Jonas Weber" } } end,
        getSourceByCharacterId = function(_, id) return id == "M2" and 7 or nil end,
        getCharacterName = function() return "Tim Schulz" end,
        getVehicleSchema = function() return schema end,
    },
}
TE = { locale = function(key) return key end }
Social = { Rate = function() return true end }
Tablet = { Apps = {} }
Config = { Workshops = {} }
dofile("te_tablet/server/apps/workshop.lua")
local app = Tablet.Apps.workshop

local function player(job, grade, boss) return { identifier = "C1", job = { name = job, label = "Job " .. job, grade = grade, boss = boss } } end
local function list(who) return app.list(1, who or player("unemployed", 0)).data end
local function order(id, workshop, who, plate)
    return { id = id, workshop = workshop, plate = plate or "ABC 123", type = "repair", state = "open", customer = "C1", mechanic = who, price = 5 }
end

mechanic.shops = {
    mechanic = { label = "Airfield Garage", duty = 1, coords = { x = 1.0, y = 2.0, z = 3.0 } },
    deadframe = { private = true, duty = 0 },
}
orders = { order(1, "mechanic", "M1"), order(2, "mechanic", "M2"), order(3, "mechanic"), order(4, "deadframe", "M1"), order(5, "gone") }
local got = list().orders
check(got[1].shop == "Airfield Garage" and got[1].route == "mechanic" and got[1].mechanic == "Jonas Weber", "name, route and mechanic without an own entry in the config")
check(got[2].mechanic == "Tim Schulz", "a mechanic who is no longer employed, but online")
check(got[3].mechanic == nil and got[3].assigned == false, "nobody has the order yet")
check(got[4].shop == "workshop_private" and got[4].route == nil and got[4].mechanic == nil and got[4].assigned == true,
    "a private workshop: no name, no place, no mechanic, only that somebody has it")
check(got[5].shop == "workshop_private", "a workshop that is gone")
check(app.route(1, nil, { workshop = "mechanic" }).x == 1.0 and not app.route(1, nil, { workshop = "deadframe" }).ok, "the route only to a public one")

check(list(player("mechanic", 1)).staff and not list(player("mechanic", 0)).staff and not list(player("police", 9)).staff, "the order board from the duty grade on")
check(list(player("mechanic", 3, true)).boss and not list(player("police", 3, true)).boss, "the boss of a workshop only")
check(app.export(1, player("deadframe", 3, true), {}).data.workshop == "Job deadframe", "the export of a private workshop names the job")

Config.Workshops = { mechanic = { label = "My Garage" }, deadframe = { private = false, label = "Deadframe" } }
got = list().orders
check(got[1].shop == "My Garage" and got[1].route == "mechanic", "an own entry overrides only what it names")
check(got[4].shop == "Deadframe" and got[4].mechanic == "Jonas Weber", "and can open a private one")
Config.Workshops = {}

mechanic.shops = nil
check(list().orders[1].shop == "workshop_private", "te_mechanic without the export: no error")
mechanic.shops, mechanic.state = { mechanic = { label = "Airfield Garage" } }, "stopped"
check(list().orders[1].shop == "workshop_private", "te_mechanic stopped: not asked")
mechanic.state = "started"
check(list().orders[1].shop == "Airfield Garage", "running again: its workshops are back")

owned = { { plate = "ABC 123 ", model = "sultan" }, { plate = "XYZ", model = "" } }
orders = { order(1, "mechanic"), order(2, "mechanic", nil, "XYZ") }
vehicleRows = { { plate = "XYZ     ", model = "970598228" } }
asked = {}
got = list().orders
check(got[1].model == "sultan" and got[2].model == "970598228", "the model, or its hash where the framework stores nothing else")
check(#asked == 2 and #asked[2].params[1] == 1 and asked[2].sql:find("JSON_EXTRACT(`vehicle`", 1, true) ~= nil, "asked only for the one without a model")

-- the customer cancels: te_mechanic decides, its reason reaches the page
mechanic.keeps = true
check(list().keepsDeposit == true, "the page knows that the workshop keeps a deposit")
check(app.cancel(4, player("unemployed", 0), { id = 3 }).ok and mechanic.cancelled[1] == 4 and mechanic.cancelled[2] == 3,
    "cancel: asked te_mechanic for this player and order")
local refused = app.cancel(4, player("unemployed", 0), { id = 9 })
check(not refused.ok and refused.text == "Work is already done.", "cancel refused: with te_mechanic's reason")
check(not app.cancel(4, player("unemployed", 0), { id = "x" }).ok, "cancel: no order number, not asked")
mechanic.state = "stopped"
check(not app.cancel(4, player("unemployed", 0), { id = 3 }).ok and list().keepsDeposit == false, "te_mechanic stopped: no cancel")
mechanic.state = "started"

io.write(failures == 0 and "all passed\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
