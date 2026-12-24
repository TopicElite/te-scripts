-- te_wildlife: items for hunting: what gutting gives and the game dealer and the fence buy, and the hunting license.
-- ox_inventory (also Qbox and ESX with ox_inventory): paste the entries (without return and the outer braces)
-- into ox_inventory/data/items.lua. Skip an entry your server already has.
-- Item images are not included; put a <name>.png for each item where your inventory looks for images.

return {
    ['deer_meat'] = {
        label = 'Deer meat',
        weight = 1000,
        description = 'Fresh venison.',
    },
    ['deer_hide'] = {
        label = 'Deer hide',
        weight = 2000,
        description = 'A tanned-to-be deer hide.',
    },
    ['deer_antler'] = {
        label = 'Deer antler',
        weight = 1500,
        description = 'A rare antler.',
    },
    ['boar_meat'] = {
        label = 'Boar meat',
        weight = 1000,
        description = 'Fresh boar meat.',
    },
    ['boar_hide'] = {
        label = 'Boar hide',
        weight = 2000,
        description = 'A rough boar hide.',
    },
    ['boar_tusk'] = {
        label = 'Boar tusk',
        weight = 500,
        description = 'A rare tusk.',
    },
    ['coyote_meat'] = {
        label = 'Coyote meat',
        weight = 800,
        description = 'Tough coyote meat.',
    },
    ['coyote_hide'] = {
        label = 'Coyote hide',
        weight = 1500,
        description = 'A coyote pelt.',
    },
    ['mtlion_meat'] = {
        label = 'Mountain lion meat',
        weight = 1200,
        description = 'Meat of a mountain lion.',
    },
    ['mtlion_hide'] = {
        label = 'Mountain lion hide',
        weight = 3000,
        description = 'A valuable mountain lion pelt.',
    },
    ['fox_hide'] = {
        label = 'Fox hide',
        weight = 1000,
        description = 'A fox pelt.',
    },
    ['hunting_license'] = {
        label = 'Hunting license',
        weight = 10,
        stack = false,
        description = 'Allows its holder to hunt.',
    },
}
