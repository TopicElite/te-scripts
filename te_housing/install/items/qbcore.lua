-- te_housing: items for the burglary (lockpick) and its loot.
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- common item, most servers have it already
    lockpick = { name = 'lockpick', label = 'Lockpick', weight = 150, type = 'item', image = 'lockpick.png', unique = false, useable = false, shouldClose = true, description = 'Opens a lock, with some skill.' },
    md_goldring = { name = 'md_goldring', label = 'Gold ring', weight = 50, type = 'item', image = 'md_goldring.png', unique = false, useable = false, shouldClose = true, description = 'Loot from a burglary.' },
    md_goldearings = { name = 'md_goldearings', label = 'Gold earrings', weight = 30, type = 'item', image = 'md_goldearings.png', unique = false, useable = false, shouldClose = true, description = 'Loot from a burglary.' },
    md_goldnecklace = { name = 'md_goldnecklace', label = 'Gold chain', weight = 80, type = 'item', image = 'md_goldnecklace.png', unique = false, useable = false, shouldClose = true, description = 'Loot from a burglary.' },
    md_goldnugget = { name = 'md_goldnugget', label = 'Gold nugget', weight = 100, type = 'item', image = 'md_goldnugget.png', unique = false, useable = false, shouldClose = true, description = 'Loot from a burglary.' },
    goldbull = { name = 'goldbull', label = 'Gold bull', weight = 1000, type = 'item', image = 'goldbull.png', unique = false, useable = false, shouldClose = true, description = 'Loot from a burglary.' },
}
