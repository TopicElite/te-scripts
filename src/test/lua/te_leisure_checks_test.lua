-- What the servers of te_arena, te_wildlife, te_humanelabs, te_carsteal and te_carwax decide themselves: place, state,
-- time and money, with the real server files and a stubbed game. Every refusal stands next to the case that must work.
-- Start from the repository root: lua5.3 src/test/lua/te_leisure_checks_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local V = {}
V.__index = function(v, key) if key == "xyz" then return setmetatable({ x = v.x, y = v.y, z = v.z }, V) end return V[key] end
V.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, V) end
V.__len = function(a) return math.sqrt(a.x * a.x + a.y * a.y + a.z * a.z) end
local function vec(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, V) end

local function vectors(t)
    for key, value in pairs(t) do
        if type(value) == "table" then
            if type(value.x) == "number" and type(value.y) == "number" and type(value.z) == "number" then
                t[key] = vec(value.x, value.y, value.z, value.w)
            else
                vectors(value)
            end
        end
    end
    return t
end

--- A server with the files of one resource. Natives the test does not name do nothing.
local function server(resource, files, extra)
    local w = { clock = 100000, now = 1000000, peds = {}, entities = {}, calls = {}, handlers = {}, sent = {}, notes = {},
        warnings = {}, threads = {}, bridge = {} }
    local env = setmetatable({}, { __index = function(_, key) return _G[key] or function() end end })
    w.env = env
    env.source = 0
    env.exports = setmetatable({ te_bridge = setmetatable({}, { __index = function(_, name)
        return function(_, ...) if w.bridge[name] then return w.bridge[name](...) end end
    end }) }, { __call = function() end })
    env.TE = {
        date = function(epoch) return tostring(epoch) end,
        locale = function(key) return key end, setLocale = function(l) return l end, command = function() end,
        notify = function(src, text) w.notes[#w.notes + 1] = { src, text } end,
        aceAllowed = function() return true end,
        getPlayers = function() return {} end,
        getPlayer = function(src) return { identifier = "c" .. src, getJob = function() return { name = "mechanic" } end } end,
        callback = { register = function(name, fn) w.calls[name:match(":(.+)$")] = fn end },
    }
    env.TESchema = { new = function() return { runStatements = function() return true end } end }
    env.MySQL = setmetatable({}, { __index = function() return setmetatable({ await = function() end }, { __call = function() end }) end })
    env.vec3, env.vector3 = vec, vec
    env.joaat = function(name) return type(name) == "string" and #name * 7919 or name end
    env.print = function(line) w.warnings[#w.warnings + 1] = tostring(line) end
    env.os = setmetatable({ time = function() return w.now end }, { __index = os })
    env.GetGameTimer = function() return w.clock end
    env.GetPlayerPed = function(src) return w.peds[tonumber(src)] and 100 + tonumber(src) or 0 end
    env.GetPlayers = function() local list = {} for src in pairs(w.peds) do list[#list + 1] = src end return list end
    local function thing(id) return w.entities[id] or w.peds[id - 100] end
    env.GetEntityCoords = function(id) return thing(id).at end
    env.GetEntityHealth = function(id) return thing(id).health or 200 end
    env.DoesEntityExist = function(id) return thing(id) ~= nil end
    env.GetPlayerName = function(src) return w.peds[tonumber(src)] and "P" .. src or nil end
    env.GetPlayerRoutingBucket = function(src) return w.peds[src].bucket or 0 end
    env.SetPlayerRoutingBucket = function(src, bucket) w.peds[src].bucket = bucket end
    env.NetworkGetEntityFromNetworkId = function(id) return id end
    env.NetworkGetNetworkIdFromEntity = function(id) return id end
    env.NetworkGetEntityOwner = function(id) return thing(id).owner or -1 end
    env.TriggerClientEvent = function(name, target, ...) w.sent[#w.sent + 1] = { name = name, target = target, args = { ... } } end
    env.AddEventHandler = function(name, fn) w.handlers[name] = w.handlers[name] or {} table.insert(w.handlers[name], fn) end
    env.RegisterNetEvent = function(name, fn) if fn then env.AddEventHandler(name, fn) end end
    env.CreateThread = function(fn) w.threads[#w.threads + 1] = coroutine.create(fn) end
    env.SetTimeout = function(_, fn) env.CreateThread(fn) end
    env.Wait = function(ms) coroutine.yield(ms) end
    env.GlobalState = { set = function() end }
    env.GetCurrentResourceName = function() return resource end
    for key, value in pairs(extra or {}) do env[key] = value end
    env.Config = vectors(dofile(resource .. "/config" .. (resource == "te_carsteal" and "/config" or "") .. ".default.lua"))
    w.fire = function(name, src, ...)
        env.source = src
        for _, fn in ipairs(w.handlers[name] or {}) do fn(...) end
    end
    -- every waiting thread `steps` times
    w.run = function(steps)
        for _ = 1, steps or 1 do
            local list = w.threads
            w.threads = {}
            for _, co in ipairs(list) do
                local ok, err = coroutine.resume(co)
                assert(ok, err)
                if coroutine.status(co) ~= "dead" then w.threads[#w.threads + 1] = co end
            end
        end
    end
    for _, file in ipairs(files) do assert(loadfile(resource .. "/" .. file, "t", env))() end
    return w
end

-- ---- te_arena: a lobby is an instance ----
do
    local w = server("te_arena", { "server/main.lua" })
    local gate, hall = w.env.Config.Entrance.coords, w.env.Config.Arena.lobbySpawn
    w.peds[1] = { at = vec(0, 0, 0) }
    check(w.calls.create(1, {}).error == "err_not_at_entrance" and not w.peds[1].bucket, "arena: no lobby from anywhere, the player stays in the world")
    w.peds[1].at = vec(gate.x + 2, gate.y, gate.z)
    w.peds[1].bucket = 7
    w.bridge.getDownState = function(src) return src == 1 and "dead" or nil end
    check(w.calls.create(1, {}).error == "err_down" and w.peds[1].bucket == 7, "arena: no lobby for a dead player whose ped is alive")
    w.bridge.getDownState = nil
    check(w.calls.create(1, { private = true, code = "123" }).ok and w.peds[1].bucket >= w.env.Config.Buckets.from, "arena: at the entrance it opens")
    w.peds[2] = { at = vec(0, 0, 0) }
    check(w.calls.join(2, { id = 1, code = "123" }).error == "err_not_at_entrance", "arena: joining needs the entrance as well")
    w.peds[2].at = vec(gate.x, gate.y, gate.z)
    check(w.calls.join(2, { id = 1, code = "999" }).error == "err_wrong_code"
        and w.calls.join(2, { id = 1, code = "123" }).error == "err_code_wait", "arena: one code per second")
    w.clock = w.clock + 1100
    check(w.calls.join(2, { id = 1, code = "123" }).ok, "arena: the right code after that")
    check(w.calls.join(3, "x").ok == false, "arena: nonsense is refused")
    w.peds[1].at = vec(hall.x, hall.y, hall.z)
    w.run(20)
    local left
    for _, s in ipairs(w.sent) do if s.name == "te_arena:exit" then left = s end end
    check(w.peds[1].bucket >= w.env.Config.Buckets.from and w.peds[2].bucket == 0 and left.target == 2 and left.args[1] == true,
        "arena: who is not in it leaves the lobby and stays where he is, who is in it stays")
    w.calls.leave(1)
    check(w.peds[1].bucket == 7, "arena: leaving goes back into the instance the player came from")
end

-- ---- te_wildlife: only a dead animal is dead ----
do
    local logged, alerts = {}, {}
    local record = { entity = 500, netId = 500, species = "deer", zone = "z", alive = true, spawnedAt = 0 }
    local function animal()
        logged, alerts = {}, {}
        record.alive, record.hint, record.kind = true, nil, nil
        local w = server("te_wildlife", { "server/world/deaths.lua" }, {
            Animals = { ByNetId = function(id) return id == 500 and record or nil end, Block = function() end, Publish = function() end },
            ZoneById = {}, FW = { GetIdentifier = function(src) return "c" .. src end, GetRangers = function() return {} end },
            Security = { RateLimit = function() return true end },
            Protection = { IsProtected = function() return true end },
            Licenses = { Has = function() return true end },
            Alerts = { Poaching = function(_, _, _, key) alerts[#alerts + 1] = key end, Roadkill = function() end },
            Log = { Event = function(name, _, who) logged[#logged + 1] = { name, who } end, Debug = function() end },
        })
        w.env.GetPedCauseOfDeath = function() return 0 end
        w.env.GetPedSourceOfDeath = function() return 0 end
        w.env.GetSelectedPedWeapon = function() return w.env.joaat(w.env.Config.Hunting.weapon) end
        w.entities[500] = { at = vec(0, 0, 0), owner = 1, health = 100 }
        w.peds[1], w.peds[2] = { at = vec(10, 0, 0) }, { at = vec(5, 0, 0) }
        return w, w.env.joaat(w.env.Config.Hunting.weapon)
    end

    local w, musket = animal()
    w.fire("te_wildlife:animal:died", 1, 500, musket, 1, false)
    w.run(15)
    check(record.alive and #logged == 0, "wildlife: a report about a living animal changes nothing")
    w.entities[500].health = 0
    w.env.Deaths.Handle(record)
    check(record.kind == "hunted" and logged[1][2] == 1, "wildlife: it dies a moment later, the report still explains it")

    w, musket = animal()
    w.entities[500].health = 0
    w.fire("te_wildlife:animal:died", 1, 500, musket, 1, false)
    w.run(3)
    check(not record.alive and record.kind == "hunted" and logged[1][1] == "AnimalHunted" and logged[1][2] == 1, "wildlife: the own kill counts")

    w, musket = animal()
    w.entities[500].health = 0
    w.fire("te_wildlife:animal:died", 1, 500, musket, 2, false)
    w.run(3)
    check(record.kind == "hunted" and logged[1][1] == "AnimalDied" and logged[1][2] == nil and #logged == 1 and alerts[1] == "zone:z",
        "wildlife: somebody else is only named by the client: the carcass counts, nobody is accused")

    w, musket = animal()
    w.fire("weaponDamageEvent", 0, 2, { weaponType = musket, hitGlobalId = 500 })
    w.entities[500].health = 0
    w.fire("te_wildlife:animal:died", 1, 500, musket, 2, false)
    w.run(3)
    check(logged[1][1] == "AnimalHunted" and logged[1][2] == 2, "wildlife: with the hit the server saw the shooter is known")
end

-- ---- te_humanelabs ----
do
    local items, money, added
    local function lab()
        items, money, added = {}, { 100000, 100000 }, {}
        local w = server("te_humanelabs", { "server/core/log.lua", "server/core/framework.lua", "server/core/security.lua",
            "server/core/games.lua", "server/core/inventory.lua" })
        w.bridge.getItemCount = function(src, item) return items[src .. item] or 0 end
        w.bridge.addItem = function(src, item, n) added[#added + 1] = item items[src .. item] = (items[src .. item] or 0) + n return true end
        w.bridge.removeItem = function(src, item, n) items[src .. item] = (items[src .. item] or 0) - n return true end
        w.bridge.canCarryItem = function() return true end
        w.bridge.getCharacterId = function(src) return "c" .. src end
        w.bridge.getMoney = function(src) return { cash = money[src], black = money[src], bank = money[src] } end
        w.bridge.removeMoney = function(src, _, amount) money[src] = money[src] - amount return true end
        w.bridge.addMoney = function(src, _, amount) money[src] = money[src] + amount return true end
        w.bridge.getOnDutySources = function() return {} end
        w.env.Config.Contract.requirements = {}
        w.env.Audit = { Log = function() end, Money = tostring }
        for _, file in ipairs({ "heist", "alarm", "contract", "entry", "loot", "security" }) do
            assert(loadfile("te_humanelabs/server/" .. file .. ".lua", "t", w.env))()
        end
        w.env.Heist.State.ready = true
        w.peds[1], w.peds[2] = { at = vec(0, 0, 0) }, { at = vec(0, 0, 0) }
        return w, w.env.Heist.State, w.env.Config
    end
    local function at(w, src, c) w.peds[src].at = vec(c.x, c.y, c.z) end

    local w, S, C = lab()
    S.phase, S.serial = "contract", 5
    at(w, 1, C.Keycard.reader)
    check(w.calls.reader(1).reason == "keycard_need" and not S.doorsOpen, "lab: no card, no door, whatever the inventory says about removing")
    items["1" .. C.Keycard.item] = 1
    w.clock = w.clock + 3000
    check(w.calls.reader(1).ok and S.doorsOpen, "lab: with the card the doors open")

    w, S, C = lab()
    S.phase = "breached"
    at(w, 1, C.Cameras.spot)
    local round = w.calls["cameras:begin"](1).round
    w.clock = w.clock + 20000
    check(w.calls["vault:finish"](1, round.id, { won = true }).ok == false and not S.vaultTaken, "lab: a round of the cameras does not open the cold room")
    at(w, 1, C.Vault.spot)
    round = w.calls["vault:begin"](1).round
    w.clock = w.clock + 20000
    local give = w.bridge.addItem
    w.bridge.addItem = function(...)
        w.bridge.addItem = give
        check(S.vaultTaken, "lab: the case is gone before it is given")
        return give(...)
    end
    check(w.calls["vault:finish"](1, round.id, { won = true }).ok and #added == 1, "lab: won at the cold room, one case")

    w, S, C = lab()
    S.phase, S.lockers = "breached", { 1 }
    at(w, 1, C.Lockers.list[1].coords)
    w.calls["locker:begin"](1, 1)
    w.clock = w.clock + C.Lockers.search
    w.bridge.addItem = function() return false end
    check(w.calls["locker:finish"](1, 1).ok == false and S.lockers[1] == 1, "lab: nothing given, nothing used up")

    w, S, C = lab()
    at(w, 1, C.Contract.place) at(w, 2, C.Contract.place)
    local pay = w.bridge.removeMoney
    w.bridge.removeMoney = function(...)
        w.bridge.removeMoney = pay
        check(w.calls["contract:buy"](2).ok == false and money[2] == 100000, "lab: a second buyer at the same moment pays nothing")
        return pay(...)
    end
    check(w.calls["contract:buy"](1).ok and S.leader == "c1" and money[1] == 100000 - C.Contract.fee, "lab: the first one has the contract")

    w, S, C = lab()
    at(w, 1, C.Buyer.place)
    local good = next(C.Goods)
    items["1" .. good] = 2
    w.bridge.addMoney = function() return false end
    check(w.calls["buyer:sell"](1).reason == "sell_no_account" and items["1" .. good] == 2, "lab: an account the framework does not have: the goods come back")
    w.bridge.addMoney = function(_, _, amount) money[1] = money[1] + amount return true end
    w.clock = w.clock + 4000
    check(w.calls["buyer:sell"](1).ok and items["1" .. good] == 0 and money[1] == 100000 + 2 * C.Goods[good].price, "lab: sold and paid")
end

-- ---- te_carsteal ----
do
    local paid, done, booked = 0, 0, true
    local order = { stage = "taken", yard = 1, pay = 1000, tier = 1, endsAt = 0, label = "Blista", plate = "X", identifier = "c1" }
    local w = server("te_carsteal", { "server/core/log.lua", "server/core/security.lua" }, {
        L = function(key) return key end, ActiveOrders = { [1] = order }, Report = { Log = function() end, Money = tostring },
        Orders = { VehicleOf = function() return 700 end, Complete = function(o) o.over = true done = done + 1 end, Tier = function() return 1, { label = "" } end },
        Reputation = { Delivered = function() return 5, false end },
        FW = { GetPolice = function() return {} end },
    })
    local C = w.env.Config
    w.env.FW.AddMoney = function(_, _, amount) if booked then paid = paid + amount end return booked end
    w.env.Notify = function() end
    w.env.GetVehiclePedIsIn = function() return 700 end
    w.env.GetPedInVehicleSeat = function() return 101 end
    w.env.GetVehicleBodyHealth = function() return 0.0 end
    w.env.GetVehicleEngineHealth = function() return 1000.0 end
    w.peds[1] = { at = C.Yards[1].coords }
    w.entities[700] = { at = C.Yards[1].coords }
    assert(loadfile("te_carsteal/server/yard.lua", "t", w.env))()
    local result = w.calls["yard:present"](1, { body = 1000, engine = 1000 })
    check(result.ok and result.pay == 1000 - 1000 * 10 * C.Inspection.bodyPerHundred / 100, "carsteal: the body the server reads counts, not a better one from the client")
    booked = false
    check(w.calls["yard:accept"](1, {}).reason == "yard_no_account" and done == 0, "carsteal: nothing booked, the vehicle and the order stay")
    booked = true
    w.clock = w.clock + 3000
    local add = w.env.FW.AddMoney
    w.env.FW.AddMoney = function(...)
        w.env.FW.AddMoney = add
        w.clock = w.clock + 3000
        check(w.calls["yard:accept"](1, {}).ok == false, "carsteal: a second confirmation while the first is being paid")
        return add(...)
    end
    check(w.calls["yard:accept"](1, {}).ok and done == 1 and paid == result.pay, "carsteal: delivered and paid once")
end

-- ---- te_carwax ----
do
    local w = server("te_carwax", { "server/main.lua" })
    local C = w.env.Config
    local service = C.Services[1]
    local bags = {}
    w.env.Entity = function(id) return { state = { set = function(_, key, value) bags[id .. key] = value end } } end
    w.env.GetVehicleType = function() return "automobile" end
    w.env.GetVehicleNumberPlateText = function(id) return id == 700 and "MINE" or "OTHER" end
    w.env.json = { encode = function() return "{}" end, decode = function() return { wax = w.now + 100 } end }
    w.env.promise = { new = function() return { resolve = function(self, value) self.value = value end } end }
    w.env.Citizen = { Await = function(p) return p.value end }
    w.env.MySQL = { scalar = { await = function() return "{}" end }, update = { await = function() return 1 end }, query = { await = function() return {} end } }
    local taken = true   -- te_bridge answers true, false, or nil when the database did not say
    w.bridge.isPlateTaken = function(_, cb) cb(taken, taken == nil and "failed" or nil) end
    w.bridge.getInventory = function() return { { name = service.item, slot = 1, metadata = { tier = service.id } } } end
    local removed = 0
    w.bridge.removeItem = function() removed = removed + 1 return true end
    w.peds[1] = { at = vec(0, 0, 0) }
    w.entities[700] = { at = vec(2, 0, 0) }
    check(w.calls["server:applyService"](1, 700, service.id, 0).success == false and removed == 0, "carwax: without the round around the vehicle nothing is applied")
    w.clock = w.clock + 5000
    check(w.calls["server:canApply"](1, 700, service.id, 0) == true, "carwax: the round starts")
    check(w.calls["server:applyService"](1, 700, service.id, 0).success == false and removed == 0, "carwax: done at once: refused")
    w.clock = w.clock + 5000
    w.calls["server:canApply"](1, 700, service.id, 0)
    w.clock = w.clock + #C.WaxPoints * service.pointDuration
    check(w.calls["server:applyService"](1, 700, service.id, 0).success and removed == 1, "carwax: after the round it is applied, one item")
    for _, case in ipairs({ { false, "notOwned" }, { nil, "busy" } }) do
        taken = case[1]
        w.clock = w.clock + 5000
        local ok, reason = w.calls["server:canApply"](1, 700, service.id, 0)
        check(ok == false and reason == case[2], "carwax: refused before the round: " .. case[2])
        taken = true
        w.calls["server:canApply"](1, 700, service.id, 0)
        w.clock = w.clock + 5000
        w.calls["server:canApply"](1, 700, service.id, 0)
        w.clock = w.clock + #C.WaxPoints * service.pointDuration
        taken = case[1]
        local result = w.calls["server:applyService"](1, 700, service.id, 0)
        check(result.success == false and result.reason == case[2] and removed == 1, "carwax: and after it, the item stays: " .. case[2])
    end
    taken = true
    bags = {}
    local co = coroutine.create(function() w.fire("te_carwax:server:syncOnTakeOut", 1, "OTHER", 700) end)
    while coroutine.status(co) ~= "dead" do assert(coroutine.resume(co)) end
    check(next(bags) == nil, "carwax: the protection of another plate does not go onto this vehicle")
    w.clock = w.clock + 5000
    w.fire("te_carwax:server:syncOnTakeOut", 1, "MINE", 700)
    check(bags["700te_wax"] ~= nil, "carwax: its own does")
end

-- ---- te_mechanic: wax and sealant of an order ----
do
    local taken, written, problems = true, 0, {}
    local env = setmetatable({
        Config = { Protection = { enabled = true } },
        Log = setmetatable({}, { __index = function() return function() end end }),
        json = { encode = function() return "{}" end, decode = function() return {} end },
        promise = { new = function() return { resolve = function(self, value) self.value = value end } end },
        Citizen = { Await = function(p) return p.value end },
        exports = { te_bridge = { isPlateTaken = function(_, _, cb) cb(taken) end } },
        MySQL = { scalar = { await = function() end }, update = { await = function() written = written + 1 return 1 end },
            query = { await = function() return {} end } },
        GetAllVehicles = function() return {} end,
        TE = { callback = { register = function() end, registerCb = function() end } },
    }, { __index = function(_, key) return _G[key] or function() end end })
    assert(loadfile("te_mechanic/server/vehicle/protection.lua", "t", env))()
    local service = { protection = { type = "wax", duration = 3600 } }
    local result = env.Protection.grant("MINE", service)
    check(result and result.kind == "protection" and written == 1, "mechanic: wax on an owned vehicle is stored")
    for _, answer in ipairs({ "no", "unknown" }) do
        taken = nil
        if answer == "no" then taken = false end
        local done, reason = env.Protection.grant("MINE", service)
        problems[answer] = { done, reason }
    end
    check(not problems.no[1] and problems.no[2] == "order.needs_registration" and written == 1, "mechanic: not registered, and the message says so")
    check(not problems.unknown[1] and problems.unknown[2] == nil and written == 1, "mechanic: no answer of the database is not 'not registered'")
end

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
