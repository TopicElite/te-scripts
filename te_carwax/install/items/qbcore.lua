-- te_carwax: items for wax and sealant (the tier is in the item metadata).
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    car_wax = { name = 'car_wax', label = 'Car wax', weight = 500, type = 'item', image = 'car_wax.png', unique = true, useable = false, shouldClose = true, description = 'Protects the paint for a few days.' },
    paint_sealant = { name = 'paint_sealant', label = 'Paint sealant', weight = 800, type = 'item', image = 'paint_sealant.png', unique = true, useable = false, shouldClose = true, description = 'Seals the paint for two weeks.' },
}
