Inventory = {}

-- Everything through te_bridge (area `inventory`). Stashes need an inventory that has them
-- (ox_inventory, qb-inventory, qs-inventory); a stash id is passed where the player id would go.
local RESOURCE = 'te_bridge'

function Inventory.isAvailable()
    return Safe.IsAvailable(RESOURCE)
end

function Inventory.registerStash(workshop, label)
    -- RegisterStash returns nothing, so only a thrown error counts as failure.
    return Safe.Export(RESOURCE, 'registerStash', {
        name = Const.StashId(workshop),
        label = label,
        slots = Config.Storage.slots,
        maxWeight = Config.Storage.maxWeight,
        groups = { [workshop] = 0 },
        -- Opened only through the server (te_mechanic:openStash), which checks the
        -- shelf is in reach; the job group alone would open it from anywhere.
        serverOnly = true,
    }) == true
end

--- Opens the workshop stash for a player. false: the inventory opens stashes on the
--- client; te_bridge left a pass for this one opening.
function Inventory.openStashFor(src, workshop)
    return Safe.Export(RESOURCE, 'openStashForPlayer', src, Const.StashId(workshop)) == true
end

--- The inventory script te_bridge uses (its id in the area `inventory`), for messages; 'the inventory' without one.
function Inventory.name()
    local id = Safe.Export(RESOURCE, 'getIntegration', 'inventory')
    return type(id) == 'string' and id ~= '' and id or 'the inventory'
end

function Inventory.itemExists(item)
    return Safe.Export(RESOURCE, 'getItemDefinition', item) ~= nil
end

--- Can the storage be read right now? No with an inventory that gives te_bridge no access to a stash (te_bridge says
--- so in the console), or while the inventory keeps it to a player who has it open. A count is 0 then, which must not
--- turn into "part missing".
function Inventory.storageReadable(workshop)
    return type(Safe.Export(RESOURCE, 'getInventoryItems', Const.StashId(workshop))) == 'table'
end

function Inventory.stashCount(workshop, item)
    local items = Safe.Export(RESOURCE, 'getInventoryItems', Const.StashId(workshop))
    if type(items) ~= 'table' then return 0 end

    local total = 0
    for _, entry in pairs(items) do
        if entry.name == item then
            total = total + (entry.count or 0)
        end
    end
    return total
end

-- Always take the part through RemoveItem and trust its return value.
-- Checking the stock first and booking afterwards lets two mechanics take the
-- same last part.
--
-- 'ExportOk', not 'ExportVoid': an empty stash answers false and throws nothing; with ExportVoid
-- every booking counted as success.
function Inventory.takePart(workshop, item, count)
    return Safe.ExportOk(RESOURCE, 'removeItem', Const.StashId(workshop), item, count)
end

--- Returns false when the slot is full. The caller MUST handle that: a part
--- that does not fit back is otherwise lost.
function Inventory.returnPart(workshop, item, count)
    return Safe.ExportOk(RESOURCE, 'addItem', Const.StashId(workshop), item, count)
end

--- Puts parts into the storage, with count and optional tier.
---
--- The same as 'returnPart', just without the meaning "comes back": this
--- creates stock that was not there before. Kept separate so the log can tell
--- returns from restocking.
function Inventory.stock(workshop, item, count, metadata)
    return Safe.ExportOk(RESOURCE, 'addItem', Const.StashId(workshop), item,
        count or 1, type(metadata) == 'table' and metadata or nil)
end

function Inventory.playerHas(source, item, count)
    local found = Safe.Export(RESOURCE, 'getItemCount', source, item)
    return type(found) == 'number' and found >= (count or 1)
end

function Inventory.takeFromPlayer(source, item, count)
    return Safe.ExportOk(RESOURCE, 'removeItem', source, item, count or 1)
end

function Inventory.moduleKind(metadata)
    if type(metadata) ~= 'table' then return nil end
    return metadata.kind or metadata.type
end

function Inventory.moduleSlot(source, item, kind)
    local slots = Safe.Export(RESOURCE, 'getInventory', source)
    if type(slots) ~= 'table' then return nil end

    for _, entry in pairs(slots) do
        if type(entry) == 'table' and entry.name == item and Inventory.moduleKind(entry.metadata) == kind then return entry end
    end

    return nil
end

--- How many tuning modules of each kind the player carries, for every item a mobile service installs. Counted here
--- and not on the client: the client has no inventory access of its own outside te_bridge.
function Inventory.moduleCounts(source)
    local items = {}
    for _, services in pairs(Config.Services or {}) do
        for _, service in pairs(services) do
            local mobile = type(service) == 'table' and service.mobile
            if type(mobile) == 'table' and type(mobile.item) == 'string' then items[mobile.item] = true end
        end
    end

    local counts = {}
    if not next(items) then return counts end
    local slots = Safe.Export(RESOURCE, 'getInventory', source)
    if type(slots) ~= 'table' then return counts end

    for _, entry in pairs(slots) do
        local kind = type(entry) == 'table' and items[entry.name] and Inventory.moduleKind(entry.metadata) or nil
        if kind then counts[kind] = (counts[kind] or 0) + (tonumber(entry.count) or 1) end
    end
    return counts
end

function Inventory.takeModule(source, item, kind)
    local entry = Inventory.moduleSlot(source, item, kind)
    if not entry then return nil end

    if not Safe.ExportOk(RESOURCE, 'removeItem', source, item, 1, nil, entry.slot) then return nil end
    return entry.metadata
end

function Inventory.returnModule(source, item, metadata)
    return Safe.ExportOk(RESOURCE, 'addItem', source, item, 1, metadata)
end

function Inventory.giveToPlayer(source, item, count)
    return Safe.ExportOk(RESOURCE, 'addItem', source, item, count or 1)
end

-- Wax and sealant are ONE item each; which tier it is comes from
-- 'metadata.tier'. Counting by name is therefore not enough - three tiers of
-- the same item sit side by side in the same storage.
local function tieredSlot(workshop, item, tier)
    local items = Safe.Export(RESOURCE, 'getInventoryItems', Const.StashId(workshop))
    if type(items) ~= 'table' then return nil end

    for _, entry in pairs(items) do
        if entry.name == item and type(entry.metadata) == 'table'
            and entry.metadata.tier == tier
        then
            return entry
        end
    end

    return nil
end

function Inventory.tieredCount(workshop, item, tier)
    local items = Safe.Export(RESOURCE, 'getInventoryItems', Const.StashId(workshop))
    if type(items) ~= 'table' then return 0 end

    local total = 0

    for _, entry in pairs(items) do
        if entry.name == item and type(entry.metadata) == 'table'
            and entry.metadata.tier == tier
        then
            total = total + (entry.count or 0)
        end
    end

    return total
end

--- Takes one piece of the matching tier out of the storage and returns its
--- metadata, so a reset step puts back exactly the same item - with label and
--- image, not just the tier.
---
--- Removed by slot, not by a metadata filter: some inventories compare EVERY field, an item with an
--- extra 'label' or 'image' would not match.
function Inventory.takeTieredPart(workshop, item, tier)
    local slot = tieredSlot(workshop, item, tier)
    if not slot then return false, nil end

    local ok = Safe.ExportOk(RESOURCE, 'removeItem',
        Const.StashId(workshop), item, 1, nil, slot.slot)

    if not ok then return false, nil end

    return true, slot.metadata
end

function Inventory.returnTieredPart(workshop, item, metadata, tier)
    return Safe.ExportOk(RESOURCE, 'addItem', Const.StashId(workshop), item, 1,
        type(metadata) == 'table' and metadata or { tier = tier })
end

--- Moves every stack of item `old` in a workshop storage to item `new`, keeping count and metadata. A stack whose new
--- item cannot be added goes back under its old name. Returns moved, failed (stacks).
function Inventory.renameInStash(workshop, old, new)
    local stash = Const.StashId(workshop)
    local items = Safe.Export(RESOURCE, 'getInventoryItems', stash)
    if type(items) ~= 'table' then return 0, 0 end
    local moved, failed = 0, 0
    for _, entry in pairs(items) do
        if type(entry) == 'table' and entry.name == old and (tonumber(entry.count) or 0) > 0 then
            local count = tonumber(entry.count)
            local metadata = type(entry.metadata) == 'table' and next(entry.metadata) and entry.metadata or nil
            if Safe.ExportOk(RESOURCE, 'removeItem', stash, old, count, nil, entry.slot) then
                if Safe.ExportOk(RESOURCE, 'addItem', stash, new, count, metadata) then
                    moved = moved + 1
                else
                    failed = failed + 1
                    if not Safe.ExportOk(RESOURCE, 'addItem', stash, old, count, metadata) then
                        Log.error("storage %s: %dx '%s' could neither be renamed nor put back", stash, count, old)
                    end
                end
            else
                failed = failed + 1
            end
        end
    end
    return moved, failed
end

-- Item count for the client, only to decide whether a target option shows (client/bridge/inventory.lua).
TE.callback.register('te_mechanic:itemCount', function(source, item)
    if type(item) ~= 'string' then return 0 end
    return tonumber(Safe.Export(RESOURCE, 'getItemCount', source, item)) or 0
end)
