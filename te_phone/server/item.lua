-- The phone as an inventory item, through te_bridge (any inventory it supports).
PhoneItem = {}

local bridge = exports.te_bridge

function PhoneItem.has(src)
    return (tonumber(bridge:getItemCount(src, Config.item)) or 0) > 0
end

--- Slots of the player that hold a phone: { { slot, metadata } }. Empty when the inventory has no slots.
function PhoneItem.slots(src)
    local out = {}
    local items = bridge:getInventoryItems(src)
    if type(items) ~= 'table' then return out end
    for _, item in pairs(items) do
        if type(item) == 'table' and item.name == Config.item and item.slot then
            out[#out + 1] = { slot = item.slot, metadata = type(item.metadata) == 'table' and item.metadata or {} }
        end
    end
    return out
end

function PhoneItem.setMetadata(src, slot, metadata)
    return bridge:setItemMetadata(src, slot, metadata)
end
