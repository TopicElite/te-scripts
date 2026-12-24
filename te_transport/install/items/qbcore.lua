-- te_transport: items for the robbery of a transport and its loot.
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    thermite = { name = 'thermite', label = 'Thermite', weight = 1000, type = 'item', image = 'thermite.png', unique = false, useable = false, shouldClose = true, description = 'Burns through the rear door of a transport.' },
    c4_bomb = { name = 'c4_bomb', label = 'C4', weight = 1500, type = 'item', image = 'c4_bomb.png', unique = false, useable = false, shouldClose = true, description = 'Blows the rear door of a transport.' },
    -- only used where the framework has no black money (QBCore/Qbox); QBCore ships it already
    markedbills = { name = 'markedbills', label = 'Marked bills', weight = 1000, type = 'item', image = 'markedbills.png', unique = true, useable = false, shouldClose = true, description = 'Loot of a transport.' },
}
