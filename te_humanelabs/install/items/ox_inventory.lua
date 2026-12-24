-- te_humanelabs: items for ways in, the sample case and the goods of the heist.
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    ['hl_keycard'] = {
        label = 'Lab keycard',
        weight = 10,
        description = 'Opens the roller doors of the lab.',
    },
    ['boltcutter'] = {
        label = 'Bolt cutter',
        weight = 2500,
        description = 'Cuts through grilles.',
    },
    ['drill'] = {
        label = 'Drill',
        weight = 3000,
        description = 'A heavy drill.',
    },
    ['sample_case'] = {
        label = 'Sample case',
        weight = 5000,
        description = 'A sealed case from the cold room.',
    },
    ['chemical_canister'] = {
        label = 'Chemical canister',
        weight = 15000,
        description = 'Carried in both hands.',
    },
    ['research_crates'] = {
        label = 'Research crates',
        weight = 20000,
        description = 'Carried in both hands.',
    },
    ['cryo_container'] = {
        label = 'Cryo container',
        weight = 12000,
        description = 'Carried in both hands.',
    },
    ['prototype_parts'] = {
        label = 'Prototype parts',
        weight = 15000,
        description = 'Carried in both hands.',
    },
    ['data_drive'] = {
        label = 'Data drive',
        weight = 100,
        description = 'Research data.',
    },
    ['research_papers'] = {
        label = 'Research papers',
        weight = 300,
        description = 'Confidential papers.',
    },
}
