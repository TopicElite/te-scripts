-- te_mechanic: items for the parts in the workshop storage (Parts in the settings).
-- ESX with its own inventory: run once against the game database. With ox_inventory use ox_inventory.lua instead.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

-- Weight in kg, as ESX counts (at least 1). INSERT IGNORE keeps items your server already has.
INSERT IGNORE INTO `items` (`name`, `label`, `weight`, `rare`, `can_remove`) VALUES
    ('mech_tire', 'Tyre', 8, 0, 1),
    ('mech_rim', 'Rim', 10, 0, 1),
    ('mech_brakepad', 'Brake pads', 2, 0, 1),
    ('mech_bumper', 'Bumper', 6, 0, 1),
    ('mech_door', 'Door', 15, 0, 1),
    ('mech_window', 'Window', 5, 0, 1),
    ('mech_hood', 'Bonnet', 12, 0, 1),
    ('mech_headlight', 'Headlight', 2, 0, 1),
    ('mech_bodykit', 'Body kit part', 8, 0, 1),
    ('mech_oil', 'Engine oil', 1, 0, 1),
    ('mech_filter', 'Filter', 1, 0, 1),
    ('mech_sparkplug', 'Spark plugs', 1, 0, 1),
    ('mech_clutch', 'Clutch', 6, 0, 1),
    ('mech_battery', 'Battery', 12, 0, 1),
    ('mech_radiator', 'Radiator', 7, 0, 1),
    ('mech_alternator', 'Alternator', 5, 0, 1),
    ('mech_enginepart', 'Engine part', 15, 0, 1),
    ('mech_gearbox', 'Transmission part', 15, 0, 1),
    ('mech_suspension', 'Suspension part', 6, 0, 1),
    ('mech_paint', 'Paint', 2, 0, 1),
    ('mech_primer', 'Primer', 2, 0, 1),
    ('mech_clearcoat', 'Clear coat', 2, 0, 1),
    ('nos_bottle', 'NOS bottle', 5, 0, 1),
    ('car_wax', 'Car wax', 1, 0, 1),
    ('paint_sealant', 'Paint sealant', 1, 0, 1),
    ('tuning_module', 'Tuning module', 1, 0, 1);
