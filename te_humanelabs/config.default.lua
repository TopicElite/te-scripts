-- Settings of te_humanelabs with their defaults. Copy only the lines you change into a config.lua next to this
-- file (it returns a table as well); te_bridge merges it in key by key, a list replaces the default list as a
-- whole. A key that is not in this file is ignored with a warning. Plain data only: coordinates are
-- { x, y, z, w } tables, the resource turns them into vectors.

return {
    -- General settings. The building (doors, ways in, cold room) is in lab.lua, the loot in loot.lua,
    -- cameras, alarm and guards in security.lua. These files are the example config: adjust values,
    -- coordinates and items to your server.
    --
    -- Coordinates are guide values for the Humane Labs site. To measure your own: the point command
    -- (humanelabspoint) prints the own position into the F8 console.


    Debug = false,

    -- Language of the texts in the game: 'en' or 'de' (locales/).
    Locale = 'en',

    -- Events for a log script (te_bridge area log). false switches a single event off, e.g.
    -- events = { AlarmStage = false }.
    Audit = {
        events = {},
    },

    -- Centre of the site and how far it reaches. Who is closer sees the status display and counts as
    -- "at the lab".
    Lab = {
        center = { x = 3600.0, y = 3768.0, z = 28.5 },
        radius = 230.0,
    },

    -- The contact sells access to the lab: who pays has Config.Contract.window minutes to break in.
    -- After that the fee is gone. account: 'cash', 'bank' or 'black' (te_bridge accounts; QBCore and Qbox have no
    -- 'black', the same goes for Buyer).
    Contract = {
        ped      = { model = 'a_m_m_prolhost_01', scenario = 'WORLD_HUMAN_SMOKING_POT' },
        place    = { x = 2464.16, y = 4057.68, z = 37.72, w = 327.5 },

        fee      = 15000,
        account  = 'black',
        window   = 90,

        -- Units on duty it needs at least (te_bridge area duty). Every line must be met; a line with
        -- min = 0 is switched off.
        requirements = {
            { label = 'Police', jobs = { 'police', 'sheriff' }, min = 4 },
        },
    },

    -- After a heist the lab stays closed this long, however it ended.
    Cooldown = {
        hours = 72,
    },

    -- The heist ends by itself when nobody has been at the lab for this many seconds.
    EmptyEnd = 150,

    -- Buyer of the goods. Counted is what the player carries and what lies in the trunk of the vehicle
    -- last driven, if it stands closer than vehicleRange (trunks need an inventory that has them).
    Buyer = {
        ped          = { model = 'g_m_m_armboss_01', scenario = 'WORLD_HUMAN_STAND_IMPATIENT' },
        place        = { x = -2195.35, y = 4246.46, z = 47.82, w = 47.8 },
        account      = 'black',
        vehicleRange = 12.0,
    },

    -- Names of the chat commands (staff: humanelabs, humanelabsreset, humanelabsstop, humanelabspoint), restricted by ACE: add_ace group.admin command.<English name> allow,
    -- which covers every spelling. Every command answers to its English name and to the name of the language
    -- (command.<name> in locales/). Here, keyed by the English name, a name of your own replaces the name of the
    -- language: { humanelabs = 'status' }, per language { humanelabs = { de = 'labor' } }; false turns a command off;
    -- _english = false drops the English names.
    Commands = {},

    -- The building: roller doors, the three ways in and the cold room.

    -- Roller doors of the lab. They stay shut while no heist runs and open as soon as somebody gets in
    -- through the reader or the drill.
    Doors = {
        model = -1081024910,
        list = {
            { x = 3627.71, y = 3746.71, z = 27.69 },
            { x = 3621.69, y = 3750.28, z = 27.69 },
        },
    },

    -- Way 1, quiet: keycard. During the contract a lab employee takes a break at one of these spots (the
    -- server picks one per contract); who confronts him with a drawn weapon takes his card. At the reader
    -- next to the main gate it opens the roller doors. The spots have to be outside: the doors are still
    -- shut, so nobody reaches an employee in the building.
    Keycard = {
        item   = 'hl_keycard',
        model  = 's_m_m_scientist_01',
        spots  = {
            { x = 3594.40, y = 3754.40, z = 29.99, w = 355.0 },
            { x = 3574.10, y = 3756.40, z = 29.99, w = 355.0 },
            { x = 3554.20, y = 3758.20, z = 29.99, w = 355.0 },
        },
        take   = 5000,   -- ms of progress while taking it
        reader = { x = 3628.13, y = 3747.21, z = 28.68 },
        alarm  = 4,      -- alarm while taking it: the employee screams
    },

    -- Way 2, quiet but risky: ventilation shaft. The grille is cut open with the bolt cutter (minigame),
    -- then you crawl through and come out inside. Every missed cut is loud. outside has to be reachable with
    -- the roller doors shut (beside the dumpster at the gate); w = heading when you come out there.
    Vent = {
        item    = 'boltcutter',
        outside = { x = 3643.60, y = 3748.40, z = 28.50, w = 330.0 },   -- grille at the building
        inside  = { x = 3540.64, y = 3675.77, z = 28.12, w = 166.7 },
        alarm   = 6,      -- base noise while cutting
        failed  = 18,     -- on top when the grille does not open
        game    = { bars = 4, spot = 12, speed = 70, misses = 2, seconds = 40 },
    },

    -- Way 3, loud: drill open the roller door motor. The alarm is full at once.
    Drill = {
        item     = 'drill',
        consume  = false,
        spot     = { x = 3621.18, y = 3751.74, z = 28.70 },
        duration = 25000,
    },

    -- Cold room with the sample case. One case per heist, purely a roleplay lever.
    Vault = {
        spot   = { x = 3536.95, y = 3668.64, z = 28.12 },
        reward = 'sample_case',
        alarm  = 8,
        game   = { cols = 6, rows = 4, seconds = 55 },
    },

    -- Loot. Big goods lie in crate stacks and have to be carried and loaded into a vehicle, small parts lie
    -- in lockers and go straight into the inventory. Every item here must exist in your inventory.

    -- What the buyer pays per piece.
    Goods = {
        chemical_canister = { label = 'Chemical canister', price = 8200, carry = true },
        research_crates   = { label = 'Research crates',   price = 9600, carry = true },
        cryo_container    = { label = 'Cryo container',    price = 6400, carry = true },
        prototype_parts   = { label = 'Prototype parts',   price = 8800, carry = true },
        data_drive        = { label = 'Data drive',        price = 1900 },
        research_papers   = { label = 'Research papers',   price = 2100 },
    },

    -- Crate stacks. Every stack is a real prop on the spot and holds one kind of goods in a fixed number per
    -- heist. Once empty, the prop disappears.
    Crates = {
        prop  = 'prop_boxpile_07d',
        carry = { prop = 'prop_cardbordbox_02a', bone = 28422, offset = { x = 0.0, y = -0.18, z = -0.12 }, rot = { x = 0.0, y = 0.0, z = 0.0 } },
        take  = 3500,     -- ms of progress while pulling one out
        load  = 2500,     -- ms while loading
        alarm = 2,        -- per crate, halved with the cameras off
        list = {
            { goods = 'chemical_canister', count = 45, coords = { x = 3623.73, y = 3728.15, z = 28.69, w = 90.0 } },
            { goods = 'research_crates', count = 30, coords = { x = 3608.20, y = 3742.48, z = 28.69, w = 0.0 } },
            { goods = 'prototype_parts', count = 25, coords = { x = 3597.92, y = 3721.43, z = 29.69, w = 60.0 } },
            { goods = 'cryo_container', count = 35, coords = { x = 3581.25, y = 3691.25, z = 27.12, w = 150.0 } },
        },
    },

    -- Lockers with small parts. Each can be searched as often as uses says.
    Lockers = {
        search = 6000,
        alarm  = 1,
        list = {
            { coords = { x = 3559.43, y = 3672.30, z = 28.12 }, uses = 10, goods = { 'data_drive', 'research_papers' } },
            { coords = { x = 3565.28, y = 3689.05, z = 28.12 }, uses = 10, goods = { 'research_papers', 'data_drive' } },
        },
        -- Pieces per search, random in between.
        amount = { 1, 2 },
    },

    -- Cameras, alarm level and guards.

    -- Alarm level from 0 to 100. It rises with time, with every grab into the goods and with every shot
    -- on the site. At the thresholds something happens:
    --   sensor  silent call to the police
    --   team    the first security team moves in
    --   full    full alarm: siren, call to all units, more teams in waves
    Alarm = {
        sensor = 35,
        team   = 65,
        full   = 100,

        -- Rise over time once somebody is inside: one point per this many seconds.
        tickCameras = 20,
        tickDark    = 60,

        -- Shots on the site. At most once per cooldown seconds and player.
        shot         = 12,
        shotCooldown = 3,

        -- With the cameras off, grabs into the goods only count this much.
        darkFactor = 0.5,
    },

    -- Power box of the cameras. Who matches the frequency (minigame) shuts the cameras down for offFor
    -- seconds. Once per heist.
    Cameras = {
        spot   = { x = 3645.07, y = 3765.48, z = 28.52 },   -- box on the outer wall
        offFor = 420,
        game   = { rounds = 2, knobs = 3, need = 86, hold = 900, drift = 0.2, seconds = 60 },
    },

    -- Police. Calls go through te_bridge (area dispatch: a dispatch script, else a message to the jobs).
    -- jobs: who counts as police (calls, the red marking at full alarm).
    Dispatch = {
        sensor = { code = '10-66', title = 'Humane Labs: sensor triggered', priority = 3 },
        full   = { code = '10-90', title = 'Humane Labs: break-in, guards under fire', priority = 1 },
        jobs   = { 'police', 'sheriff' },
        blipMinutes = 15,
    },

    -- The security team. It does not come from the start, but at the thresholds.
    Guards = {
        models   = { 's_m_m_security_01', 's_m_m_armoured_01' },
        weapons  = { 'WEAPON_SMG', 'WEAPON_PUMPSHOTGUN', 'WEAPON_COMBATPISTOL' },
        health   = 200,
        armour   = 60,
        accuracy = 30,

        first  = 4,       -- team size at the threshold team
        wave   = 5,       -- per wave after full alarm
        waves  = 3,
        every  = 90,      -- seconds between two waves

        spawns = {
            { x = 3603.08, y = 3722.06, z = 29.69, w = 144.3 },
            { x = 3593.40, y = 3715.29, z = 29.69, w = 165.9 },
            { x = 3592.23, y = 3693.52, z = 28.82, w = 235.8 },
            { x = 3581.25, y = 3691.25, z = 27.12, w = 65.4 },
        },
    },
}
