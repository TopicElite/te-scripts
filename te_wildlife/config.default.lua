-- Settings of te_wildlife with their defaults. Copy only the lines you change into a config.lua next to this
-- file (it returns a table as well); te_bridge merges it in key by key, a list replaces the default list as a
-- whole. A key that is not in this file is ignored with a warning. Plain data only: coordinates are
-- { x, y, z, w } tables, the resource turns them into vectors.

return {
    -- General settings first, then the species (Animals), the hunting areas (Zones, NoGoZones), everything
    -- around the ranger jobs (Ranger, Alerts, Licenses) and the game dealer (Shop, Fence). The values are an
    -- example: adjust them to your server.


    -- More console output (spawns, deaths, assignment).
    Debug = false,

    -- Language of the texts in the game: 'en' or 'de' (locales/).
    Locale = 'en',

    -- Names of the chat commands (staff: wildlife, wildlifezones, wildlifepoint, huntinglicense, wildlife_logtest), restricted by ACE: add_ace group.admin command.<English name> allow,
    -- which covers every spelling. Every command answers to its English name and to the name of the language
    -- (command.<name> in locales/). Here, keyed by the English name, a name of your own replaces the name of the
    -- language: { wildlife = 'status' }, per language { wildlife = { de = 'wild' } }; false turns a command off;
    -- _english = false drops the English names.
    Commands = {},

    Hunting = {
        -- The hunting weapon. Game killed with anything else is ruined and cannot be gutted.
        weapon = 'WEAPON_MUSKET',

        -- false: hits of the hunting weapon on players are dropped. The musket is then a pure hunting tool
        -- and no good for shootouts.
        weaponHarmsPlayers = false,

        -- Gutting only works with one of these items in the inventory.
        knives = { 'WEAPON_KNIFE' },

        -- Older switch for LicenseRule.needs.hunting: false = hunting needs no license.
        requireLicense = true,

        -- How close you have to stand to gut an animal.
        gutDistance = 2.5,
    },

    Carcass = {
        -- Seconds a killed animal stays while nobody guts or removes it. At least 300.
        lifetime = 600,

        -- Seconds an animal stays reserved for the player gutting it. If they cancel or lose the
        -- connection, it is free again afterwards.
        gutLock = 45,
    },

    Spawning = {
        -- Seconds between two runs. One run checks every area.
        tick = 4,

        -- How close a player has to be to the edge of an area for animals to live there.
        activationRange = 250.0,

        -- Seconds without a player nearby, then the living animals of an area disappear. Killed animals stay
        -- until Config.Carcass.lifetime.
        despawnAfter = 120,

        -- No animal appears closer to a player than this, so nothing pops up in front of anyone.
        minPlayerDistance = 70.0,

        -- A player nearby searches the spot for a new animal, only within this radius around them. Further
        -- away the ground is not loaded on their side.
        searchRadius = 200.0,

        -- At most this many new animals per area and run.
        batch = 3,

        -- Seconds an animal may roam outside its area (or in a closed area). Then it is removed as soon as no
        -- player looks.
        straySeconds = 40,
    },

    -- Species.
    --
    --   label      name in the game
    --   models     one or more ped models; a spawn picks one of them
    --   enabled    false: the species spawns nowhere (e.g. while the model is missing)
    --   protected  default of the species protection. Rangers change it in the game at the ranger station,
    --              their setting stays over restarts.
    --   behavior   'shy'        flees from players and shots
    --              'defensive'  flees, but fights back when hurt or approached too closely
    --              'aggressive' attacks players who come too close
    --   notice     from this distance (m) the animal notices a player on foot. Crouched halves it, in a
    --              vehicle only who is very close counts.
    --   attack     (defensive, aggressive) from this distance (m) the animal attacks
    --   chase      (aggressive) how far (m) it chases a player away from its area
    --   gutTime    milliseconds for gutting
    --   loot       what gutting gives. min/max = amount, chance = percent (without chance the item always
    --              drops).
    --
    -- The items must exist in your inventory (see README.md).

    Animals = {
        deer = {
            label     = 'Deer',
            models    = { 'a_c_deer' },
            enabled   = true,
            protected = false,
            behavior  = 'shy',
            notice    = 40.0,
            gutTime   = 9000,
            loot = {
                { item = 'deer_meat', min = 2, max = 4 },
                { item = 'deer_hide', min = 1, max = 1, chance = 30 },
                { item = 'deer_antler', min = 1, max = 1, chance = 8 },
            },
        },

        boar = {
            label     = 'Boar',
            models    = { 'a_c_boar' },
            enabled   = true,
            protected = false,
            behavior  = 'defensive',
            notice    = 25.0,
            attack    = 4.0,
            gutTime   = 9000,
            loot = {
                { item = 'boar_meat', min = 2, max = 4 },
                { item = 'boar_hide', min = 1, max = 1, chance = 30 },
                { item = 'boar_tusk', min = 1, max = 1, chance = 8 },
            },
        },

        coyote = {
            label     = 'Coyote',
            models    = { 'a_c_coyote' },
            enabled   = true,
            protected = false,
            behavior  = 'defensive',
            notice    = 30.0,
            attack    = 3.0,
            gutTime   = 7000,
            loot = {
                { item = 'coyote_meat', min = 1, max = 3 },
                { item = 'coyote_hide', min = 1, max = 1, chance = 30 },
            },
        },

        mountain_lion = {
            label     = 'Mountain lion',
            models    = { 'a_c_mtlion' },
            enabled   = true,
            protected = true,
            behavior  = 'aggressive',
            notice    = 45.0,
            attack    = 25.0,
            chase     = 80.0,
            gutTime   = 11000,
            loot = {
                { item = 'mtlion_meat', min = 1, max = 3 },
                { item = 'mtlion_hide', min = 1, max = 1, chance = 40 },
            },
        },

        -- GTA has no fox model. The species stays off until an add-on ped is streamed on the server; then
        -- enter its model name here and set enabled = true.
        fox = {
            label     = 'Fox',
            models    = { 'a_c_fox' },
            enabled   = false,
            protected = true,
            behavior  = 'shy',
            notice    = 45.0,
            gutTime   = 7000,
            loot = {
                { item = 'fox_hide', min = 1, max = 1 },
            },
        },
    },

    -- Hunting areas and closed areas.
    --
    -- An area is a polygon of map points (x, y), clockwise or counter-clockwise. Animals only appear inside,
    -- on walkable ground, never in water, buildings or on the road. To adjust an area: in the game the zones
    -- command (staff) shows every border, the point command prints the own position into the F8 console.
    --
    --   animals   species -> number alive at the same time
    --   respawn   seconds until a killed or vanished animal is replaced
    --   blip      true: the area shows on the map as a hunting area
    --
    -- The areas below are examples in Blaine County; adjust them to your map.

    Zones = {
        {
            id      = 'senora_park',
            label   = 'Senora National Park',
            animals = { deer = 4, coyote = 3 },
            respawn = 240,
            blip    = true,
            points  = {
                { x = 2451.1, y = 3818.2 }, { x = 2591.7, y = 3641.0 }, { x = 2570.8, y = 3451.9 },
                { x = 2340.3, y = 3354.1 }, { x = 2219.3, y = 3317.4 }, { x = 1954.4, y = 3362.7 },
                { x = 1873.3, y = 3372.4 }, { x = 1793.3, y = 3439.3 },
            },
        },

        {
            id      = 'paleto_forest',
            label   = 'Paleto Forest',
            -- fox: only spawns with a fox model (see animals.lua).
            animals = { boar = 5, mountain_lion = 3, deer = 4, fox = 3 },
            respawn = 240,
            blip    = true,
            points  = {
                { x = -1282.0, y = 4999.8 }, { x = -484.9, y = 5556.8 }, { x = -439.3, y = 5534.6 },
                { x = -450.8, y = 5388.3 }, { x = -508.4, y = 5200.4 }, { x = -634.0, y = 4932.4 },
            },
        },

        -- The border crosses itself; no animal appears in the overlaps.
        {
            id      = 'braddock',
            label   = 'Braddock Pass',
            animals = { boar = 2, coyote = 4 },
            respawn = 300,
            blip    = true,
            points  = {
                { x = 1682.5, y = 6479.4 }, { x = 1626.6, y = 6573.3 }, { x = 1629.3, y = 6632.9 },
                { x = 1726.5, y = 6646.0 }, { x = 1811.1, y = 6635.5 }, { x = 1956.0, y = 6637.8 },
                { x = 2087.0, y = 6653.5 }, { x = 2020.7, y = 6513.3 }, { x = 1959.8, y = 6464.3 },
                { x = 1891.9, y = 6457.4 }, { x = 1966.3, y = 6703.3 }, { x = 2169.5, y = 6550.6 },
                { x = 2108.5, y = 6467.4 },
            },
        },

        -- Near Raton Canyon.
        {
            id      = 'cassidy_creek',
            label   = 'Cassidy Creek',
            animals = { mountain_lion = 3, deer = 4 },
            respawn = 300,
            blip    = true,
            points  = {
                { x = -1526.4, y = 4848.6 }, { x = -1679.3, y = 4744.5 }, { x = -1880.4, y = 4559.4 },
                { x = -1980.2, y = 4434.0 }, { x = -1924.4, y = 4369.7 }, { x = -1823.1, y = 4351.2 },
                { x = -1710.0, y = 4314.6 }, { x = -1460.1, y = 4419.4 }, { x = -1414.3, y = 4525.1 },
            },
        },
    },

    -- No animal ever appears in a closed area. One that walks in is sent back and removed if need be.
    NoGoZones = {
        {
            id     = 'sandy_shores',
            label  = 'Sandy Shores',
            points = {
                { x = 1350.0, y = 3560.0 }, { x = 1450.0, y = 3800.0 }, { x = 1700.0, y = 3900.0 },
                { x = 2000.0, y = 3900.0 }, { x = 2110.0, y = 3780.0 }, { x = 2080.0, y = 3600.0 },
                { x = 1900.0, y = 3520.0 }, { x = 1500.0, y = 3500.0 },
            },
        },
        {
            id     = 'paleto_bay',
            label  = 'Paleto Bay',
            points = {
                { x = -560.0, y = 6250.0 }, { x = -520.0, y = 5950.0 }, { x = -300.0, y = 5880.0 },
                { x = 250.0, y = 6380.0 }, { x = 250.0, y = 6700.0 }, { x = -100.0, y = 6700.0 },
            },
        },
        {
            id     = 'grapeseed',
            label  = 'Grapeseed',
            points = {
                { x = 1580.0, y = 4640.0 }, { x = 2250.0, y = 4640.0 }, { x = 2250.0, y = 5230.0 },
                { x = 1580.0, y = 5230.0 },
            },
        },
    },

    -- Look of the hunting areas on the map.
    ZoneBlip = {
        sprite = 141,
        colour = 2,
        scale  = 0.8,
        alpha  = 0,      -- opacity of the area, 0 = only the symbol

        -- Category in the map legend: all hunting areas under one entry. Numbers 12 to 133, pick one no
        -- other script of your server uses. nil = every area stands on its own in the legend.
        category      = 106,
        categoryLabel = 'Hunting areas',
    },

    -- Who has the tasks of the rangers: inspect and remove carcasses, check licenses, the ranger station,
    -- alerts, species protection. The licenses themselves come from a license script (te_bridge area
    -- licenses).

    Ranger = {
        -- job -> rights. grades: from which grade on (0 = lowest), false = never.
        --   sell        sell game to the dealer, only with Config.Shop.access = 'ranger'
        --   protection  change species protection
        -- dispatch: alerts also go to a dispatch script (te_bridge area dispatch) for agencyId; without one,
        --           to the players of these jobs as a message.
        -- blips:    alerts as a blip in the game (te_wildlife itself).
        jobs = {
            ranger = {
                agencyId = 'rangers',
                dispatch = false,
                blips    = true,
                grades   = { sell = 1, protection = 3 },
            },
            sheriff = {
                agencyId = 'sheriff',
                dispatch = true,
                blips    = true,
                grades   = { sell = false, protection = 4 },
            },
        },

        -- true: only officers on duty get alerts (te_bridge area duty: a duty script or the framework flag).
        requireDuty = true,

        -- true: officers on duty raise no poaching alert when they kill an animal.
        exemptOnDuty = true,

        -- The ranger station: license register, species protection, alerts.
        station = {
            coords = { x = -450.01, y = 6013.02, z = 31.55 },
            radius = 1.2,
        },
    },

    Alerts = {
        -- Poaching: a protected species killed or hunting without a license. The place is only reported
        -- roughly, the officers have to search.
        poaching = {
            enabled  = true,
            blipTime = 300,
            radius   = 120.0,
            offset   = { 40.0, 100.0 },
            colour   = 1,
            throttle = 30,
            priority = 2,
        },

        -- Roadkill: an animal was run over. Exact place.
        roadkill = {
            enabled  = true,
            blipTime = 240,
            colour   = 5,
            throttle = 60,
            priority = 4,
        },

        history = 40,
    },

    -- License types te_wildlife shows and checks. A license script keeps them (duration, issuing, revoking);
    -- te_wildlife asks it through te_bridge (area licenses, e.g. hasLicense(source, 'fishing')).

    Licenses = {
        hunting = { label = 'Hunting license' },
        fishing = { label = 'Fishing license' },
    },

    -- Who needs a hunting license, and what counts as one. The dealer and the poaching alert use the same rule.
    LicenseRule = {
        -- false: nobody needs a license for anything.
        required = true,

        -- What needs one: 'always', 'never' or 'script' (only on a server with a license script, te_bridge area
        -- licenses; without one it is free for everybody).
        needs = {
            buy     = 'script', -- equipment that is no weapon (ammunition …)
            sell    = 'script', -- selling game to the dealer
            weapons = 'always', -- equipment whose item name starts with WEAPON_
            hunting = 'always', -- killing an animal; without a license it is poaching
        },

        -- What counts as a license:
        --   'license'  the license of a license script (te_bridge area licenses)
        --   'item'     the license item in the inventory
        --   'any'      one of the two
        source = 'any',

        -- Name of the license in the license script, and of the item (install/items/).
        name = 'hunting',
        item = 'hunting_license',

        -- true: a license item issued to somebody else counts as well. An item without a name on it (given out by
        -- another script, or an inventory without metadata) always counts.
        borrowed = false,
    },

    -- The game dealer at the ranger station: hunting equipment, buying game and the own licenses.

    Shop = {
        -- Who may trade with him:
        --   'license'  everybody, within LicenseRule
        --   'ranger'   only jobs of Config.Ranger.jobs; buying from grade grades.sell on. The job replaces
        --              LicenseRule, only equipment with a license of its own still asks for it
        access = 'license',

        -- Older setting, wins over LicenseRule.needs at the dealer on a server without a license script:
        --   ''           not set, LicenseRule decides
        --   'everybody'  the dealer serves everybody, weapons included
        --   'nobody'     everything at the dealer needs a license
        withoutLicenseScript = '',

        ped = {
            model    = 's_m_y_ranger_01',
            coords   = { x = -443.8558, y = 6017.2964, z = 31.7122, w = 314.8457 },
            scenario = 'WORLD_HUMAN_CLIPBOARD',
        },

        blip = {
            enabled = true,
            sprite  = 141,
            colour  = 25,
            scale   = 0.75,
            label   = 'Game dealer',
        },

        -- Equipment. license overrides LicenseRule.needs for this item: false = never needs one, 'hunting' or
        -- 'fishing' (Licenses above) = always needs this one.
        -- max = at most this many at once. serial = prefix of the serial number (prefix + eight digits, put
        -- into the item metadata with the buyer's name); every such weapon goes into the weapon register of
        -- a police MDT, if there is one (te_bridge area dispatch, registerWeapon).
        -- instead = other names for the same thing: the first one your inventory knows is sold (QBCore has no
        -- ammo-musket, its musket takes shotgun_ammo). An item the inventory does not know at all is not offered.
        equipment = {
            { item = 'WEAPON_MUSKET', price = 4500, max = 1, serial = 'HNT' },
            { item = 'ammo-musket',   price = 50,   max = 50, instead = { 'shotgun_ammo' } },
            { item = 'WEAPON_KNIFE',  price = 500,  max = 1 },
        },

        -- Accounts to pay the equipment with: 'cash', 'bank' (te_bridge accounts).
        payment = { 'cash', 'bank' },

        -- Buying: item -> price per piece. account = account the money goes to.
        -- Goods of a species the rangers put under protection are refused while the protection lasts
        -- (ranger station, species protection).
        buys = {
            deer_meat   = { price = 750,  account = 'cash' },
            deer_hide   = { price = 900,  account = 'cash' },
            deer_antler = { price = 1200, account = 'cash' },
            boar_meat   = { price = 900,  account = 'cash' },
            boar_hide   = { price = 1100, account = 'cash' },
            boar_tusk   = { price = 1000, account = 'cash' },
            coyote_meat = { price = 850,  account = 'cash' },
            coyote_hide = { price = 1000, account = 'cash' },
            mtlion_meat = { price = 1000, account = 'cash' },
            mtlion_hide = { price = 1500, account = 'cash' },
            fox_hide    = { price = 1200, account = 'cash' },
        },
    },

    -- The fence in the woods near Paleto. He buys everything from everybody but rangers and pays in dirty
    -- money. No blip: who knows him finds him.
    Fence = {
        ped = {
            model    = 'a_m_m_hillbilly_01',
            coords   = { x = -680.5125, y = 5801.9556, z = 17.3309, w = 62.4126 },
            scenario = 'WORLD_HUMAN_SMOKING',
        },

        -- Account the money goes to ('black' = dirty money, te_bridge accounts). QBCore and Qbox have no 'black': set
        -- 'cash' or 'bank' there, until then he takes nothing.
        account = 'black',

        -- Markup for goods of a species the rangers just put under protection (poaching). 1.5 = half more
        -- than the base price.
        poachingMarkup = 1.7,

        -- item -> base price.
        buys = {
            deer_meat   = 750,
            deer_hide   = 900,
            deer_antler = 1200,
            boar_meat   = 900,
            boar_hide   = 1100,
            boar_tusk   = 1000,
            coyote_meat = 850,
            coyote_hide = 1000,
            mtlion_meat = 1000,
            mtlion_hide = 1500,
            fox_hide    = 1200,
        },
    },
}
