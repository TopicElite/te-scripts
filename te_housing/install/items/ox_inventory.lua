-- te_housing: items for the burglary (lockpick) and its loot.
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- common item, most servers have it already
    ['lockpick'] = {
        label = 'Lockpick',
        weight = 150,
        description = 'Opens a lock, with some skill.',
    },
    ['md_goldring'] = {
        label = 'Gold ring',
        weight = 50,
        description = 'Loot from a burglary.',
    },
    ['md_goldearings'] = {
        label = 'Gold earrings',
        weight = 30,
        description = 'Loot from a burglary.',
    },
    ['md_goldnecklace'] = {
        label = 'Gold chain',
        weight = 80,
        description = 'Loot from a burglary.',
    },
    ['md_goldnugget'] = {
        label = 'Gold nugget',
        weight = 100,
        description = 'Loot from a burglary.',
    },
    ['goldbull'] = {
        label = 'Gold bull',
        weight = 1000,
        description = 'Loot from a burglary.',
    },
}
