-- The one place that decides which live settings count. Today they come from the file (Config.settings); a
-- te_bridge with the config channel (exports getConfig/reportConfig/publishFileConfig, event
-- te_bridge:configChanged) hands over the revision published in the panel, which is merged onto the file values.
-- A revision with problems is not taken: the last good settings stay and the problem is reported back.
-- Clients get the part they need (branches, blips, ATM models) through GlobalState.teBanking.

Settings = {}

local RESOURCE = GetCurrentResourceName()
local NAME = "settings"
local current, revision = nil, nil
-- Settings.get() may fill `current` before the first load; only a finished load may skip the next one.
local loaded = false
local listeners = {}

--- The block of the channel: data (nil = the file counts), revision (0 = nothing published, nil = not readable or no
--- channel). Call from a thread: the bridge may wait for its tables.
local function channelRevision()
    local ok, data, rev = pcall(function() return exports.te_bridge:getConfig(RESOURCE, NAME) end)
    if not ok then return nil, nil end
    return type(data) == "table" and data or nil, tonumber(rev)
end

local function report(rev, ok, problem)
    if rev == nil then return end
    pcall(function() exports.te_bridge:reportConfig(RESOURCE, NAME, rev, ok, problem) end)
end

local function publicPart(s)
    return {
        bankName = s.bankName,
        branches = s.branches,
        teller = s.teller,
        blip = s.blip,
        atm = { models = s.atm.models, range = s.atm.range, cardRequired = s.atm.cardRequired == true,
            pinRequired = s.atm.pinRequired ~= false },
        garnish = s.garnish.enabled == true,
    }
end

--- Hands the fees of the file to a price catalogue behind te_bridge as starting values, so they show up there (and
--- with "bridge" a new catalogue does not lock every service). The catalogue keeps what it has; without one the call
--- does nothing.
local function seedCatalogue(s)
    if s.priceSource == "config" then return end
    local entries = {}
    for key, fee in pairs(s.fees or {}) do
        local value = math.tointeger(tonumber(fee))
        if value and value >= 0 then
            entries[#entries + 1] = { key = "te_banking:" .. key, price = value, label = "te_banking · " .. key }
        end
    end
    if #entries > 0 then pcall(function() return exports.te_bridge:seedPrices(entries) end) end
end

--- Loads the settings again (start, channel event, te_bridge restart). Returns true when they changed.
function Settings.load()
    local data, rev = channelRevision()
    -- channel not readable right now: keep what counts (the first time: the file)
    if rev == nil and loaded then return false end
    local settings, problems = BankLogic.settings(Config.settings, data)
    local refused = false
    if data and #problems > 0 then
        local text = table.concat(problems, "; ")
        Log.warn("settings revision %s not taken: %s", tostring(rev), text)
        report(rev, false, problems)
        if loaded then return false end
        refused = true
        settings = BankLogic.settings(Config.settings, nil)
    elseif not data then
        for _, problem in ipairs(problems) do Log.warn("config: %s", problem) end
    end
    current, revision, loaded = settings, rev, true
    if not refused then report(rev, true, nil) end
    seedCatalogue(settings)
    GlobalState.teBanking = publicPart(settings)
    for _, fn in ipairs(listeners) do pcall(fn, settings) end
    return true
end

--- Never nil: before the first load (still waiting for te_bridge) the file values count.
function Settings.get()
    if not current then current = BankLogic.settings(Config.settings, nil) end
    return current
end
function Settings.revision() return revision end
function Settings.onChange(fn) listeners[#listeners + 1] = fn end

--- The fee of a service, nil when the service is locked. "auto": the catalogue's price, else the fee of the file, and
--- a file fee below 0 locks the service whatever the catalogue says; "bridge": the catalogue only, a missing price
--- locks; "config": the file only.
function Settings.fee(key)
    local s = Settings.get()
    local fee = math.tointeger(tonumber(s.fees[key]))
    if fee and fee < 0 then fee = nil end
    if s.priceSource == "config" or (s.priceSource == "auto" and not fee) then return fee end
    local ok, price = pcall(function() return exports.te_bridge:getPrice("te_banking:" .. key) end)
    price = ok and math.tointeger(tonumber(price)) or nil
    if price and price >= 0 then return price end
    if s.priceSource == "auto" then return fee end
    return nil
end

AddEventHandler("te_bridge:configChanged", function(resource, name)
    if resource == RESOURCE and name == NAME then Settings.load() end
end)

AddEventHandler("onResourceStart", function(name)
    if name == "te_bridge" then SetTimeout(2000, Settings.load) end
    -- started after te_banking: its catalogue has not seen the fees yet
    if name == "te_economy" then SetTimeout(2000, function() seedCatalogue(Settings.get()) end) end
end)

CreateThread(function()
    Settings.load()
    pcall(function() exports.te_bridge:publishFileConfig(RESOURCE, NAME, Config.settings) end)
    -- safety net against a missed te_bridge:configChanged; the event is the normal way
    while true do
        Wait(600000)
        local _, rev = channelRevision()
        if rev ~= nil and rev ~= revision then Settings.load() end
    end
end)
