-- te_banking: the bank card, needed only with atm.cardRequired = true (name in atm.cardItem).
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    ['bank_card'] = {
        label = 'Bank card',
        weight = 10,
        stack = false,
        description = 'Opens the ATMs.',
    },
}
