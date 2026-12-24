-- te_carwax: items for wax and sealant (the tier is in the item metadata).
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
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
}
