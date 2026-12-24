-- te_garage: items for breaking into and hotwiring vehicles.
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- common item, most servers have it already
    ['lockpick'] = {
        label = 'Lockpick',
        weight = 150,
        description = 'Opens a lock, with some skill.',
    },
}
