-- Items through te_bridge (area inventory).

Inv = {}

local bridge = exports.te_bridge

function Inv.Count(src, item)
    return tonumber(bridge:getItemCount(src, item)) or 0
end

function Inv.HasAny(src, items)
    for _, item in ipairs(items) do
        if Inv.Count(src, item) > 0 then return true end
    end
    return false
end

function Inv.CanCarry(src, item, amount)
    return bridge:canCarryItem(src, item, amount) == true
end

--- Does every item fit? items = { [name] = amount }. Checked item by item.
function Inv.CanCarryAll(src, items)
    for item, amount in pairs(items) do
        if not Inv.CanCarry(src, item, amount) then return false end
    end
    return true
end

function Inv.Add(src, item, amount, metadata)
    return bridge:addItem(src, item, amount, metadata) == true
end

function Inv.Remove(src, item, amount, metadata, slot)
    return bridge:removeItem(src, item, amount, metadata, slot) == true
end

--- { { slot, count, metadata } } of an item the player carries; one entry without metadata when the inventory
--- only counts.
function Inv.Pieces(src, item)
    local list = bridge:getInventory(src)
    if type(list) ~= 'table' then
        local count = Inv.Count(src, item)
        return count > 0 and { { count = count } } or {}
    end
    local out, wanted = {}, item:lower()
    for _, entry in pairs(list) do
        if tostring(entry.name):lower() == wanted and (tonumber(entry.count) or 0) > 0 then
            out[#out + 1] = { slot = entry.slot, count = entry.count, metadata = entry.metadata }
        end
    end
    return out
end

--- Loot on the ground next to coords when the inventory is full; false when the inventory has no drops.
function Inv.Drop(items, coords)
    return bridge:dropItems(coords, items, TE.locale('drop_label')) == true
end

function Inv.Label(item)
    return bridge:getItemLabel(item) or item
end

-- The catalog is a large table and is asked per item, so it is kept for a moment.
local CATALOG_SECONDS = 60
local catalog, catalogAt = nil, 0

--- The items the inventory knows; nil when it cannot tell (yet).
local function items()
    if catalog and os.time() - catalogAt < CATALOG_SECONDS then return catalog end
    local list = bridge:getItems()
    if type(list) ~= 'table' or next(list) == nil then return nil end
    catalog, catalogAt = list, os.time()
    return catalog
end

--- QBCore writes every name in lower case, also WEAPON_KNIFE.
local function definition(list, item)
    return list[item] or list[item:lower()]
end

--- Image address per item for the NUI ({ [item] = url }), from the item catalog of the inventory.
function Inv.Images(names)
    local list = items() or {}
    local out = {}
    for _, item in ipairs(names) do
        local def = definition(list, item)
        if def and def.image then out[item] = def.image end
    end
    return out
end

--- Known to the inventory? An inventory that cannot tell counts as knowing it; second result: true when it could tell.
function Inv.Exists(item)
    local list = items()
    if not list then return true, false end
    return definition(list, item) ~= nil, true
end
