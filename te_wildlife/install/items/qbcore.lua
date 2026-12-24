-- te_wildlife: items for hunting: what gutting gives and the game dealer and the fence buy, and the hunting license.
-- QBCore: paste the entries into the table of qb-core/shared/items.lua. Qbox uses ox_inventory.lua.
-- Paste the entries without return and the outer braces. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    deer_meat = { name = 'deer_meat', label = 'Deer meat', weight = 1000, type = 'item', image = 'deer_meat.png', unique = false, useable = false, shouldClose = true, description = 'Fresh venison.' },
    deer_hide = { name = 'deer_hide', label = 'Deer hide', weight = 2000, type = 'item', image = 'deer_hide.png', unique = false, useable = false, shouldClose = true, description = 'A tanned-to-be deer hide.' },
    deer_antler = { name = 'deer_antler', label = 'Deer antler', weight = 1500, type = 'item', image = 'deer_antler.png', unique = false, useable = false, shouldClose = true, description = 'A rare antler.' },
    boar_meat = { name = 'boar_meat', label = 'Boar meat', weight = 1000, type = 'item', image = 'boar_meat.png', unique = false, useable = false, shouldClose = true, description = 'Fresh boar meat.' },
    boar_hide = { name = 'boar_hide', label = 'Boar hide', weight = 2000, type = 'item', image = 'boar_hide.png', unique = false, useable = false, shouldClose = true, description = 'A rough boar hide.' },
    boar_tusk = { name = 'boar_tusk', label = 'Boar tusk', weight = 500, type = 'item', image = 'boar_tusk.png', unique = false, useable = false, shouldClose = true, description = 'A rare tusk.' },
    coyote_meat = { name = 'coyote_meat', label = 'Coyote meat', weight = 800, type = 'item', image = 'coyote_meat.png', unique = false, useable = false, shouldClose = true, description = 'Tough coyote meat.' },
    coyote_hide = { name = 'coyote_hide', label = 'Coyote hide', weight = 1500, type = 'item', image = 'coyote_hide.png', unique = false, useable = false, shouldClose = true, description = 'A coyote pelt.' },
    mtlion_meat = { name = 'mtlion_meat', label = 'Mountain lion meat', weight = 1200, type = 'item', image = 'mtlion_meat.png', unique = false, useable = false, shouldClose = true, description = 'Meat of a mountain lion.' },
    mtlion_hide = { name = 'mtlion_hide', label = 'Mountain lion hide', weight = 3000, type = 'item', image = 'mtlion_hide.png', unique = false, useable = false, shouldClose = true, description = 'A valuable mountain lion pelt.' },
    fox_hide = { name = 'fox_hide', label = 'Fox hide', weight = 1000, type = 'item', image = 'fox_hide.png', unique = false, useable = false, shouldClose = true, description = 'A fox pelt.' },
    hunting_license = { name = 'hunting_license', label = 'Hunting license', weight = 10, type = 'item', image = 'hunting_license.png', unique = true, useable = false, shouldClose = true, description = 'Allows its holder to hunt.' },
}
