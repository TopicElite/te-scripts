-- te_transport: items for the robbery of a transport and its loot.
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    ['thermite'] = {
        label = 'Thermite',
        weight = 1000,
        description = 'Burns through the rear door of a transport.',
    },
    ['c4_bomb'] = {
        label = 'C4',
        weight = 1500,
        description = 'Blows the rear door of a transport.',
    },
    -- only used where the framework has no black money (QBCore/Qbox); QBCore ships it already
    ['markedbills'] = {
        label = 'Marked bills',
        weight = 1000,
        description = 'Loot of a transport.',
    },
}
