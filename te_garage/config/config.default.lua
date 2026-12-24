-- Defaults of te_garage. Do not change this file, every update replaces it: put only the keys you change into
-- config/config.lua next to it, same layout (return { ... }), merged by te_bridge (export loadConfig). Tables are
-- merged key by key; a list replaces the default list as a whole, and so do BlipCategoryLabels, GaragePeds.overrides
-- and Halls.assign (maps you fill with your own keys: copy the whole map when you change one entry). Plain data only:
-- no functions and no vector3/vector4 - points are { x = , y = , z = } and with a heading { x = , y = , z = , w = }.
-- Changes count after a restart of the resource.
--
-- The garages themselves are not here: config/garages.lua (written by the TE Admin Panel, module garages, or by
-- hand), without it the example config/garages.default.lua.
-- Size, price and look of the office halls, shared by the office types in Halls.types.
local OFFICE_STYLE = {
    price  = 60000,
    shells = {
        { key = 'concrete', label = 'Concrete' },
        { key = 'plain',    label = 'Plain' },
        { key = 'marble',   label = 'Marble' },
        { key = 'wooden',   label = 'Wood' },
    },
    tints = {
        { key = 1, label = 'Light 1' }, { key = 2, label = 'Light 2' }, { key = 3, label = 'Light 3' },
        { key = 4, label = 'Light 4' }, { key = 5, label = 'Light 5' }, { key = 6, label = 'Light 6' },
        { key = 7, label = 'Light 7' }, { key = 8, label = 'Light 8' }, { key = 9, label = 'Light 9' },
    },
}

return {

    -- General settings

    -- Language of all texts in the game and in the UI: 'en' or 'de'. The texts
    -- live in locales/<language>.json; missing keys fall back to English.
    -- Labels left empty ('') below take their text from there.
    Locale            = 'en',

    -- Names of the chat commands (impound, givekey, removekey). Every command answers to its English name and to the name of
    -- the language. Here, keyed by the English name, a name of your own replaces the name of the language:
    -- { impound = 'x' }, per language { impound = { de = 'x' } }; false turns a command off; _english = false drops
    -- the English names. ACE (command.<English name>) and key bindings stay on the English name.
    Commands = {},

    -- Debug lines: client lines (GarageDbg) in the F8 console and the server's extra Garage.Log lines. Off by
    -- default: a take-out runs its checks on every client near the vehicle, so each of them would print plates
    -- and props. Errors and setup problems are printed either way.
    Debug             = false,

    -- Server side logging. Goes into its own file instead of the server
    -- console, so neither txAdmin nor log collectors pick it up.
    Log = {
        dir           = 'logs',   -- subfolder of the resource; one file per day
        fileLevel     = 'debug',  -- from which level into the file: debug | info | warn | error
        consoleLevel  = 'warn',   -- from which level also into the console: off | debug | info | warn | error
        flushInterval = 2000,     -- ms between two writes (warn/error go out immediately)
        maxBuffer     = 5000,     -- lines in the buffer before it is discarded (protection against a blocked file)

        -- Also send client debug lines (GarageDbg) to the server and write them
        -- into the file there. Without this half the story of a failed take-out
        -- is only in the player's F8 console. Only while Debug is on.
        client = {
            enabled   = true,
            maxLines  = 40,    -- lines per player and window
            windowMs  = 10000, -- length of the window
            maxLength = 300,   -- characters per line, cut off after that
        },
    },

    -- Marker (applies to all garages)
    Marker = {
        type     = 21,                                       -- marker type (see https://docs.fivem.net/docs/game-references/markers/)
        color    = { r = 255, g = 255, b = 255, a = 180 },   -- RGB + alpha
        size     = { x = 0.4, y = 0.4, z = 0.4 },            -- scale
        offsetZ  = 0.0,                                      -- height offset (above the ground)
        rotation = { x = 0.0, y = 0.0, z = 0.0 },            -- static rotation
        bobUpAndDown = false,                                 -- "arrow bounces" for marker type 21
        rotate       = true,                                -- instead of bob: rotate continuously
        faceCamera   = false,                                -- always face the camera
        renderDistance = 20.0,                               -- from which distance the marker is drawn (metres)
        renderDistanceVehicle = 10.0,                        -- the same in a vehicle; smaller = per-frame tick less often (performance)
    },

    -- Size of all garage blips on the map. Applies to all, so you do not have
    -- to touch over a hundred single values. Single garages can still get their
    -- own `scale` in config/garages.lua, which then wins.
    -- For comparison: the GTA default is 1.0, jg-advancedgarages used 0.5.
    BlipScale = 0.3,

    -- Blip categories: group the garages in the map legend.
    --
    -- Without this there is a line for each of the over a hundred garages.
    -- With the same category number they end up under one expandable entry;
    -- the garage name stays on the single blip.
    --
    -- Numbers must be between 12 and 133. Everything below are the built-in
    -- GTA categories – 10 is "property" and often taken by other scripts, so we
    -- get our own.
    --
    -- Check which numbers other scripts on your server already use, e.g.:
    --   100 banks
    --   102 a GPS script
    --   103 a boss menu script
    --
    -- nil = no category, the blips are single entries in the legend again.
    BlipCategory = {
        public  = 105,
        job     = 105,
        impound = 105,
    },

    -- Heading per category number. Registered as game text
    -- ("BLIP_CAT_<number>"), like other scripts do it. If you want e.g. the
    -- impound separate: enter another number above and name it here.
    BlipCategoryLabels = {
        [105] = '',   -- '' = text from locales/ (blip_category_garages)
    },

    -----------------------------------------------------------------------
    -- NPCs at the garages
    --
    -- Every garage from config/garages.lua has an NPC. On foot you open the
    -- garage through its target option (te_bridge `target`); there is no marker or E key on
    -- foot. In a vehicle it is marker and [E] to store.
    --
    -- House garages registered by other resources get no NPC, they keep the
    -- marker.
    --
    -- The NPCs are purely local (not networked) and only stand while you are
    -- nearby. Faction garages show their NPC only to members – just like the
    -- blip.
    -----------------------------------------------------------------------
    GaragePeds = {
        enabled        = true,
        spawnDistance  = 60.0,   -- the NPC stands from here on, beyond that it is removed
        targetDistance = 2.5,    -- range of the target option

        -- Model and scenario per garage kind. 'impound' applies to the impound
        -- garages, otherwise the vehicle type of the garage decides.
        -- Scenario nil = just stands there.
        models = {
            car     = { model = 's_m_y_valet_01',     scenario = 'WORLD_HUMAN_CLIPBOARD' },
            boat    = { model = 's_m_m_dockwork_01',  scenario = 'WORLD_HUMAN_CLIPBOARD' },
            air     = { model = 's_m_y_airworker',    scenario = 'WORLD_HUMAN_CLIPBOARD' },
            impound = { model = 's_m_m_security_01',  scenario = 'WORLD_HUMAN_CLIPBOARD' },
        },

        -- Adjust single garages (key = garage_id from garages.lua).
        -- garages.lua is generated by the admin panel, so exceptions go here.
        --
        -- Without an entry the NPC stands on the garage's `coords` and faces the
        -- first spawn point. The panel can set per garage in garages.lua
        -- `pedHeading = 123.4` (heading on `coords`) or
        -- `ped = vector4(x, y, z, heading)` (own position); an override here
        -- still wins. Possible fields:
        --   coords   = { x = , y = , z = , w = heading }  -- own position
        --   model    = 'a_m_y_business_01'
        --   scenario = 'WORLD_HUMAN_SMOKING'      -- false = none
        --   disabled = true                       -- no NPC, marker + E as before
        overrides = {
            -- ['impound_city'] = { coords = { x = 409.5, y = -1623.0, z = 29.29, w = 230.0 } },
        },
    },

    InteractKey              = 38, -- E
    InteractDistance         = 2.0, -- metres on foot (open garage)
    InteractDistanceVehicle  = 6.0, -- metres in a vehicle (store)

    --- Allow storing at the spawn points too.
    ---
    --- Without this only the radius around `coords` counts. But the spawn
    --- points are about 7 m away from it in the median, every tenth over 14 m –
    --- whoever puts his vehicle back where it stood is just outside and has to
    --- manoeuvre back to the marker first.
    ---
    --- The radius per point is the same as at the marker
    --- (InteractDistanceVehicle). Only applies in a vehicle: opening the garage
    --- on foot stays at the marker, otherwise the panel could be pulled up from
    --- half across the yard.
    ParkAtSpawnPoints        = true,

    --- What the server checks itself before taking out or storing (the
    --- client checks the closer distances above for the prompt).
    ---
    --- ServerCheckRadius: the player (taking out) or the vehicle (storing)
    --- must be this close to the marker, the NPC or a spawn point of the
    --- garage. Generous, so lag and long rows of spawn points still pass.
    --- ParkMaxSpeed: metres per second; faster vehicles cannot be stored.
    --- ParkChaseBlock: no storing while a player of one of these jobs is
    --- within `radius` (not counting players of the same job). Empty = off.
    ServerCheckRadius        = 25.0,
    ParkMaxSpeed             = 5.0,
    ParkChaseBlock           = { jobs = {}, radius = 75.0 },

    --- May ordinary faction members rename fleet vehicles?
    ---
    --- `false`: only whoever manages the fleet (te_garage.fleet permission).
    --- The idea: "Patrol 01" should not suddenly be called "lol".
    ---
    --- `true`: everyone who may also drive the vehicle. The check on job and
    --- minimum grade (Garage.OwnsVehicle) still applies – someone outside the
    --- faction still cannot rename anything, and neither can someone without
    --- the grade for the vehicle.
    FleetRenameByMembers     = true,

    -- Impound
    ImpoundFee = {
        car  = 500,
        boat = 750,
        air  = 2000,
    },

    -- Adopt vehicles impounded by an old garage system (jg-advancedgarages).
    -- They are in an own column `impound` there and would otherwise be
    -- invisible for us – neither in a garage nor in the impound.
    --
    -- Runs once at start and adopts reason, lock period and fee from the old
    -- record: a set deadline stays, and vehicles only an officer could hand out
    -- there count as permanently impounded for us. Set to false if the old
    -- system runs in parallel.
    ImportLegacyImpound = false,

    -- Vehicles without a te_garage home: everything from before te_garage on an existing server, and what other
    -- scripts keep adding (a vehicle shop writes only the framework's own garage column, a coin shop maybe none).
    -- Nothing to migrate: they are resolved whenever a garage list is read.
    --
    -- legacyGarages: old garage name in the framework's column (QBCore/Qbox `garage`, ESX `parking`) -> te_garage
    -- garage id, e.g. { pillboxgarage = 'car_park' }. A name that already is a te_garage id needs no entry.
    -- Vehicles whose old garage has no te_garage counterpart are offered at every public garage of their type.
    --
    -- defaultGarage: a fixed public garage per type for those vehicles instead of "any public garage". An empty
    -- value, an unknown id or a garage of the wrong type means "any public garage".
    --
    -- An impounded vehicle without a te_garage impound record (another script impounded it) is released at any
    -- impound lot of its type for the old script's amount (QBCore/Qbox `depotprice`) or ImpoundFee.
    ExistingVehicles = {
        legacyGarages = {},
        defaultGarage = { car = '', boat = '', air = '' },
    },

    -- Entries per page in the impound management. The list is paged on the
    -- server – on a full server several hundred vehicles quickly stand there.
    -- Clamped to 5..100.
    ImpoundAdminPageSize = 25,

    -- Upper limit for the impound duration. The officer enters days, hours and
    -- minutes freely; the sum must not exceed this value. Prevents typos like
    -- "9999 days", which would practically be permanent – there is the
    -- "permanent" checkbox for that.
    ImpoundMaxDays = 365,

    -- Minimum length of the impound reason (characters after trim).
    ImpoundReasonMinLen = 5,

    -- Maximum distance between officer and vehicle when impounding.
    --
    -- Without this check the plate alone would be enough: a foreign car stored
    -- in a private garage for days could be sent to the lot just by its plate.
    ImpoundMaxDistance = 15.0,

    -- Who may impound: jobname -> min_grade
    -- Examples:
    --   ['police'] = 0   → all police officers from grade 0 (all)
    --   ['sheriff'] = 2  → only sheriff from grade 2 upwards
    -- The player must have xPlayer.job.grade >= min_grade.
    ImpoundJobs = {
        ['police']  = 0,
        ['sheriff'] = 0,
        -- ['fib']     = 2,
    },

    -- Who may open the impound management and release vehicles.
    -- Same format: jobname -> min_grade.
    --
    -- Deliberately separate from Config.ImpoundJobs: any patrol officer may
    -- seize if in doubt, but only a higher grade may hand it out again.
    --
    -- Set to nil (comment out the line) so the same list as for impounding
    -- applies.
    ImpoundAdminJobs = {
        ['police']  = 3,
        ['sheriff'] = 3,
    },

    -- Spawn behaviour
    -- (How long the vehicle stays frozen after the spawn follows from the flow
    --  in client/spawn.lua and the budget Config.UnparkTotalMs.)
    SpawnSlotRadius  = 2.5, -- metres: no vehicle may stand closer to the slot
    -- Helicopters need much more clearance than the radius for cars: the rotor
    -- spans 10-20 m on most models, so it reaches far beyond the vehicle centre
    -- checked through GetEntityCoords. At 2.5 m a freshly spawned helicopter
    -- clips into every vehicle standing just a few metres next to the slot ->
    -- the rotor collision when the physics unfreeze tips it over and damages /
    -- kills the pilot.
    SpawnSlotRadiusAir = 10.0,
    SpawnCheckZ      = 3.0, -- Z tolerance for the slot check (multi-floor garages)
    SpawnOwnerTimeoutMs = 5000, -- max. wait for a client taking over the entity
    SpawnOwnerPollMs    = 50, -- poll interval for that
    UnparkTotalMs       = 12000, -- total budget for preparing (ownership + props + health + damage)
    UnparkOwnershipMs   = 3000, -- of that for the first ownership attempt

    -----------------------------------------------------------------------
    -- Verification of the appearance (colour, livery, plate)
    --
    -- Why this is needed is explained in server/spawn.lua. In short: colour,
    -- mods, livery, window tint, wheel type AND plate live in ONE sync node in
    -- GTA (CVehicleAppearanceDataNode). Whoever reports it last wins – and for a
    -- vehicle created on the server that is not necessarily the client that
    -- just set the props.
    --
    -- The official FiveM documentation on CREATE_VEHICLE_SERVER_SETTER says
    -- literally: "It is highly recommended that you have a mechanism to check
    -- if the changes applied server-side (for example checking
    -- GET_VEHICLE_COLOURS)".
    --
    -- That is exactly this: after the spawn the server reads back what is
    -- really on the vehicle, and lets the client apply again if it differs.
    -- The check runs on the server, because only there is the value that also
    -- reaches all OTHER players – the local copy of the one setting it always
    -- looks right, even if nothing was synced.
    SpawnVerify = {
        enabled   = true,
        delayMs   = 2500,   -- lead time before the first check
        intervalMs = 2000,  -- gap between two checks
        attempts  = 4,      -- how often it is checked/reapplied in total
    },

    -----------------------------------------------------------------------
    -- Vehicle preview
    --
    -- Instead of vehicle images the UI shows the selected vehicle live in the
    -- world: a purely local, not networked vehicle on a free spawn slot, plus
    -- a script camera. No image material needed, and the preview shows real
    -- tuning, real colour and real damage.
    --
    -- Position: by default a free spawn slot of the garage. Per garage an own
    -- spot can be set in config/garages.lua:
    --   preview = vector4(x, y, z, heading)
    -----------------------------------------------------------------------
    -- Distance and height derive from the dimensions of the model, so a
    -- motorcycle sits in the frame just like a helicopter. Fixed metre values
    -- would be off for every second vehicle.
    Preview = {
        enabled        = true,
        fov            = 40.0,   -- field of view of the camera
        angle          = 55.0,   -- angle to the vehicle front (0 = frontal, 90 = side)

        distanceFactor = 2.2,    -- x largest footprint of the model
        distanceMin    = 5.0,    -- lower limit, so tiny vehicles are not too close
        heightFactor   = 0.9,    -- x vehicle height = camera height above the ground
        heightMin      = 1.2,

        -- Shifts the vehicle to the right, away from the sidebar.
        -- As a share of the distance, so the image layout stays the same for
        -- every vehicle. 0 = centred.
        sideOffsetFactor = 0.16,
    },

    -----------------------------------------------------------------------
    -- Lock/unlock: feedback on the vehicle
    --
    -- Runs for all players nearby, not only the one triggering it – so you can
    -- see from outside when someone locks his car.
    -----------------------------------------------------------------------
    LockEffects = {
        blinkCount  = 2,      -- blink cycles when locking (unlocking: one)
        blinkMs     = 160,    -- duration per light/dark phase
        lights      = true,   -- flash headlights and tail lights too
        doorSound   = true,   -- locking sound
        -- Remote key beep. Deliberately NOT through the horn: on emergency
        -- vehicles the siren is on it, and siren scripts like wk_wars2x also
        -- react to the horn state – that occasionally turned the siren on when
        -- locking/unlocking. An own sound behaves the same on every vehicle and
        -- never touches the siren.
        fobSound     = true,
        fobBeeps     = { lock = 1, unlock = 2 },   -- number of beeps per direction
        fobGapMs     = 140,                        -- pause between two beeps
        fobSoundName = 'Remote_Control_Fob',
        fobSoundSet  = 'PI_Menu_Sounds',
    },

    -----------------------------------------------------------------------
    -- Cracking vehicles
    --
    -- Two separate stages, like in real life:
    --
    --   1. Pick the lock (from outside, through the target script of te_bridge)
    --      -> unlocks all doors. You get in, but cannot drive.
    --
    --   2. Hotwire (in the driver's seat, key from `hotwire.key`)
    --      -> removes the engine block, you can drive off.
    --
    -- Minigame per stage:
    --   'lockpick'   -> exports['lockpick']:startLockpick(tries)
    --                   Requires the lockpick resource (ensure lockpick).
    --                   Falls back to 'skillcheck' automatically if the
    --                   resource is not running.
    --   'skillcheck' -> te_bridge area `minigame` (export skillCheck), so no
    --                   extra resource beyond what te_bridge already uses.
    --
    -- Note: minigames necessarily run on the client. A manipulated client can
    -- always report "passed". Only item consumption and cooldown help against
    -- that – both are checked and set by the server.
    -----------------------------------------------------------------------
    Lockpick = {
        enabled = true,

        -- Alarm system: goes off on a cracking attempt – whether it worked or
        -- not. The alarm runs for all players nearby, not only the thief,
        -- otherwise it would be pointless.
        alarm = {
            enabled    = true,
            chance     = 50,      -- percent: not every vehicle has an alarm system
            durationMs = 15000,   -- how long it lasts
        },


        -- Stage 1: door lock (target option on the vehicle, from outside)
        door = {
            label       = '',   -- '' = text from locales/ (target_lockpick); a fixed string works too
            icon        = 'fa-solid fa-screwdriver',
            maxDistance = 2.5,

            item        = 'lockpick',   -- inventory item ("lockpick"); '' = none needed
            consume     = 'success',    -- 'success' | 'always' | 'never'

            minigame    = 'lockpick',
            tries       = 3,                              -- only for 'lockpick'
            skillCheck  = { 'easy', 'easy', 'medium' },   -- only for 'skillcheck'

            cooldownMs  = 10000,
            minMs       = 1500,     -- the server ignores a result that arrives sooner
        },

        -- Stage 2: hotwiring (in the driver's seat)
        hotwire = {
            key         = 'H',          -- rebindable in the FiveM settings

            item        = 'lockpick',
            consume     = 'success',

            -- Deliberately a different minigame than for the door lock, so the
            -- two stages differ – and a bit harder.
            minigame    = 'skillcheck',
            tries       = 4,
            skillCheck  = { 'easy', 'medium', 'medium', 'hard' },

            cooldownMs  = 15000,
            minMs       = 1500,
        },
    },

    -----------------------------------------------------------------------
    -- Faction fleet
    --
    -- Faction vehicles belong to the faction, not to single players
    -- (owner = 'job:police'). They are added by an admin in the job garage and
    -- exist as a fixed number of physical vehicles: one DB entry = one vehicle
    -- = can be taken out once at a time.
    -----------------------------------------------------------------------

    -- ACE permission for the "Fleet" tab in faction garages.
    -- Grant it e.g. in server.cfg (or through your staff menu):
    --   add_ace group.admin te_garage.fleet allow
    FleetAce = 'te_garage.fleet',

    -- How many vehicles an admin may create per action.
    FleetMaxPerAdd = 20,

    -- Plate assignment for fleet vehicles.
    -- With prefix "LSPD" you get LSPD001, LSPD002, ... (limited to 8 characters,
    -- because GTA shows no more). Without a prefix: 8 random letters.
    FleetPlatePrefixMaxLen = 5,
    FleetPlateDigits       = 3,

    Halls = {
        enabled      = true,
        bucketBase   = 810000,
        driveInKey   = 47,
        slotRadius   = 2.5,
        gateRadius   = 4.0,
        pointRadius  = 2.0,
        publicFloors = 2,
        jobFloors    = 1,
        floorPrice   = 50000,
        toolAce      = 'te_garage.halls',
        radioBlocked = true,
        fadeMs       = 400,
        keepEngine   = true,
        driveFadeMs  = 1400,
        driveHoldMs  = 3200,
        engineIdleMs = 700,
        rollSpeed    = 3.0,
        rollClear    = 6.0,
        closeLeadMs  = 900,
        soundDistance = 12.0,
        sounds       = {
            open  = { name = 'Garage_Door_Open',  set = 'GTAO_Script_Doors_Faded_Screen_Sounds' },
            close = { name = 'Garage_Door_Close', set = 'GTAO_Script_Doors_Faded_Screen_Sounds' },
        },
        outReserveMs = 15000,
        inviteMs     = 120000,
        inviteRadius = 15.0,
        maxVehicle   = { length = 6.5, width = 3.0, height = 3.2 },

        assign = {
            motel_pink_cage = 'garage10',
        },

        types = {
            eclipse = {
                label  = 'Eclipse Blvd',
                use    = { house = true, job = true },
                ipl    = 'eclipse',
                floors = 5,
                entry  = { x = 519.25, y = -2618.79, z = -50.0, w = 0.0 },
                drive  = nil,
                gate   = nil,
                exit   = nil,
                lift   = nil,
                slots  = {},
                style  = {
                    price  = 75000,
                    shells = {
                        { key = 'immaculate', label = 'Immaculate' },
                        { key = 'industrial', label = 'Industrial' },
                        { key = 'indulgent',  label = 'Indulgent' },
                    },
                    tints = {
                        { key = 1,  label = 'White' },
                        { key = 2,  label = 'Grey' },
                        { key = 3,  label = 'Black' },
                        { key = 4,  label = 'Purple' },
                        { key = 5,  label = 'Orange' },
                        { key = 6,  label = 'Yellow' },
                        { key = 7,  label = 'Blue' },
                        { key = 8,  label = 'Red' },
                        { key = 9,  label = 'Green' },
                        { key = 10, label = 'Light blue' },
                        { key = 11, label = 'Light red' },
                        { key = 12, label = 'Light green' },
                    },
                },
            },

            office = {
                label  = 'Office garage Arcadius',
                use    = {},
                ipl    = 'office',
                floors = 3,
                entry  = { x = -191.01, y = -579.14, z = 135.0, w = 0.0 },
                slots  = {},
                style  = OFFICE_STYLE,
            },

            office_maze = {
                label  = 'Office garage Maze Bank',
                use    = { public = true, job = true },
                ipl    = 'office2',
                floors = 3,
                entry  = { x = -84.2193, y = -823.0851, z = 221.0, w = 0.0 },
                slots  = {},
                style  = OFFICE_STYLE,
            },

            office_lom = {
                label  = 'Office garage Lom Bank',
                use    = {},
                ipl    = 'office3',
                floors = 3,
                entry  = { x = -1581.112, y = -567.245, z = 85.5, w = 0.0 },
                slots  = {},
                style  = OFFICE_STYLE,
            },

            office_mazewest = {
                label  = 'Office garage Maze Bank West',
                use    = {},
                ipl    = 'office4',
                floors = 3,
                entry  = { x = -1388.84, y = -478.7402, z = 56.1, w = 0.0 },
                slots  = {},
                style  = OFFICE_STYLE,
            },

            warehouse = {
                label  = 'Vehicle warehouse Import/Export',
                use    = {},
                floors = 1,
                entry  = { x = 994.5925, y = -3002.594, z = -39.64699, w = 0.0 },
                slots  = {},
            },

            warehouse_ce = {
                label  = 'Vehicle warehouse Criminal Enterprises',
                use    = { job = true },
                floors = 1,
                entry  = { x = 800.13696, y = -3001.4297, z = -65.14074, w = 0.0 },
                slots  = {},
            },

            agency = {
                label  = 'Agency garage',
                use    = { house = true },
                floors = 1,
                entry  = { x = -1071.4387, y = -77.033875, z = -93.525505, w = 0.0 },
                slots  = {},
            },

            tuner = {
                label  = 'Tuner workshop',
                use    = { job = true },
                floors = 1,
                entry  = { x = -1350.0, y = 160.0, z = -100.0, w = 0.0 },
                slots  = {},
            },

            carmeet = {
                label  = 'Car Meet',
                use    = {},
                floors = 1,
                entry  = { x = -2000.0, y = 1113.211, z = -25.36243, w = 0.0 },
                slots  = {},
            },

            cartel = {
                label  = 'Cartel garage',
                use    = { job = true },
                floors = 1,
                entry  = { x = 1220.133, y = -2277.844, z = -50.0, w = 0.0 },
                slots  = {},
            },

            salvage = {
                label  = 'Scrapyard hall',
                use    = { house = true },
                floors = 1,
                entry  = { x = 1077.276, y = -2274.876, z = -50.0, w = 0.0 },
                slots  = {},
            },

            bunker = {
                label  = 'Bunker',
                use    = {},
                floors = 1,
                entry  = { x = 892.6384, y = -3245.8664, z = -98.2645, w = 0.0 },
                slots  = {},
            },

            clubhouse1 = {
                label  = 'Biker clubhouse 1',
                use    = {},
                floors = 1,
                entry  = { x = 1107.04, y = -3157.399, z = -37.51859, w = 0.0 },
                slots  = {},
            },

            clubhouse2 = {
                label  = 'Biker clubhouse 2',
                use    = {},
                floors = 1,
                entry  = { x = 998.4809, y = -3164.711, z = -38.90733, w = 0.0 },
                slots  = {},
            },

            facility = {
                label  = 'Doomsday facility',
                use    = {},
                floors = 1,
                entry  = { x = 345.0, y = 4842.0, z = -60.0, w = 0.0 },
                slots  = {},
            },

            garage2 = {
                label  = 'Garage, 2 spots',
                use    = { house = true },
                floors = 1,
                entry  = { x = 173.2, y = -1003.6, z = -99.0, w = 0.0 },
                slots  = {},
            },

            garage6 = {
                label  = 'Garage, 6 spots',
                use    = { house = true },
                floors = 1,
                entry  = { x = 197.8, y = -1002.3, z = -99.0, w = 0.0 },
                slots  = {},
            },

            garage10 = {
                label  = 'Garage, 10 spots',
                use    = { public = true },
                floors = 2,
                entry  = { x = 228.0, y = -1003.0, z = -99.0, w = 0.0 },
                drive  = { x = 228.0, y = -999.0, z = -99.41, w = 0.0 },
                gate   = { x = 228.0, y = -1005.0, z = -99.0 },
                exit   = { x = 228.0, y = -1005.0, z = -99.0 },
                lift   = nil,
                slots  = {
                    { x = 233.0, y = -984.0, z = -99.41, w = 118.0 },
                    { x = 233.0, y = -988.5, z = -99.41, w = 118.0 },
                    { x = 233.0, y = -993.0, z = -99.41, w = 118.0 },
                    { x = 233.0, y = -997.5, z = -99.41, w = 118.0 },
                    { x = 233.0, y = -1002.0, z = -99.41, w = 118.0 },
                    { x = 223.6, y = -983.6, z = -99.41, w = 235.2 },
                    { x = 223.6, y = -988.2, z = -99.41, w = 235.2 },
                    { x = 223.6, y = -992.8, z = -99.41, w = 235.2 },
                    { x = 223.6, y = -997.4, z = -99.41, w = 235.2 },
                    { x = 223.6, y = -1002.0, z = -99.41, w = 235.2 },
                },
            },
        },
    },
}
