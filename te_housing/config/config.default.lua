-- Defaults of te_housing. Do not change this file, every update replaces it: put only the keys you change into
-- config/config.lua next to it, same layout (return { ... }), merged by te_bridge (export loadConfig). Tables are
-- merged key by key, a list replaces the default list as a whole (Interiors, Shells.list, Catalog ...: copy the
-- whole list when you change one entry). Plain data only: no functions and no vector3/vector4 - points are
-- { x = , y = , z = } and the exit of an interior { x = , y = , z = , w = heading }.
return {
    -- Changes count after a restart of the resource. This is an example with neutral values: change it for your
    -- server (job of the real estate office, its location, authority jobs, prices).
    --
    -- The interior points are in Interiors below. They are only the template when a house is created - from then on
    -- every house lives with its own copy in the database, a change there only counts for new objects.
    --
    -- Alarm stages, stash types, key rights and bell colours are lists: append a line when you need one more.

    Debug = false,

    -- Language of the texts in the game and in the house window: "en" or "de".
    Locale = 'en',

    -- Account rent, deposit and upgrades are charged from (te_bridge: cash, bank or black).
    Account = 'bank',

    MaxHouses = 2,

    -- Keys an owner may give. Their own does not count.
    MaxKeys = 3,

    -- Jobs for which Config.MaxKeys does not count - safe houses of authorities need more keys than a home. The job of
    -- the one who gives the key is checked: the job of an offline owner cannot be read.
    KeyExemptJobs = {},

    -- Whoever dies in a house is put in front of the door. Otherwise the ped lies in the routing bucket of the house and
    -- the paramedics cannot reach it.
    DeathTeleport = true,

    -- Percent of the price an owner gets back when selling.
    SellFee = 50,

    -- Commission of the real estate office on a purchase, percent of the price.
    ProvisionFee = 30,

    -- Seconds between two upgrades. Alarm and stash share the lock. It only catches the double click: every upgrade
    -- costs money, two requests in the same moment must not both go through.
    UpgradeCooldown = 2,

    -- Names of the chat commands. Every command answers to its English name and to the name of the language
    -- (command.<name> in locales/). Here, keyed by the English name, a name of your own replaces the name of the
    -- language: { furnish = 'decorate' }, per language { furnish = { de = 'moebel', en = 'decorate' } }; false turns
    -- a command off; _english = false drops the English names. Permissions stay on the English name.
    -- The commands: createhouse, deletehouse, evicthouse, housebuild, housetools, houseplot, showhouseplots, furnish,
    -- leavehouse, gethousepoint, showhousepoints, shellpoints, fixhousepoints, givehouseprop, houserobreset.
    -- (The older keys create, delete, build and tools are still read.)
    Commands = {},

    Rent = {
        interval         = 24 * 60 * 60,     -- seconds between two charges
        grace            = 3 * 24 * 60 * 60, -- seconds of overdue rent until the contract ends
        cronInterval     = 5 * 60,           -- seconds between two runs of the rent check
        maxDuration      = 365,              -- days an agent may enter at most
        defaultDuration  = 30,               -- days for old contracts without a term
        refundKaution    = true,             -- deposit back at the regular end of a contract
        chargeOnlineOnly = true,             -- offline tenants are not charged (and not evicted) until they are online
    },

    Viewing = {
        maxMinutes     = 15,
        defaultMinutes = 5,
    },

    -- Image a mailbox post without its own link gets.
    DefaultImageLink = '',

    -- The drawn marker only shows where a point is; it is used through the target script (te_bridge area target).
    --
    --   drawDistance      the marker is seen from here; the server checks the same distance when a player triggers
    --                     something at the house
    --   interactDistance  radius of the target point
    --   reach             how far away from the point the player may stand
    --   garageRadius,     the same for the garage point. There the player sits in the vehicle when parking and
    --   garageReach       cannot come closer
    Marker = {
        type             = 20,
        size             = 0.4,
        height           = 0.4,
        colour           = '#2ECC71',
        alpha            = 200,
        bob              = true,
        rotate           = false,
        drawDistance     = 10.0,
        interactDistance = 1.5,
        reach            = 2.5,
        garageRadius     = 3.5,
        garageReach      = 8.0,
    },

    Blips = {
        enabled  = true,   -- house blips on the map; the office blip of the agents does not depend on it
        free     = { sprite = 40, colour = 2, scale = 0.4, shortRange = true },
        owned    = { sprite = 40, colour = 1, scale = 0.4, shortRange = true },
        personal = { sprite = 40, colour = 5, scale = 0.4, shortRange = true },
        key      = { sprite = 40, colour = 3, scale = 0.4, shortRange = true },
    },

    -- What a key may do in the house. Every key opens the door; the owner gives everything else to every key on its own.
    -- The owner may always do everything.
    --
    --   default   = true: a new key comes with the right until it is deselected
    --   ownerOnly = true: only the owner gives it, no key passes it on
    --
    -- The names are in the code (Housing.Perm) and in the stored keys; label and hint are texts (locales/, keyrights.*).
    KeyRights = {
        { name = 'warehouse' },
        { name = 'build' },
        { name = 'settings' },
        { name = 'management', ownerOnly = true },
        { name = 'garage',     ownerOnly = true },
    },

    -- Keys from the time of key stages carry 'key', 'keyplus' or 'owner' instead of single rights. They keep what their
    -- stage could until someone sets them again. 'owner' was a co-resident who could do everything - not the owner of
    -- the house, that is only who is in the column owner.
    KeyLegacy = {
        key     = {},
        keyplus = { warehouse = true },
        owner   = { warehouse = true, build = true, settings = true, management = true },
    },

    -- Colours of the bell sign. The name goes to the UI, the hex value is drawn there.
    BellSignColours = {
        { name = 'red',    colour = '#FF3333' },
        { name = 'blue',   colour = '#3399FF' },
        { name = 'green',  colour = '#33FF33' },
        { name = 'yellow', colour = '#FFFF33' },
        { name = 'purple', colour = '#9933FF' },
        { name = 'pink',   colour = '#FF33CC' },
        { name = 'cyan',   colour = '#33FFFF' },
        { name = 'white',  colour = '#FFFFFF' },
    },

    -- Log in the house menu, only for the owner. The server deletes older entries at start and once a day.
    Log = {
        days  = 30,    -- days an entry stays
        limit = 200,   -- entries the menu gets at most
    },

    -- Alarm stages. Stage 0 is the delivery state and has no price, the others cost when upgrading. dispatch is the
    -- chance in percent that a burglary reaches the police.
    Alarm = {
        { stage = 0, dispatch = 20,  price = 0 },
        { stage = 1, dispatch = 40,  price = 50000 },
        { stage = 2, dispatch = 60,  price = 75000 },
        { stage = 3, dispatch = 75,  price = 100000 },
        { stage = 4, dispatch = 100, price = 125000 },
    },

    Agents = {
        -- job of the real estate office; its business account (te_bridge area society) gets rent, deposits, commission
        job             = 'realestate',
        minGrade        = 1,   -- from here the agent menu
        -- from here the agent tools: create and delete houses, draw plots, set the points of shells
        toolsMinGrade   = 2,
        robberyMinGrade = 2,   -- from here burglary reports
        -- from here edit the furnishing in every house: move, store, delete (no proceeds), not buy. They also get into
        -- locked houses for it.
        propsMinGrade   = 3,

        -- What an agent may write into a contract, in whole dollars. The server refuses anything outside.
        limits = {
            price   = { min = 1, max = 10000000 },   -- purchase price
            deposit = { min = 1, max = 1000000 },    -- deposit of a rental
            rent    = { min = 1, max = 100000 },     -- rent per charge (Rent.interval)
        },

        blip = {
            enabled    = true,   -- off when the office is on the map another way
            sprite     = 374,
            colour     = 2,
            scale      = 0.7,
            shortRange = true,
        },

        -- Location of the office (counters). The blip is at the first one. Example: the real estate office in Vinewood.
        points = {
            { x = -716.4, y = 261.2, z = 84.14 },
        },
    },

    -- Jobs that may enter a house on duty and put a warrant into the mailbox.
    AuthorityJobs = { 'police' },

    -- House garages (with te_garage). halls = garage interiors of te_garage that can be bought.
    Garage = {
        decoBase     = 10,
        maxDeco      = 40,
        offerSeconds = 60,
        nearRadius   = 5.0,
        floorPrice   = 75000,
        agencyShare  = 10,
        halls = {
            { hall = 'garage2', label = '2 spaces', price = 40000 },
            { hall = 'garage6', label = '6 spaces', price = 100000 },
        },
    },

    -- Postal codes of the houses: a JSON list [{ "code": "…", "x": …, "y": … }] in another resource, e.g. the file
    -- new-postals.json of a nearest-postal resource. Empty resource = no postal codes.
    Postals = {
        resource = 'nearest-postal',
        file     = 'new-postals.json',
    },

    -- Weather while inside a shell: local client events that pause and resume the weather script (e.g.
    -- 'qb-weathersync:client:DisableSync' / 'qb-weathersync:client:EnableSync'). Empty = only the player stays dry.
    Weather = {
        disableSync = '',
        enableSync  = '',
    },

    -- Events that are not written to the log (te_bridge area log), e.g. { 'LockToggled', 'BellRung' }.
    Audit = {
        muted = {},
    },

    -- Differences for single objects. Only needs a line for the houses that should run differently from the rest.
    -- -1 in a number field means "as above", an empty text field as well. So 0 stays a valid value: robCooldown = 0
    -- really means "no lock".
    HouseOverrides = {
        -- { house = '12', robbery = false, robCooldown = -1, robMinPolice = -1, maxKeys = -1, warehouseType = '' },
    },

    -- -------------------- warehouse
    -- The stashes of the houses: stash types per interior, the second stash, reach.

    Warehouse = {
        -- The inventory keeps every house stash under <prefix><number>, and the stash contents hang on that name.
        -- Changing it points every house to an empty stash.
        stashPrefix = 'te_housing_',

        -- Bought houses have practically no weight limit, rented ones that of their type.
        boughtStorage = 1000000000,

        -- The second stash. Every house has one; the residents buy a second one on top. It starts with slotsMin of the
        -- stash type and can be upgraded like the first.
        second = { price = 75000 },

        -- How close whoever opens the stash has to stand (metres).
        reach = 3.0,

        -- One type per interior. An interior without its own line falls back to 'default'; the line 'default' must
        -- therefore exist.
        types = {
            { interior = 'default',  storage = 80000, slotsMin = 10, slotsMax = 20, price = 50000, step = 1 },
            { interior = 'modern_1', storage = 80000, slotsMin = 20, slotsMax = 30, price = 50000, step = 1 },
            { interior = 'house_1',  storage = 80000, slotsMin = 30, slotsMax = 40, price = 50000, step = 1 },
        },
    },

    -- -------------------- robbery
    -- Burglary: conditions, front door, alarm system, loot spots, loot.

    Robbery = {
        enabled        = true,      -- main switch, counts for every house without its own rule
        cooldown       = 48 * 60,   -- minutes a house is left alone after a burglary
        minPolice      = 5,         -- officers on duty without whom no burglary starts
        enterGrace     = 300,       -- seconds the burglar has to go in after the lock
        item           = 'lockpick',
        warehousePart  = 30,        -- percent of the lines of `items` that end up in the stash of the burglary
        realLootChance = 15,        -- percent per stack in the residents' stash that the burglar finds it

        -- Which residents have to be on the server so that a burglary can start: 'any' (does not matter), 'online' (at
        -- least one of them) or 'offline' (none of them). Residents are the owner and everybody with a key; the
        -- burglar never counts.
        residents = 'any',

        -- false: no safes, drawers and closets to search, only the stash of the burglary is left. What the loot spots
        -- give never belongs to the residents, whatever `stash.source` says.
        lootSpots = true,

        -- What the burglar finds in the stash of the house. 0 means "no limit" for every limit here.
        --
        --   source         'real'     things out of the residents' stash, they lose them
        --                  'virtual'  random loot, the residents lose nothing
        --                  'mixed'    both
        --   realChance     only for 'mixed': percent per burglary that things of the residents are among it
        --   virtualChance  only for 'mixed': percent per burglary that random loot is among it
        stash = {
            source        = 'mixed',
            realChance    = 100,
            virtualChance = 100,

            -- Things of the residents. realLootChance above decides per stack.
            --
            --   stashes    which house stashes count: { 1 }, { 2 } or { 1, 2 }
            --   residents  like `residents` above, but only for the things of the residents: with 'online' nobody
            --              loses anything while all of them are offline, the random loot stays
            --   order      which stacks come first when a limit is reached: 'random' or 'first' (from the first slot on)
            --   minStacks  at least this many stacks, even if the chance found fewer
            --   maxStacks  at most this many stacks
            --   maxPieces  at most this many pieces of one stack, the rest stays with the residents
            --   maxWeight  weight of all of it together, in the unit of the inventory (usually grams)
            --   allow      only these items; empty = every item
            --   block      never these items, wins over allow. In both lists * stands for any text and upper or lower
            --              case does not matter: { 'weapon_*', '*key*', 'phone', 'quest_*' }
            real = {
                stashes   = { 1 },
                residents = 'any',
                order     = 'random',
                minStacks = 0,
                maxStacks = 0,
                maxPieces = 0,
                maxWeight = 0,
                allow     = {},
                block     = {},
            },

            -- Random loot. Without a table that fits the house it comes from `items` below: warehousePart percent of
            -- the lines, each once. The first fitting table counts, so put the one without interior and risk last.
            --
            --   interior            only for houses with this interior or shell, e.g. 'modern_1' (optional)
            --   risk                only for houses of this risk: 'low', 'medium' or 'high' (optional)
            --   drawsMin, drawsMax  how often a line is drawn; the same line can come up again
            --   items               name = item, min and max = pieces per draw, weight = share against the sum of all
            --                       lines (1 without it)
            virtual = {
                tables = {
                    -- { risk = 'high', drawsMin = 3, drawsMax = 5, items = {
                    --     { name = 'goldbull',    min = 1, max = 2, weight = 10 },
                    --     { name = 'md_goldring', min = 1, max = 4, weight = 60 },
                    -- } },
                },
            },
        },

        -- The front door: a pin tumbler lock. Every pin is lifted with a held key and has to be released inside its
        -- zone; releasing too late or pushing it to the stop costs a lockpick.
        --
        --   pins     pins in the lock
        --   window   height of the zone in percent of the travel. Smaller means harder; below 10 it becomes
        --            gambling. Risk and condition of the house come on top.
        --   speed    percent of the travel a pin rises per second
        --   picks    lockpicks; the last break loses
        --   seconds  clock over the whole lock
        --   anim     runs alongside the game, so that others can see from outside that someone is at the door
        door = {
            pins    = 4,
            window  = 18,
            speed   = 70,
            picks   = 3,
            seconds = 45,
            anim    = { dict = 'missheistfbisetup1', clip = 'unlock_loop_janitor', flag = 49 },
        },

        -- Percent more loot at the highest score at the door. The points only grade the loot: 100 per pin, 50 per
        -- intact lockpick, 5 per second left.
        doorBonus = 25,

        -- The alarm system, from stage 1 right after the lock: a signal match. Whoever lets the time run out, gives
        -- up or runs away sets off the alarm at once; bypassed, the burglary stays silent. Either way the burglar
        -- gets in. Stage 0 has no system and rolls with dispatch from Config.Alarm, a system without power reports
        -- nothing.
        --
        --   stage    alarm stage; a stage without its own line takes the highest one below it
        --   rounds   signals that have to be taken over one after the other
        --   knobs    controls: 2 (frequency, amplitude) or 3 (plus the phase)
        --   need     required match in percent
        --   hold     ms the match has to hold
        --   drift    how fast the signal of the system wanders (only with 3 controls), 0 = not at all
        --   seconds  clock over all signals
        --
        -- always arms the alarm for every burglary: it goes off delay seconds after the lock, no matter whether there
        -- is a system, power or a bypassed signal. Noise and chance can still set it off earlier. With
        -- always = false only those count, and a bypassed signal then keeps the burglary silent.
        alarm = {
            always = true,
            delay  = 30,
            anim   = { dict = 'mp_heists@keypad@', clip = 'idle_a', flag = 1 },
            panel  = {
                { stage = 1, rounds = 1, knobs = 2, need = 84, hold = 600, drift = 0,    seconds = 30 },
                { stage = 2, rounds = 2, knobs = 2, need = 86, hold = 700, drift = 0,    seconds = 35 },
                { stage = 3, rounds = 2, knobs = 3, need = 86, hold = 700, drift = 0,    seconds = 45 },
                { stage = 4, rounds = 2, knobs = 3, need = 88, hold = 800, drift = 0.12, seconds = 45 },
            },
        },

        -- Every botched loot spot makes this much noise, in percent. At 100 the alarm goes off, even without a
        -- system: the neighbours hear it.
        noise = {
            perFail = 40,
        },

        -- Traces the emergency jobs can secure at the front door. days is how long a burglary can be found there,
        -- duration the time for securing them in ms.
        traces = {
            days     = 3,
            duration = 8000,
        },

        -- Who gets the report and who sees the blip.
        jobs = { 'police' },

        blip = {
            sprite      = 161,
            colour      = 1,
            scale       = 0.7,
            radius      = 60.0,
            radiusAlpha = 128,
        },
        ownerBlip = {
            sprite      = 161,
            colour      = 1,
            scale       = 0.9,
            radius      = 60.0,
            radiusAlpha = 128,
        },

        -- Loot. The name shown to the player is a text (locales/, robbery.loot.<name>); without one the item name.
        items = {
            { type = 'item',  name = 'md_goldring',     min = 1,    max = 3 },
            { type = 'item',  name = 'md_goldearings',  min = 1,    max = 3 },
            { type = 'item',  name = 'md_goldnecklace', min = 1,    max = 3 },
            { type = 'item',  name = 'md_goldnugget',   min = 1,    max = 3 },
            { type = 'item',  name = 'goldbull',        min = 1,    max = 3 },
            -- The percentages from spots and risk multiply (up to 200 % times 130 % times 125 %) and hit cash a
            -- hundred times harder than three gold rings. The range therefore stays low; the maths is the same for
            -- all entries.
            { type = 'money', name = 'cash',            min = 400,  max = 2000 },
        },

        -- Kind per loot spot. It is rolled anew for every burglary, the points themselves stay the ones from the
        -- house list - no new spots come up. The name of a kind is a text (locales/, robbery.spot.<kind>).
        --
        --   weight  share of the roll, against the sum of all lines
        --   rolls   draws from Config.Robbery.items the spot gives
        --   factor  percentage on the drawn amount
        --   game    game at the spot: drill, search or signal
        --   setup   settings of the game, see html/public/games/<game>.js
        --   anim    animation while the game runs. Without it the player just stands there
        --
        -- drill   layers layers, heat factor on the heating, bits spare drill bits, reflex ms to let go at the
        --         breakthrough
        -- search  cols times rows fields, items valuables, moves grabs in total
        -- signal  like at the keypad of the alarm system
        spots = {
            { kind = 'safe', weight = 25, rolls = 3, factor = 200,
              game = 'drill', setup = { layers = 4, heat = 1.0, bits = 2, reflex = 450, seconds = 40 },
              anim = { dict = 'mini@safe_cracking', clip = 'dial_turn_clock_normal', flag = 1 } },
            { kind = 'drawer', weight = 40, rolls = 2, factor = 100,
              game = 'search', setup = { cols = 4, rows = 3, items = 1, moves = 4, seconds = 20 },
              anim = { dict = 'mini@repair', clip = 'fixing_a_player', flag = 49 } },
            { kind = 'closet', weight = 35, rolls = 1, factor = 60,
              game = 'search', setup = { cols = 5, rows = 4, items = 2, moves = 7, seconds = 25 },
              anim = { dict = 'switch@michael@closet', clip = 'closet_b', flag = 1 } },
            { kind = 'wallsafe', weight = 15, rolls = 2, factor = 150,
              game = 'signal', setup = { rounds = 2, knobs = 3, need = 86, hold = 700, drift = 0, seconds = 45 },
              anim = { dict = 'mp_heists@keypad@', clip = 'idle_a', flag = 1 } },
        },

        -- The risk of the house only steers the burglary: how much a loot spot gives and how easily the door opens.
        -- loot is the percentage on the loot, window the bonus on the zone height at the pin tumbler lock.
        risk = {
            { risk = 'low',    loot = 80,  window = 4 },
            { risk = 'medium', loot = 100, window = 0 },
            { risk = 'high',   loot = 130, window = -3 },
        },
    },

    -- -------------------- upkeep
    -- Upkeep: plants, power, defects and the condition of the house.

    -- Upkeep: houseplant, power and defects.
    --
    -- None of it ticks. What is stored are points in time - when it was last watered, until when the power is paid,
    -- since when a defect exists - and what follows from them is worked out the moment someone asks.
    Upkeep = {
        -- Objects from the time before upkeep have neither plant nor power meter nor defect spots. With true the
        -- start adds them as soon as Interiors holds the points for their interior - once per object. What was left
        -- out on purpose in the creator stays out. With false it only happens by hand through /fixhousepoints.
        retrofit = true,

        -- Every plant from the catalogue (plant = true in Catalog) that is set up in the house needs care. It wants
        -- water every few days; whoever forgets it for too long has to replace it. Nothing dries out in storage or
        -- in the garden.
        plant = {
            thirstyAfter = 2,      -- days after watering from which it wants water
            wiltedAfter  = 4,      -- ... from which it is wilted
            deadAfter    = 7,      -- ... from which it is dead
            replacePrice = 750,    -- replace a dead one, per plant
            waterMs      = 4000,   -- how long watering takes
            reach        = 2.5,    -- how close whoever waters the plant has to stand (metres)
        },

        -- Power is prepaid. It is topped up at the meter in the house or in the house menu under upkeep; as long as
        -- there is credit, alarm system and stash lock work. Objects without a meter point are on the grid and
        -- always have power.
        power = {
            -- The packages as they are offered.
            packages = {
                { days = 3,  price = 1200 },
                { days = 7,  price = 2500 },
                { days = 30, price = 8000 },
            },
            maxDays      = 45,     -- the meter takes no more credit than this
            startDays    = 7,      -- credit of a freshly allocated or retrofitted house
            warnHours    = 24,     -- from here whoever enters gets a hint
            locksStorage = true,   -- without power the stash lock stays shut (the burglar breaks it open)

            -- The standing order tops up by itself as soon as the credit runs low. Only the owner can set it up and
            -- end it, and it is charged to them.
            standing = {
                package    = 3,    -- which line of packages is charged
                underHours = 12,   -- as soon as the credit falls below this
                retryHours = 6,    -- next attempt when the account was not covered
                every      = 300,  -- seconds between two checks
            },
        },

        -- Defects turn up over time at the defect spots of the interior, at most one per visit. They are fixed by
        -- the residents themselves (a game at the spot) or for money by the craftsman (house menu under upkeep).
        defects = {
            everyMin   = 3,        -- days until the next defect, rolled between
            everyMax   = 6,        --   these two
            neglect    = 60,       -- percent of that time while the plant is dead or the power is off
            worseAfter = 3,        -- days after which a minor defect becomes a major one
            craftsman  = { minor = 400, major = 900 },   -- craftsman per defect
            -- The game at the spot (html/public/games/parts.js): rounds parts, size edge length of the pattern,
            -- choices spare parts to choose from, misses wrong picks it forgives.
            game = {
                minor = { rounds = 2, size = 3, choices = 4, misses = 2, seconds = 30 },
                major = { rounds = 3, size = 4, choices = 5, misses = 2, seconds = 40 },
            },
            anim = { dict = 'mini@repair', clip = 'fixing_a_player', flag = 49 },
        },

        -- The condition of the house, 100 to 0: this many points each neglect costs. It shows in the house menu and
        -- makes the door easier for burglars - doorEase are the percentage points by which the zone at the pin
        -- tumbler lock is larger at condition 0.
        condition = {
            thirsty  = 5,
            wilted   = 10,
            dead     = 15,
            minor    = 8,
            major    = 15,
            noPower  = 20,
            doorEase = 8,
        },
    },

    -- -------------------- furniture
    -- Plot, surveillance cameras and furnishing including the build mode.
    -- What can be bought is in Catalog.

    -- The plot: a polygon around the house that the agent walks off - in the creator or later at an existing house
    -- (command or house menu at the door).
    Plot = {
        -- Commands: /houseplot [house number] (without a number the nearest house) and /showhouseplots (show and
        -- hide the borders nearby, agents and admins only); names in Commands above.

        minPoints = 3,
        maxPoints = 24,
        maxReach  = 150,     -- metres a corner may lie away from the entrance at most
        minArea   = 4,       -- m²
        maxArea   = 8000,    -- m²
        below     = 3.0,     -- the plot reaches this far below the lowest corner
        above     = 25.0,    -- and this far above the highest

        -- This far before the border a player already counts as "near". What stands on the plot is loaded from
        -- here; with 0 only when entering it.
        margin    = 15.0,
    },

    -- Surveillance cameras (camera = true in the catalogue). They hang outside around the front door, also on houses
    -- without a plot, and show their picture from inside: at the exit or in the house menu. Without power the
    -- picture stays black.
    Camera = {
        radius   = 15.0,    -- metres around the front door in which a camera may hang
        max      = 2,       -- this many per house
        fov      = 60.0,    -- field of view when opening; the mouse wheel zooms between fovMin and fovMax
        fovMin   = 20.0,
        fovMax   = 75.0,
        swing    = 70.0,    -- how far the picture can be panned left and right (degrees)
        pitchMin = -60.0,
        pitchMax = 15.0,
        -- Where the camera looks, measured against the orientation of the model: the rotation around the vertical
        -- axis in degrees and the position of the lens (right, forward, up in metres). Both depend on the model and
        -- want to be checked in the game.
        viewYaw  = 180.0,
        lens     = { x = 0.0, y = -0.3, z = -0.1 },
        filter   = 'scanline_cam_cheap',
    },

    -- Lamps (light = '...' in the catalogue) really shine: the client draws a light at the bulb while the player is in
    -- the house or at the plot. That costs one call per lamp in every frame, so only the nearest max lamps within
    -- reach shine. The light casts no shadow and shines through thin walls.
    --
    -- They are switched at the eye (target) of the lamp. Inside, lamps need power (upkeep), outside they only shine
    -- at night.
    Lights = {
        max       = 12,      -- at most this many lamps shine at the same time
        reach     = 25.0,    -- only lamps within this radius around the player (metres)
        nightFrom = 20,      -- outside on from this hour ...
        nightTo   = 6,       -- ... until this one
        color     = { 255, 214, 170 },   -- warm white

        -- Per type: where the bulb sits on the model (share of the height, 0 = bottom, 1 = top), how far the light
        -- reaches (metres) and how bright it is.
        types = {
            floor   = { at = 0.88, range = 7.0, intensity = 1.6 },
            table   = { at = 0.75, range = 4.5, intensity = 1.2 },
            ceiling = { at = 0.10, range = 8.0, intensity = 1.8 },
            wall    = { at = 0.50, range = 5.0, intensity = 1.2 },
        },
    },

    -- The furnishing: furniture and objects the residents set up themselves - outside on the plot and inside the
    -- house. What there is, is in Catalog.
    Props = {
        maxOutside  = 60,     -- at most this many pieces stand on the plot
        maxInside   = 120,    -- and this many in the house
        insideReach = 60.0,   -- metres around the exit in which something may stand inside

        -- Pieces are bought in build mode straight from the catalogue, paid on placing from the bank account of whoever
        -- builds. On selling, this share of the price is paid back.
        sellBack    = 0.5,

        -- Outside, the pieces are only built when a player is at the plot (Config.Plot.margin) and not faster than
        -- maxSpeed. Whoever drives past loads nothing. On the plot itself the speed does not count.
        maxSpeed    = 12.0,   -- m/s, about 43 km/h
        perTick     = 4,      -- this many pieces are created per step
        tickMs      = 60,     -- gap between the steps
        modelWaitMs = 4000,   -- how long to wait for a model, after that the piece is skipped

        -- The build mode (client/furniture/builder.lua), command /furnish (in the house or on the own plot).
        camSpeed   = 6.0,     -- m/s of the build camera; Shift triples, Alt quarters
        camLook    = 6.0,     -- sensitivity of the view while the right mouse button is held
        camFov     = 55.0,
        camAbove   = 15.0,    -- how far the camera may rise above the plot outside
        placeReach = 40.0,    -- metres the view ray reaches when placing

        -- Quiet music in build mode. Without a file (the default) the UI plays its own calm soundscape; with one,
        -- e.g. file = 'audio/music.ogg', the file under html/dist plays in a loop (put it there and into html/public).
        -- Every player can mute it in build mode. The file has to be an .ogg and should stay small: every player
        -- downloads it when connecting. No music ships with this resource.
        music = { enabled = true, volume = 0.25, file = '' },
    },

    -- -------------------- interiors
    -- The points per interior. The creator copies them into the database when a house is created, after that the
    -- house lives with its own copy - so a change here only affects newly created houses.
    --
    --   door     exit, with heading
    --   wardrobe wardrobe
    --   menu     house menu
    --   robbery  loot spots for burglaries
    --   plant    houseplant, optional
    --   power    power meter, optional
    --   damage   defect spots, optional
    --
    -- Exception for the three optional points: the start (Config.Upkeep.retrofit) and /fixhousepoints add them to
    -- objects that have nothing at that place yet. Points already set stay.
    --
    -- All of them are interiors of the game itself, no extra map is needed. The offices (*_office, Executive Rich*)
    -- and the penthouses modern_1 to modern_3, eclipse_penthouse and eclipse_suite are only there while a resource
    -- such as bob74_ipl loads them; without it whoever enters falls through.

    Interiors = {
        { id = "default", -- default interior
            door = { x = 346.5485, y = -1012.4471, z = -99.1963, w = 0.0139 },
            wardrobe = { x = 350.6665, y = -994.1148, z = -99.1962 },
            menu = { x = 349.8712, y = -1007.4684, z = -99.1963 },
            robbery = {
                { x = 343.9837, y = -1001.2053, z = -99.1961 },
                { x = 338.1552, y = -995.0114, z = -99.1961 },
                { x = 351.9451, y = -998.8412, z = -99.1962 }
            },
            plant = { x = 346.1942, y = -1001.8661, z = -99.1963 },
            power = { x = 347.6985, y = -1003.4856, z = -99.1963 },
            damage = {
                { x = 346.4451, y = -998.1269, z = -99.1963 },
            },
        },
        { id = "modern_1",
            door = { x = -786.7562, y = 315.7344, z = 217.6384, w = 270.8398 },
            wardrobe = { x = -797.6864, y = 328.2977, z = 220.4384 },
            menu = { x = -782.1920, y = 321.9829, z = 217.6436 },
            robbery = {
                { x = -788.9117, y = 320.9653, z = 217.0383 },
                { x = -783.7195, y = 325.3445, z = 217.0383 },
                { x = -800.0439, y = 338.4606, z = 220.4386 }
            },
            -- The same flat as modern_2, 29.72 m higher: the points are taken from there.
            plant = { x = -792.0457, y = 330.9396, z = 217.0379 },
            power = { x = -784.2826, y = 322.4503, z = 217.4380 },
            damage = {
                { x = -786.0511, y = 334.3963, z = 216.8380 },
            },
        },
        { id = "modern_2",
            door = { x = -787.1130, y = 315.7261, z = 187.9135, w = 268.2733 },
            wardrobe = { x = -797.6664, y = 328.1155, z = 190.7158 },
            menu = { x = -782.2229, y = 322.2010, z = 187.9179 },
            robbery = {
                { x = -783.6711, y = 325.4409, z = 187.3134 },
                { x = -796.4438, y = 328.1962, z = 187.3134 },
                { x = -800.0250, y = 338.4609, z = 190.7161 }
            },
            plant = { x = -792.0457, y = 330.9396, z = 187.3135 },
            power = { x = -784.2826, y = 322.4503, z = 187.7136 },
            damage = {
                { x = -786.0511, y = 334.3963, z = 187.1136 },
            },
        },
        { id = "modern_3",
            door = { x = -773.9323, y = 341.9649, z = 196.6862, w = 92.2867 },
            wardrobe = { x = -763.3119, y = 329.3853, z = 199.4865 },
            menu = { x = -778.6823, y = 335.5443, z = 196.6862 },
            robbery = {
                { x = -777.3907, y = 332.2436, z = 196.0861 },
                { x = -764.4608, y = 329.5582, z = 196.0861 },
                { x = -760.9016, y = 319.6459, z = 199.4865 }
            },
            -- The same flat as modern_2, rotated by 180 degrees: the points are converted from there.
            plant = { x = -768.9306, y = 326.7061, z = 196.0841 },
            power = { x = -776.6937, y = 335.1954, z = 196.4842 },
            damage = {
                { x = -774.9252, y = 323.2494, z = 195.8842 },
            },
        },
        { id = "modern_4",
            door = { x = -1449.8896, y = -525.9483, z = 56.9290, w = 34.4956 },
            wardrobe = { x = -1467.6348, y = -537.4415, z = 50.7325 },
            menu = { x = -1460.5382, y = -520.4767, z = 56.9290 },
            robbery = {
                { x = -1459.8678, y = -538.0211, z = 55.5264 },
                { x = -1468.4139, y = -533.0858, z = 50.7217 },
                { x = -1469.6123, y = -545.6183, z = 55.5264 }
            },
            plant = { x = -1462.8188, y = -530.5863, z = 55.5264 },
            power = { x = -1454.8688, y = -526.1901, z = 56.9290 },
            damage = {
                { x = -1467.4733, y = -525.9872, z = 55.5264 },
            },
        },
        { id = "modern_5",
            door = { x = -784.8558, y = 323.6748, z = 211.9971, w = 269.8644 },
            wardrobe = { x = -793.3251, y = 326.4395, z = 210.7967 },
            menu = { x = -769.8380, y = 323.6654, z = 211.9970 },
            robbery = {
                { x = -786.2877, y = 337.9334, z = 211.1972 },
                { x = -771.2126, y = 335.2257, z = 211.3968 },
                { x = -765.3529, y = 326.5723, z = 211.3967 }
            },

            plant = { x = -776.5099, y = 332.7729, z = 211.3971 },
            power = { x = -775.9803, y = 328.0958, z = 211.5969 },
            damage = {
                { x = -781.8633, y = 340.7854, z = 211.1971 },
            },
        },
        { id = "modern_6",
            door = { x = -603.0699, y = 58.9682, z = 98.2002, w = 92.1173 },
            wardrobe = { x = -594.7139, y = 55.9748, z = 96.9996 },
            menu = { x = -618.5822, y = 58.9808, z = 98.2000 },
            robbery = {
                { x = -622.7841, y = 56.1106, z = 97.5996 },
                { x = -601.8308, y = 44.6817, z = 97.4001 },
                { x = -597.3506, y = 51.9696, z = 96.9997 }
            },

            plant = { x = -616.3818, y = 52.5913, z = 97.6001 },
            power = { x = -612.0970, y = 54.4650, z = 97.8001 },
            damage = {
                { x = -606.3304, y = 41.7278, z = 97.4001 },
            },
        },
        { id = "house_1",
            door = { x = -174.1371, y = 497.1445, z = 137.6670, w = 197.6476 },
            wardrobe = { x = -167.4264, y = 487.6552, z = 133.8436 },
            menu = { x = -172.1924, y = 490.4494, z = 137.4436 },
            robbery = {
                { x = -171.3409, y = 486.9741, z = 137.4438 },
                { x = -170.2950, y = 481.9229, z = 133.8469 },
                { x = -176.0003, y = 492.1974, z = 130.0438 }
            },

            plant = { x = -171.5805, y = 488.9004, z = 137.4435 },
            power = { x = -170.7935, y = 482.6413, z = 137.2443 },
            damage = {
                { x = -162.6334, y = 482.6451, z = 137.2448 },
            },
        },
        { id = "house_2",
            door = { x = 373.4851, y = 423.3514, z = 145.9079, w = 169.3196 },
            wardrobe = { x = 374.3735, y = 411.4864, z = 142.1001 },
            menu = { x = 371.1934, y = 415.9879, z = 145.7001 },
            robbery = {
                { x = 370.4216, y = 412.6390, z = 145.7001 },
                { x = 369.3667, y = 407.6871, z = 142.1004 },
                { x = 379.0489, y = 429.9218, z = 138.3002 },
            },

            plant = { x = 376.9252, y = 408.1110, z = 145.5005 },
            power = { x = 369.1404, y = 408.2291, z = 145.5005 },
            damage = {
                { x = 376.4612, y = 404.8293, z = 145.5003 },
            },
        },
        { id = "eclipse_penthouse",
            door = { x = -786.8663, y = 315.7642, z = 217.6385, w = 268.0 },
            wardrobe = { x = -797.7, y = 328.2, z = 220.4 },
            menu = { x = -782.2, y = 322.0, z = 217.6 },
            robbery = {
                { x = -788.9, y = 321.0, z = 217.0 },
                { x = -783.8, y = 325.3, z = 217.0 },
                { x = -800.0, y = 338.4, z = 220.4 }
            },
            -- The same flat as modern_2, 29.72 m higher: the points are taken from there.
            plant = { x = -792.0457, y = 330.9396, z = 217.0379 },
            power = { x = -784.2826, y = 322.4503, z = 217.4380 },
            damage = {
                { x = -786.0511, y = 334.3963, z = 216.8380 },
            },
        },

        { id = "eclipse_suite",
            door = { x = -773.9, y = 342.1, z = 196.7, w = 92.0 },
            wardrobe = { x = -763.2, y = 329.4, z = 199.5 },
            menu = { x = -778.7, y = 335.5, z = 196.7 },
            robbery = {
                { x = -777.4, y = 332.2, z = 196.0 },
                { x = -764.5, y = 329.5, z = 196.0 },
                { x = -760.8, y = 319.6, z = 199.4 }
            },
            -- The same flat as modern_2, rotated by 180 degrees: the points are converted from there.
            plant = { x = -768.9306, y = 326.7061, z = 196.0841 },
            power = { x = -776.6937, y = 335.1954, z = 196.4842 },
            damage = {
                { x = -774.9252, y = 323.2494, z = 195.8842 },
            },
        },

        { id = "richard_deluxe",
            door = { x = -1451.6394, y = -523.5562, z = 69.5560, w = 35.0 },
            wardrobe = { x = -1467.3525, y = -537.1351, z = 63.3601 },
            menu = { x = -1460.8385, y = -519.9922, z = 69.5566 },
            robbery = {
                { x = -1476.2104, y = -530.7000, z = 68.1540 },
                { x = -1469.4822, y = -545.5095, z = 68.1541 },
                { x = -1469.8096, y = -534.0624, z = 63.3493 }
            },

            plant = { x = -1462.9329, y = -530.6285, z = 68.1540 },
            power = { x = -1456.3381, y = -533.5396, z = 69.5607 },
            damage = {
                { x = -1452.4241, y = -529.1381, z = 69.5567 },
            },
        },

        { id = "integrity_way",
            door = { x = -31.4754, y = -594.9133, z = 80.0309, w = 250.6173 },
            wardrobe = { x = -38.1529, y = -589.0657, z = 78.8303 },
            menu = { x = -17.0471, y = -600.6103, z = 80.0307 },
            robbery = {
                { x = -12.0857, y = -599.4798, z = 79.4303 },
                { x = -27.3923, y = -581.1668, z = 79.2308 },
                { x = -34.2317, y = -586.3056, z = 78.8304 }
            },
        },

        { id = "arcadius_office",
            door = { x = -141.4509, y = -620.9377, z = 168.8204, w = 269.6663 },
            wardrobe = { x = -132.3790, y = -634.8285, z = 168.8204 },
            menu = { x = -140.8554, y = -613.3723, z = 168.8204 },
            robbery = {
                { x = -150.2356, y = -634.0652, z = 168.8204 },
                { x = -129.8659, y = -638.9971, z = 168.8205 },
                { x = -125.8342, y = -641.4815, z = 168.8222 }
            },
        },

        { id = "maze_bank_office",
            door = { x = -75.4680, y = -827.0940, z = 243.3858, w = 68.1752 },
            wardrobe = { x = -77.7923, y = -811.0392, z = 243.3858 },
            menu = { x = -76.7972, y = -816.8571, z = 243.3858 },
            robbery = {
                { x = -62.1269, y = -818.9890, z = 243.3858 },
                { x = -78.7904, y = -805.7950, z = 243.3860 },
                { x = -80.8298, y = -802.2531, z = 243.4008 }
            },
        },

        { id = "lom_bank_office",
            door = { x = -1579.7578, y = -565.1272, z = 108.5229, w = 297.7423 },
            wardrobe = { x = -1564.8579, y = -572.2618, z = 108.5229 },
            menu = { x = -1570.3549, y = -569.6736, z = 108.5229 },
            robbery = {
                { x = -1580.2180, y = -580.9739, z = 108.5230 },
                { x = -1567.7008, y = -580.3691, z = 108.5230 },
                { x = -1555.8284, y = -574.0803, z = 108.5271 }
            },
        },

        { id = "maze_west_office",
            door = { x = -1392.5739, y = -480.6606, z = 72.0421, w = 3.0663 },
            wardrobe = { x = -1379.2456, y = -470.7809, z = 72.0421 },
            menu = { x = -1400.1613, y = -480.5149, z = 72.0421 },
            robbery = {
                { x = -1378.9485, y = -488.6513, z = 72.0421 },
                { x = -1375.2334, y = -468.0250, z = 72.0422 },
                { x = -1372.9924, y = -463.8530, z = 72.0439 }
            },
        },

        { id = "stilt_house_1",
            door = { x = -859.8584, y = 690.4292, z = 152.8759, w = 187.4529 },
            wardrobe = { x = -854.9332, y = 679.9020, z = 149.0525 },
            menu = { x = -859.1294, y = 683.4956, z = 152.6525 },
            robbery = {
                { x = -858.9064, y = 679.9245, z = 152.6527 },
                { x = -858.7711, y = 674.7679, z = 149.0558 },
                { x = -862.5678, y = 685.8900, z = 145.2527 }
            },
        },

        { id = "mad_wayne_house",
            door = { x = 1396.8635, y = 1141.8271, z = 114.6344, w = 90.0 },
            wardrobe = { x = 1402.0, y = 1130.0, z = 114.3 },
            menu = { x = 1397.0, y = 1136.0, z = 114.6 },
            robbery = {
                { x = 1395.0, y = 1140.0, z = 114.6 },
                { x = 1403.0, y = 1132.0, z = 114.3 },
                { x = 1410.0, y = 1145.0, z = 114.3 }
            },
        },

        { id = "vinewood_mansion",
            door = { x = -174.3491, y = 497.6921, z = 137.6669, w = 197.0 },
            wardrobe = { x = -167.4, y = 487.6, z = 133.8 },
            menu = { x = -172.1, y = 490.4, z = 137.4 },
            robbery = {
                { x = -171.3, y = 486.9, z = 137.4 },
                { x = -170.2, y = 481.9, z = 133.8 },
                { x = -176.0, y = 492.1, z = 130.0 }
            },

            plant = { x = -171.6955, y = 488.3918, z = 137.4437 },
            power = { x = -178.3285, y = 492.6391, z = 137.6537 },
            damage = {
                { x = -168.6781, y = 496.2754, z = 137.6535 },
            },
        },

        { id = "integrity_28",
            door = { x = -31.4754, y = -594.9133, z = 80.0309, w = 250.6173 },
            wardrobe = { x = -38.1529, y = -589.0657, z = 78.8303 },
            menu = { x = -17.0471, y = -600.6103, z = 80.0307 },
            robbery = {
                { x = -12.0857, y = -599.4798, z = 79.4303 },
                { x = -27.3923, y = -581.1668, z = 79.2308 },
                { x = -34.2317, y = -586.3056, z = 78.8304 }
            },
        },

        { id = "richard_majestic",
            door = { x = -912.3813, y = -365.1298, z = 114.2747, w = 117.8173 },
            wardrobe = { x = -903.5538, y = -364.2034, z = 113.0741 },
            menu = { x = -926.3646, y = -371.8455, z = 114.2745 },
            robbery = {
                { x = -928.9061, y = -376.2540, z = 113.6741 },
                { x = -905.0693, y = -377.4657, z = 113.4746 },
                { x = -904.1928, y = -368.9559, z = 113.0742 }
            },
        },

        { id = "tinsel_towers",
            door = { x = -603.0699, y = 58.9682, z = 98.2002, w = 92.1173 },
            wardrobe = { x = -594.7139, y = 55.9748, z = 96.9996 },
            menu = { x = -618.5822, y = 58.9808, z = 98.2000 },
            robbery = {
                { x = -622.7841, y = 56.1106, z = 97.5996 },
                { x = -601.8308, y = 44.6817, z = 97.4001 },
                { x = -597.3506, y = 51.9696, z = 96.9997 }
            },
        },

        { id = "eclipse_tower_3",
            door = { x = -784.8558, y = 323.6748, z = 211.9971, w = 269.8644 },
            wardrobe = { x = -793.3251, y = 326.4395, z = 210.7967 },
            menu = { x = -769.8380, y = 323.6654, z = 211.9970 },
            robbery = {
                { x = -786.2877, y = 337.9334, z = 211.1972 },
                { x = -771.2126, y = 335.2257, z = 211.3968 },
                { x = -765.3529, y = 326.5723, z = 211.3967 }
            },
        },

        { id = "wild_oats",
            door = { x = -174.1371, y = 497.1445, z = 137.6670, w = 197.6476 },
            wardrobe = { x = -167.4264, y = 487.6552, z = 133.8436 },
            menu = { x = -172.1924, y = 490.4494, z = 137.4436 },
            robbery = {
                { x = -171.3409, y = 486.9741, z = 137.4438 },
                { x = -170.2950, y = 481.9229, z = 133.8469 },
                { x = -176.0003, y = 492.1974, z = 130.0438 }
            },
        },

        { id = "conker_2044",
            door = { x = 341.6605, y = 437.3603, z = 149.3941, w = 122.5422 },
            wardrobe = { x = 334.2150, y = 428.4360, z = 145.5707 },
            menu = { x = 335.6902, y = 433.7600, z = 149.1707 },
            robbery = {
                { x = 332.5506, y = 432.0439, z = 149.1709 },
                { x = 327.9379, y = 429.7347, z = 145.5740 },
                { x = 336.4007, y = 437.8893, z = 141.7709 }
            },
        },

        { id = "hillcrest_2874",
            door = { x = -859.8584, y = 690.4292, z = 152.8759, w = 187.4529 },
            wardrobe = { x = -854.9332, y = 679.9020, z = 149.0525 },
            menu = { x = -859.1294, y = 683.4956, z = 152.6525 },
            robbery = {
                { x = -858.9064, y = 679.9245, z = 152.6527 },
                { x = -858.7711, y = 674.7679, z = 149.0558 },
                { x = -862.5678, y = 685.8900, z = 145.2527 }
            },
        },

        { id = "Executive Rich",
            door = { x = -1392.5739, y = -480.6606, z = 72.0421, w = 3.0663 },
            wardrobe = { x = -1379.2456, y = -470.7809, z = 72.0421 },
            menu = { x = -1400.1613, y = -480.5149, z = 72.0421 },
            robbery = {
                { x = -1378.9485, y = -488.6513, z = 72.0421 },
                { x = -1375.2334, y = -468.0250, z = 72.0422 },
                { x = -1372.9924, y = -463.8530, z = 72.0439 }
            },
        },

        { id = "Executive Rich2",
            door = { x = -1579.7578, y = -565.1272, z = 108.5229, w = 297.7423 },
            wardrobe = { x = -1564.8579, y = -572.2618, z = 108.5229 },
            menu = { x = -1570.3549, y = -569.6736, z = 108.5229 },
            robbery = {
                { x = -1580.2180, y = -580.9739, z = 108.5230 },
                { x = -1567.7008, y = -580.3691, z = 108.5230 },
                { x = -1555.8284, y = -574.0803, z = 108.5271 }
            },
        },

        { id = "Executive Rich3",
            door = { x = -75.4680, y = -827.0940, z = 243.3858, w = 68.1752 },
            wardrobe = { x = -77.7923, y = -811.0392, z = 243.3858 },
            menu = { x = -76.7972, y = -816.8571, z = 243.3858 },
            robbery = {
                { x = -62.1269, y = -818.9890, z = 243.3858 },
                { x = -78.7904, y = -805.7950, z = 243.3860 },
                { x = -80.8298, y = -802.2531, z = 243.4008 }
            },
        },

        { id = "mad_wayne",
            door = { x = -1289.9277, y = 448.8243, z = 97.9177, w = 183.1945 },
            wardrobe = { x = -1285.7978, y = 437.9604, z = 94.0943 },
            menu = { x = -1289.7155, y = 441.8557, z = 97.6943 },
            robbery = {
                { x = -1289.7584, y = 438.2779, z = 97.6945 },
                { x = -1290.0063, y = 433.1255, z = 94.0976 },
                { x = -1292.9666, y = 444.4988, z = 90.2945 }
            },
        },
    },

    -- -------------------- shells
    -- Interiors as a shell: a single model that is built for the player as soon as they enter the house. Unlike the
    -- flats from Interiors, the agent does not have to set any point for it: the shell stands below the entrance of
    -- the house, the exit follows from door, and the residents place house menu, wardrobe and stash themselves
    -- (server/house/spots.lua).
    --
    --   id        name of the model (here: the K4MB1 Starter Shells, a separate pack). Shells are optional: one whose
    --             model is not streamed falls out of every list by itself, the server console names it once
    --   furnished true: the shell brings its furniture along. Otherwise it is empty, and the residents furnish it
    --             themselves in build mode
    --   door      where the player arrives in the model, measured from the origin of the model, and where they
    --             face (h). The values here are only the start: they come from the previous version of the pack or
    --             are the centre of the model. The right exit is set once per shell in the game (agent tools,
    --             "set the points of this shell") and then counts before the value here.
    --
    -- How the agent sees the shell in the lists is a text (locales/, shells.name.<id>, with "Empty: " or
    -- "Furnished: " in front). An own shell gets label = '...' (and name = '...' for the creator) in config/config.lua.

    Shells = {
        -- The shell stands this deep below the entrance of the house. Every player only sees the one of the house
        -- they are in.
        depth = 60.0,

        -- Sun shadows in the shell. To the game a shell is no interior: with true the shadows of the houses above
        -- fall onto its floor as hard patches. With false the sun shadows are switched off while the player stands in
        -- the shell.
        sunShadows = false,

        list = {
            { id = 'k4_v16low1_shell',       door = { x = 4.69, y = -6.50, z = -1.00, h = 358.50 } },
            { id = 'k4_house3_shell',        door = { x = -1.49, y = -0.59, z = -0.37, h = 0.00 } },   -- centre of the model, set the exit in the game
            { id = 'k4_v16mid1_shell',       door = { x = 1.44, y = -10.25, z = -1.17, h = 0.00 } },
            { id = 'k4_shell_medium1',       door = { x = 0.09, y = -0.02, z = -1.20, h = 0.00 } },   -- centre of the model, set the exit in the game
            { id = 'k4_modern9_shell',       door = { x = 0.26, y = 1.04, z = -1.09, h = 0.00 } },   -- centre of the model, set the exit in the game
            { id = 'k4_trailer1_shell',      door = { x = -1.27, y = -2.08, z = -1.20, h = 358.84 } },
            { id = 'k4_trevor1_shell',       door = { x = 0.20, y = -3.82, z = -1.20, h = 358.40 } },
            { id = 'k4_lester1_shell',       door = { x = -1.61, y = -6.02, z = -1.20, h = 357.70 } },
            { id = 'k4_ranch1_shell',        door = { x = -1.23, y = -5.54, z = -1.10, h = 272.21 } },
            { id = 'k4_michael_shell',       door = { x = -9.60, y = 5.63, z = -4.07, h = 268.55 } },
            { id = 'k4_house11_shell',       door = { x = 0.00, y = 0.00, z = -7.20, h = 0.00 } },   -- centre of the model, set the exit in the game
            { id = 'k4_office6_shell',       door = { x = 1.20, y = 4.90, z = 0.77, h = 180.00 } },
            { id = 'k4_store1_shell',        door = { x = -2.69, y = -4.56, z = -1.20, h = 1.91 } },
            { id = 'k4_garage6_shell',       door = { x = 14.00, y = 1.70, z = -1.20, h = 88.49 } },
            { id = 'k4_warehouse1_shell',    door = { x = -8.96, y = 0.11, z = -1.17, h = 270.64 } },
            { id = 'k4_warehouse4_shell',    door = { x = -2.23, y = -0.03, z = -2.00, h = 0.00 } },   -- centre of the model, set the exit in the game
            { id = 'k4_container_shell',     door = { x = 0.05, y = -5.70, z = -0.63, h = 1.70 } },
            { id = 'k4_motel2_furn',         door = { x = -0.50, y = -2.30, z = 0.00, h = 90.00 }, furnished = true },
            { id = 'k4_hotel4_furn',         door = { x = 4.98, y = 4.35, z = -0.97, h = 179.79 }, furnished = true },
            { id = 'k4_house4_furn',         door = { x = 1.44, y = -10.25, z = -1.17, h = 0.00 }, furnished = true },
        },
    },

    -- -------------------- catalog
    -- The furnishing catalogue: what residents can order and set up.
    --
    -- One category per block (outdoor = true: meant for the plot), in it one line per model: model (name of the GTA
    -- object, lower case), price in dollars. The names are texts: category catalog.category.<id>, piece
    -- catalog.item.<model> (locales/). An own entry may bring label = '...' instead; without either the model name
    -- is shown.
    -- plant = true means: the piece is a plant and needs care in the house.
    -- light = '...' means: the piece is a lamp and really shines. The value names the type (floor, table, ceiling,
    -- wall) and with it where the bulb sits and how far the light reaches (Lights above).
    -- camera = true means: the piece is a surveillance camera. It hangs outside, around the front door
    -- (Config.Camera), and can be viewed from inside.
    --
    -- All models come from the base game. The selection follows the furniture list of SOZ (MIT licence); names and
    -- prices are our own.
    -- Whoever does not want to offer a piece deletes its line - what already stands in houses stays, but can no
    -- longer be handed out anew.

    Catalog = {
        {
            id = 'sicherheit', outdoor = true,
            items = {
                { model = 'prop_cctv_cam_01a', price = 2500, camera = true },
                { model = 'hei_prop_bank_cctv_01', price = 3000, camera = true },
            },
        },
        {
            id = 'sofas', outdoor = false,
            items = {
                { model = 'prop_rub_couch01', price = 250 },
                { model = 'prop_rub_couch02', price = 250 },
                { model = 'prop_ld_farm_couch01', price = 350 },
                { model = 'sf_prop_sf_sofa_chefield_01a', price = 4000 },
                { model = 'bkr_prop_biker_chairstrip_01', price = 700 },
                { model = 'prop_couch_sm_05', price = 700 },
                { model = 'prop_couch_lg_05', price = 1400 },
                { model = 'apa_mp_h_stn_sofa_daybed_01', price = 2000 },
                { model = 'v_res_fh_barcchair', price = 2500 },
                { model = 'hei_heist_stn_sofa3seat_01', price = 2400 },
                { model = 'hei_heist_stn_sofa3seat_06', price = 2400 },
                { model = 'hei_heist_stn_sofacorn_05', price = 3500 },
                { model = 'hei_heist_stn_sofacorn_06', price = 3500 },
                { model = 'apa_mp_h_stn_sofacorn_01', price = 3500 },
                { model = 'apa_mp_h_stn_sofacorn_06', price = 3800 },
                { model = 'apa_mp_h_stn_sofacorn_09', price = 4000 },
                { model = 'p_lev_sofa_s', price = 3500 },
                { model = 'v_ilev_m_sofa', price = 3500 },
                { model = 'v_res_fh_singleseat', price = 1500 },
                { model = 'apa_mp_h_stn_foot_stool_01', price = 400 },
                { model = 'v_med_p_easychair', price = 1200 },
                { model = 'prop_couch_lg_06', price = 1800 },
                { model = 'p_v_med_p_sofa_s', price = 2200 },
                { model = 'prop_couch_sm_06', price = 1000 },
                { model = 'bkr_prop_clubhouse_sofa_01a', price = 1500 },
                { model = 'ex_mp_h_off_sofa_02', price = 2500 },
                { model = 'ex_mp_h_off_sofa_01', price = 2500 },
                { model = 'apa_mp_h_stn_chairstrip_03', price = 1200 },
                { model = 'apa_mp_h_stn_chairstrip_06', price = 1300 },
                { model = 'ex_mp_h_off_easychair_01', price = 1300 },
                { model = 'ex_mp_h_stn_chairstrip_01', price = 1300 },
                { model = 'ex_mp_h_stn_chairstrip_07', price = 1300 },
                { model = 'apa_mp_h_yacht_strip_chair_01', price = 1300 },
                { model = 'apa_mp_h_stn_chairarm_24', price = 1200 },
                { model = 'v_res_mbottoman', price = 600 },
                { model = 'apa_mp_h_yacht_stool_01', price = 450 },
                { model = 'apa_mp_h_yacht_sofa_02', price = 2500 },
                { model = 'v_res_fh_pouf', price = 400 },
                { model = 'apa_mp_h_stn_chairarm_09', price = 1100 },
                { model = 'imp_prop_impexp_sofabed_01a', price = 1500 },
                { model = 'v_res_mbchair', price = 1200 },
                { model = 'apa_mp_h_stn_chairarm_01', price = 900 },
                { model = 'v_res_m_armchair', price = 1500 },
                { model = 'apa_mp_h_stn_chairarm_13', price = 1000 },
                { model = 'p_armchair_01_s', price = 800 },
                { model = 'v_res_fh_easychair', price = 1500 },
                { model = 'apa_mp_h_stn_chairarm_25', price = 1000 },
                { model = 'prop_couch_sm_02', price = 700 },
                { model = 'apa_mp_h_stn_chairarm_23', price = 1000 },
                { model = 'apa_mp_h_stn_chairarm_12', price = 1000 },
                { model = 'apa_mp_h_yacht_armchair_01', price = 1000 },
                { model = 'prop_couch_sm_07', price = 700 },
                { model = 'v_corp_facebeanbag', price = 400 },
                { model = 'prop_couch_lg_07', price = 1500 },
                { model = 'v_res_tre_sofa_s', price = 900 },
                { model = 'prop_couch_01', price = 1000 },
                { model = 'v_res_m_h_sofa_sml', price = 1800 },
                { model = 'prop_yaught_sofa_01', price = 1500 },
                { model = 'prop_couch_lg_02', price = 1400 },
                { model = 'v_res_fh_sofa', price = 4500 },
                { model = 'xm_lab_sofa_02', price = 2000 },
                { model = 'prop_t_sofa', price = 2000 },
                { model = 'xm_lab_sofa_01', price = 2000 },
                { model = 'apa_mp_h_yacht_sofa_01', price = 3000 },
                { model = 'ex_mp_h_off_sofa_003', price = 1800 },
                { model = 'apa_mp_h_yacht_armchair_03', price = 1200 },
                { model = 'apa_mp_h_stn_sofa2seat_02', price = 1800 },
                { model = 'hei_heist_stn_sofa2seat_03', price = 1800 },
            },
        },
        {
            id = 'stuehle', outdoor = false,
            items = {
                { model = 'prop_old_wood_chair', price = 100 },
                { model = 'prop_bar_stool_01', price = 250 },
                { model = 'bkr_prop_biker_barstool_04', price = 300 },
                { model = 'bkr_prop_biker_barstool_01', price = 300 },
                { model = 'ba_prop_int_glam_stool', price = 450 },
                { model = 'h4_prop_int_edgy_stool', price = 450 },
                { model = 'bkr_prop_biker_barstool_02', price = 300 },
                { model = 'apa_mp_h_yacht_barstool_01', price = 400 },
                { model = 'v_club_barchair', price = 350 },
                { model = 'v_ilev_fh_dineeamesa', price = 600 },
                { model = 'v_res_fh_dineeamesb', price = 600 },
                { model = 'h4_prop_h4_stool_01a', price = 250 },
                { model = 'apa_mp_h_din_chair_09', price = 450 },
                { model = 'apa_mp_h_din_chair_12', price = 450 },
                { model = 'v_res_j_dinechair', price = 250 },
                { model = 'v_ilev_m_dinechair', price = 550 },
                { model = 'p_dinechair_01_s', price = 400 },
                { model = 'hei_heist_din_chair_01', price = 500 },
                { model = 'hei_heist_din_chair_03', price = 500 },
                { model = 'apa_mp_h_din_chair_04', price = 450 },
                { model = 'apa_mp_h_din_chair_08', price = 500 },
                { model = 'ba_prop_int_stool_low', price = 300 },
                { model = 'v_res_tre_stool', price = 150 },
                { model = 'apa_mp_h_din_stool_04', price = 300 },
                { model = 'v_ilev_tort_stool', price = 150 },
                { model = 'prop_chair_03', price = 250 },
                { model = 'prop_table_02_chr', price = 250 },
                { model = 'prop_table_05_chr', price = 250 },
                { model = 'prop_table_01_chr_b', price = 300 },
                { model = 'bkr_prop_clubhouse_chair_01', price = 350 },
                { model = 'prop_table_01_chr_a', price = 250 },
                { model = 'prop_cs_folding_chair_01', price = 150 },
                { model = 'xm3_prop_xm3_folding_chair_01a', price = 200 },
                { model = 'sf_prop_sf_bench_piano_01a', price = 400 },
                { model = 'v_ilev_fh_kitchenstool', price = 350 },
                { model = 'v_res_tre_stool_leather', price = 250 },
                { model = 'v_ilev_chair02_ped', price = 150 },
                { model = 'prop_direct_chair_01', price = 300 },
                { model = 'prop_rock_chair_01', price = 450 },
                { model = 'sf_prop_sf_chair_stool_08a', price = 250 },
                { model = 'prop_fib_3b_bench', price = 900 },
                { model = 'hei_heist_stn_benchshort', price = 700 },
                { model = 'v_res_fh_benchshort', price = 700 },
                { model = 'v_res_fh_benchlong', price = 900 },
                { model = 'v_res_fa_chair01', price = 200 },
                { model = 'prop_chair_01a', price = 200 },
                { model = 'prop_chair_04a', price = 200 },
                { model = 'v_ret_chair_white', price = 250 },
                { model = 'prop_wait_bench_01', price = 600 },
                { model = 'prop_rub_stool', price = 150 },
            },
        },
        {
            id = 'tische', outdoor = false,
            items = {
                { model = 'prop_rub_table_01', price = 150 },
                { model = 'prop_table_07', price = 450 },
                { model = 'prop_ld_farm_table01', price = 400 },
                { model = 'apa_mp_h_tab_sidelrg_01', price = 500 },
                { model = 'hei_heist_tab_sidelrg_01', price = 500 },
                { model = 'apa_mp_h_yacht_side_table_01', price = 450 },
                { model = 'v_res_m_sidetable', price = 500 },
                { model = 'apa_mp_h_tab_sidesml_01', price = 350 },
                { model = 'v_res_msidetblemod', price = 500 },
                { model = 'apa_mp_h_tab_sidelrg_04', price = 500 },
                { model = 'apa_mp_h_yacht_side_table_02', price = 450 },
                { model = 'v_club_vu_table', price = 500 },
                { model = 'h4_prop_int_glam_table', price = 700 },
                { model = 'apa_mp_h_tab_sidelrg_07', price = 700 },
                { model = 'hei_heist_tab_coffee_07', price = 700 },
                { model = 'v_med_p_coffeetable', price = 600 },
                { model = 'prop_t_coffe_table', price = 400 },
                { model = 'apa_mp_h_yacht_coffee_table_02', price = 800 },
                { model = 'prop_fbi3_coffee_table', price = 500 },
                { model = 'hei_prop_yah_table_01', price = 800 },
                { model = 'apa_mp_h_tab_coffee_07', price = 700 },
                { model = 'ex_mp_h_yacht_coffee_table_01', price = 800 },
                { model = 'v_res_j_coffeetable', price = 300 },
                { model = 'apa_mp_h_yacht_coffee_table_01', price = 800 },
                { model = 'ex_mp_h_tab_coffee_05', price = 800 },
                { model = 'v_res_fh_coftablea', price = 800 },
                { model = 'apa_mp_h_tab_coffee_08', price = 700 },
                { model = 'v_ret_fh_dinetable', price = 1200 },
                { model = 'apa_mp_h_din_table_01', price = 1500 },
                { model = 'hei_heist_din_table_01', price = 1500 },
                { model = 'apa_mp_h_din_table_04', price = 1600 },
                { model = 'apa_mp_h_din_table_11', price = 2000 },
                { model = 'ex_mp_h_din_table_05', price = 2200 },
                { model = 'hei_heist_din_table_07', price = 2000 },
                { model = 'v_res_m_dinetble_replace', price = 2000 },
                { model = 'hei_prop_yah_table_02', price = 1500 },
                { model = 'v_res_fh_diningtable', price = 1800 },
                { model = 'apa_mp_h_din_table_06', price = 1500 },
                { model = 'ex_mp_h_tab_sidelrg_07', price = 600 },
                { model = 'prop_table_01', price = 500 },
                { model = 'prop_table_02', price = 700 },
                { model = 'prop_table_05', price = 400 },
                { model = 'bkr_prop_weed_table_01b', price = 200 },
                { model = 'v_res_m_console', price = 800 },
                { model = 'v_res_mconsoletrad', price = 900 },
                { model = 'v_res_mconsolemod', price = 900 },
                { model = 'ba_prop_int_edgy_table_01', price = 900 },
                { model = 'prop_table_04', price = 450 },
                { model = 'ba_prop_int_trad_table', price = 600 },
                { model = 'ba_prop_int_edgy_table_02', price = 900 },
                { model = 'prop_yacht_table_03', price = 700 },
                { model = 'prop_table_08', price = 500 },
                { model = 'prop_tablesmall_01', price = 300 },
                { model = 'vw_prop_vw_table_casino_short_02', price = 600 },
                { model = 'prop_yacht_table_02', price = 700 },
            },
        },
        {
            id = 'betten', outdoor = false,
            items = {
                { model = 'prop_rub_matress_01', price = 100 },
                { model = 'prop_rub_matress_04', price = 100 },
                { model = 'v_res_tt_bed', price = 800 },
                { model = 'v_res_tre_bed1', price = 700 },
                { model = 'v_res_tre_bed2', price = 700 },
                { model = 'v_res_mdbed', price = 1800 },
                { model = 'p_lestersbed_s', price = 1800 },
                { model = 'apa_mp_h_bed_with_table_02', price = 5000 },
                { model = 'apa_mp_h_bed_double_08', price = 3000 },
                { model = 'apa_mp_h_bed_double_09', price = 3000 },
                { model = 'p_mbbed_s', price = 4500 },
                { model = 'apa_mp_h_yacht_bed_01', price = 4000 },
                { model = 'apa_mp_h_yacht_bed_02', price = 4000 },
                { model = 'hei_heist_bed_double_08', price = 3000 },
                { model = 'ex_prop_exec_bed_01', price = 1200 },
                { model = 'v_res_msonbed_s', price = 1200 },
                { model = 'gr_prop_bunker_bed_01', price = 800 },
                { model = 'bkr_prop_biker_campbed_01', price = 300 },
                { model = 'apa_mp_h_bed_wide_05', price = 4500 },
                { model = 'v_res_tt_bedpillow', price = 100 },
                { model = 'v_res_mdbedtable', price = 350 },
                { model = 'apa_mp_h_bed_table_wide_12', price = 600 },
                { model = 'v_res_tre_bedsidetable', price = 250 },
                { model = 'v_res_tre_bedsidetableb', price = 250 },
                { model = 'v_res_mbbedtable', price = 500 },
            },
        },
        {
            id = 'schraenke', outdoor = false,
            items = {
                { model = 'prop_rub_cabinet01', price = 200 },
                { model = 'prop_rub_cabinet03', price = 250 },
                { model = 'v_res_tre_smallbookshelf', price = 400 },
                { model = 'v_res_cdstorage', price = 200 },
                { model = 'v_res_mddresser', price = 1000 },
                { model = 'v_res_mbdresser', price = 1500 },
                { model = 'prop_coathook_01', price = 150 },
                { model = 'sum_prop_ac_drinkglobe_01a', price = 2000 },
                { model = 'h4_prop_h4_chest_01a', price = 450 },
                { model = 'v_res_tre_wardrobe', price = 1200 },
                { model = 'v_res_m_armoire', price = 2500 },
                { model = 'prop_clothes_rail_01', price = 300 },
                { model = 'v_res_mdchest', price = 800 },
                { model = 'apa_mp_h_bed_chestdrawer_02', price = 900 },
                { model = 'hei_heist_bed_chestdrawer_04', price = 900 },
                { model = 'v_ret_fh_shelf_02', price = 400 },
                { model = 'apa_mp_h_str_shelffreel_01', price = 1200 },
                { model = 'v_res_tre_storageunit', price = 500 },
                { model = 'prop_cabinet_01', price = 600 },
                { model = 'v_res_cabinet', price = 600 },
                { model = 'v_res_msoncabinet', price = 700 },
                { model = 'v_res_mcupboard', price = 1000 },
                { model = 'apa_mp_h_str_sideboards_02', price = 900 },
                { model = 'v_med_p_sideboard', price = 1200 },
                { model = 'hei_heist_str_sideboardl_03', price = 1800 },
                { model = 'hei_heist_str_sideboardl_04', price = 1500 },
                { model = 'apa_mp_h_str_sideboardl_13', price = 1800 },
                { model = 'v_res_tre_sideboard', price = 600 },
                { model = 'v_res_fh_sidebrddine', price = 1500 },
                { model = 'apa_mp_h_str_sideboardl_06', price = 1500 },
                { model = 'apa_mp_h_str_sideboards_01', price = 900 },
                { model = 'v_res_fh_sidebrdlngb', price = 1800 },
                { model = 'apa_mp_h_str_sideboardm_02', price = 1200 },
                { model = 'hei_heist_str_sideboardl_05', price = 1800 },
                { model = 'p_cs_locker_01', price = 500 },
                { model = 'bkr_prop_biker_garage_locker_01', price = 500 },
                { model = 'apa_mp_h_str_shelffloorm_02', price = 900 },
                { model = 'prop_ld_int_safe_01', price = 3000 },
                { model = 'p_v_43_safe_s', price = 2000 },
                { model = 'h4_prop_h4_safe_01a', price = 5000 },
                { model = 'prop_devin_box_closed', price = 400 },
                { model = 'prop_tv_cabinet_03', price = 800 },
                { model = 'prop_tv_cabinet_05', price = 600 },
                { model = 'prop_tv_cabinet_04', price = 700 },
                { model = 'v_res_tre_tvstand', price = 400 },
                { model = 'v_res_tre_tvstand_tall', price = 450 },
                { model = 'prop_disp_cabinet_01', price = 900 },
                { model = 'v_ret_fh_displayc', price = 1200 },
                { model = 'apa_mp_h_str_shelfwallm_01', price = 500 },
                { model = 'v_res_j_magrack', price = 150 },
            },
        },
        {
            id = 'kueche', outdoor = false,
            items = {
                { model = 'prop_bar_fridge_01', price = 1500 },
                { model = 'prop_bar_fridge_02', price = 1000 },
                { model = 'prop_bar_beerfridge_01', price = 1500 },
                { model = 'v_ret_fh_fry02', price = 100 },
                { model = 'ex_p_ex_decanter_02_s', price = 200 },
                { model = 'prop_kitch_juicer', price = 200 },
                { model = 'prop_chip_fryer', price = 1200 },
                { model = 'apa_mp_h_acc_drink_tray_02', price = 200 },
                { model = 'prop_glass_stack_01', price = 100 },
                { model = 'prop_pitcher_01', price = 100 },
                { model = 'prop_cooker_03', price = 1800 },
                { model = 'v_res_mmug', price = 100 },
                { model = 'v_res_fa_potcof', price = 100 },
                { model = 'prop_coffee_mac_01', price = 1200 },
                { model = 'apa_mp_h_acc_coffeemachine_01', price = 300 },
                { model = 'prop_ceramic_jug_cork', price = 150 },
                { model = 'v_res_ovenhobmod', price = 2500 },
                { model = 'v_ret_fh_pot01', price = 100 },
                { model = 'prop_kitch_pot_lrg', price = 100 },
                { model = 'prop_kitch_pot_sm', price = 100 },
                { model = 'prop_foodprocess_01', price = 250 },
                { model = 'prop_sink_04', price = 800 },
                { model = 'prop_utensil', price = 100 },
                { model = 'prop_fridge_01', price = 1500 },
                { model = 'v_res_fridgemoda', price = 3500 },
                { model = 'v_res_fridgemodsml', price = 2500 },
                { model = 'v_res_tre_fridge', price = 1000 },
                { model = 'prop_trailr_fridge', price = 1200 },
                { model = 'prop_knife_stand', price = 100 },
                { model = 'v_res_mkniferack', price = 100 },
                { model = 'prop_micro_04', price = 300 },
                { model = 'prop_microwave_1', price = 350 },
                { model = 'prop_micro_01', price = 300 },
                { model = 'v_med_cor_minifridge', price = 500 },
                { model = 'v_res_tre_mixer', price = 150 },
                { model = 'prop_bin_11a', price = 150 },
                { model = 'hei_heist_kit_bin_01', price = 250 },
                { model = 'v_res_fh_fruitbowl', price = 150 },
                { model = 'prop_juice_dispenser', price = 400 },
                { model = 'v_res_mbowl', price = 100 },
                { model = 'v_res_fa_chopbrd', price = 100 },
                { model = 'prop_cs_silver_tray', price = 150 },
                { model = 'prop_slush_dispenser', price = 800 },
                { model = 'prop_bar_sink_01', price = 800 },
                { model = 'v_res_r_teapot', price = 150 },
                { model = 'prop_tea_trolly', price = 400 },
                { model = 'v_res_tt_platepile', price = 100 },
                { model = 'prop_cs_toaster', price = 100 },
                { model = 'prop_pot_rack', price = 400 },
                { model = 'apa_mp_h_acc_jar_02', price = 100 },
                { model = 'prop_cs_kettle_01', price = 100 },
                { model = 'prop_kettle_01', price = 100 },
                { model = 'prop_whiskey_glasses', price = 100 },
                { model = 'prop_bar_pump_01', price = 800 },
            },
        },
        {
            id = 'bad', outdoor = false,
            items = {
                { model = 'v_res_mbsink', price = 700 },
                { model = 'v_res_mbtowel', price = 100 },
                { model = 'v_res_mbath', price = 2500 },
                { model = 'apa_mp_h_bathtub_01', price = 2500 },
                { model = 'v_res_mbbin', price = 100 },
                { model = 'prop_cs_ironing_board', price = 150 },
                { model = 'prop_shower_rack_01', price = 100 },
                { model = 'prop_toilet_soap_03', price = 100 },
                { model = 'prop_handdry_01', price = 300 },
                { model = 'prop_ftowel_01', price = 150 },
                { model = 'prop_towel2_01', price = 100 },
                { model = 'prop_tint_towel', price = 100 },
                { model = 'prop_towel_01', price = 100 },
                { model = 'prop_towel_rail_02', price = 150 },
                { model = 'prop_towel_shelf_01', price = 200 },
                { model = 'prop_towel_rail_01', price = 150 },
                { model = 'v_res_r_perfume', price = 150 },
                { model = 'v_res_r_bublbath', price = 100 },
                { model = 'prop_soap_disp_01', price = 100 },
                { model = 'prop_toilet_soap_01', price = 100 },
                { model = 'prop_toilet_shamp_01', price = 100 },
                { model = 'p_int_jewel_mirror', price = 300 },
                { model = 'prop_sink_06', price = 600 },
                { model = 'v_res_tissues', price = 100 },
                { model = 'prop_toilet_02', price = 800 },
                { model = 'prop_ld_toilet_01', price = 200 },
                { model = 'prop_toilet_01', price = 600 },
                { model = 'prop_toilet_brush_01', price = 100 },
                { model = 'prop_toilet_roll_02', price = 100 },
                { model = 'prop_toilet_roll_01', price = 100 },
                { model = 'prop_sink_02', price = 500 },
                { model = 'prop_sink_05', price = 500 },
                { model = 'prop_washing_basket_01', price = 100 },
                { model = 'v_res_fh_laundrybasket', price = 150 },
                { model = 'v_ret_fh_dryer', price = 1200 },
                { model = 'prop_clothes_tub_01', price = 100 },
                { model = 'prop_washer_02', price = 900 },
                { model = 'prop_washer_01', price = 500 },
                { model = 'v_ret_fh_washmach', price = 1500 },
                { model = 'prop_washer_03', price = 900 },
            },
        },
        {
            id = 'elektronik', outdoor = false,
            items = {
                { model = 'bkr_prop_weed_fan_floor_01a', price = 200 },
                { model = 'prop_boombox_01', price = 300 },
                { model = 'v_club_roc_cab1', price = 900 },
                { model = 'ba_prop_battle_club_speaker_large', price = 1200 },
                { model = 'ba_prop_battle_club_speaker_small', price = 600 },
                { model = 'v_res_mountedprojector', price = 800 },
                { model = 'h4_prop_battle_dj_stand', price = 2500 },
                { model = 'prop_dj_deck_02', price = 2500 },
                { model = 'prop_cs_dvd_player', price = 250 },
                { model = 'prop_elec_heater_01', price = 250 },
                -- { model = 'prop_tv_stand_01', price = 700 }, -- not an rtx_tv TV
                -- { model = 'xm_prop_x17_tv_stand_01a', price = 1800 }, -- not an rtx_tv TV
                -- { model = 'xm_prop_x17_tv_ceiling_01', price = 1500 }, -- not an rtx_tv TV
                -- { model = 'apa_mp_h_str_avunitm_03', price = 4000 }, -- not an rtx_tv TV
                { model = 'prop_trev_tv_01', price = 300 },
                { model = 'des_tvsmash_start', price = 1500 },
                -- { model = 'xm_prop_x17_tv_flat_01', price = 2000 }, -- not an rtx_tv TV
                { model = 'ex_prop_ex_tv_flat_01', price = 3000 },
                { model = 'prop_tv_flat_michael', price = 2500 },
                { model = 'prop_ghettoblast_01', price = 250 },
                { model = 'apa_mp_h_str_avunits_01', price = 3500 },
                { model = 'v_ret_fh_radiator', price = 300 },
                { model = 'prop_hifi_01', price = 600 },
                { model = 'prop_tapeplayer_01', price = 200 },
                { model = 'prop_speaker_01', price = 450 },
                { model = 'prop_speaker_05', price = 250 },
                { model = 'prop_speaker_06', price = 450 },
                { model = 'prop_speaker_07', price = 600 },
                { model = 'v_res_fh_speakerdock', price = 300 },
                { model = 'v_ilev_fos_mic', price = 250 },
                { model = 'prop_mp3_dock', price = 200 },
                { model = 'v_ilev_mm_screen', price = 1000 },
                { model = 'prop_radio_01', price = 150 },
                { model = 'prop_portable_hifi_01', price = 150 },
                { model = 'v_res_fa_radioalrm', price = 100 },
                -- { model = 'v_ret_gc_tv', price = 300 }, -- not an rtx_tv TV
                { model = 'prop_tv_01', price = 300 },
                { model = 'prop_tv_03', price = 350 },
                { model = 'prop_tv_06', price = 300 },
                -- { model = 'prop_cs_tv_stand', price = 500 }, -- not an rtx_tv TV
                { model = 'prop_console_01', price = 500 },
                { model = 'v_res_fh_speaker', price = 600 },
                { model = 'v_res_vacuum', price = 250 },
                { model = 'sf_prop_sf_speaker_l_01a', price = 500 },
                { model = 'sf_prop_sf_mic_rec_01b', price = 400 },
                { model = 'v_res_fa_fan', price = 150 },
                { model = 'v_res_fh_towerfan', price = 300 },
                { model = 'apa_mp_h_str_avunitl_04', price = 5000 },
                -- { model = 'apa_mp_h_str_avunitm_01', price = 4000 }, -- not an rtx_tv TV
                { model = 'hei_heist_str_avunitl_01', price = 6000 },
                { model = 'hei_heist_str_avunits_01', price = 4000 },
                { model = 'apa_mp_h_str_avunitl_01_b', price = 6000 },
                { model = 'v_ret_gc_fan', price = 200 },
                { model = 'prop_amp_01', price = 400 },
                { model = 'prop_vcr_01', price = 200 },
                { model = 'prop_tv_flat_01', price = 2500 },
                { model = 'prop_tv_flat_03', price = 1200 },
                { model = 'prop_tv_flat_02', price = 1800 },
            },
        },
        {
            id = 'lampen', outdoor = false,
            items = {
                { model = 'prop_worklight_01a', price = 350, light = 'floor' },
                { model = 'xm_base_cia_lamp_ceiling_01', price = 500, light = 'ceiling' },
                { model = 'ch_prop_ch_lamp_ceiling_02a', price = 300, light = 'ceiling' },
                { model = 'apa_mp_h_ceiling_light_01', price = 300, light = 'ceiling' },
                { model = 'apa_mp_h_ceiling_light_02', price = 400, light = 'ceiling' },
                { model = 'bkr_prop_biker_ceiling_fan_base', price = 600, light = 'ceiling' },
                { model = 'vw_prop_casino_art_lampf_01a', price = 2500, light = 'floor' },
                { model = 'vw_prop_casino_art_lampm_01a', price = 2500, light = 'floor' },
                { model = 'prop_barebulb_01', price = 100, light = 'ceiling' },
                { model = 'prop_cd_lamp', price = 150, light = 'table' },
                { model = 'm23_2_prop_m32_lights_small_01a', price = 200, light = 'ceiling' },
                { model = 'apa_mp_h_lit_lamptablenight_16', price = 200, light = 'table' },
                { model = 'v_res_mdbedlamp', price = 200, light = 'table' },
                { model = 'apa_mp_h_lit_lamptable_17', price = 300, light = 'table' },
                { model = 'apa_mp_h_lit_lamptable_005', price = 250, light = 'table' },
                { model = 'apa_mp_h_lampbulb_multiple_a', price = 500, light = 'ceiling' },
                { model = 'hei_heist_lit_lightpendant_02', price = 500, light = 'ceiling' },
                { model = 'apa_mp_h_lit_lightpendant_05', price = 450, light = 'ceiling' },
                { model = 'apa_mp_h_lit_lightpendant_01', price = 450, light = 'ceiling' },
                { model = 'hei_heist_lit_lightpendant_003', price = 450, light = 'ceiling' },
                { model = 'apa_mp_h_floorlamp_a', price = 500, light = 'floor' },
                { model = 'bkr_prop_fakeid_desklamp_01a', price = 200, light = 'table' },
                { model = 'v_res_desklamp', price = 200, light = 'table' },
                { model = 'hei_prop_hei_bnk_lamp_02', price = 250, light = 'table' },
                { model = 'apa_mp_h_lit_lamptable_14', price = 250, light = 'table' },
                { model = 'xm_prop_base_tripod_lampa', price = 350, light = 'floor' },
                { model = 'v_med_p_floorlamp', price = 400, light = 'floor' },
                { model = 'apa_mp_h_lit_floorlamp_01', price = 450, light = 'floor' },
                { model = 'apa_mp_h_lit_floorlamp_17', price = 400, light = 'floor' },
                { model = 'v_res_fh_floorlamp', price = 600, light = 'floor' },
                { model = 'xm_base_cia_lamp_floor_01a', price = 400, light = 'floor' },
                { model = 'apa_mp_h_lit_floorlamp_10', price = 550, light = 'floor' },
                { model = 'apa_mp_h_lit_floorlamp_06', price = 400, light = 'floor' },
                { model = 'apa_mp_h_lit_floorlampnight_07', price = 400, light = 'floor' },
                { model = 'v_res_tre_talllamp', price = 300, light = 'floor' },
                { model = 'v_res_m_lampstand', price = 500, light = 'floor' },
                { model = 'apa_mp_h_lit_floorlampnight_14', price = 450, light = 'floor' },
                { model = 'apa_mp_h_floor_lamp_int_08', price = 400, light = 'floor' },
                { model = 'apa_mp_h_floorlamp_b', price = 450, light = 'floor' },
                { model = 'hei_heist_lit_floorlamp_02', price = 450, light = 'floor' },
                { model = 'apa_mp_h_lit_floorlamp_13', price = 450, light = 'floor' },
                { model = 'prop_studio_light_01', price = 500, light = 'floor' },
                { model = 'apa_mp_h_yacht_table_lamp_02', price = 300, light = 'table' },
                { model = 'v_res_fa_lamp1on', price = 200, light = 'table' },
                { model = 'v_ilev_fh_lampa_on', price = 350, light = 'table' },
                { model = 'apa_mp_h_yacht_table_lamp_01', price = 300, light = 'table' },
                { model = 'v_res_m_lamptbl', price = 350, light = 'table' },
                { model = 'v_res_mtblelampmod', price = 350, light = 'table' },
                { model = 'v_res_j_tablelamp1', price = 150, light = 'table' },
                { model = 'ch_prop_ch_lamp_01', price = 300, light = 'table' },
                { model = 'apa_mp_h_lit_lamptable_02', price = 250, light = 'table' },
                { model = 'apa_mp_h_lit_lamptable_21', price = 300, light = 'table' },
                { model = 'hei_prop_hei_bnk_lamp_01', price = 300, light = 'wall' },
                { model = 'prop_wall_light_01a', price = 250, light = 'wall' },
                { model = 'prop_wall_light_02a', price = 250, light = 'wall' },
                { model = 'prop_wall_light_03a', price = 250, light = 'wall' },
                { model = 'prop_wall_light_05a', price = 250, light = 'wall' },
                { model = 'v_ret_fh_walllighton', price = 300, light = 'wall' },
                { model = 'prop_wall_light_05c', price = 300, light = 'wall' },
                { model = 'prop_oldlight_01b', price = 300, light = 'wall' },
            },
        },
        {
            id = 'deko', outdoor = false,
            items = {
                { model = 'v_ret_fh_ashtray', price = 150 },
                { model = 'prop_ashtray_01', price = 100 },
                { model = 'vw_prop_casino_art_car_01a', price = 1500 },
                { model = 'vw_prop_casino_art_car_02a', price = 1500 },
                { model = 'apa_mp_h_acc_candles_06', price = 200 },
                { model = 'v_res_mbronzvase', price = 600 },
                { model = 'prop_cs_book_01', price = 100 },
                { model = 'v_ret_ta_book1', price = 100 },
                { model = 'vw_prop_book_stack_01a', price = 200 },
                { model = 'vw_prop_book_stack_02a', price = 200 },
                { model = 'vw_prop_book_stack_03a', price = 200 },
                { model = 'v_res_mvasechinese', price = 900 },
                { model = 'sum_prop_ac_sarcophagus_01a', price = 4000 },
                { model = 'reh_prop_reh_skeleton_01a', price = 800 },
                { model = 'apa_mp_h_acc_dec_head_01', price = 600 },
                { model = 'v_res_sculpt_dec', price = 500 },
                { model = 'v_res_sculpt_decd', price = 500 },
                { model = 'apa_mp_h_acc_dec_plate_01', price = 350 },
                { model = 'vw_prop_casino_art_vase_01a', price = 1200 },
                { model = 'vw_prop_casino_art_vase_02a', price = 1200 },
                { model = 'vw_prop_casino_art_vase_03a', price = 1200 },
                { model = 'vw_prop_casino_art_vase_04a', price = 1200 },
                { model = 'apa_mp_h_acc_scent_sticks_01', price = 150 },
                { model = 'vw_prop_casino_art_statue_04a', price = 3000 },
                { model = 'apa_mp_h_acc_vase_04', price = 450 },
                { model = 'vw_prop_casino_art_figurines_01a', price = 600 },
                { model = 'sf_prop_sf_art_dog_01b', price = 3500 },
                { model = 'sf_prop_sf_art_dog_01a', price = 3000 },
                { model = 'vw_prop_casino_art_dog_01a', price = 1500 },
                { model = 'apa_mp_h_acc_bowl_ceramic_01', price = 250 },
                { model = 'v_res_fa_candle01', price = 100 },
                { model = 'prop_mem_candle_04', price = 100 },
                { model = 'apa_mp_h_acc_candles_04', price = 200 },
                { model = 'v_res_m_candle', price = 150 },
                { model = 'v_res_m_candlelrg', price = 200 },
                { model = 'apa_mp_h_acc_candles_01', price = 150 },
                { model = 'apa_mp_h_acc_candles_02', price = 200 },
                { model = 'prop_mem_candle_combo', price = 200 },
                { model = 'h4_prop_h4_pillow_03a', price = 100 },
                { model = 'h4_prop_h4_pillow_01a', price = 150 },
                { model = 'vw_prop_casino_art_head_01c', price = 2500 },
                { model = 'vw_prop_casino_art_head_01a', price = 2000 },
                { model = 'vw_prop_miniature_yacht_01a', price = 1500 },
                { model = 'vw_prop_miniature_yacht_01c', price = 2500 },
                { model = 'vw_prop_art_pug_03a', price = 2000 },
                { model = 'vw_prop_art_pug_01a', price = 1500 },
                { model = 'v_res_fh_bedsideclock', price = 150 },
                { model = 'vw_prop_casino_art_panther_01c', price = 3000 },
                { model = 'vw_prop_casino_art_panther_01a', price = 2500 },
                { model = 'vw_prop_casino_art_horse_01b', price = 3000 },
                { model = 'vw_prop_casino_art_horse_01a', price = 2500 },
                { model = 'ba_prop_battle_trophy_battler', price = 500 },
                { model = 'ch_prop_ch_trophy_racer_01a', price = 500 },
                { model = 'ba_prop_battle_trophy_no1', price = 600 },
                { model = 'v_res_r_figflamenco', price = 200 },
                { model = 'v_res_r_figcat', price = 200 },
                { model = 'v_res_r_fighorse', price = 200 },
                { model = 'v_res_r_figdancer', price = 200 },
                { model = 'vw_prop_casino_art_skull_01a', price = 2500 },
                { model = 'vw_prop_casino_art_skull_03a', price = 2500 },
                { model = 'v_res_jewelbox', price = 250 },
                { model = 'apa_mp_h_acc_box_trinket_01', price = 200 },
                { model = 'vw_prop_art_wings_01a', price = 5000 },
                { model = 'vw_prop_art_wings_01b', price = 4500 },
                { model = 'apa_mp_h_acc_dec_sculpt_01', price = 600 },
                { model = 'apa_mp_h_acc_dec_sculpt_02', price = 700 },
                { model = 'v_res_fh_sculptmod', price = 900 },
                { model = 'v_res_tre_cushiona', price = 100 },
                { model = 'v_res_tre_cushionb', price = 100 },
                { model = 'v_ilev_m_sofacushion', price = 150 },
                { model = 'ex_office_citymodel_01', price = 2500 },
                { model = 'v_res_m_statue', price = 1200 },
                { model = 'hei_prop_hei_bust_01', price = 1500 },
                { model = 'hei_heist_acc_tray_01', price = 400 },
                { model = 'prop_mem_candle_01', price = 100 },
                { model = 'v_club_vusnaketank', price = 2500 },
                { model = 'v_ret_ta_skull', price = 300 },
                { model = 'prop_garden_dreamcatch_01', price = 150 },
                { model = 'v_res_cherubvase', price = 500 },
                { model = 'apa_mp_h_acc_vase_01', price = 300 },
                { model = 'apa_mp_h_acc_vase_06', price = 400 },
                { model = 'apa_mp_h_acc_vase_02', price = 500 },
                { model = 'ex_mp_h_acc_vase_05', price = 450 },
                { model = 'v_res_mbowlornate', price = 350 },
                { model = 'v_res_m_urn', price = 500 },
                { model = 'sf_prop_sf_art_box_cig_01a', price = 300 },
            },
        },
        -- Event rewards: a line with reward = true is only a reward, not for sale - the build mode does not show it
        -- in the catalogue, the server refuses the purchase. Handed out through
        -- exports.te_housing:GrantHouseProp(houseId, model, amount) or /givehouseprop. Price 0: nothing is paid back
        -- on selling. Example: { model = 'my_event_prop', price = 0, reward = true } (models from a streamed prop
        -- resource need that resource running).
        {
            id = 'weihnachten', outdoor = false,
            items = {
                { model = 'xm_prop_x17_xmas_tree_int', price = 500 },
            },
        },
        {
            id = 'wand', outdoor = false,
            items = {
                { model = 'ex_mp_h_acc_artwallm_02', price = 900 },
                { model = 'ex_p_h_acc_artwallm_01', price = 900 },
                { model = 'ex_p_h_acc_artwallm_03', price = 900 },
                { model = 'apa_p_h_acc_artwalll_02', price = 1200 },
                { model = 'apa_p_h_acc_artwalll_03', price = 1200 },
                { model = 'ex_p_h_acc_artwalll_01', price = 1200 },
                { model = 'v_ilev_trev_pictureframe', price = 100 },
                { model = 'prop_cs_photoframe_01', price = 150 },
                { model = 'prop_dart_bd_01', price = 200 },
                { model = 'prop_dart_bd_cab_01', price = 350 },
                { model = 'sf_prop_sf_art_s_board_01a', price = 800 },
                { model = 'sf_prop_sf_art_s_board_02a', price = 800 },
                { model = 'ch_prop_vault_painting_01a', price = 2000 },
                { model = 'ch_prop_vault_painting_01b', price = 2000 },
                { model = 'ch_prop_vault_painting_01c', price = 2000 },
                { model = 'ch_prop_vault_painting_01d', price = 2000 },
                { model = 'ch_prop_vault_painting_01e', price = 2000 },
                { model = 'ch_prop_vault_painting_01f', price = 2000 },
                { model = 'apa_mp_h_acc_artwalll_03', price = 1200 },
                { model = 'apa_mp_h_acc_artwallm_03', price = 900 },
                { model = 'apa_mp_h_acc_artwallm_02', price = 900 },
                { model = 'apa_mp_h_acc_artwalll_02', price = 1200 },
                { model = 'apa_mp_h_acc_artwalll_01', price = 1200 },
                { model = 'ch_prop_ch_wallart_08a', price = 400 },
                { model = 'ch_prop_ch_wallart_02a', price = 400 },
                { model = 'ch_prop_ch_wallart_03a', price = 400 },
                { model = 'sum_prop_ac_qub3d_poster_01a', price = 400 },
                { model = 'ch_prop_ch_wallart_09a', price = 400 },
                { model = 'ch_prop_ch_wallart_01a', price = 400 },
                { model = 'hei_heist_acc_artgolddisc_01', price = 1500 },
                { model = 'hei_heist_acc_artgolddisc_02', price = 1500 },
                { model = 'vw_prop_casino_art_deer_01a', price = 1500 },
                { model = 'vw_prop_vw_wallart_01a', price = 500 },
                { model = 'vw_prop_vw_wallart_02a', price = 500 },
                { model = 'vw_prop_vw_wallart_03a', price = 500 },
                { model = 'vw_prop_vw_wallart_15a', price = 500 },
                { model = 'vw_prop_vw_wallart_26a', price = 500 },
                { model = 'vw_prop_vw_wallart_30a', price = 500 },
                { model = 'vw_prop_vw_wallart_76a', price = 600 },
                { model = 'vw_prop_vw_wallart_88a', price = 500 },
                { model = 'vw_prop_vw_wallart_71a', price = 500 },
                { model = 'h4_prop_h4_painting_01a', price = 2500 },
                { model = 'h4_prop_h4_painting_01b', price = 2500 },
                { model = 'h4_prop_h4_painting_01c', price = 2500 },
                { model = 'h4_prop_h4_painting_01d', price = 2500 },
                { model = 'h4_prop_h4_painting_01e', price = 2500 },
                { model = 'h4_prop_h4_painting_01f', price = 2500 },
                { model = 'prop_cork_board', price = 150 },
                { model = 'sf_prop_sf_lp_plaque_01a', price = 1200 },
                { model = 'vw_prop_vw_wallart_34a', price = 900 },
                { model = 'hei_heist_acc_artwalll_01', price = 1200 },
                { model = 'v_ret_mirror', price = 400 },
                { model = 'v_ret_gc_clock', price = 200 },
                { model = 'prop_v_15_cars_clock', price = 250 },
                { model = 'prop_v_5_bclock', price = 300 },
            },
        },
        {
            id = 'teppiche', outdoor = false,
            items = {
                { model = 'hei_heist_acc_rughidel_01', price = 1500 },
                { model = 'm25_2_prop_m52_rug_round_01a', price = 800 },
                { model = 'm25_2_prop_m52_rug_round_01b', price = 800 },
                { model = 'm25_2_prop_m52_rug_round_02a', price = 800 },
                { model = 'm25_2_prop_m52_rug_round_02b', price = 800 },
                { model = 'sum_prop_ac_tigerrug_01a', price = 3500 },
                { model = 'apa_mp_h_acc_rugwools_03', price = 500 },
                { model = 'hei_heist_acc_rugwooll_03', price = 900 },
                { model = 'hei_heist_acc_rugwooll_02', price = 900 },
                { model = 'apa_mp_h_acc_rugwooll_04', price = 900 },
                { model = 'ex_mp_h_acc_rugwoolm_04', price = 700 },
                { model = 'apa_mp_h_acc_rugwoolm_02', price = 700 },
                { model = 'apa_mp_h_acc_rugwoolm_03', price = 700 },
                { model = 'hei_heist_acc_rugwooll_01', price = 900 },
                { model = 'apa_mp_h_acc_rugwools_01', price = 500 },
                { model = 'apa_mp_h_acc_rugwoolm_04', price = 700 },
                { model = 'apa_mp_h_acc_rugwooll_03', price = 900 },
                { model = 'apa_mp_h_acc_rugwoolm_01', price = 700 },
            },
        },
        {
            id = 'pflanzen', outdoor = false,
            items = {
                { model = 'v_res_m_bananaplant', price = 450, plant = true },
                { model = 'vw_prop_casino_art_plant_06a', price = 600, plant = true },
                { model = 'prop_pot_plant_02a', price = 250, plant = true },
                { model = 'apa_mp_h_acc_vase_flowers_04', price = 250, plant = true },
                { model = 'apa_mp_h_acc_vase_flowers_02', price = 250, plant = true },
                { model = 'sf_mp_h_acc_vase_flowers_01', price = 300, plant = true },
                { model = 'v_res_fh_flowersa', price = 300, plant = true },
                { model = 'v_ret_j_flowerdisp', price = 300, plant = true },
                { model = 'prop_windowbox_b', price = 200, plant = true },
                { model = 'prop_plant_interior_05a', price = 300, plant = true },
                { model = 'hei_heist_acc_flowers_01', price = 250, plant = true },
                { model = 'v_res_mflowers', price = 300, plant = true },
                { model = 'v_res_mplanttongue', price = 300, plant = true },
                { model = 'v_corp_bombplant', price = 300, plant = true },
                { model = 'prop_fib_plant_01', price = 350, plant = true },
                { model = 'vw_prop_casino_art_plant_02a', price = 600, plant = true },
                { model = 'vw_prop_casino_art_plant_07a', price = 600, plant = true },
                { model = 'prop_bush_ivy_01_pot', price = 250, plant = true },
                { model = 'vw_prop_casino_art_plant_01a', price = 600, plant = true },
                { model = 'v_res_rubberplant', price = 350, plant = true },
                { model = 'prop_pot_plant_6a', price = 250, plant = true },
                { model = 'vw_prop_casino_art_plant_10a', price = 450, plant = true },
                { model = 'vw_prop_flowers_potted_03a', price = 350, plant = true },
                { model = 'v_ret_ps_flowers_02', price = 350, plant = true },
                { model = 'apa_mp_h_acc_vase_flowers_01', price = 300, plant = true },
                { model = 'vw_prop_flowers_potted_01a', price = 400, plant = true },
                { model = 'prop_pot_plant_05c', price = 250, plant = true },
                { model = 'v_med_p_planter', price = 400, plant = true },
                { model = 'vw_prop_flowers_vase_02a', price = 300, plant = true },
                { model = 'v_res_rosevase', price = 250, plant = true },
                { model = 'vw_prop_casino_art_plant_08a', price = 600, plant = true },
                { model = 'vw_prop_casino_art_plant_05a', price = 500, plant = true },
                { model = 'prop_pot_plant_01a', price = 200, plant = true },
                { model = 'prop_pot_plant_01b', price = 200, plant = true },
                { model = 'prop_pot_plant_01c', price = 200, plant = true },
                { model = 'prop_pot_plant_03b', price = 200, plant = true },
                { model = 'prop_pot_plant_05a', price = 200, plant = true },
                { model = 'p_int_jewel_plant_01', price = 350, plant = true },
                { model = 'h4_prop_int_plants_01a', price = 350, plant = true },
                { model = 'h4_prop_int_plants_01b', price = 350, plant = true },
                { model = 'h4_prop_int_plants_02', price = 350, plant = true },
                { model = 'h4_prop_int_plants_03', price = 350, plant = true },
                { model = 'vw_prop_flowers_vase_03a', price = 300, plant = true },
                { model = 'vw_prop_flowers_vase_01a', price = 300, plant = true },
                { model = 'v_res_tre_tree', price = 350, plant = true },
                { model = 'apa_mp_h_acc_plant_palm_01', price = 400, plant = true },
                { model = 'prop_fbibombplant', price = 350, plant = true },
                { model = 'v_res_m_palmstairs', price = 500, plant = true },
                { model = 'prop_plant_int_01a', price = 250, plant = true },
                { model = 'prop_plant_int_01b', price = 250, plant = true },
                { model = 'prop_plant_int_02a', price = 250, plant = true },
                { model = 'prop_plant_int_03a', price = 250, plant = true },
                { model = 'prop_plant_int_04a', price = 250, plant = true },
                { model = 'apa_mp_h_acc_plant_tall_01', price = 350, plant = true },
                { model = 'vw_prop_casino_art_plant_04a', price = 600, plant = true },
            },
        },
        {
            id = 'garten', outdoor = true,
            items = {
                { model = 'prop_old_deck_chair', price = 150 },
                { model = 'prop_garden_edging_01', price = 150 },
                { model = 'prop_patio_lounger1_table', price = 250 },
                { model = 'prop_letterbox_01', price = 200 },
                { model = 'prop_letterbox_02', price = 200 },
                { model = 'prop_skid_chair_02', price = 100 },
                { model = 'prop_skid_chair_01', price = 100 },
                { model = 'prop_flamingo', price = 150 },
                { model = 'prop_flagpole_2a', price = 600 },
                { model = 'prop_rock_4_c', price = 300 },
                { model = 'prop_rock_5_a', price = 250 },
                { model = 'prop_flag_german_s', price = 300 },
                { model = 'prop_flag_eu_s', price = 300 },
                { model = 'prop_flag_uk_s', price = 300 },
                { model = 'prop_flag_sa_s', price = 300 },
                { model = 'prop_flag_us_s', price = 300 },
                { model = 'prop_fountain1', price = 4000 },
                { model = 'prop_fountain2', price = 3000 },
                { model = 'prop_tool_rake', price = 100 },
                { model = 'prop_hose_1', price = 150 },
                { model = 'prop_table_03_chr', price = 100 },
                { model = 'prop_table_03b', price = 250 },
                { model = 'prop_table_03', price = 250 },
                { model = 'prop_gnome1', price = 150 },
                { model = 'prop_gnome2', price = 150 },
                { model = 'prop_bbq_3', price = 1500 },
                { model = 'prop_wateringcan', price = 100 },
                { model = 'prop_bbq_1', price = 800 },
                { model = 'prop_bbq_2', price = 300 },
                { model = 'prop_bbq_4', price = 600 },
                { model = 'prop_hedge_trimmer_01', price = 300 },
                { model = 'prop_patio_heater_01', price = 900 },
                { model = 'prop_doghouse_01', price = 600 },
                { model = 'sf_prop_sf_chophse_01a', price = 800 },
                { model = 'prop_garden_zapper_01', price = 250 },
                { model = 'prop_coolbox_01', price = 150 },
                { model = 'prop_beach_fire', price = 300 },
                { model = 'prop_leaf_blower_01', price = 350 },
                { model = 'prop_beach_lilo_01', price = 150 },
                { model = 'hei_prop_yah_seat_01', price = 900 },
                { model = 'prop_bench_01a', price = 400 },
                { model = 'prop_bench_02', price = 400 },
                { model = 'prop_bench_03', price = 400 },
                { model = 'prop_bench_04', price = 400 },
                { model = 'prop_gazebo_01', price = 3500 },
                { model = 'prop_gazebo_02', price = 3500 },
                { model = 'prop_ld_planter1a', price = 450 },
                { model = 'prop_ld_planter1b', price = 450 },
                { model = 'prop_ld_planter2a', price = 450 },
                { model = 'prop_ld_dstplanter_01', price = 600 },
                { model = 'prop_picnictable_01', price = 500 },
                { model = 'prop_yacht_seat_02', price = 900 },
                { model = 'prop_yaught_chair_01', price = 500 },
                { model = 'prop_yacht_seat_01', price = 500 },
                { model = 'prop_poolskimmer', price = 150 },
                { model = 'prop_lawnmower_01', price = 900 },
                { model = 'prop_sprink_park_01', price = 200 },
                { model = 'prop_stickbfly', price = 100 },
                { model = 'prop_wheelbarrow01a', price = 250 },
                { model = 'prop_beach_ring_01', price = 100 },
                { model = 'prop_patio_lounger1b', price = 500 },
                { model = 'prop_patio_lounger1', price = 600 },
                { model = 'prop_yacht_lounger', price = 700 },
                { model = 'prop_patio_lounger_2', price = 500 },
                { model = 'prop_parasol_01', price = 350 },
                { model = 'prop_parasol_01_b', price = 350 },
                { model = 'prop_parasol_02', price = 350 },
                { model = 'prop_parasol_05', price = 350 },
                { model = 'prop_parasol_01_down', price = 350 },
                { model = 'prop_stoneshroom1', price = 200 },
                { model = 'prop_beach_parasol_01', price = 200 },
                { model = 'prop_beach_parasol_02', price = 200 },
                { model = 'prop_beach_parasol_03', price = 200 },
                { model = 'prop_beach_towel_01', price = 100 },
                { model = 'prop_beach_towel_02', price = 100 },
                { model = 'prop_chateau_chair_01', price = 350 },
                { model = 'prop_chateau_table_01', price = 600 },
                { model = 'prop_birdbath1', price = 500 },
                { model = 'prop_birdbath2', price = 500 },
                { model = 'prop_hottub2', price = 8000 },
                { model = 'prop_hot_tub_coverd', price = 7500 },
                { model = 'prop_windmill2', price = 200 },
                { model = 'prop_garden_chimes_01', price = 150 },
                { model = 'prop_skid_tent_01', price = 600 },
            },
        },
        {
            id = 'gartenpflanzen', outdoor = true,
            items = {
                { model = 'prop_agave_01', price = 300 },
                { model = 'prop_tree_maple_02', price = 2000 },
                { model = 'prop_aloevera_01', price = 300 },
                { model = 'prop_tree_log_01', price = 250 },
                { model = 'prop_tree_stump_01', price = 200 },
                { model = 'prop_tree_birch_01', price = 1500 },
                { model = 'prop_tree_birch_02', price = 1500 },
                { model = 'prop_plant_flower_01', price = 400 },
                { model = 'prop_plant_flower_02', price = 400 },
                { model = 'prop_plant_flower_03', price = 400 },
                { model = 'prop_bush_lrg_01', price = 600 },
                { model = 'prop_bush_lrg_02', price = 600 },
                { model = 'prop_bush_lrg_03', price = 600 },
                { model = 'prop_bush_med_01', price = 400 },
                { model = 'prop_bush_med_02', price = 400 },
                { model = 'prop_bush_med_03', price = 400 },
                { model = 'prop_bush_ivy_01_l', price = 200 },
                { model = 'prop_bush_ivy_02_1m', price = 200 },
                { model = 'prop_bush_ivy_02_2m', price = 300 },
                { model = 'prop_tree_oak_01', price = 2500 },
                { model = 'prop_tree_eng_oak_01', price = 3000 },
                { model = 'prop_tree_eucalip_01', price = 2500 },
                { model = 'prop_palm_fan_02_a', price = 2500 },
                { model = 'prop_palm_fan_03_a', price = 2500 },
                { model = 'prop_fan_palm_01a', price = 1000 },
                { model = 'prop_plant_fern_01a', price = 250 },
                { model = 'prop_plant_fern_02a', price = 350 },
                { model = 'prop_tree_lficus_02', price = 2000 },
                { model = 'prop_veg_grass_01_a', price = 200 },
                { model = 'prop_veg_grass_01_b', price = 200 },
                { model = 'prop_p_spider_01a', price = 250 },
                { model = 'prop_bush_neat_01', price = 500 },
                { model = 'prop_bush_neat_02', price = 500 },
                { model = 'prop_bush_neat_03', price = 500 },
                { model = 'prop_bush_neat_04', price = 500 },
                { model = 'prop_tree_jacada_01', price = 2500 },
                { model = 'prop_joshua_tree_01a', price = 1200 },
                { model = 'prop_joshua_tree_02a', price = 1200 },
                { model = 'prop_cactus_01a', price = 350 },
                { model = 'prop_cactus_01b', price = 350 },
                { model = 'prop_cactus_01c', price = 350 },
                { model = 'prop_cactus_02', price = 300 },
                { model = 'prop_cactus_03', price = 400 },
                { model = 'prop_tree_pine_01', price = 2000 },
                { model = 'prop_plant_clover_01', price = 300 },
                { model = 'prop_tree_olive_01', price = 2000 },
                { model = 'prop_plant_palm_01a', price = 700 },
                { model = 'prop_plant_palm_01b', price = 700 },
                { model = 'prop_palm_med_01a', price = 2000 },
                { model = 'prop_palm_sm_01a', price = 1500 },
                { model = 'prop_palm_huge_01a', price = 3000 },
                { model = 'prop_plant_paradise', price = 400 },
                { model = 'prop_plant_paradise_b', price = 400 },
                { model = 'prop_plant_group_01', price = 500 },
                { model = 'prop_plant_group_02', price = 500 },
                { model = 'prop_plant_group_03', price = 500 },
                { model = 'prop_cat_tail_01', price = 250 },
                { model = 'prop_bush_grape_01', price = 400 },
                { model = 'prop_plant_01a', price = 500 },
                { model = 'prop_tree_cedar_02', price = 2000 },
                { model = 'prop_tree_cedar_s_01', price = 1200 },
                { model = 'prop_bush_ornament_01', price = 500 },
                { model = 'prop_bush_ornament_02', price = 500 },
                { model = 'prop_bush_ornament_03', price = 500 },
                { model = 'prop_tree_cypress_01', price = 1800 },
            },
        },
        {
            id = 'zaeune', outdoor = true,
            items = {
                { model = 'prop_ld_balcfnc_01a', price = 300 },
                { model = 'prop_ld_balcfnc_02b', price = 300 },
                { model = 'prop_ld_balcfnc_03a', price = 300 },
                { model = 'm24_2_prop_am_fence_bamboo_sht', price = 250 },
                { model = 'm24_2_prop_am_fence_bamboo_lng', price = 450 },
                { model = 'm24_2_prop_am_fence_bamboo_med', price = 350 },
                { model = 'm24_2_prop_am_fence_bamboo_xl', price = 600 },
                { model = 'prop_fncply_01a', price = 150 },
                { model = 'prop_fncwood_09a', price = 250 },
                { model = 'prop_fncwood_12a', price = 250 },
                { model = 'prop_fncwood_14a', price = 250 },
                { model = 'prop_fncwood_17b', price = 250 },
                { model = 'prop_fncwood_19a', price = 250 },
                { model = 'prop_fncres_01a', price = 250 },
                { model = 'prop_fncres_02a', price = 250 },
                { model = 'prop_fncres_03a', price = 250 },
                { model = 'prop_fncres_04a', price = 250 },
                { model = 'prop_fncglass_01a', price = 500 },
                { model = 'prop_fncwood_01a', price = 200 },
                { model = 'prop_fncwood_01b', price = 200 },
                { model = 'prop_fncwood_02b', price = 200 },
                { model = 'prop_fncwood_04a', price = 200 },
                { model = 'prop_fncwood_07a', price = 200 },
                { model = 'prop_ch2_wdfence_01', price = 200 },
                { model = 'prop_fnclink_01a', price = 200 },
                { model = 'prop_fnclink_02a', price = 200 },
                { model = 'prop_fnclink_04a', price = 200 },
                { model = 'prop_fnclink_09a', price = 200 },
                { model = 'prop_ld_dstpillar_08', price = 400 },
                { model = 'prop_ld_dstpillar_02', price = 300 },
                { model = 'prop_fnclog_01a', price = 200 },
                { model = 'prop_fnclog_02a', price = 200 },
                { model = 'prop_fence_log_01', price = 200 },
                { model = 'prop_ld_dstpillar_07', price = 400 },
                { model = 'prop_fncsec_01a', price = 400 },
                { model = 'prop_fncsec_02a', price = 400 },
                { model = 'prop_fncsec_04a', price = 400 },
                { model = 'prop_fncbeach_01a', price = 150 },
                { model = 'prop_fncbeach_01b', price = 150 },
                { model = 'prop_fncres_07a', price = 300 },
                { model = 'prop_fncres_08a', price = 300 },
                { model = 'prop_fnc_farm_01a', price = 150 },
                { model = 'prop_fnc_farm_01b', price = 150 },
                { model = 'prop_fnccorgm_01a', price = 200 },
                { model = 'prop_fnccorgm_02a', price = 200 },
                { model = 'prop_fncply_01post', price = 100 },
                { model = 'prop_fnclink_05pole', price = 100 },
                { model = 'prop_fncsec_01pole', price = 100 },
                { model = 'prop_wallbrick_01', price = 350 },
                { model = 'prop_wallbrick_02', price = 350 },
            },
        },
        {
            id = 'buero', outdoor = false,
            items = {
                { model = 'prop_inout_tray_01', price = 100 },
                { model = 'v_res_binder', price = 100 },
                { model = 'v_ret_gc_folder1', price = 100 },
                { model = 'prop_rub_cabinet', price = 250 },
                { model = 'v_corp_filecabtall', price = 700 },
                { model = 'v_corp_filecablow', price = 500 },
                { model = 'prop_shredder_01', price = 250 },
                { model = 'ex_prop_trailer_monitor_01', price = 1500 },
                { model = 'v_corp_offshelf', price = 600 },
                { model = 'ba_prop_battle_club_chair_01', price = 400 },
                { model = 'prop_off_chair_04', price = 400 },
                { model = 'hei_prop_hei_skid_chair', price = 300 },
                { model = 'prop_off_chair_03', price = 400 },
                { model = 'v_club_officechair', price = 600 },
                { model = 'xm_prop_x17_corp_offchair', price = 600 },
                { model = 'bkr_prop_clubhouse_offchair_01a', price = 350 },
                { model = 'v_corp_cd_chair', price = 400 },
                { model = 'prop_off_chair_05', price = 400 },
                { model = 'prop_sol_chair', price = 700 },
                { model = 'prop_off_chair_01', price = 450 },
                { model = 'prop_off_phone_01', price = 150 },
                { model = 'ex_prop_offchair_exec_01', price = 1200 },
                { model = 'ex_prop_offchair_exec_04', price = 1200 },
                { model = 'ba_prop_battle_club_computer_01', price = 1500 },
                { model = 'prop_mouse_01a', price = 100 },
                { model = 'hei_prop_heist_pc_01', price = 1200 },
                { model = 'prop_dyn_pc_02', price = 1000 },
                { model = 'xm_prop_staff_screens_01', price = 1000 },
                { model = 'prop_printer_02', price = 350 },
                { model = 'prop_printer_01', price = 300 },
                { model = 'v_ret_gc_fax', price = 250 },
                { model = 'v_res_fa_phone', price = 150 },
                { model = 'prop_office_phone_tnt', price = 150 },
                { model = 'v_res_pcheadset', price = 200 },
                { model = 'bkr_prop_biker_boardchair01', price = 450 },
                { model = 'v_ilev_liconftable_sml', price = 1500 },
                { model = 'prop_copier_01', price = 1500 },
                { model = 'v_ilev_mchalkbrd_1', price = 150 },
                { model = 'prop_laptop_01a', price = 800 },
                { model = 'prop_laptop_02_closed', price = 800 },
                { model = 'v_ilev_leath_chr', price = 800 },
                { model = 'prop_monitor_01a', price = 350 },
                { model = 'v_res_monitorwidelarge', price = 500 },
                { model = 'v_res_monitor', price = 350 },
                { model = 'prop_monitor_w_large', price = 500 },
                { model = 'prop_cd_folder_pile1', price = 100 },
                { model = 'prop_bin_07c', price = 100 },
                { model = 'v_res_pcspeaker', price = 100 },
                { model = 'prop_pc_02a', price = 900 },
                { model = 'prop_pc_01a', price = 800 },
                { model = 'prop_lectern_01', price = 500 },
                { model = 'v_corp_cabshelves01', price = 800 },
                { model = 'prop_monitor_03b', price = 200 },
                { model = 'v_res_mddesk', price = 900 },
                { model = 'v_med_p_desk', price = 1500 },
                { model = 'reh_prop_reh_desk_comp_01a', price = 4500 },
                { model = 'xm_prop_base_staff_desk_01', price = 5000 },
                { model = 'h4_prop_office_desk_01', price = 2000 },
                { model = 'v_res_son_desk', price = 700 },
                { model = 'xm_prop_lab_desk_01', price = 1000 },
                { model = 'xm_base_cia_desk1', price = 1500 },
                { model = 'v_res_desktidy', price = 100 },
                { model = 'v_res_study_chair', price = 350 },
                { model = 'v_med_p_deskchair', price = 500 },
                { model = 'prop_b_board_blank', price = 250 },
                { model = 'v_corp_servercln', price = 4000 },
                { model = 'v_res_pcwoofer', price = 300 },
                { model = 'prop_cs_tablet_02', price = 500 },
                { model = 'prop_muster_wboard_02', price = 450 },
                { model = 'prop_keyboard_01a', price = 100 },
                { model = 'reh_prop_reh_deskflag_us_01a', price = 100 },
                { model = 'apa_mp_h_acc_phone_01', price = 200 },
                { model = 'prop_watercooler', price = 500 },
                { model = 'prop_w_board_blank_2', price = 350 },
                { model = 'prop_w_board_blank', price = 450 },
            },
        },
        {
            id = 'freizeit', outdoor = false,
            items = {
                { model = 'prop_airhockey_01', price = 3000 },
                { model = 'prop_acc_guitar_01', price = 400 },
                { model = 'prop_arcade_01', price = 3500 },
                { model = 'sum_prop_arcade_qub3d_01a', price = 4000 },
                { model = 'ch_prop_arcade_space_01a', price = 4000 },
                { model = 'ch_prop_arcade_street_01a', price = 4000 },
                { model = 'ch_prop_arcade_wizard_01a', price = 4000 },
                { model = 'prop_arm_wrestle_01', price = 600 },
                { model = 'prop_bball_arcade_01', price = 3500 },
                { model = 'prop_basketball_net', price = 900 },
                { model = 'prop_muscle_bench_06', price = 900 },
                { model = 'prop_pooltable_02', price = 5000 },
                { model = 'prop_pooltable_3b', price = 5000 },
                { model = 'prop_boogieboard_01', price = 200 },
                { model = 'prop_bongos_01', price = 250 },
                { model = 'prop_speedball_01', price = 350 },
                { model = 'prop_punch_bag_l', price = 500 },
                { model = 'prop_curl_bar_01', price = 250 },
                { model = 'prop_beach_dip_bars_01', price = 600 },
                { model = 'prop_el_guitar_01', price = 800 },
                { model = 'prop_el_guitar_02', price = 800 },
                { model = 'sf_prop_sf_guitars_rack_01a', price = 2500 },
                { model = 'prop_golf_bag_01', price = 600 },
                { model = 'ch_prop_arcade_claw_01a', price = 3500 },
                { model = 'prop_swiss_ball_01', price = 100 },
                { model = 'v_ilev_exball_grey', price = 100 },
                { model = 'prop_weight_bench_02', price = 700 },
                { model = 'prop_muscle_bench_03', price = 1000 },
                { model = 'prop_muscle_bench_01', price = 700 },
                { model = 'prop_muscle_bench_02', price = 800 },
                { model = 'prop_barbell_02', price = 400 },
                { model = 'prop_weight_rack_02', price = 700 },
                { model = 'prop_exer_bike_01', price = 1500 },
                { model = 'bkr_prop_clubhouse_jukebox_01a', price = 2500 },
                { model = 'prop_50s_jukebox', price = 3000 },
                { model = 'prop_jukebox_01', price = 2500 },
                { model = 'ch_prop_arcade_jukebox_01a', price = 3000 },
                { model = 'prop_can_canoe', price = 1200 },
                { model = 'sf_prop_sf_piano_01a', price = 9000 },
                { model = 'prop_beach_bars_01', price = 800 },
                { model = 'prop_pris_bars_01', price = 600 },
                { model = 'prop_weight_squat', price = 900 },
                { model = 'prop_freeweight_02', price = 100 },
                { model = 'prop_barbell_01', price = 300 },
                { model = 'prop_barbell_100kg', price = 600 },
                { model = 'apa_p_apdlc_treadmill_s', price = 3000 },
                { model = 'vw_prop_vw_table_01a', price = 2500 },
                { model = 'prop_pool_rack_01', price = 300 },
                { model = 'prop_pool_rack_02', price = 300 },
                { model = 'ch_prop_arcade_race_car_01a', price = 6000 },
                { model = 'ch_prop_arcade_race_bike_02a', price = 6000 },
                { model = 'sf_prop_sf_drum_kit_01a', price = 3000 },
                { model = 'prop_surf_board_03', price = 500 },
                { model = 'prop_surf_board_01', price = 500 },
                { model = 'prop_surf_board_02', price = 500 },
                { model = 'prop_t_telescope_01b', price = 1200 },
                { model = 'prop_tennis_rack_01', price = 150 },
                { model = 'prop_table_tennis', price = 1500 },
                { model = 'ch_prop_arcade_fortune_01a', price = 4000 },
                { model = 'prop_yoga_mat_01', price = 100 },
                { model = 'prop_yoga_mat_03', price = 100 },
            },
        },
        {
            id = 'kinder', outdoor = false,
            items = {
                { model = 'prop_bskball_01', price = 100 },
                { model = 'p_ld_am_ball_01', price = 100 },
                { model = 'p_ld_frisbee_01', price = 100 },
                { model = 'p_ld_soc_ball_01', price = 100 },
                { model = 'prop_gumball_01', price = 600 },
                { model = 'prop_gumball_02', price = 600 },
                { model = 'ch_prop_shiny_wasabi_plush_08a', price = 150 },
                { model = 'ch_prop_arcade_claw_plush_03a', price = 100 },
                { model = 'ch_prop_arcade_claw_plush_02a', price = 100 },
                { model = 'ch_prop_arcade_claw_plush_04a', price = 100 },
                { model = 'ch_prop_princess_robo_plush_07a', price = 150 },
                { model = 'ch_prop_arcade_claw_plush_01a', price = 100 },
                { model = 'vw_prop_casino_art_rocket_01a', price = 600 },
                { model = 'vw_prop_vw_colle_pogo', price = 300 },
                { model = 'vw_prop_vw_pogo_gold_01a', price = 800 },
                { model = 'vw_prop_vw_colle_alien', price = 300 },
                { model = 'vw_prop_vw_colle_beast', price = 300 },
                { model = 'vw_prop_vw_colle_sasquatch', price = 300 },
                { model = 'vw_prop_vw_colle_prbubble', price = 300 },
                { model = 'vw_prop_vw_colle_imporage', price = 300 },
                { model = 'vw_prop_vw_colle_rsrgeneric', price = 300 },
                { model = 'prop_beach_sandcas_01', price = 100 },
                { model = 'prop_beach_sandcas_03', price = 100 },
                { model = 'prop_buck_spade_02', price = 100 },
                { model = 'prop_buck_spade_03', price = 100 },
                { model = 'v_res_skateboard', price = 200 },
                { model = 'ba_prop_battle_hobby_horse', price = 150 },
                { model = 'prop_mr_rasberryclean', price = 150 },
                { model = 'prop_beachball_01', price = 100 },
                { model = 'prop_beachball_02', price = 100 },
            },
        },
        {
            id = 'sonstiges', outdoor = false,
            items = {
                { model = 'v_serv_plastic_box', price = 100 },
                { model = 'prop_tool_broom', price = 100 },
                { model = 'prop_tool_drill', price = 200 },
                { model = 'prop_bucket_01a', price = 100 },
                { model = 'prop_medstation_01', price = 300 },
                { model = 'prop_paints_can01', price = 100 },
                { model = 'prop_fire_exting_1a', price = 200 },
                { model = 'prop_wooden_barrel', price = 250 },
                { model = 'prop_box_wood01a', price = 150 },
                { model = 'prop_box_wood05a', price = 150 },
                { model = 'sf_prop_sf_bed_dog_01a', price = 200 },
                { model = 'xm3_prop_xm3_toy_dog_01a', price = 100 },
                { model = 'prop_cardbordbox_01a', price = 100 },
                { model = 'prop_rub_boxpile_04', price = 100 },
                { model = 'v_res_fa_basket', price = 100 },
                { model = 'prop_bin_03a', price = 150 },
                { model = 'prop_cs_bin_02', price = 200 },
                { model = 'prop_recyclebin_03_a', price = 200 },
                { model = 'prop_sewing_machine', price = 400 },
                { model = 'prop_crate_11a', price = 100 },
                { model = 'prop_cs_mopbucket_01', price = 150 },
                { model = 'prop_cleaning_trolly', price = 400 },
                { model = 'prop_recyclebin_01a', price = 200 },
                { model = 'prop_recyclebin_02a', price = 200 },
                { model = 'prop_tyre_rack_01', price = 500 },
                { model = 'prop_sacktruck_01', price = 250 },
                { model = 'prop_tool_sawhorse', price = 150 },
                { model = 'prop_paint_stepl02', price = 150 },
                { model = 'prop_paint_stepl01', price = 200 },
                { model = 'prop_cs_box_clothes', price = 100 },
                { model = 'prop_devin_box_01', price = 150 },
                { model = 'v_ret_fh_wickbskt', price = 150 },
                { model = 'h4_prop_h4_barrel_01a', price = 400 },
                { model = 'prop_tool_bench02', price = 800 },
                { model = 'gr_prop_gr_bench_04a', price = 1000 },
                { model = 'prop_tool_bench01', price = 600 },
                { model = 'gr_prop_gr_bench_03a', price = 1500 },
                { model = 'prop_tool_box_01', price = 150 },
                { model = 'prop_tool_box_03', price = 150 },
                { model = 'gr_prop_gr_tool_box_01a', price = 200 },
                { model = 'gr_prop_gr_tool_chest_01a', price = 900 },
                { model = 'prop_toolchest_01', price = 700 },
                { model = 'prop_toolchest_03', price = 700 },
                { model = 'prop_toolchest_05', price = 900 },
                { model = 'v_ind_cs_toolboard', price = 500 },
            },
        },
    },
}
