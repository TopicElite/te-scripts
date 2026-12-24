-- te_phone: items for the phone (the number is in the item metadata).
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- common item, most servers have it already; it must not stack
    ['phone'] = {
        label = 'Phone',
        weight = 190,
        stack = false,
        description = 'A smartphone.',
    },
}
