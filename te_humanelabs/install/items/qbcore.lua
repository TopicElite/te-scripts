-- te_humanelabs: items for ways in, the sample case and the goods of the heist.
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    hl_keycard = { name = 'hl_keycard', label = 'Lab keycard', weight = 10, type = 'item', image = 'hl_keycard.png', unique = true, useable = false, shouldClose = true, description = 'Opens the roller doors of the lab.' },
    boltcutter = { name = 'boltcutter', label = 'Bolt cutter', weight = 2500, type = 'item', image = 'boltcutter.png', unique = false, useable = false, shouldClose = true, description = 'Cuts through grilles.' },
    drill = { name = 'drill', label = 'Drill', weight = 3000, type = 'item', image = 'drill.png', unique = false, useable = false, shouldClose = true, description = 'A heavy drill.' },
    sample_case = { name = 'sample_case', label = 'Sample case', weight = 5000, type = 'item', image = 'sample_case.png', unique = false, useable = false, shouldClose = true, description = 'A sealed case from the cold room.' },
    chemical_canister = { name = 'chemical_canister', label = 'Chemical canister', weight = 15000, type = 'item', image = 'chemical_canister.png', unique = false, useable = false, shouldClose = true, description = 'Carried in both hands.' },
    research_crates = { name = 'research_crates', label = 'Research crates', weight = 20000, type = 'item', image = 'research_crates.png', unique = false, useable = false, shouldClose = true, description = 'Carried in both hands.' },
    cryo_container = { name = 'cryo_container', label = 'Cryo container', weight = 12000, type = 'item', image = 'cryo_container.png', unique = false, useable = false, shouldClose = true, description = 'Carried in both hands.' },
    prototype_parts = { name = 'prototype_parts', label = 'Prototype parts', weight = 15000, type = 'item', image = 'prototype_parts.png', unique = false, useable = false, shouldClose = true, description = 'Carried in both hands.' },
    data_drive = { name = 'data_drive', label = 'Data drive', weight = 100, type = 'item', image = 'data_drive.png', unique = false, useable = false, shouldClose = true, description = 'Research data.' },
    research_papers = { name = 'research_papers', label = 'Research papers', weight = 300, type = 'item', image = 'research_papers.png', unique = false, useable = false, shouldClose = true, description = 'Confidential papers.' },
}
