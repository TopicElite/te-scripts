-- te_tablet: the item that opens the tablet.
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- te_tablet registers the item as usable through te_bridge
    tablet = { name = 'tablet', label = 'Tablet', weight = 600, type = 'item', image = 'tablet.png', unique = true, useable = true, shouldClose = true, description = 'A tablet with apps.' },
}
