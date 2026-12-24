-- te_tablet: the item that opens the tablet.
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- te_tablet registers the item as usable through te_bridge
    ['tablet'] = {
        label = 'Tablet',
        weight = 600,
        stack = false,
        description = 'A tablet with apps.',
    },
}
