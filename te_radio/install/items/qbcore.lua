-- te_radio: items for the radio.
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- te_radio makes the item usable itself (te_bridge registerUsableItem)
    radio = { name = 'radio', label = 'Radio', weight = 500, type = 'item', image = 'radio.png', unique = false, useable = true, shouldClose = true, description = 'A handheld radio.' },
}
