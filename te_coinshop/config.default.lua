-- Settings with their defaults. Copy only the lines you change into a config.lua next to this file (it
-- returns a table as well); te_bridge merges it in key by key, a list replaces the default list as a whole.
--
-- The values marked "(panel)" can also be edited in the TE Admin Panel (module "coinshop"); they are stored in
-- te_coinshop_settings and a value there wins over this file. Catalogue and coin packages come from the panel or,
-- without it, from `catalog` and `packages` below.
-- Secrets never go here: te_bridge asks Tebex (target "tebex" of its setting `external`) with the key
-- from the convar sv_tebexSecret (set, never setr).

return {
    -- Language of the texts in the game and in the shop window: "en" or "de".
    locale = "en",

    -- Names of the chat commands: coinshop (opens the shop) and the admin commands coinshop_give, coinshop_remove,
    -- coinshop_set, coinshop_coins, coinshop_code, coinshop_reload, coinshop_release. Every command answers to its
    -- English name and to the name of the language. Here, keyed by the English name, a name of your own replaces
    -- the name of the language: { coinshop = "shop" }, per language { coinshop = { de = "laden" } }; false turns a
    -- command off; _english = false drops the English names.
    commands = {},

    -- Shown in the shop: where players buy coins (your Tebex store). Empty = no hint. (panel)
    storeUrl = "",

    -- Garage a bought vehicle is parked in (name as your garage script stores it). Empty = a public garage of the
    -- garage script (te_garage, qb-garages, qbx_garages, esx_garage: a central one, else the first); a script that cannot
    -- list its garages needs a name here, or the vehicle belongs to no garage. (panel)
    garage = "",

    -- Paint of a bought vehicle and of the test drive, as GTA paint numbers (0 to 160; 111 = metallic white, 0 = black,
    -- 4 = silver). Pictures of the catalogue best show the same paint.
    vehiclePaint = { primary = 111, secondary = 111 },

    -- Shop window header: name, small text below it, logo (file in web/assets/, also named in fxmanifest.lua files, or a full URL; empty = none).
    brand = {
        name = "Coin Shop",
        subtitle = "",
        logo = "",
    },

    -- Items published within this many days carry the "new" badge.
    newDays = 7,

    tebex = {
        -- Seconds between two Tebex lookups of one player.
        cooldown = 5,
        -- Prefix of Tebex transaction ids; a code with it is looked up at Tebex.
        prefix = "tbx-",
    },

    redeem = {
        -- Seconds between two attempts of one player.
        cooldown = 3,
        -- Wrong codes in a row before the player is locked out for lockMinutes.
        maxAttempts = 8,
        lockMinutes = 10,
        -- Prefix of generated voucher codes (/coinshop_code without a code): PREFIX-XXXX-XXXX-XXXX.
        codePrefix = "TE",
    },

    testDrive = {
        -- (panel)
        enabled = true,
        -- Length in seconds, 15 to 600. (panel)
        seconds = 60,
        -- Where the test drive starts: x, y, z, heading.
        coords = { x = -1375.47, y = -2926.76, z = 13.94, w = 241.70 },
        -- Driving farther than this (metres) from the start ends it.
        radius = 800.0,
        -- Routing buckets for test drives, from and to; one free bucket per drive.
        buckets = { 700, 800 },
        -- Plate of the test vehicle.
        plate = "TESTDRV",
    },

    -- Seconds between checks for catalogue changes and for jobs from the panel.
    catalogRefresh = 5,
    actionPoll = 3,

    -- Vehicles of the showroom, by category, for servers without the panel. Written into te_coinshop_categories and
    -- te_coinshop_items at a start only while both tables are empty; once they hold rows (from here, the panel or
    -- SQL) this list is not read again and nothing is overwritten. To take a changed list, empty both tables and
    -- restart. Per vehicle: model (spawn name), label, price (coins); optional discount (percent), stock (-1 =
    -- unlimited), storage (trunk), image (https:// address), testdrive, enabled. Example:
    -- catalog = {
    --     { label = "Sports", items = {
    --         { model = "zentorno", label = "Pegassi Zentorno", price = 2500 },
    --         { model = "t20", label = "Progen T20", price = 3000, stock = 10, discount = 15 },
    --     } },
    -- },
    catalog = {},

    -- Tebex packages and the coins a redeemed purchase of them credits, for servers without the panel. Same rule as
    -- catalog: written into te_coinshop_packages only while it is empty. id = the Tebex package id. Example:
    -- packages = { { id = 6123456, label = "1000 coins", coins = 1000 } },
    packages = {},

    -- ACE that may use the admin commands and open a closed shop.
    adminAce = "te_coinshop.admin",

    -- Register the shop as an app in te_tablet, when it runs.
    tabletApp = true,
}
