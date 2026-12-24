-- te_mechanic: items for the parts in the workshop storage (Parts in the settings).
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    mech_tire = { name = 'mech_tire', label = 'Tyre', weight = 8000, type = 'item', image = 'mech_tire.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_rim = { name = 'mech_rim', label = 'Rim', weight = 10000, type = 'item', image = 'mech_rim.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_brakepad = { name = 'mech_brakepad', label = 'Brake pads', weight = 1500, type = 'item', image = 'mech_brakepad.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_bumper = { name = 'mech_bumper', label = 'Bumper', weight = 6000, type = 'item', image = 'mech_bumper.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_door = { name = 'mech_door', label = 'Door', weight = 15000, type = 'item', image = 'mech_door.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_window = { name = 'mech_window', label = 'Window', weight = 5000, type = 'item', image = 'mech_window.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_hood = { name = 'mech_hood', label = 'Bonnet', weight = 12000, type = 'item', image = 'mech_hood.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_headlight = { name = 'mech_headlight', label = 'Headlight', weight = 1500, type = 'item', image = 'mech_headlight.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_bodykit = { name = 'mech_bodykit', label = 'Body kit part', weight = 8000, type = 'item', image = 'mech_bodykit.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_oil = { name = 'mech_oil', label = 'Engine oil', weight = 1000, type = 'item', image = 'mech_oil.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_filter = { name = 'mech_filter', label = 'Filter', weight = 300, type = 'item', image = 'mech_filter.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_sparkplug = { name = 'mech_sparkplug', label = 'Spark plugs', weight = 200, type = 'item', image = 'mech_sparkplug.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_clutch = { name = 'mech_clutch', label = 'Clutch', weight = 6000, type = 'item', image = 'mech_clutch.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_battery = { name = 'mech_battery', label = 'Battery', weight = 12000, type = 'item', image = 'mech_battery.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_radiator = { name = 'mech_radiator', label = 'Radiator', weight = 7000, type = 'item', image = 'mech_radiator.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_alternator = { name = 'mech_alternator', label = 'Alternator', weight = 5000, type = 'item', image = 'mech_alternator.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_enginepart = { name = 'mech_enginepart', label = 'Engine part', weight = 15000, type = 'item', image = 'mech_enginepart.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_gearbox = { name = 'mech_gearbox', label = 'Transmission part', weight = 15000, type = 'item', image = 'mech_gearbox.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_suspension = { name = 'mech_suspension', label = 'Suspension part', weight = 6000, type = 'item', image = 'mech_suspension.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_paint = { name = 'mech_paint', label = 'Paint', weight = 2000, type = 'item', image = 'mech_paint.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_primer = { name = 'mech_primer', label = 'Primer', weight = 2000, type = 'item', image = 'mech_primer.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    mech_clearcoat = { name = 'mech_clearcoat', label = 'Clear coat', weight = 2000, type = 'item', image = 'mech_clearcoat.png', unique = false, useable = false, shouldClose = true, description = 'Workshop part.' },
    nos_bottle = { name = 'nos_bottle', label = 'NOS bottle', weight = 5000, type = 'item', image = 'nos_bottle.png', unique = false, useable = true, shouldClose = true, description = 'Refills the nitrous of a vehicle.' },
    car_wax = { name = 'car_wax', label = 'Car wax', weight = 500, type = 'item', image = 'car_wax.png', unique = true, useable = false, shouldClose = true, description = 'Protects the paint for a few days.' },
    paint_sealant = { name = 'paint_sealant', label = 'Paint sealant', weight = 800, type = 'item', image = 'paint_sealant.png', unique = true, useable = false, shouldClose = true, description = 'Seals the paint for two weeks.' },
    tuning_module = { name = 'tuning_module', label = 'Tuning module', weight = 500, type = 'item', image = 'tuning_module.png', unique = true, useable = false, shouldClose = true, description = 'Installed from the driver seat (pops & bangs, ESP).' },
}
