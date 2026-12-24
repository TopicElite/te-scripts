-- What the server of te_phone, te_apps and te_tablet refuses although the window would never ask: apps a player does
-- not have, pictures on foreign hosts, live streams without a relay, addresses inside the messages of a stream.
-- Start from the repository root: lua5.3 src/test/lua/te_phone_guards_test.lua

local failures = 0
local function check(ok, what)
    if ok then
        io.write("ok   " .. what .. "\n")
    else
        failures = failures + 1
        io.write("FAIL " .. what .. "\n")
    end
end

-- FiveM -----------------------------------------------------------------------------------------------------------------
local clock, handlers, exported, callbacks, convars, sent = 0, {}, {}, {}, {}, {}
local running = { te_phone = true, te_tablet = true, te_apps = true }
local others = {}
function GetGameTimer() return clock end
function GetConvar(name, default) return convars[name] or default end
function GetResourceState(name) return running[name] and "started" or "stopped" end
function GetCurrentResourceName() return "test" end
function GetInvokingResource() return "te_apps" end
function GetResourceMetadata() return "1.0.0" end
function GetHashKey() return 1 end
function GetPlayerPed() return 0 end
function GetAllObjects() return {} end
function IsPlayerAceAllowed() return false end
function AddEventHandler(name, fn) handlers[name] = handlers[name] or {} table.insert(handlers[name], fn) end
function TriggerClientEvent(name, target, data) sent[#sent + 1] = { name = name, target = target, data = data } end
function TriggerEvent() end
function CreateThread() end
function SetTimeout() end
GlobalState = { set = function(self, key, value) rawset(self, key, value) end }
exports = setmetatable({}, {
    __call = function(_, name, fn) exported[name] = fn end,
    __index = function(_, name) return others[name] end,
})
json = { encode = function() return "" end, decode = function() return {} end }

local players = { [1] = { job = "police", grade = 1 }, [2] = { job = "none", grade = 0 } }
local items = { [1] = { phone = 1, tablet = 1 }, [2] = { phone = 1, tablet = 0 } }
TE = {
    heldJobs = function(job) return job and job.name and { [job.name] = tonumber(job.grade) or 0 } or {} end,
    callback = { register = function(name, fn) callbacks[name] = fn end },
    command = function() end,
    aceAllowed = function() return false end,
    locale = function(key) return key end,
    getPlayers = function() return { 1, 2 } end,
    getPlayer = function(src)
        local p = players[src]
        return p and { source = src, identifier = "char" .. src, job = { name = p.job, grade = p.grade }, getName = function() return "Name" .. src end }
    end,
}
others.te_bridge = {
    getMultijobs = function() return nil end,
    getItemCount = function(_, src, item) return items[src][item] end,
}
local photos = {}
MySQL = {
    ready = function() end,
    query = { await = function(_, values)
        local out = {}
        for _, link in ipairs(values and values[2] or {}) do if photos[link] then out[#out + 1] = { link = link } end end
        return out
    end },
    scalar = { await = function() return 0 end }, update = { await = function() return 1 end }, insert = { await = function() return 1 end },
}

-- Live streams: rules ----------------------------------------------------------------------------------------------------
dofile("te_phone/server/liverules.lua")
local R = PhoneLiveRules
local config = load(assert(io.open("te_phone/config.default.lua")):read("a"), "config", "t", {})()

check(R.mode(config.live, {}) == nil, "live: the default without a relay means no streams")
check(R.mode(config.live, { "turn:relay.example:3478" }) == "relay", "live: a relay turns them on")
check(R.mode({ direct = true }, {}) == "direct", "live: direct only when it is set")
check(R.mode({ direct = true }, { "turn:relay.example" }) == "relay", "live: a relay wins over direct")
check(R.mode({ enabled = false, direct = true }, { "turn:relay.example" }) == nil, "live: off is off")
check(#R.turn("turn:a.example:3478 turns:b.example:5349?transport=tcp, stun:c.example http://d.example") == 2, "live: only turn addresses")

local HOST = "candidate:1 1 udp 2122260223 192.0.2.7 50000 typ host generation 0"
local PUBLIC = "candidate:2 1 udp 1686052607 198.51.100.7 50000 typ srflx raddr 192.0.2.7 rport 50000"
local RELAY = "candidate:3 1 udp 41885439 203.0.113.9 60000 typ relay raddr 198.51.100.7 rport 50000 generation 0"
check(R.signal("relay", { ice = { candidate = HOST } }) == nil, "live: own address is not passed on")
check(R.signal("relay", { ice = { candidate = PUBLIC } }) == nil, "live: public address is not passed on")
local kept = R.signal("relay", { ice = { candidate = RELAY, sdpMid = "0", sdpMLineIndex = 0 } })
check(kept and kept.ice.candidate:find("203.0.113.9", 1, true) and not kept.ice.candidate:find("198.51.100.7", 1, true), "live: the relay's address without the own one behind it")
check(kept and kept.ice.sdpMid == "0" and kept.ice.sdpMLineIndex == 0, "live: the rest of the candidate stays")
check(R.signal("relay", { ice = { candidate = "" } }) ~= nil, "live: end of candidates")
check(R.signal("direct", { ice = { candidate = HOST } }).ice.candidate == HOST, "live: direct passes everything")
local sdp = table.concat({ "v=0", "o=- 1 2 IN IP4 127.0.0.1", "m=video 50000 UDP/TLS/RTP/SAVPF 96", "c=IN IP4 198.51.100.7", "a=rtcp:50001 IN IP4 198.51.100.7", "a=" .. HOST, "a=" .. PUBLIC, "a=" .. RELAY, "a=mid:0" }, "\r\n")
local clean = R.signal("relay", { sdp = { type = "offer", sdp = sdp } }).sdp.sdp
check(not clean:find("198.51.100.7", 1, true) and not clean:find("192.0.2.7", 1, true), "live: no player address in the description")
check(clean:find("typ relay", 1, true) and clean:find("a=mid:0", 1, true) and clean:find("m=video", 1, true), "live: the description stays usable")
check(R.signal("relay", { sdp = { type = "x", sdp = sdp } }) == nil and R.signal("relay", { sdp = { type = "offer", sdp = ("x"):rep(20001) } }) == nil, "live: bad description")
check(R.signal(nil, { ice = { candidate = RELAY } }) == nil and R.signal("relay", "x") == nil, "live: nothing without a mode or data")

-- Live streams: server ----------------------------------------------------------------------------------------------------
Config = { live = config.live }
Ops = {}
dofile("te_phone/server/live.lua")
check(GlobalState.tePhoneLive == false and exported.LiveAvailable() == false, "live: clients know that it is off")
check(Ops.liveStart(1, {}).why == "off" and #exported.LiveList() == 0, "live: no stream without a relay")
convars.te_phone_turn_urls, convars.te_phone_turn_user, convars.te_phone_turn_password = "turn:relay.example:3478", "u", "p"
Ops = {}
dofile("te_phone/server/live.lua")
local start = Ops.liveStart(1, {})
check(start.ok and start.connection.iceTransportPolicy == "relay" and start.connection.iceServers[1].username == "u", "live: stream through the relay only")
check(Ops.liveJoin(2, { id = 1 }).connection.iceTransportPolicy == "relay", "live: the viewer as well")
sent = {}
check(Ops.liveSignal(2, { to = 1, data = { ice = { candidate = HOST } } }) == false and #sent == 0, "live: a changed page gets no address through")
check(Ops.liveSignal(2, { to = 1, data = { ice = { candidate = RELAY } } }) == true and sent[1].target == 1, "live: signals of a viewer arrive")
check(Ops.liveSignal(2, { to = 3, data = { ice = { candidate = RELAY } } }) == false, "live: no signal to somebody outside the stream")
local passed = 0
for _ = 1, 400 do if Ops.liveSignal(2, { to = 1, data = { ice = { candidate = RELAY } } }) then passed = passed + 1 end end
check(passed > 100 and passed < 200, "live: a burst of signals passes, a flood does not")

-- Pictures ----------------------------------------------------------------------------------------------------------------
Config = { media = { hosts = { "pics.example" } } }
Devices = { Of = function() return { number = "555" } end }
dofile("te_phone/server/media.lua")
check(MediaHosted("https://pics.example/a.png", { png = true }) and MediaHosted("https://cdn.pics.example/a.png"), "pictures: allowed host and its subdomain")
check(not MediaHosted("https://pics.example.other.example/a.png") and not MediaHosted("https://notpics.example/a.png"), "pictures: no host that only looks like it")
check(not MediaHosted('https://pics.example/a"),url("https://other.example/b.png'), "pictures: no second address inside a link")
check(not MediaHosted("http://pics.example/a.png"), "pictures: https only")
photos["https://old.example/mine.png"] = true
local list = MediaPictures("555", { "https://pics.example/a.png", "https://other.example/b.png", "https://old.example/mine.png", 5 }, 4)
check(#list == 2 and list[1] == "https://pics.example/a.png" and list[2] == "https://old.example/mine.png", "pictures: known hosts and the own photos, nothing else")
check(#MediaPictures("555", "x", 4) == 0 and #MediaPictures("555", { "https://pics.example/a.png", "https://pics.example/b.png" }, 1) == 1, "pictures: shape and number")
for _, path in ipairs({ "te_apps/server/social.lua", "te_tablet/server/social.lua" }) do
    Config = { PhotoHosts = { "pics.example" } }
    Tablet = { Apps = {} }
    dofile(path)
    check(Social.Hosted("https://pics.example/a.png") and not Social.Hosted("https://other.example/a.png")
        and not Social.Hosted('https://pics.example/a"),url("https://other.example/b.png'), "pictures: " .. path)
end

-- Apps of te_phone ----------------------------------------------------------------------------------------------------------
dofile("te_phone/server/apprules.lua")
local opFile = ""
for _, name in ipairs({ "apps", "live" }) do opFile = opFile .. assert(io.open("te_phone/server/" .. name .. ".lua")):read("a") end
for op in pairs(PhoneAppRules.OP_APP) do check(opFile:find("function Ops." .. op .. "%(") ~= nil, "apps: call " .. op .. " exists") end
local state, fine, passes = nil, nil, 0
for _ = 1, 50 do state, fine = PhoneAppRules.pace(state, 1000) if fine then passes = passes + 1 end end
check(passes == 30, "calls: 30 per second")
state, fine = PhoneAppRules.pace(state, 2001)
check(fine, "calls: the next second is free again")

Config = { apps = { { id = "phone", system = true }, { id = "weather" }, { id = "music" } }, appAccess = { weather = { enabled = false }, fleeca = { jobs = { police = 1 } } } }
Ops, DB = {}, { ready = false, Wait = function() end }
dofile("te_phone/server/apps.lua")
exported.RegisterApp({ id = "fleeca", name = "Fleeca", page = "web/x.html" })
exported.RegisterApp({ id = "notes", name = "Notes", page = "web/x.html" })
local mayPhone = exported.CanUseApp
check(mayPhone(1, "phone") and mayPhone(1, "music") and mayPhone(1, "notes"), "apps: free apps")
check(not mayPhone(1, "weather"), "apps: switched off")
check(mayPhone(1, "fleeca") and not mayPhone(2, "fleeca"), "apps: only with the job")
check(not mayPhone(1, "nothing") and not mayPhone(1, nil) and not mayPhone(9, "notes"), "apps: unknown app or player")
players[2].job, players[2].grade = "police", 1
for _, fn in ipairs(handlers["te_bridge:jobChanged"]) do fn(2) end
check(mayPhone(2, "fleeca"), "apps: a new job counts at once")
players[2].job, players[2].grade = "none", 0
for _, fn in ipairs(handlers["te_bridge:jobChanged"]) do fn(2) end

Calls, Messages, Contacts = { Of = function() end }, { Unread = function() end }, {}
PhoneItem = { has = function() return true end }
Config.prop = { model = "x" }
Devices = { Of = function(src) return players[src] and { number = "555" } or nil end }
dofile("te_phone/server/main.lua")
Ops.weather, Ops.songList = function() return "weather" end, function() return "songs" end
check(callbacks.rpc(1, "weather") == false, "rpc: call of an app that is switched off")
check(callbacks.rpc(1, "songList") == "songs", "rpc: call of an app the player has")
check(callbacks.rpc(1, {}) == false and callbacks.rpc(1, "nothing") == false, "rpc: unknown call")

-- Apps of te_tablet ---------------------------------------------------------------------------------------------------------
Config = { Apps = { { id = "bank", name = "Bank" }, { id = "games", name = "Games" } }, PhotoHosts = {}, Wallpapers = { "a" }, Prop = { model = "x" }, Item = "tablet" }
dofile("te_tablet/server/main.lua")
exported.RegisterApp({ id = "fleeca", name = "Fleeca", type = "frame", page = "web/x.html", replaces = "bank", jobs = { police = 1 } })
exported.RegisterApp({ id = "notes", name = "Notes", type = "frame", page = "web/x.html", jobs = { police = 1 } })
local mayTablet = exported.CanUseApp
check(mayTablet(1, "fleeca") and mayTablet(1, "bank"), "tablet: an app that replaces a built-in one is found by both names")
check(mayTablet(1, "notes") and not mayTablet(2, "notes"), "tablet: only with the job")
check(not mayTablet(1, "nothing") and not mayTablet(9, "notes"), "tablet: unknown app or player")

-- te_apps -------------------------------------------------------------------------------------------------------------------
Config = { Items = { phone = "phone", tablet = "tablet" } }
dofile("te_apps/server/main.lua")
Apps.Add({ id = "fleeca" }, { data = function() return { ok = true } end })
Apps.Add({ id = "notes" }, { list = function() return { ok = true } end })
Apps.Add({ id = "gallery" }, { list = function() return { ok = true } end, remove = function() return { ok = true } end })
Apps.Add({ id = "deskonly", phone = false }, { list = function() return { ok = true } end })
Apps.handlers.kit = { boot = function() return { ok = true } end }
local phoneApps, tabletApps = { notes = true }, { deskonly = true, fleeca = true }
others.te_phone = { CanUseApp = function(_, _, id) return phoneApps[id] == true end }
others.te_tablet = { CanUseApp = function(_, _, id) return tabletApps[id] == true end }
local function call(src, app, op)
    clock = clock + 2000
    return callbacks["te_apps:server:rpc"](src, app, op, {})
end
check(call(1, "notes", "list").ok, "te_apps: app of the phone")
check(call(1, "fleeca", "data").ok, "te_apps: app only on the tablet the player carries")
check(call(2, "fleeca", "data").why == "denied", "te_apps: not without the tablet")
check(call(2, "deskonly", "list").why == "denied", "te_apps: an app without a phone version")
check(call(2, "gallery", "list").ok and call(2, "gallery", "remove").why == "denied", "te_apps: the photo picker works, the hidden gallery does not")
check(call(2, "kit", "boot").ok, "te_apps: start data of a page")
check(call(2, "nothing", "list").why == "error", "te_apps: unknown app")
others.te_phone = {}
check(call(2, "notes", "list").ok, "te_apps: an older te_phone is not asked")
running.te_phone = false
check(call(2, "notes", "list").why == "denied", "te_apps: nothing without a running device")

-- Bank app: invoices of the company -------------------------------------------------------------------------------------------
local onDuty, bills = false, 0
others.te_bridge.isOnDuty = function() return onDuty end
others.te_bridge.getBankingFeatures = function() return { invoices = { create = true } } end
others.te_bridge.getBankAccounts = function() return {} end
others.te_bridge.createInvoice = function() bills = bills + 1 return 1 end
for _, path in ipairs({ "te_apps/server/apps/fleeca.lua", "te_tablet/server/apps/banking.lua" }) do
    bills, onDuty = 0, false
    Sessions = { Check = function() return "acc" end }
    Tablet = { Apps = {} }
    local bank
    Apps = { Add = function(_, list) bank = list end }
    dofile(path)
    bank = bank or Tablet.Apps.bank
    local function bill(from)
        clock = clock + 2000
        return bank.action(1, TE.getPlayer(1), { token = "x", name = "sendInvoice", args = { to = "#2", from = from, amount = 5, reason = "r" } })
    end
    check(bill("job:police").reason == "duty" and bills == 0, "bank: no company invoice off duty, " .. path)
    onDuty = true
    check(bill("job:police").ok and bills == 1, "bank: company invoice on duty")
    check(bill("job:ambulance").reason == "error" and bills == 1, "bank: not for another company")
    onDuty = false
    check(bill("personal").ok and bills == 2, "bank: a private invoice needs no duty")
    check(bank.action(1, TE.getPlayer(1), { token = "x", name = "sendInvoice", args = { to = "#2", amount = 5 } }).reason == "busy" and bills == 2, "bank: one action per second")
end

if failures > 0 then
    print(failures .. " check(s) failed")
    os.exit(1)
end
print("te_phone guards: all checks passed")
