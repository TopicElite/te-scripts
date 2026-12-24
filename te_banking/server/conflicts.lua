-- Another bank script with its own window at the same counters: both answer the same key or target, and players see
-- two banks. te_banking does not stop anything; it names the script once so the operator can decide.

local warned = {}

local function reachable()
    local s = Settings.get()
    return #(s.branches or {}) > 0 or #((s.atm or {}).models or {}) > 0
end

local function check(resource)
    if warned[resource] or GetResourceState(resource) ~= "started" then return end
    if not reachable() then return end
    warned[resource] = true
    Log.warn("%s also opens a bank window at the branches and ATMs - stop it, or set settings.branches = {} and "
        .. "settings.atm.models = {} in te_banking's config.lua", resource)
end

local function checkAll()
    for _, resource in ipairs(Config.foreignBanks or {}) do check(resource) end
end

AddEventHandler("te_banking:ready", checkAll)

AddEventHandler("onResourceStart", function(resource)
    for _, name in ipairs(Config.foreignBanks or {}) do
        if name == resource then
            check(resource)
            return
        end
    end
end)

AddEventHandler("onResourceStop", function(resource) warned[resource] = nil end)
