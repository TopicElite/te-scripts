-- te_transport: items for the robbery of a transport and its loot.
-- ESX with its own inventory: run once against the game database. With ox_inventory use ox_inventory.lua instead.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

-- Weight in kg, as ESX counts (at least 1). INSERT IGNORE keeps items your server already has.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('thermite', 'Thermite', 1, 0, 1),
    ('c4_bomb', 'C4', 2, 0, 1),
    ('markedbills', 'Marked bills', 1, 0, 1);
