-- The game dealer, the fence and the ranger station of te_wildlife outside of FiveM: the real client and server
-- files talk to each other through the real te_bridge/imports/lib.lua, with te_bridge stubbed. Every click has to
-- end in a window or in a message, also when te_bridge or the server does not answer.
-- Start from the repository root: lua5.3 src/test/lua/te_wildlife_dealer_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

-- ---- vectors and the scheduler ----

local vec = {}
vec.__index = function(v, key)
    if key == "xyz" then return setmetatable({ x = v.x, y = v.y, z = v.z }, vec) end
end
vec.__sub = function(a, b) return setmetatable({ x = a.x - b.x, y = a.y - b.y, z = a.z - b.z }, vec) end
vec.__len = function(v) return math.floor(math.sqrt(v.x ^ 2 + v.y ^ 2 + v.z ^ 2) + 0.5) end
local function vector(x, y, z, w) return setmetatable({ x = x, y = y, z = z, w = w }, vec) end

local clock, timers = 0, {}
local function at(ms, fn) timers[#timers + 1] = { at = clock + ms, fn = fn } end
local function spawn(fn, ...)
    local co = coroutine.create(fn)
    local function step(...)
        local ok, wait = coroutine.resume(co, ...)
        if not ok then error(debug.traceback(co, tostring(wait)), 0) end
        if coroutine.status(co) ~= "dead" and wait then at(wait, step) end
    end
    step(...)
    return co
end
--- Runs everything that is due within the next ms.
local function run(ms)
    local untilAt = clock + ms
    while true do
        local best
        for i, t in ipairs(timers) do if t.at <= untilAt and (not best or t.at < timers[best].at) then best = i end end
        if not best then break end
        local t = table.remove(timers, best)
        clock = math.max(clock, t.at)
        t.fn()
    end
    clock = untilAt
end

-- ---- one world: a client and a server of te_wildlife ----

local ROOT = "te_wildlife/"
local function readFile(path)
    local file = io.open(path, "r")
    if not file then return nil end
    local text = file:read("a")
    file:close()
    return text
end

-- Only what the locale files need: one flat object of strings.
local function decodeFlat(raw)
    local out = {}
    for key, value in raw:gmatch('"([^"]+)"%s*:%s*"(.-[^\\])"%s*[,}\n]') do out[key] = value:gsub('\\"', '"') end
    return out
end

--- opts: bridge (exports of te_bridge on the server), config (function that changes the settings),
--- lost (requests never reach the server), at (position of the player)
local function world(opts)
    clock, timers = 0, {}
    local w = { messages = {}, windows = {}, printed = {}, target = {}, points = {}, page = {}, commands = {} }
    local handlers = { client = {}, server = {} }

    local function deliver(side, name, src, ...)
        for _, fn in ipairs(handlers[side][name] or {}) do
            local env = w[side]
            local args = table.pack(...)
            spawn(function()
                env.source = src
                fn(table.unpack(args, 1, args.n))
            end)
        end
    end

    local function env(side)
        local server = side == "server"
        local e = setmetatable({}, { __index = _G })
        e._G = e
        local function on(name, fn)
            if not fn then return end
            handlers[side][name] = handlers[side][name] or {}
            table.insert(handlers[side][name], fn)
        end
        local bridge = setmetatable({}, { __index = function(_, name)
            return function(_, ...)
                local own = (server and opts.bridge or opts.clientBridge or {})[name]
                if own then return own(...) end
                if name == "notify" then
                    w.messages[#w.messages + 1] = (select(server and 2 or 1, ...)).text
                    return true
                elseif name == "addTargetEntity" then
                    local entity, options = ...
                    w.target[entity] = options
                    for _, o in ipairs(options) do w.points[o.name] = o end
                    return true
                elseif name == "addTargetPoint" then
                    local _, _, options = ...
                    for _, o in ipairs(options) do w.points[o.name] = o end
                    return true
                end
                return nil
            end
        end })
        e.exports = setmetatable({}, {
            __index = function(_, resource)
                assert(resource == "te_bridge", "te_wildlife calls " .. resource)
                return bridge
            end,
            __call = function() end,
        })
        e.print = function(line) w.printed[#w.printed + 1] = tostring(line) end
        e.json = { decode = decodeFlat, encode = function() return "{}" end }
        e.IsDuplicityVersion = function() return server end
        e.GetCurrentResourceName = function() return "te_wildlife" end
        e.LoadResourceFile = function(_, path)
            local text = readFile(ROOT .. path)
            return text
        end
        e.load = function(source, name, mode, chunkEnv)
            local chunk = load(source, name, mode, chunkEnv)
            return chunk and function()
                local config = chunk()
                if opts.config then opts.config(config) end
                return config
            end
        end
        e.GetResourceState = function() return "started" end
        e.GetResourceMetadata = function(_, key) return key == "ui_page" and "html/index.html" or nil end
        e.GetGameTimer = function() return clock end
        e.AddEventHandler, e.RegisterNetEvent = on, on
        e.TriggerEvent = function(name, ...) deliver(side, name, "", ...) end
        e.AddStateBagChangeHandler = function() end
        e.GlobalState = {}
        e.vector2 = vector
        e.vector3, e.vector4, e.vec3 = vector, vector, vector
        e.joaat = function(name) return name end
        e.SetTimeout = function(ms, fn) at(ms, function() spawn(fn) end) end
        e.CreateThread = spawn
        e.Wait = function(ms) coroutine.yield(ms) end
        e.promise = { new = function()
            local p = { state = 0 }
            function p:resolve(value)
                if self.state ~= 0 then return end
                self.state, self.value = 1, value
            end
            return p
        end }
        e.Citizen = {
            CreateThread = spawn,
            Await = function(p)
                while p.state == 0 do coroutine.yield(10) end
                return p.value
            end,
        }
        e.StartFindKvp = function() return -1 end
        e.GetResourceKvpString = function() return nil end
        e.SetResourceKvp = function() end
        e.GetPlayerName = function() return "Player" end
        e.GetPlayerPed = function() return 1 end
        e.PlayerPedId, e.PlayerId = function() return 1 end, function() return 1 end
        e.GetPlayerServerId = function() return 1 end
        e.GetVehiclePedIsIn = function() return 0 end
        e.GetEntityCoords = function() return opts.at end
        e.TriggerServerEvent = function(name, ...)
            if not opts.lost then deliver("server", name, 1, ...) end
        end
        e.TriggerClientEvent = function(name, _, ...) deliver("client", name, "", ...) end
        e.RegisterCommand = function(name, fn, restricted) w.commands[name] = { fn = fn, restricted = restricted } end
        e.IsPlayerAceAllowed = function(src) return opts.admin == true and tostring(src) == "1" end
        e.IsPrincipalAceAllowed = function() return false end
        e.RegisterNUICallback = function(name, fn) w.page[name] = fn end
        -- client natives of the ped and the page
        e.DoesEntityExist = function(entity) return entity ~= nil end
        e.IsModelInCdimage, e.HasModelLoaded = function() return true end, function() return true end
        e.CreatePed = function(_, model) return model end
        e.SendNUIMessage = function(message)
            if message.action == "open" then w.windows[#w.windows + 1] = message.view end
        end
        for _, name in ipairs({ "RequestModel", "SetModelAsNoLongerNeeded", "SetEntityInvincible", "FreezeEntityPosition",
            "SetBlockingOfNonTemporaryEvents", "TaskStartScenarioInPlace", "SetNuiFocus", "SetBlipSprite",
            "SetBlipColour", "SetBlipScale", "SetBlipAsShortRange", "BeginTextCommandSetBlipName",
            "AddTextComponentSubstringPlayerName", "EndTextCommandSetBlipName", "AddBlipForCoord", "RemoveBlip" }) do
            e[name] = function() end
        end
        w[side] = e
        return e
    end

    local function loadInto(e, files)
        for _, path in ipairs(files) do assert(loadfile(path, "t", e))() end
    end
    loadInto(env("server"), { "te_bridge/imports/lib.lua", ROOT .. "shared/config.lua",
        ROOT .. "server/core/log.lua", ROOT .. "server/core/framework.lua", ROOT .. "server/core/inventory.lua",
        ROOT .. "server/core/security.lua", ROOT .. "server/ranger/licenses.lua", ROOT .. "server/ranger/protection.lua" })
    w.server.Spawner, w.server.Animals = { Status = function() return {} end }, { All = function() return {} end }
    w.server.Alerts = { History = function() return {} end }
    loadInto(w.server, { ROOT .. "server/ranger/station.lua", ROOT .. "server/shop/shop.lua", ROOT .. "server/shop/fence.lua",
        ROOT .. "server/admin.lua", ROOT .. "server/exports.lua" })
    loadInto(env("client"), { "te_bridge/imports/lib.lua", ROOT .. "shared/config.lua",
        ROOT .. "client/core/framework.lua", ROOT .. "client/core/nui.lua", ROOT .. "client/ranger/station.lua",
        ROOT .. "client/shop/shop.lua", ROOT .. "client/shop/fence.lua" })
    run(3000)
    if not opts.pageLoading then w.page["te:ready"]({}, function() end) end

    --- Clicks a target option and waits ms; → messages and windows since then
    function w.click(name, ms)
        w.messages, w.windows = {}, {}
        local option = assert(w.points[name], "no target option " .. name)
        spawn(function() option.onSelect() end)
        run(ms or 100)
        return w.messages, w.windows
    end
    return w
end

local text = decodeFlat(readFile(ROOT .. "locales/en.json"))
local settings = dofile(ROOT .. "config.default.lua")
local function spot(c) return vector(c.x, c.y, c.z) end
local dealer, fence = spot(settings.Shop.ped.coords), spot(settings.Fence.ped.coords)

local function bridge(overrides)
    local b = {
        getCharacterId = function() return "ABC12345" end,
        getCharacterName = function() return "Test" end,
        getJob = function() return { name = "unemployed", grade = 0 } end,
        getMoney = function() return { cash = 100, bank = 100 } end,
        getItems = function() return {} end,
        getItemLabel = function(item) return item end,
        getIntegration = function() return "qbcore" end,
        hasLicense = function() return false end,
        getLicenses = function() return {} end,
    }
    for name, fn in pairs(overrides or {}) do b[name] = fn end
    return b
end

-- ---- the dealer ----

local w = world({ at = dealer, bridge = bridge() })
local messages, windows = w.click("te_wildlife_shop")
check(#windows == 0 and messages[1] == text.shop_license_any:format("Hunting license", "hunting_license"), "no hunting license: a message says so")
w.server.GetEntityCoords = function() return vector(0, 0, 0) end
check(w.click("te_wildlife_shop")[1] == text.shop_too_far, "too far away: a message")

w = world({ at = dealer, bridge = bridge({ hasLicense = function(_, kind) return kind == "hunting" end }) })
messages, windows = w.click("te_wildlife_shop")
check(windows[1] == "shop" and #messages == 0, "with a hunting license: the window")

-- a server where nothing knows licenses (ESX without esx_license): te_bridge answers nil everywhere
local function noScript() return bridge({ getIntegration = function() end, hasLicense = function() end, getLicenses = function() end }) end
w = world({ at = dealer, bridge = noScript() })
messages, windows = w.click("te_wildlife_shop")
check(windows[1] == "shop" and #messages == 0, "no license script: the dealer opens for everybody by default")
check(table.concat(w.printed, " "):find("a license is needed for weapons", 1, true) ~= nil, "no license script: the console says what is left")
w = world({ at = dealer, bridge = noScript(), config = function(c) c.Shop.withoutLicenseScript = "nobody" end })
messages, windows = w.click("te_wildlife_shop")
check(#windows == 0 and messages[1] == text.shop_license_item:format("hunting_license"), "no license script, old 'nobody': a message with the reason")

-- a license script that does not answer is not a missing one: the dealer stays closed
w = world({ at = dealer, bridge = bridge({ hasLicense = function() end }) })
messages, windows = w.click("te_wildlife_shop")
check(#windows == 0 and messages[1] == text.shop_license_any:format("Hunting license", "hunting_license"), "license unknown: closed, with a message")

-- te_bridge restarting answers nil as well
w = world({ at = dealer, bridge = noScript() })
w.server.TE.bridgeReady = function() return false end
messages, windows = w.click("te_wildlife_shop")
check(#windows == 0 and #messages == 1, "te_bridge not ready: closed, with a message")

-- ---- broken paths still end in a message ----

w = world({ at = dealer, bridge = bridge({ hasLicense = function() error("license script broken") end }) })
messages, windows = w.click("te_wildlife_shop")
check(#windows == 0 and messages[1] == text.failed, "an error on the server: a message")
check(table.concat(w.printed, " "):find("license script broken", 1, true) ~= nil, "an error on the server: the console has it")

w = world({ at = dealer, bridge = bridge(), lost = true })
check(#w.click("te_wildlife_shop", 10000) == 0, "no answer: the callback still waits after 10 s")
messages = w.click("te_wildlife_shop", 16000)
check(messages[#messages] == text.failed, "no answer: a message once the callback gives up")

w = world({ at = dealer, bridge = bridge() })
w.client.NotifyReason({ ok = false })
check(w.messages[1] == text.failed, "a refusal without a reason: a message")

-- the window waits for the page (te_bridge TE.nui) and still opens, or the player is told
w = world({ at = dealer, bridge = bridge({ hasLicense = function() return true end }), pageLoading = true })
messages, windows = w.click("te_wildlife_shop")
check(#windows == 0 and #messages == 0, "page still loading: the window waits")
w.page["te:ready"]({}, function() end)
check(windows[1] == "shop", "page loaded: the window opens")
w = world({ at = dealer, bridge = bridge({ hasLicense = function() return true end }), pageLoading = true })
messages, windows = w.click("te_wildlife_shop", 11000)
check(#windows == 0 and #messages == 1, "page never loads: a message")

-- the page: no answer must not count as a success
local answer
w.client.RegisterNUICallback = function(_, fn) spawn(function() fn({}, function(result) answer = result end) end) end
w.client.Nui.Handle("test", function() return nil end)
check(answer and answer.ok == false and answer.error == text.failed, "an action of the page without an answer fails with a text")

-- ---- fence and ranger station ----

w = world({ at = fence, bridge = bridge() })
messages, windows = w.click("te_wildlife_fence")
check(windows[1] == "shop" and #messages == 0, "fence: the window")
do   -- selling: an account the framework does not have (dirty money on QBCore) must not swallow the goods
    local item, given = next(settings.Fence.buys), 0
    local booked = false
    local b = bridge({ getItemCount = function() return 2 end, removeItem = function() return true end,
        addItem = function(_, _, amount) given = given + amount return true end, addMoney = function() return booked end })
    local sale = world({ at = fence, bridge = b })
    local function sell()
        local result
        spawn(function() result = sale.client.TE.callback.await("te_wildlife:fence:sell", { [item] = 2 }) end)
        run(100)
        return result
    end
    check(sell().reason == "fence_no_account" and given == 2, "fence: nothing booked, the goods come back")
    booked = true
    run(2000)
    check(sell().ok and given == 2, "fence: sold and paid")
end
local ranger = { getJob = function() return { name = "ranger", grade = 3 } end }
check(world({ at = fence, bridge = bridge(ranger) }).click("te_wildlife_fence")[1] == text.fence_ranger, "fence: rangers get a message")
check(world({ at = fence, bridge = bridge() }).click("te_wildlife_station")[1] == text.no_ranger, "station: a message for everybody else")
w = world({ at = spot(settings.Ranger.station.coords), bridge = bridge(ranger) })
messages, windows = w.click("te_wildlife_station")
check(windows[1] == "station" and #messages == 0, "station: the window for rangers")

-- ---- LicenseRule: who needs a license, and what counts as one ----

--- A server with a pocket and a license script that keeps what te_bridge grants.
--- o: script (false = none), held (license), pocket (list of pieces), rule, shop, hunting (settings), counts = no metadata
local function rules(o)
    local r = { held = o.held == true, pocket = o.pocket or {}, money = 100000 }
    local overrides = {
        getMoney = function() return { cash = r.money, bank = 0 } end,
        removeMoney = function(_, _, amount) r.money = r.money - amount return true end,
        addMoney = function(_, _, amount) r.money = r.money + amount return true end,
        getItems = function() return o.items or { hunting_license = { label = "hunting_license" }, ["ammo-musket"] = {},
            WEAPON_MUSKET = {}, WEAPON_KNIFE = {} } end,
        canCarryItem = function() return o.full ~= true end,
        getInventory = function()
            if o.counts then return nil end
            return r.pocket
        end,
        getItemCount = function(_, item)
            local n = 0
            for _, piece in ipairs(r.pocket) do if piece.name == item then n = n + piece.count end end
            return n
        end,
        addItem = function(_, item, count, metadata)
            r.pocket[#r.pocket + 1] = { name = item, count = count, metadata = metadata, slot = #r.pocket + 1 }
            return true
        end,
        removeItem = function(_, item, count, _, slot)
            for i, piece in ipairs(r.pocket) do
                if piece.name == item and piece.count >= count and (not slot or piece.slot == slot) then
                    piece.count = piece.count - count
                    if piece.count == 0 then table.remove(r.pocket, i) end
                    return true
                end
            end
            return false
        end,
        hasLicense = function(_, kind) return r.held and kind == (o.name or "hunting") end,
        grantLicense = function(_, kind)
            if o.cannotGrant then return false, "unsupported" end
            r.held, r.granted = true, kind
            return true
        end,
        revokeLicense = function() r.held = false return true end,
        log = function(name) r.logged = name end,
    }
    if o.script == false then
        overrides.getIntegration = function() end
        overrides.hasLicense, overrides.getLicenses = function() end, function() end
        overrides.grantLicense = function() return false, "unsupported" end
    end
    if o.noCharacter then overrides.getCharacterId = function() end end
    r.w = world({ at = dealer, admin = o.admin ~= false, bridge = bridge(overrides), config = function(c)
        for key, value in pairs(o.rule or {}) do
            if key == "needs" then for what, v in pairs(value) do c.LicenseRule.needs[what] = v end
            else c.LicenseRule[key] = value end
        end
        for key, value in pairs(o.shop or {}) do c.Shop[key] = value end
        for key, value in pairs(o.hunting or {}) do c.Hunting[key] = value end
    end })
    function r.ask(name, ...)
        local args, result = table.pack(...), nil
        run(2000)
        spawn(function() result = r.w.client.TE.callback.await("te_wildlife:shop:" .. name, table.unpack(args, 1, args.n)) end)
        run(100)
        return result
    end
    function r.buys(item) return r.ask("buy", { [item] = 1 }, "cash") end
    function r.sells()
        r.pocket[#r.pocket + 1] = { name = "deer_meat", count = 1, slot = 90 }
        return r.ask("sell", { deer_meat = 1 })
    end
    --- "buy sell weapons hunting", a dash for each that is refused
    function r.can()
        local function mark(ok, name) return ok and name or "-" end
        return table.concat({ mark(r.buys("ammo-musket").ok, "buy"), mark(r.sells().ok, "sell"),
            mark(r.buys("WEAPON_MUSKET").ok, "weapons"), mark(r.w.server.Licenses.MayHunt(1), "hunting") }, " ")
    end
    function r.command(src, ...)
        r.w.messages, r.w.printed = {}, {}
        local args = { ... }
        spawn(function() r.w.commands.huntinglicense.fn(src, args, "huntinglicense " .. table.concat(args, " ")) end)
        run(100)
        return table.concat(src == 0 and r.w.printed or r.w.messages, "|")
    end
    return r
end

local ALL, NONE = "buy sell weapons hunting", "- - - -"
local mine = { name = "hunting_license", count = 1, slot = 1, metadata = { owner = "ABC12345" } }
local theirs = { name = "hunting_license", count = 1, slot = 1, metadata = { owner = "XYZ99999" } }
local nameless = { name = "hunting_license", count = 1, slot = 1, metadata = {} }
local function piece(p) return { name = p.name, count = p.count, slot = p.slot, metadata = p.metadata } end
local never = { buy = "never", sell = "never", weapons = "never", hunting = "never" }
local always = { buy = "always", sell = "always", weapons = "always", hunting = "always" }

for _, case in ipairs({
    -- defaults
    { "license script, no license", {}, NONE },
    { "license script, license", { held = true }, ALL },
    { "license script, own item", { pocket = { piece(mine) } }, ALL },
    { "no license script, nothing", { script = false }, "buy sell - -" },
    { "no license script, own item", { script = false, pocket = { piece(mine) } }, ALL },
    -- source
    { "source license: the item does not count", { rule = { source = "license" }, pocket = { piece(mine) } }, NONE },
    { "source license: the license counts", { rule = { source = "license" }, held = true }, ALL },
    { "source item: the license does not count", { rule = { source = "item" }, held = true }, NONE },
    { "source item: the item counts", { rule = { source = "item" }, pocket = { piece(mine) } }, ALL },
    { "an unknown source is 'any'", { rule = { source = "x" }, held = true }, ALL },
    -- whose item
    { "somebody else's item", { pocket = { piece(theirs) } }, NONE },
    { "somebody else's item, borrowed", { pocket = { piece(theirs) }, rule = { borrowed = true } }, ALL },
    { "an item without a name", { pocket = { piece(nameless) } }, ALL },
    { "an inventory that only counts", { pocket = { piece(theirs) }, counts = true }, ALL },
    -- what needs one
    { "required = false", { rule = { required = false } }, ALL },
    { "needs: never", { rule = { needs = never } }, ALL },
    { "needs: always, no script", { script = false, rule = { needs = always } }, NONE },
    { "needs: only selling", { rule = { needs = { buy = "never", weapons = "never", hunting = "never" } } }, "buy - weapons hunting" },
    { "an unknown need is 'always'", { script = false, rule = { needs = { sell = "x" } } }, "buy - - -" },
    { "another name in the license script", { held = true, name = "jagd", rule = { name = "jagd" } }, ALL },
    -- older settings
    { "old 'everybody', no script", { script = false, shop = { withoutLicenseScript = "everybody" } }, "buy sell weapons -" },
    { "old 'nobody', no script", { script = false, shop = { withoutLicenseScript = "nobody" } }, NONE },
    { "old 'everybody' with a script changes nothing", { shop = { withoutLicenseScript = "everybody" } }, NONE },
    { "old requireLicense = false", { hunting = { requireLicense = false } }, "- - - hunting" },
}) do
    local got = rules(case[2]).can()
    check(got == case[3], ("rule: %s → %s%s"):format(case[1], case[3], got == case[3] and "" or (", got " .. got)))
end

do   -- one item of the shop
    local list = { { item = "WEAPON_KNIFE", price = 1, license = false }, { item = "ammo-musket", price = 1, license = "fishing" },
        { item = "WEAPON_MUSKET", price = 1 } }
    local r = rules({ shop = { equipment = list } })
    check(r.buys("WEAPON_KNIFE").ok, "shop item: license = false is free")
    local refused = r.buys("ammo-musket")
    check(refused.reason == "shop_license" and refused.args[1] == "Fishing license", "shop item: its own license is named")
    check(r.ask("open").ok and r.ask("open").canSell == false, "one free item opens the window, selling stays closed")
    check(rules({ held = true, shop = { equipment = list } }).buys("WEAPON_MUSKET").ok, "shop item: without an own setting the rule counts")
    check(rules({ shop = { equipment = list }, rule = { required = false } }).buys("ammo-musket").ok, "required = false covers items as well")
end

do   -- QBCore: names in lower case, the musket has other ammo; no item at all: not in the window
    local r = rules({ held = true, items = { weapon_musket = { image = "musket.png" }, shotgun_ammo = {}, hunting_license = {} } })
    local offered, data = {}, r.ask("open")
    for _, e in ipairs(data.equipment) do offered[e.item] = true end
    check(offered.WEAPON_MUSKET and offered.shotgun_ammo and not offered["ammo-musket"] and not offered.WEAPON_KNIFE,
        "QBCore: the dealer offers what the inventory knows, under its name there")
    check(data.images.WEAPON_MUSKET == "musket.png", "QBCore: the picture of a weapon written in capitals")
    local before = r.money
    check(r.buys("shotgun_ammo").ok and r.money < before, "QBCore: the other ammo is sold")
    before = r.money
    check(not r.buys("WEAPON_KNIFE").ok and r.money == before, "an item the inventory does not know costs nothing")
end

do   -- the refusal names what is missing, the money stays
    local r = rules({ pocket = { piece(theirs) } })
    local refused = r.buys("WEAPON_MUSKET")
    check(refused.reason == "shop_license_foreign" and r.money == 100000, "somebody else's license: the message says so, nothing is charged")
    check(rules({ rule = { source = "item" } }).buys("WEAPON_MUSKET").reason == "shop_license_item", "source item: the message names the item")
    check(rules({ rule = { source = "license" } }).buys("WEAPON_MUSKET").reason == "shop_license", "source license: the message names the license")
    check(rules({ script = false, rule = { source = "license" } }).buys("WEAPON_MUSKET").reason == "shop_no_license_script",
        "source license without a script: the message says why nobody can have one")
end

do   -- the command
    local r = rules({})
    check(r.w.commands.huntinglicense.restricted == true, "huntinglicense is restricted")
    check(r.command(0, "1"):find("now has a hunting license", 1, true) and r.granted == "hunting" and #r.pocket == 0,
        "huntinglicense: the license script gets it")
    check(r.w.messages[1] == text.license_you_issued and r.logged == "LicenseIssued", "huntinglicense: the player is told, the log has it")
    check(r.command(0, "1"):find("already", 1, true) ~= nil, "huntinglicense twice: already there")
    check(r.command(0, "1", "remove"):find("no longer", 1, true) and not r.held, "huntinglicense remove")
    check(r.command(0, "1", "remove"):find("has no hunting license", 1, true) ~= nil, "huntinglicense remove twice: nothing to take")
    check(r.command(0):find("Usage", 1, true) and r.command(0, "1", "x"):find("Usage", 1, true), "huntinglicense: wrong arguments")

    r = rules({ script = false })
    check(r.command(1, "1"):find("now has", 1, true) and r.pocket[1].metadata.owner == "ABC12345", "without a script: the item with its owner")
    check(r.w.server.Licenses.MayHunt(1), "… and it counts")
    r.pocket[2] = piece(theirs)
    r.pocket[2].slot = 2
    r.command(1, "1", "remove")
    check(#r.pocket == 1 and r.pocket[1].metadata.owner == "XYZ99999", "remove takes the own item, not somebody else's")

    r = rules({ cannotGrant = true })
    check(r.command(0, "1"):find("now has", 1, true) and #r.pocket == 1, "a license script that cannot issue: the item")
    r = rules({ cannotGrant = true, rule = { source = "license" } })
    check(r.command(0, "1"):find("does not issue", 1, true) and #r.pocket == 0, "source license: no item instead, a reason")
    check(rules({ script = false, full = true }).command(0, "1"):find("no room", 1, true) ~= nil, "full inventory: a reason")
    check(rules({ noCharacter = true }).command(0, "1"):find("No player", 1, true) ~= nil, "nobody there: a reason")
    r = rules({ admin = false })
    r.command(1, "1")
    check(not r.held and #r.pocket == 0, "without the ACE nothing happens")
end

if failures > 0 then
    io.write(failures .. " failed\n")
    os.exit(1)
end
io.write("all passed\n")
