-- te_phone: items for the phone (the number is in the item metadata).
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- common item, most servers have it already; it must not stack
    phone = { name = 'phone', label = 'Phone', weight = 190, type = 'item', image = 'phone.png', unique = true, useable = false, shouldClose = true, description = 'A smartphone.' },
}
