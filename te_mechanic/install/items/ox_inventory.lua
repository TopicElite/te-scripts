-- te_mechanic: items for the parts in the workshop storage (Parts in the settings).
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    ['mech_tire'] = {
        label = 'Tyre',
        weight = 8000,
        description = 'Workshop part.',
    },
    ['mech_rim'] = {
        label = 'Rim',
        weight = 10000,
        description = 'Workshop part.',
    },
    ['mech_brakepad'] = {
        label = 'Brake pads',
        weight = 1500,
        description = 'Workshop part.',
    },
    ['mech_bumper'] = {
        label = 'Bumper',
        weight = 6000,
        description = 'Workshop part.',
    },
    ['mech_door'] = {
        label = 'Door',
        weight = 15000,
        description = 'Workshop part.',
    },
    ['mech_window'] = {
        label = 'Window',
        weight = 5000,
        description = 'Workshop part.',
    },
    ['mech_hood'] = {
        label = 'Bonnet',
        weight = 12000,
        description = 'Workshop part.',
    },
    ['mech_headlight'] = {
        label = 'Headlight',
        weight = 1500,
        description = 'Workshop part.',
    },
    ['mech_bodykit'] = {
        label = 'Body kit part',
        weight = 8000,
        description = 'Workshop part.',
    },
    ['mech_oil'] = {
        label = 'Engine oil',
        weight = 1000,
        description = 'Workshop part.',
    },
    ['mech_filter'] = {
        label = 'Filter',
        weight = 300,
        description = 'Workshop part.',
    },
    ['mech_sparkplug'] = {
        label = 'Spark plugs',
        weight = 200,
        description = 'Workshop part.',
    },
    ['mech_clutch'] = {
        label = 'Clutch',
        weight = 6000,
        description = 'Workshop part.',
    },
    ['mech_battery'] = {
        label = 'Battery',
        weight = 12000,
        description = 'Workshop part.',
    },
    ['mech_radiator'] = {
        label = 'Radiator',
        weight = 7000,
        description = 'Workshop part.',
    },
    ['mech_alternator'] = {
        label = 'Alternator',
        weight = 5000,
        description = 'Workshop part.',
    },
    ['mech_enginepart'] = {
        label = 'Engine part',
        weight = 15000,
        description = 'Workshop part.',
    },
    ['mech_gearbox'] = {
        label = 'Transmission part',
        weight = 15000,
        description = 'Workshop part.',
    },
    ['mech_suspension'] = {
        label = 'Suspension part',
        weight = 6000,
        description = 'Workshop part.',
    },
    ['mech_paint'] = {
        label = 'Paint',
        weight = 2000,
        description = 'Workshop part.',
    },
    ['mech_primer'] = {
        label = 'Primer',
        weight = 2000,
        description = 'Workshop part.',
    },
    ['mech_clearcoat'] = {
        label = 'Clear coat',
        weight = 2000,
        description = 'Workshop part.',
    },
    ['nos_bottle'] = {
        label = 'NOS bottle',
        weight = 5000,
        description = 'Refills the nitrous of a vehicle.',
    },
    ['car_wax'] = {
        label = 'Car wax',
        weight = 500,
        description = 'Protects the paint for a few days.',
    },
    ['paint_sealant'] = {
        label = 'Paint sealant',
        weight = 800,
        description = 'Seals the paint for two weeks.',
    },
    ['tuning_module'] = {
        label = 'Tuning module',
        weight = 500,
        stack = false,
        description = 'Installed from the driver seat (pops & bangs, ESP).',
    },
}
