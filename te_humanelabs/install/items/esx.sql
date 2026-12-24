-- te_humanelabs: items for ways in, the sample case and the goods of the heist.
-- ESX with its own inventory: run once against the game database. With ox_inventory use ox_inventory.lua instead.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

-- Weight in kg, as ESX counts (at least 1). INSERT IGNORE keeps items your server already has.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('hl_keycard', 'Lab keycard', 1, 0, 1),
    ('boltcutter', 'Bolt cutter', 2, 0, 1),
    ('drill', 'Drill', 3, 0, 1),
    ('sample_case', 'Sample case', 5, 0, 1),
    ('chemical_canister', 'Chemical canister', 15, 0, 1),
    ('research_crates', 'Research crates', 20, 0, 1),
    ('cryo_container', 'Cryo container', 12, 0, 1),
    ('prototype_parts', 'Prototype parts', 15, 0, 1),
    ('data_drive', 'Data drive', 1, 0, 1),
    ('research_papers', 'Research papers', 1, 0, 1);
