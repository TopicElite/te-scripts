-- Deleting an inhabited house on qb-inventory: the house has one stash, the second was never bought and so is unknown to
-- the inventory. te_housing learns that from the reason te_bridge gives, which has to survive the call between the two
-- resources. Runs the real te_bridge and the real data store of te_housing.
-- Start from the repository root: lua5.3 src/test/lua/te_housing_delete_test.lua

local fx = dofile("src/test/lua/fx_exports.lua")
local failures = 0
local function check(ok, what)
    io.write((ok and "ok   " or "FAIL ") .. what .. "\n")
    if not ok then failures = failures + 1 end
end
local function noop() end

-- ---- FiveM ----
local registered, resource, tables = {}, "te_bridge", { inventories = {} }
local memory = {}
local qb = {   -- qb-inventory 2.2, only what deleting touches
    GetInventory = function(_, id) return id and memory[id] end,
    CreateInventory = function(_, id, data)
        if not id then return end
        memory[id] = memory[id] or { items = {}, isOpen = false }
        memory[id].label, memory[id].maxweight, memory[id].slots = data.label, data.maxweight, data.slots
    end,
    SetInventory = function(_, id, items) memory[id].items = items end,
    ClearStash = function(_, id) if memory[id] then memory[id].items = {} end end,
}
exports = fx.exports(setmetatable({}, {
    __call = function(_, name, fn) registered[name] = fn end,
    __index = function(_, name)
        if name == "qb-inventory" then return qb end
        return setmetatable({}, { __index = function(_, export)
            return registered[export] and function(_, ...) return registered[export](...) end
        end })
    end,
}))
GetCurrentResourceName = function() return resource end
GetInvokingResource = function() return "te_housing" end
GetResourceState = function(name) return (name == "qb-inventory" or name == "te_bridge") and "started" or "missing" end
GetResourceMetadata = function() return "2.2.3" end
IsDuplicityVersion = function() return true end
RegisterNetEvent, AddEventHandler, TriggerEvent, TriggerClientEvent, CreateThread, Wait = noop, noop, noop, noop, noop, noop
GetGameTimer = function() return 0 end
consolePrint = noop
json = { encode = function(list) return list end, decode = function(list) return list end }
Framework = { get = function() return { name = "qbcore", inventory = {} } end, call = noop }
FrameworkObject = { get = noop }
local databaseDown = false
Db = { await = function(query, params)
    if databaseDown then return nil end
    if query:find("^SELECT items") then
        local items = tables.inventories[params[1]]
        return items and { { items = items } } or {}
    end
    return {}
end }

Config = { integrations = { inventory = "auto" } }
for _, file in ipairs({ "integrations/registry", "integrations/areas/inventory/slots", "integrations/areas/inventory/qb",
    "integrations/areas/inventory", "server/api/inventory" }) do
    dofile("te_bridge/" .. file .. ".lua")
end

-- ---- te_housing ----
resource = "te_housing"
local backups, errors, deleted = {}, {}, {}
Config = { Warehouse = { stashPrefix = "te_housing_" } }
Log = setmetatable({ Error = function(_, text, ...) errors[#errors + 1] = text:format(...) end }, { __index = function() return noop end })
DB = {
    Transaction = function(statements)
        for _, statement in ipairs(statements) do
            if statement.query:find("^DELETE FROM `te_housing_owned_houses`") then
                deleted[#deleted + 1] = statement.values["@id"]
            else
                backups[#backups + 1] = { name = statement.values["@name"], items = statement.values["@data"] }
            end
        end
        return true
    end,
    Scalar = function() return 1 end,
    Update = function() return 1 end,
    Query = function() return {} end,
}
PlayerInHouse, StopRobbery = {}, noop
Security = { Exclusive = function(_, fn) fn() return true end }
Props, Garages = { Clear = noop }, { ForgetHouse = noop }
Lang = setmetatable({}, { __index = function() return setmetatable({}, { __index = function() return "%s" end }) end })
dofile("te_housing/server/house/houses.lua")
Housing.Sync, Housing.AwaitLootReturned = noop, function() return true end

local function house(id, items)
    backups, errors, deleted = {}, {}, {}
    Houses[id] = { owner = "CIT1", ownerName = "Ada Smith" }
    exports.te_bridge:registerStash({ name = Housing.StashId(id), label = "House", slots = 10, maxWeight = 80000 })
    if items then memory[Housing.StashId(id)] = { items = items, isOpen = false } end
end

house("901", { [1] = { name = "bread", amount = 3, slot = 1, info = "", weight = 100 } })
check(Housing.Delete("901", "evicted") == true and deleted[1] == "901" and Houses["901"] == nil and #errors == 0,
    "a house without the second stash is deleted")
check(#backups == 1 and backups[1].name == "te_housing_901" and backups[1].items[1].name == "bread"
    and backups[1].items[1].count == 3, "the items of the first stash are backed up")
check(next(memory["te_housing_901"].items) == nil, "the stash is empty for the next resident")

house("902")
check(Housing.Delete("902") == true and #backups == 0, "a stash nobody ever opened needs no backup")

house("903")
databaseDown = true
check(Housing.Delete("903") == false and Houses["903"] ~= nil and #deleted == 0 and #errors == 1,
    "a stash that cannot be read keeps the house, its items would be lost")
databaseDown = false

if failures > 0 then io.write(failures .. " failed\n") os.exit(1) end
io.write("all passed\n")
