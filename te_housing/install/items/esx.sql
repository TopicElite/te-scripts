-- te_housing: items for the burglary (lockpick) and its loot.
-- ESX with its own inventory: run once against the game database. With ox_inventory use ox_inventory.lua instead.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

-- Weight in kg, as ESX counts (at least 1). INSERT IGNORE keeps items your server already has.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('lockpick', 'Lockpick', 1, 0, 1),
    ('md_goldring', 'Gold ring', 1, 0, 1),
    ('md_goldearings', 'Gold earrings', 1, 0, 1),
    ('md_goldnecklace', 'Gold chain', 1, 0, 1),
    ('md_goldnugget', 'Gold nugget', 1, 0, 1),
    ('goldbull', 'Gold bull', 1, 0, 1);
