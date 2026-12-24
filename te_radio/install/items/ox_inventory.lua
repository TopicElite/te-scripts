-- te_radio: items for the radio.
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    -- opens the radio directly; without the client line ox_inventory asks the framework, where te_radio registers it
    ['radio'] = {
        label = 'Radio',
        weight = 500,
        description = 'A handheld radio.',
        client = { event = 'te_radio:useItem' },
    },
}
