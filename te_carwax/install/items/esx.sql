-- te_carwax: items for wax and sealant (the tier is in the item metadata).
-- ESX with its own inventory: run once against the game database. With ox_inventory use ox_inventory.lua instead.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

-- Weight in kg, as ESX counts (at least 1). INSERT IGNORE keeps items your server already has.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('car_wax', 'Car wax', 1, 0, 1),
    ('paint_sealant', 'Paint sealant', 1, 0, 1);
