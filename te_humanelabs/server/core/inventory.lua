-- Items through te_bridge (area inventory), also the trunk of a vehicle.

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
    local ok = bridge:addItem(src, item, amount, metadata)
    return ok == true
end

--- With metadata, e.g. the id of a heist on the keycard.
Inv.AddMeta = Inv.Add

--- Removes only pieces whose metadata match.
function Inv.RemoveMeta(src, item, amount, metadata)
    return bridge:removeItem(src, item, amount, metadata) == true
end

function Inv.Remove(src, item, amount)
    return bridge:removeItem(src, item, amount) == true
end

--- Loot on the ground next to coords when the inventory is full; false when the inventory has no drops.
function Inv.Drop(items, coords)
    return bridge:dropItems(coords, items, TE.locale('drop_label')) == true
end

function Inv.Label(item)
    return bridge:getItemLabel(item) or item
end

--- Known to the inventory? nil = the inventory cannot tell (then it counts as known).
function Inv.Exists(item)
    local items = bridge:getItems()
    if type(items) ~= 'table' then return true end
    return (items[item] or items[item:lower()]) ~= nil   -- QBCore: every name in lower case
end

--- The vehicle when its trunk may be used (exists and is not locked), else nil. Locks set by a garage or
--- key script through the state bag `locked` count as well.
function Inv.Trunk(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if Entity(entity).state.locked == true or GetVehicleDoorLockStatus(entity) >= 2 then return nil end
    return entity
end

function Inv.TrunkCount(vehicle, item)
    return tonumber(bridge:getVehicleItemCount(vehicle, item)) or 0
end

function Inv.TrunkAdd(vehicle, item, amount)
    return bridge:addVehicleItem(vehicle, item, amount) == true
end

function Inv.TrunkRemove(vehicle, item, amount)
    return bridge:removeVehicleItem(vehicle, item, amount) == true
end
