-- Redeeming a creator code in te_creatorcode: once per player (Rockstar license), whatever character is loaded, and
-- the setting that allows it per character. Real main.lua on a small stand-in for te_bridge and the database.
-- Start from the repository root: lua5.3 src/test/lua/te_creatorcode_redeem_test.lua

local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end

local rewards, pending = {}, {}
local events, money, rows, notes, count = {}, {}, {}, {}, 0
local character, license = {}, { "license:1", "license:2" }
RegisterNetEvent = function(name, fn) events[name] = fn end
AddEventHandler, CreateThread, SetTimeout = function() end, function() end, function() end
GetResourceState = function() return "missing" end
GetCurrentResourceName = function() return "te_creatorcode" end
local discord = {}
GetPlayerIdentifierByType = function(src, kind)
    if kind == "discord" then return discord[tonumber(src)] end
    return kind == "license" and license[tonumber(src)] or nil
end
print = function() end
local shown = {}
L = function(key, ...) shown[key] = table.concat({ ... }, "|") return key end
TE = { command = function() end, money = function(amount) return "$" .. amount end }
exports = setmetatable({ te_bridge = {
    getCharacterId = function(_, src) return character[src] end,
    getPlaytime = function() return 10 end,
    getCharacterSources = function() return {} end,
    addMoney = function(_, src, _, amount) money[src] = (money[src] or 0) + amount return true end,
    addItem = function(_, _, item) if item == "unknown" then return nil end return item == "water" end,
    getItemLabel = function(_, item) return item == "water" and "Water" or nil end,
    notify = function(_, _, message) notes[#notes + 1] = message.text end,
    log = function() end,
} }, { __call = function() end })
MySQL = setmetatable({
    scalar = { await = function(sql, v)
        for _, row in ipairs(rows) do
            if (sql:find("identifier = ?", 1, true) and row[1] == v[1]) or (sql:find("account = ?", 1, true) and row[3] == v[1]) then return 1 end
        end
    end },
    single = { await = function() return { code = "streamer", twitch_name = "S", creator_discord = "discord:9", tier = 1 } end },
    query = { await = function() return rewards end },
    update = { await = function() count = count + 1 return 1 end },
}, { __index = function() return function() end end })
MySQL.insert = setmetatable({ await = function(_, v)
    for _, row in ipairs(rows) do if v[3] and row[3] == v[3] then error("Duplicate entry") end end
    rows[#rows + 1] = v
    return #rows
end }, { __call = function(_, _, v) pending[#pending + 1] = v end })
Config = { maxPlaytimeHours = 20, redeemPer = "account",
    tiers = { [1] = { player = { money = { enabled = true, account = "bank", amount = 100 } }, creator = {} } } }
dofile("te_creatorcode/server/main.lua")

local function redeem(src, id)
    character[src] = id
    source = src
    events["te_creatorcode:redeem"](" Streamer ")
end

redeem(1, "char1")
check(money[1] == 100 and count == 1 and rows[1][3] == "license:1", "a new player gets the reward")
redeem(1, "char1")
check(money[1] == 100 and notes[#notes] == "already", "the same character: refused")
redeem(1, "char2")
check(money[1] == 100 and count == 1 and #rows == 1 and notes[#notes] == "already_account",
    "a new character of the same player: refused with its own message, the streamer's counter stays")
redeem(2, "char3")
check(money[2] == 100 and count == 2, "another player gets it")

Config.redeemPer = "character"
redeem(1, "char4")
check(money[1] == 200 and rows[#rows][3] == nil, "per character: the operator's choice")
Config.redeemPer = "account"
license[3] = nil
redeem(3, "char5")
redeem(3, "char5")
check(money[3] == 100, "without a license (local test server) the character counts")

-- What the inventory refuses is not reported as received; with a Discord account it waits for the next login.
rewards = { { recipient = "player", kind = "item", name = "water", amount = 5 }, { recipient = "player", kind = "item", name = "unknown", amount = 2 } }
license[4], license[5] = "license:4", "license:5"
redeem(4, "char6")
local text = shown.redeemed or ""
check(text:find("$100, 5x Water", 1, true) ~= nil and not text:find("unknown", 1, true), "only what arrived is named, items by label: " .. text)
check(shown.item_failed == "2|unknown" and #pending == 0, "without Discord: the player is sent to the support")
discord[5] = "discord:5"
redeem(5, "char7")
check(#pending == 1 and pending[1][1] == "discord:5" and pending[1][2] == "item" and pending[1][4] == "unknown" and pending[1][5] == 2,
    "with Discord: the item stays pending")
check(notes[#notes - 1] == "rest_pending", "and the player is told so")

io.write(failures == 0 and "all good\n" or (failures .. " failed\n"))
os.exit(failures == 0 and 0 or 1)
