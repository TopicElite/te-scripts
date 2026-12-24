-- te_garage: items for breaking into and hotwiring vehicles.
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- common item, most servers have it already
    lockpick = { name = 'lockpick', label = 'Lockpick', weight = 150, type = 'item', image = 'lockpick.png', unique = false, useable = false, shouldClose = true, description = 'Opens a lock, with some skill.' },
}
