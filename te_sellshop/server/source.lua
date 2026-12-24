-- The only place that decides where the merchant list comes from.
--
--   1. te_bridge's config channel (panel, live): exports.te_bridge:getConfig("te_sellshop", "merchants") returns
--      the last valid revision as { revision, data } (or the list itself); the local server event
--      te_bridge:configChanged(resource, name, revision) says a new one arrived.
--   2. Otherwise Config.merchants from config/config.default.lua + config/config.lua.
--
-- A te_bridge without the channel simply has no such exports: every call goes through pcall and the file applies.
-- A channel revision is taken whole or not at all: one invalid merchant keeps the last valid list and the problem
-- goes back through reportConfig, so the panel can show it. The file list drops invalid merchants with a warning
-- instead, because nobody else would see the problem there.

SellshopSource = {}

local RESOURCE = GetCurrentResourceName()
local NAME = "merchants"
local RECHECK_MS = 5 * 60 * 1000

local current = { revision = nil, origin = nil, merchants = {}, byId = {} }
local listeners = {}

local function bridge(fn, ...)
    local args = table.pack(...)
    local ok, a, b = pcall(function() return exports.te_bridge[fn](exports.te_bridge, table.unpack(args, 1, args.n)) end)
    if not ok then return false end
    return true, a, b
end

--- data (nil = the file counts) and revision (0 = nothing published, nil = channel missing or not readable).
local function fromChannel()
    local ok, data, revision = bridge("getConfig", RESOURCE, NAME)
    if not ok then return nil, nil end
    return type(data) == "table" and data or nil, tonumber(revision)
end

local function report(revision, ok, problem)
    bridge("reportConfig", RESOURCE, NAME, revision, ok, problem)
end

local function apply(merchants, revision, origin)
    local byId = {}
    for _, merchant in ipairs(merchants) do byId[merchant.id] = merchant end
    current = { revision = revision, origin = origin, merchants = merchants, byId = byId }
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, merchants, revision, origin)
        if not ok then print(("^1[%s] merchant listener failed: %s^0"):format(RESOURCE, tostring(err))) end
    end
end

--- Reads the list again and applies it when it changed. Returns true when a list is in use afterwards.
function SellshopSource.load()
    local data, revision = fromChannel()
    -- not readable right now: keep the list that counts
    if revision == nil and current.origin ~= nil then return true end
    if data ~= nil then
        if revision ~= nil and current.origin == "channel" and current.revision == revision then return true end
        local merchants, problems = SellshopRules.normalizeMerchants(data)
        if #problems > 0 then
            local problem = table.concat(problems, "; ")
            print(("^3[%s] config revision %s refused, keeping the last valid list: %s^0"):format(RESOURCE,
                tostring(revision), problem))
            report(revision, false, problems)
            -- nothing valid yet (first load): fall through, the file is better than no merchant at all
            if current.origin ~= nil then return true end
        else
            apply(merchants, revision, "channel")
            report(revision, true, nil)
            return true
        end
    end

    if current.origin == "file" then return true end
    local merchants, problems = SellshopRules.normalizeMerchants(Config.merchants or {})
    for _, problem in ipairs(problems) do
        print(("^3[%s] config: %s (merchant skipped)^0"):format(RESOURCE, problem))
    end
    apply(merchants, "file", "file")
    -- nothing published in the panel: tell it the file counts
    if revision == 0 then report(0, true, nil) end
    return true
end

--- fn(merchants, revision, origin) after every change of the list.
function SellshopSource.onChange(fn)
    listeners[#listeners + 1] = fn
end

function SellshopSource.get(id)
    return current.byId[id]
end

function SellshopSource.all()
    return current.merchants
end

function SellshopSource.revision()
    return current.revision
end

-- The file state goes to the channel as the panel's starting point ("take over from file"); without the channel
-- this does nothing.
CreateThread(function()
    bridge("publishFileConfig", RESOURCE, NAME, Config.merchants or {})
end)

AddEventHandler("te_bridge:configChanged", function(resource, name)
    if resource ~= RESOURCE or (name ~= nil and name ~= NAME) then return end
    SellshopSource.load()
end)

-- te_bridge restarted: its channel cache is new, so read again.
AddEventHandler("onResourceStart", function(resource)
    if resource == "te_bridge" then SetTimeout(2000, SellshopSource.load) end
end)

-- Rare check against a missed te_bridge:configChanged; a no-op without the channel.
CreateThread(function()
    while true do
        Wait(RECHECK_MS)
        SellshopSource.load()
    end
end)
