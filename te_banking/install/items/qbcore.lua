-- te_banking: the bank card, needed only with atm.cardRequired = true (name in atm.cardItem).
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    bank_card = { name = 'bank_card', label = 'Bank card', weight = 10, type = 'item', image = 'bank_card.png', unique = true, useable = false, shouldClose = true, description = 'Opens the ATMs.' },
}
