-- te_wildlife: items for hunting: what gutting gives and the game dealer and the fence buy, and the hunting license.
-- ESX with its own inventory: run once against the game database. With ox_inventory use ox_inventory.lua instead.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

-- Weight in kg, as ESX counts (at least 1). INSERT IGNORE keeps items your server already has.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('deer_meat', 'Deer meat', 1, 0, 1),
    ('deer_hide', 'Deer hide', 2, 0, 1),
    ('deer_antler', 'Deer antler', 2, 0, 1),
    ('boar_meat', 'Boar meat', 1, 0, 1),
    ('boar_hide', 'Boar hide', 2, 0, 1),
    ('boar_tusk', 'Boar tusk', 1, 0, 1),
    ('coyote_meat', 'Coyote meat', 1, 0, 1),
    ('coyote_hide', 'Coyote hide', 2, 0, 1),
    ('mtlion_meat', 'Mountain lion meat', 1, 0, 1),
    ('mtlion_hide', 'Mountain lion hide', 3, 0, 1),
    ('fox_hide', 'Fox hide', 1, 0, 1),
    ('hunting_license', 'Hunting license', 1, 0, 1);
