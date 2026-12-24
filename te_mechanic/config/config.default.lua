-- Defaults of te_mechanic. Do not change this file, every update replaces it: put only the keys you change into
-- config/config.lua next to it, same layout (return { ... }), merged by te_bridge (export loadConfig). Tables are
-- merged key by key; a list replaces the default list as a whole, and so do Workshops and Pricing.vehicleValues
-- (maps you fill with your own keys: your map replaces the examples, copy the entries you keep). Plain data only:
-- no functions and no vector3/vector4 - points are { x = , y = , z = } and with a heading { x = , y = , z = , w = }.
-- A model written '@<key>' is the model Models.<key> (change a model once in Models, every use follows).
-- Changes count after a restart of the resource.
-- The postures the work on the vehicle is made of.
--
-- Which one applies is decided by the LOCATION of the part, not by the tool
-- (client/work/carry.lua, Carry.workAnim):
--
--   lift up     -> ANIM_OVERHEAD. Wins over everything: kneeling under a car
--                  overhead looked wrong for every exhaust.
--   otherwise   -> the preset's 'anim', see each entry below
--   no entry    -> Config.Carry.workAnim as fallback
--
-- They are up here so each preset below shows in which posture this part
-- is installed.

-- CROUCHED. Low work: wheels, brakes, exhaust, side skirts.
-- 'fixing_a_player' is the one for work ON THE VEHICLE - 'fixing_a_ped' would
-- be for work on a person.
local ANIM_CROUCH = { dict = 'mini@repair', clip = 'fixing_a_player' }


-- FORWARD, standing. The classic mechanic: leaning slightly forward, both
-- hands working in front of the body at hip to chest height. For everything
-- reachable from the side on a vehicle on the ground.
--
-- The same dict as ANIM_CROUCH, just the other clip - the hand grip is thus
-- identical, and a tool offset applies to both.
local ANIM_FORWARD = { dict = 'mini@repair', clip = 'fixing_a_car' }


-- ARMS UP. For work under a raised vehicle.
--
-- NOTE, this is a compromise: GTA has NO animation of someone screwing
-- overhead. This is the light bulb change - he stands upright, both arms
-- work above head height. In the animation menu as 'Mechanic 5'.
--
-- The hand grip here differs from 'mini@repair'. A tool may therefore hang
-- crooked - see the note at Config.Carry.presets.
local ANIM_OVERHEAD = { dict = 'amb@prop_human_movie_bulb@idle_a', clip = 'idle_b' }


-- LEANING INTO THE ENGINE BAY. Engine, oil, turbo - everything with the hood
-- open.
--
-- NOTE when choosing: 'amb@world_human_vehicle_mechanic@male@idle_a' is the
-- posture of a mechanic LYING under the car - in the animation menu the
-- same family is 'Mechanic 3' with an 'ExitEmote = getup'.
--
-- With the play flag it looks like a mechanic whose upper body tilts 90
-- degrees backwards while standing: 'client/work/progress.lua' plays with
-- 49, which includes UPPERBODY_ONLY. The legs stay standing and only the
-- upper body lies down.
--
-- A LYING animation is therefore doubly wrong here. What is needed is a
-- standing one that bends forward: the engine bay posture from the car
-- meet, in the animation menu as 'Inspect 2'.
local ANIM_BAY    = { dict = 'anim@amb@carmeet@checkout_engine@', clip = 'female_c_idle_d' }


-- HAMMERING OUT BODYWORK, standing with a striking motion.
--
-- ONLY for that. Hung on the whole bodywork shelf it would apply to
-- headlights, windows, xenon and neon too - nobody hammers on a headlight.
--
-- Whoever wants it says so at the service: posture = 'panel'.
local ANIM_PANEL  = { dict = 'amb@world_human_hammering@male@base', clip = 'base' }


-- STANDING WORK WITH BOTH HANDS, at chest height.
--
-- The all-purpose posture for everything done from outside on a vehicle on
-- the ground: headlights, grille, bumper, spoiler, door, windows. The
-- mechanic stands upright and handles things in front of him - that reads
-- as screwing, not hammering.
--
-- Known as the emote 'mechanic4' (rpemotes-reborn).
local ANIM_STAND  = { dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@', clip = 'machinic_loop_mechandplayer' }


return {
    -- Every model te_mechanic spawns, in one place. The rest of the resource only uses Config.Models.<key>.
    -- To use models of your own, change the names here (and stream them, see fxmanifest.lua). Offsets and
    -- sizes that belong to a model (where a part sits on a lift, in a hand …) stay next to their use:
    -- shared/liftkinds.lua (lifts), client/stations/dyno.lua, client/stations/decor.lua, Decor and Carry below.
    --
    -- The ina_* models come from a purchased prop pack and are placeholders until own models replace them.
    -- Elsewhere in this file a model is written '@<key>' (e.g. '@painter'): that is the model of this table.


    Models = {
        -- ---- two-post lift (shared/liftkinds.lua, kind 'twopost'): moving parts, animated in height ----
        mech_2post_base           = 'ina_mech_2post_base',        -- base with both posts, stands still
        mech_2post_carriage       = 'ina_mech_2post_carriage',    -- carriage that runs up the posts
        mech_2post_arm            = 'ina_mech_2post_arm',         -- support arm under the vehicle (one per side)
        -- the same in orange (workshop colour variant)
        mech_or_2post_base        = 'ina_mech_or_2post_base',
        mech_or_2post_carriage    = 'ina_mech_or_2post_carriage',
        mech_or_2post_arm         = 'ina_mech_or_2post_arm',

        -- ---- scissor lift (kind 'scissor'): base, two scissor arms that fold, platform, console ----
        mech_scissor_base         = 'ina_mech_scissor_base',
        mech_scissor_arm_a        = 'ina_mech_scissor_arm_a',     -- scissor arm, rotates
        mech_scissor_arm_b        = 'ina_mech_scissor_arm_b',     -- second scissor arm, rotates the other way
        mech_scissor_platform     = 'ina_mech_scissor_platform',  -- platform the vehicle stands on, moves up
        mech_lift_console         = 'ina_mech_lift_console',      -- control column next to the lift
        mech_or_scissor_base      = 'ina_mech_or_scissor_base',
        mech_or_scissor_arm_a     = 'ina_mech_or_scissor_arm_a',
        mech_or_scissor_arm_b     = 'ina_mech_or_scissor_arm_b',
        mech_or_scissor_platform  = 'ina_mech_or_scissor_platform',
        mech_or_lift_console      = 'ina_mech_or_lift_console',

        -- ---- heavy duty lift (kind 'hdlift', trucks and buses): base + platform that moves up ----
        hdlift_base               = 'ina_hdlift_base',
        hdlift_platform           = 'ina_hdlift_platform',
        hdlift_or_base            = 'ina_hdlift_or_base',
        hdlift_or_platform        = 'ina_hdlift_or_platform',
        -- compact truck lift (kind 'lkwlift_orange')
        lkwlift_base              = 'ina_lkwlift_base',
        lkwlift_platform          = 'ina_lkwlift_platform',
        -- motorbike lift (Workshops, prop = { case, platform })
        bikers_blift              = 'ina_bikers_blift',           -- frame
        bikers_blift_fuss         = 'ina_bikers_blift_fuss',      -- foot plate that moves up

        -- ---- dyno (client/stations/dyno.lua): base, rollers that turn, console, fan with blades ----
        mech_dyno_base            = 'ina_mech_dyno_base',
        mech_dyno_roller          = 'ina_mech_dyno_roller',       -- rotates with the wheel speed
        mech_dyno_console         = 'ina_mech_dyno_console',
        mech_dyno_fan             = 'ina_mech_dyno_fan',          -- fan housing
        mech_dyno_fan_blades      = 'ina_mech_dyno_fan_blades',   -- rotates

        -- ---- workshop furniture (Decor, client/stations/decor.lua) ----
        painter                   = 'ina_painter',                -- paint booth (station 'paintbooth')
        mech_workbench            = 'ina_mech_workbench',         -- workbench (parts storage)
        mech_workbench_drawer     = 'ina_mech_workbench_drawer',  -- drawer of the workbench, slides out
        mech_compressor           = 'ina_mech_compressor',        -- compressor with hose
        mech_spraygun             = 'ina_mech_spraygun',          -- spray gun: hangs on the compressor, in the hand while painting
        mech_floorjack            = 'ina_mech_floorjack',         -- floor jack (decor)
        mech_floorjack_arm        = 'ina_mech_floorjack_arm',     -- its lifting arm
        mech_floorjack_handle     = 'ina_mech_floorjack_handle',  -- its handle
        mech_worklight            = 'ina_mech_worklight',         -- work light stand
        mech_worklight_on         = 'ina_mech_worklight_on',      -- its lit head (only while on)
        carscanner                = 'ina_carscanner',             -- diagnosis device in the hand
        part_drain_pan            = 'ina_part_drain_pan',         -- oil drain pan under the vehicle
        prop_golf_ball            = 'prop_golf_ball',             -- invisible anchor of the compressor hose (base game)

        -- ---- parts carried in the hand (Carry, carry and work steps) ----
        part_wheel                = 'ina_part_wheel',             -- complete wheel
        part_tire                 = 'ina_part_tire',              -- tyre
        part_rim                  = 'ina_part_rim',               -- rim
        part_bumper_front         = 'ina_part_bumper_front',
        part_bumper_rear          = 'ina_part_bumper_rear',
        part_hood                 = 'ina_part_hood',
        part_door_glass           = 'ina_part_door_glass',        -- door with window
        part_muffler              = 'ina_part_muffler',           -- exhaust
        part_brake_kit            = 'ina_part_brake_kit',
        part_oil_can              = 'ina_part_oil_can',
        part_torque_wrench        = 'ina_part_torque_wrench',     -- tool in the hand
        part_spoiler              = 'ina_part_spoiler',
        part_air_filter           = 'ina_part_air_filter',        -- engine parts
        part_turbo                = 'ina_part_turbo',
        prop_sponge_01            = 'prop_sponge_01',             -- sponge for washing (base game)
        prop_cs_spray_can         = 'prop_cs_spray_can',          -- spray can (base game)
        imp_prop_impexp_front_bumper_01a = 'imp_prop_impexp_front_bumper_01a', -- body part fallback (base game)
        prop_cs_tablet            = 'prop_cs_tablet',             -- workshop tablet (base game)
    },

    -- Language of the texts: 'en' or 'de' (locales/<lang>.lua for the game, locales/<lang>.json for the UI).
    -- Another language: add both files next to them and set it here; missing keys fall back to English.
    Locale = 'en',

    -- Names of the chat commands (tuning, admintuning, engine, roadsiderepair, inspectionsticker, uifix and the
    -- debug commands). Every command answers to its English name and to the name of the language. Here, keyed by
    -- the English name, a name of your own replaces the name of the language: { tuning = 'x' }, per language
    -- { tuning = { de = 'x' } }; false turns a command off; _english = false drops the English names. ACE (command.<English name>) and key bindings stay on the English name.
    Commands = {},

    -- Prints extra information to the server and client console.
    -- Leave this off on the live server, it is noisy.
    Debug = false,

    -- The red outlines ox_target draws around every interaction point.
    -- Deliberately NOT tied to 'Config.Debug': when measuring points you want
    -- them, when playing they get in the way, and both should work without the
    -- log. Takes effect when the zones are created, i.e. after a
    -- 'restart te_mechanic'.
    ShowZones = false,

    -- Log.
    --
    -- One file per day in a subfolder of the resource, like te_garage. The
    -- server console is no log: it scrolls away, it is shared by all resources,
    -- and in a support case two days later it is gone.
    Log = {
        dir           = 'logs',   -- subfolder of the resource
        -- 'debug' logs the SUCCESS cases too (e.g. "spawn delivered late
        -- after n ms", server/vehicle/lifecycle.lua) - useful for measuring
        -- wait times. Use 'info' in production: on 'debug' the resource
        -- writes many times more, which in the long run is just disk usage.
        -- The console is not affected, it follows 'Config.Debug'.
        fileLevel     = 'debug',  -- from which level into the file: debug | info | warn | error
        consoleLevel  = 'warn',   -- from which level ALSO into the console: off | debug | info | warn | error
        flushInterval = 2000,     -- ms between two writes (warn/error go out immediately)
        maxBuffer     = 5000,     -- lines in the buffer before it is dropped (protection against a blocked file)

        -- CLIENT LINES.
        --
        -- Half of what goes wrong in a work step only the client sees: whether
        -- the standing spot was found, whether the part is really attached, why
        -- a chain aborted. Otherwise that would only be in the player's F8
        -- console and lost in a support case.
        --
        -- In a SEPARATE file ('<resource>-client-<date>.log'). Otherwise the few
        -- server lines that matter disappear between hundreds of client lines
        -- from ten mechanics.
        --
        -- Only active while 'Config.Debug' is on - in live operation nobody
        -- writes along.
        client = {
            enabled   = true,
            file      = 'client', -- name suffix of the file
            maxLines  = 60,       -- lines per player and window
            windowMs  = 10000,    -- length of the window
            maxLength = 300,      -- characters per line, cut off after that
        },
    },

    -- How far a player may stand from a station and still interact with it (metres).
    InteractionDistance = 2.5,

    -- How far a vehicle may stand from a station and still be worked on (metres).
    -- Slightly larger than InteractionDistance so a badly parked car does not block work.
    VehicleDistance = 4.0,

    -- What the server checks before it accepts work on a vehicle (metres from the
    -- vehicle centre). Generous on purpose: lag and long vehicles must not block
    -- normal work, the point is that the car is really there.
    WorkGuard = {
        orderReach   = 20.0, -- caller to vehicle when an order or estimate is written
        startReach   = 40.0, -- mechanic to vehicle when a step starts (he still walks to the shelf)
        finishReach  = 12.0, -- mechanic to vehicle when a step is finished or a car is scrapped
        minStepShare = 0.5,  -- a step counts only after this share of its duration has passed
        -- A bill above the agreed amount by at most this share is charged at the
        -- agreed amount (prices that moved since the estimate); more needs a new
        -- estimate the customer accepts.
        overAgreedShare = 0.1,
    },

    -- How close two mechanics must be to hand over an order (metres). The same
    -- number the colleague list uses - handover goes from hand to hand, not
    -- across the map.
    HandoverDistance = 15.0,

    -- Marker drawn at workshop interaction points when ox_target is unavailable.
    Marker = {
        type     = 21,
        color    = { r = 255, g = 190, b = 60, a = 180 },
        size     = { x = 0.35, y = 0.35, z = 0.35 },
        offsetZ  = 0.0,
        rotate   = true,
        -- NOTE: not read anywhere. The work marker in client/work/hud.lua
        -- draws regardless of distance.
        renderDistance = 15.0,
    },

    -- Blip shown on the map for every workshop that has 'showBlip' set.
    Blip = {
        sprite = 446,
        color  = 47,
        scale  = 0.7,
    },

    -- Mileage is counted on the player's machine and written in batches.
    -- Never lower this below 60, or the database gets a write per minute per driver.
    MileageFlushSeconds = 300,

    -- ─────────────────────────────────────────────────────────────────────
    -- TIME LAPSE (for testing)
    --
    -- For playing through, the real times are unusable: a custody runs a week,
    -- an inspection sticker a month, an engine swap 65 seconds. Whoever tests a
    -- flow waits longer than he watches.
    --
    -- 'TimeScale' compresses the duration of EVERY work step
    -- (shared/order.lua). The waiting times on the other hand are set
    -- individually with their feature - custody, inspection sticker, emergency
    -- service. Lines marked 'TESTWERT' carry their production value in the
    -- comment, so turning them back is no search game.
    --
    -- BEFORE GOING LIVE: TimeScale to 1.0, and the lines marked 'TESTWERT' to
    -- the value named next to them.
    --
    -- 1.0 is real operation. 0.1 turns a minute into six seconds.
    TimeScale = 1.0,

    -- How often the server checks for expired custody and overdue supply orders.
    -- TESTWERT (test value), production 10.
    MaintenanceIntervalMinutes = 10,

    -- Completed orders older than this are deleted on resource start.
    -- 0 disables the cleanup, which will grow the table forever - not recommended.
    OrderRetentionDays = 90,

    -- Maximum entries kept per vehicle in the service book.
    ServiceBookEntries = 20,

    -- ACE permission that allows installing catalog items instantly,
    -- without an order and free of charge. Meant for admins and events.
    AdminAce = 'te_mechanic.admin',

    -- /admintuning is an admin tool of te_bridge (list /teadmin, or te_staff's Staff Center). Its ACE
    -- command.admintuning always counts; a te_staff right named here ('*' = every IC right) counts as well, only
    -- while te_staff runs. false = ACE only.
    AdminTuningStaffRight = false,

    -- Workshop furnishings.
    --
    -- Props the script places itself. They stand at points that are configured
    -- anyway, so nobody has to maintain extra coordinates:
    --
    --   storage  one prop per storage area, at its coordinate
    --   station  one prop per station type, at its coordinate
    --   toolCart one cart per spot from the workshop's 'toolCarts'
    --
    -- If the map already has something at that spot, set the entry to nil -
    -- otherwise two shelves stand inside each other. Everything here is purely
    -- visual; without these props the workshop works unchanged.
    -- What kind of spot a station is.
    --
    -- 'vehicleSpot = true'  The VEHICLE must stand there. Every station is one:
    --                       lift, paint booth and dyno are spots for a car.
    -- 'vehicleSpot = false' The MECHANIC must stand there. There is currently no
    --                       such spot - tools come from the tool cart, which is
    --                       pulled to the vehicle instead of driving the vehicle
    --                       to it.
    --
    -- Without an entry vehicleSpot = true applies.
    Stations = {
        lift       = { vehicleSpot = true },
        paintbooth = { vehicleSpot = true },
        dyno       = { vehicleSpot = true },
        aircraft   = { vehicleSpot = true },
    },

    -- Helicopters and planes.
    --
    -- They need neither lift nor paint booth. Work happens at ONE fixed spot per
    -- workshop - a station 'aircraft' in Workshops - for EVERY step,
    -- also those that otherwise need no station. It is enough for the aircraft
    -- to be within 'radius' metres of that point: you do not set a helicopter
    -- down to the centimetre.
    --
    -- If a workshop has no such spot, work happens where the aircraft stands -
    -- lift and booth are still dropped.
    --
    -- The spot does not require the tool cart (Config.Decor.toolCart.
    -- skipStations): it stands in the hall, and a landing pad is rarely next to
    -- it.
    --
    -- 15 helicopter  16 plane
    Aircraft = {
        classes = {
            [15] = true,
            [16] = true,
        },

        -- Default for the radius. A station can differ with 'radius'.
        radius = 20.0,

        -- Where the mechanic stands at the aircraft.
        --
        -- The standing spots at the vehicle are computed from its bounding box
        -- (client/work/workspot.lua). For a helicopter that includes the main
        -- rotor, for a plane the wings - the points would be several metres
        -- next to the fuselage. Here the box is limited to roughly the
        -- fuselage: half width and half length in metres, measured from the
        -- centre. The standing spot is then 'Config.Work.standoff' in front.
        workHull = {
            halfWidth  = 1.2,
            halfLength = 4.5,
        },
    },

    -- The estimate from the fault diagnosis (server/workshop/estimate.lua).
    Estimate = {
        -- Radius in metres in which the mechanic can pick a recipient. The
        -- customer should stand next to him, not at the other end of town.
        range = 20.0,

        -- How many percent the mechanic may take off on top of the agreed
        -- discount. 0 switches the reduction off.
        maxDiscount = 30,

        -- How long a sent estimate stays valid (seconds). After that it is
        -- gone, and the mechanic has to send it again.
        timeoutSeconds = 300,
    },

    Decor = {
        enabled = true,

        -- From which distance a workshop places its props (metres). Props
        -- created in an unloaded part of the map get no room in the interior
        -- and tend to disappear again - so each workshop waits until someone
        -- is there. Whoever logs in next to the workshop notices nothing.
        spawnDistance = 150.0,

        -- The storage places NO prop by default.
        --
        -- With ONE storage per workshop, the four entries under 'storage' are
        -- only shelf points the mechanic walks to - and the map usually already
        -- has something there. A second shelf next to it would stand in the way
        -- or in the wall.
        --
        -- The table stays so a workshop can place one again if needed: the key
        -- is the storage area, the value a prop as for 'station' below.
        storage = {},

        -- One prop per station type.
        --
        -- NOTE for lift and paint booth: their coordinate is the spot of the
        -- VEHICLE. Without 'offset' the prop stands in the middle of the car.
        --
        --   offset   offset as seen from the station: X to the right, Y forward,
        --            Z up. Rotated along, so the numbers are the same in every
        --            workshop, however the box lies in the map.
        --   heading  extra rotation of the prop against the station's facing.
        --   onGround Puts the prop on the ground instead of taking the station's
        --            height. The right way for everything that stands on the
        --            ground: the station height is that of the VEHICLE and is
        --            almost always off. Replaces offsetZ, which is then not
        --            needed.
        station = {
            -- The paint booth stands AROUND the vehicle spot, hence no
            -- sideways offset. If the station point does not sit centred in
            -- the booth, that is the model's origin - then shift it here with
            -- 'offset' (X to the right, Y forward, as seen from the station).
            paintbooth = { model = '@painter', onGround = true },
        },

        -- The tool cart that is pulled to the work spot.
        --
        -- Without a cart in reach there are no tools and thus no work step.
        -- Whoever works at the last lift has to fetch it once - after that it
        -- stays there until someone pulls it away.
        --
        -- Where it stands at first is given by 'toolCarts' of the workshop in
        -- Workshops - one cart per entry.
        toolCart = {
            -- On false: tools are always at hand, the cart stays decoration.
            required = true,

            -- The model of the cart.
            --
            -- The workbench cart from the prop pack. Its drawer opens while
            -- the mechanic takes tools out and closes when he has them - for
            -- everyone watching. The older cart 'ina_toolchest' is still in
            -- stream/.
            model = '@mech_workbench',

            -- How far from the mechanic a cart may be parked (metres). Without
            -- this limit the cart could be placed anywhere on the map - the
            -- coordinate comes from the client.
            parkRange = 30.0,

            -- How far the cart may be from the VEHICLE (metres).
            -- Measured from the car, not from the mechanic: the requirement is
            -- that the cart is at the work spot - where the mechanic stands
            -- right now does not matter, for a tyre change he walks around the
            -- car anyway.
            --
            -- Measured from the VEHICLE CENTRE, and a pickup alone is 5 m long:
            -- 4 m would count a cart at the rear as too far away. 8 m covers a
            -- long vehicle plus a parked cart and still means "at this work
            -- spot" and not "somewhere in the hall".
            reach = 8.0,

            -- Stations where work happens without a cart. In the paint booth
            -- the spray gun hangs on the wall - pulling the tool cart there
            -- would be pure walking.
            skipStations = {
                paintbooth = true,
                -- The spot for helicopters and planes, see Config.Aircraft.
                aircraft = true,
            },

            -- Where the cart is while being pushed.
            --
            --   X  sideways, Y  distance forward
            --   Z  only fine correction up/down
            --
            -- The height does NOT come from here: the cart is guided on the
            -- ground, and how high its origin sits above the ground is measured
            -- by the script on the parked cart when picking it up. A model
            -- change therefore needs no new number. Z stays for the case that
            -- it still sits a finger too low.
            carryOffset = { x = 0.0, y = 0.85, z = 0.0 },

            -- Rotation against the mechanic's facing, in degrees. 0 means: the
            -- cart points the same way as he does.
            carryHeading = 90.0,

            -- Posture while pushing, two parts - each can be set to nil:
            --
            --   dragClipset  changes the WALK. Off: the mechanic walks normally
            --                and only pushes with his arms. Whoever finds a
            --                fitting clipset name enters it here. A wrong name
            --                costs nothing but a message in the client console.
            --   dragAnim     puts the ARMS forward.
            --
            -- NOTE, the two are NOT interchangeable: a clipset is not an
            -- animation dictionary. Entering 'anim@move_m@trash' as
            -- dragAnim.dict loads nothing and the arms stay down - hence the
            -- same dictionary the mechanic already uses for carrying parts
            -- (Config.Carry.walkAnim).
            --
            -- If the hands do not fit the handle: do not look for another
            -- animation, shift the cart to the hands via carryOffset.
            dragClipset = nil,
            dragAnim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },

            -- Key to park while the cart is pulled. 73 is X.
            -- A target menu does not work here: the cart hangs on the own ped
            -- and is thus unreachable for the target ray. Change
            -- 'tools.park_key' in the locale file to match, it holds the key
            -- name shown.
            parkControl = 73,

            -- How long taking out the tool takes (milliseconds).
            pickTime = 1500,
        },

        -- The oil drain pan stands under the vehicle during an oil change and
        -- disappears afterwards.
        oilTub = {
            -- The drain pan from the prop pack. Like the older 'ina_oiltub' it
            -- has its origin on the ground, so the offset below applies
            -- unchanged.
            model = '@part_drain_pan',
            -- Offset from the vehicle centre: a bit to the rear, onto the ground.
            offset = { x = 0.0, y = -0.6, z = -0.9 },
            -- For which services it appears.
            services = { oil = true, fullservice = true },
        },

        -- The compressor next to every paint booth (prop pack).
        --
        -- When a mechanic takes the spray gun, a hose hangs between it and the
        -- nearest compressor - for everyone watching. While nobody paints, the
        -- gun hangs on the compressor.
        --
        --   offset   as seen from the booth, like 'station' above: X to the right,
        --            Y forward. The compressor is put on the ground.
        --   heading  extra rotation against the booth.
        --   hose     hose length in metres. Further away nothing hangs on it.
        --
        -- If it stands in the wall: place it exactly at the station with
        -- 'compressor = { x = , y = , z = , w = }' or use 'compressor = false' for none. Set
        -- to nil there is none anywhere.
        --
        -- The offset is an estimate (2.4 m next to the vehicle centre, 1.5 m to
        -- the rear). The booths in the maps differ in width.
        compressor = {
            model   = '@mech_compressor',
            offset  = { x = 2.4, y = -1.5, z = 0.0 },
            heading = 270.0,
            -- Length of the hose. Further than that from the compressor there
            -- is none. The paint points lie around the vehicle (WorkSpot.side),
            -- and for a truck the front one is about 7 m from the compressor -
            -- 12 covers that.
            --
            -- 'false' switches the hose off. To turn it on again enter a
            -- length, e.g. 12.0.
            hose    = false,
            -- Only inside the booth does the hose hang on the gun: this far
            -- (horizontally, metres) from the booth's vehicle spot. Outside it
            -- would run taut through the booth wall.
            boothRadius = 4.5,
        },
    },

    -- Tyre change.
    --
    -- The flow per wheel: loosen, take off, separate the tyre from the rim, fit
    -- the new tyre, mount the wheel again. Which prop is in hand for that is
    -- below.
    -- ============================================================================
    -- WHAT A CRASH DOES TO THE ENGINE
    --
    -- GTA damages almost only the bodywork on an impact. Engine health stays
    -- nearly untouched, which is why crashes feel consequence-free: the car looks
    -- dented and drives like new.
    --
    -- Here the body loss is therefore transferred to the ENGINE - a method
    -- proven in earlier damage scripts.
    --
    -- NOT to be confused with 'Config.Wear.crash': that is the wear a crash adds
    -- to the core parts, which the workshop bills later. This is about acute
    -- drivability.
    -- ============================================================================
    Crash = {
        enabled = true,

        -- The amplifier. A body loss of 10 on a sedan (factor 0.6) thus
        -- becomes 10 * 3.0 * 0.6 = 18 points of engine damage.
        factor = 3.0,

        -- From which COMPUTED value anything happens at all. Measured over a
        -- second, not per frame: an impact spreads over several frames, and
        -- individually none of them would cross the threshold.
        threshold = 10.0,

        -- How much of it also goes to the body.
        toBody = 0.1,

        -- It does not go below this. At 100 the vehicle is undrivable but not
        -- gone for good - the tow truck still has something to fetch.
        minEngineHealth = 100.0,
        minBodyHealth = 100.0,

        -- How much a class takes. A motorbike has no crumple zone, a truck
        -- takes more.
        byClass = {
            [0]  = 0.6,  --  0: compacts
            [1]  = 0.6,  --  1: sedans
            [2]  = 0.6,  --  2: SUVs
            [3]  = 0.6,  --  3: coupes
            [4]  = 0.6,  --  4: muscle
            [5]  = 0.6,  --  5: sports classics
            [6]  = 0.6,  --  6: sports
            [7]  = 0.6,  --  7: super
            [8]  = 0.2,  --  8: motorcycles
            [9]  = 0.6,  --  9: off-road
            [10] = 0.5,  -- 10: industrial
            [11] = 1.0,  -- 11: utility
            [12] = 1.0,  -- 12: vans
            [13] = 1.0,  -- 13: cycles
            [14] = 0.5,  -- 14: boats
            [15] = 0.1,  -- 15: helicopters
            [16] = 0.1,  -- 16: planes
            [17] = 0.4,  -- 17: service
            [18] = 0.6,  -- 18: emergency
            [19] = 0.1,  -- 19: military
            [20] = 0.8,  -- 20: commercial
            [21] = 0.1,  -- 21: trains
        },
    },

    Wheels = {
        -- Minimum duration of an intermediate step at the wheel, in
        -- milliseconds.
        --
        -- A wheel change splits into five sections (loosen, take off, pull the
        -- tyre, fit the new one, mount), a brake into three. The service
        -- duration is divided - short services give sections of under a
        -- second, which look like a bug rather than work. This number is the
        -- lower bound; the service then takes correspondingly longer than
        -- stated in Services.
        minPhase = 2500,

        -- Top speed in km/h while a wheel is completely MISSING. 0 switches
        -- the limit off.
        --
        -- te_mechanic tears a wheel off itself on a heavy crash
        -- (client/vehicle/damage.lua). Without this number the car keeps
        -- driving unchanged afterwards - GTA has no physics of its own for three
        -- wheels that would make it unpleasant by itself.
        missingSpeedLimit = 50,

        -- Make the wheel on the vehicle disappear while it is being worked on.
        --
        -- It is NOT torn off but pushed to the axle centre and thus sits inside
        -- the body - that can be undone with one number. Tearing off would also
        -- work, but GTA knows no way back; the wheels would be missing after the
        -- change.
        --
        -- On 'false' the wheel stays visible and is only handled.
        detach = true,

        -- Where the removed wheel is pushed (metres from the vehicle centre).
        -- 0.0 means axle centre.
        hiddenOffset = 0.0,

        -- How far the removed wheel is tilted, in radians. Pushed to the
        -- centre it disappears sideways but still sticks out at the bottom -
        -- laid flat it is gone. 1.5708 is a quarter turn (90°), 0.0 leaves it
        -- upright, nil switches tilting off completely.
        --
        -- The original value is measured beforehand and written back on
        -- mounting, so a tuned camber survives the wheel change.
        hiddenRotation = 1.5708,

        -- How close the mechanic must stand to the wheel (metres).
        reach = 1.5,

        -- The three wheels the mechanic holds in hand during the change. If a
        -- prop does not fit: swap names, the models are all in stream/.
        --
        -- Each with its OWN hold position: the models have different origins,
        -- so a shared position fits at most one of them. Without one the one
        -- from 'Config.Carry.presets.wheel' applies - a bare model name as a
        -- string still works.
        --
        -- The models are from the prop pack. The hold positions are converted
        -- from the older models, not measured in game: from the dimensions of
        -- both models (their bounding box) the offset was shifted so the new
        -- part sits with its centre where the old one's centre was. The prop
        -- pack models have their origin on the GROUND instead of the centre.
        -- For the rim the wheel axis is on X instead of Y, so it is rotated by
        -- 90 degrees. Starting values - verify with /mechanic_grip. The old
        -- lines are above each entry.
        props = {
            -- Tyre on rim, the whole wheel.
            -- old: 'ina_tire_casing', pos (0.0895, 0.0600, -0.3232)
            complete = {
                model = '@part_wheel',
                pos   = { x = 0.0781, y = -0.2490, z = -0.4295 },
                rot   = { x = -71.02, y = 2.00, z = 0.00 },
                bone  = 28422,
            },

            -- Only the tyre. Same dimensions as the complete wheel, hence no
            -- hold position of its own (Config.Carry.presets.wheel applies).
            -- old: 'ina_tire_casing_model'
            tire = '@part_tire',

            -- Only the rim.
            -- old: 'ina_rim', pos (0.0665, 0.1700, -0.2238), rot (-1.01, 0.00, -63.01)
            rim = {
                model = '@part_rim',
                pos   = { x = 0.0600, y = 0.1667, z = -0.4647 },
                rot   = { x = 0.00, y = 1.01, z = 26.99 },
                bone  = 28422,
            },
        },
    },

    -- Catalog camera.
    Catalog = {
        -- How far the camera aims past the vehicle, in metres. The panel covers the
        -- left side of the screen, so the car is pushed into the free half instead
        -- of sitting behind the menu.
        --
        -- Larger value = car further right. A negative one moves it left, for a
        -- panel on the other side. 0 centres it again.
        cameraSideOffset = 1.6,

        -- A catalog point belongs to the station whose centre is nearest to it,
        -- if that centre is at most this far away (metres, flat). The catalog
        -- then takes the vehicle on THAT station (within VehicleDistance of its
        -- centre), not the one next to the customer: in front of a lift you
        -- stand further from the car than VehicleDistance, and a wider radius
        -- around the player would catch the car on the neighbouring lift.
        -- A point without a station that close keeps the radius around the player.
        stationReach = 8.0,

        -- Maximum number of services in ONE request: order, draft, repair
        -- order and estimate.
        --
        -- This is a protective limit against crafted requests, not a game
        -- rule. It must stay above what the catalog offers (currently around
        -- 120 services), otherwise a complete build is silently rejected.
        maxServices = 150,

        -- Pages "build vehicle" does NOT show.
        --
        -- Maintenance confused players: what is there the mechanic finds via
        -- "read vehicle" anyway and offers from there. Everything stays
        -- orderable - only the page in the catalog is dropped. To show it
        -- again: delete the entry or set it to 'false'.
        hiddenCategories = {
            maintenance = true,
        },
    },

    -- Carrying parts.
    --
    -- A part does not appear out of thin air: the mechanic walks to the storage
    -- area it belongs to, picks it up, carries it to the vehicle and fits it. Which
    -- area that is comes from Parts - a service that needs no part has
    -- nothing to fetch and skips the walk.
    --
    -- The models are stock game assets from the Import/Export update. They are NOT
    -- streamed by anybody, so they stay available when rcore_tuning is switched off.
    -- Offsets and rotations are the values rcore_tuning uses in production, which
    -- saves a session of nudging a bumper until it stops sticking out of a wrist.
    --
    -- A service normally needs no entry at all: the preset is derived from the
    -- storage area its part comes from (see 'byArea' below). Only where a specific
    -- shape looks better does a service say so itself, with carry = 'spoiler'.

    -- Tile groups in the catalog. Several services the customer chooses between
    -- share one tile: four engine tiers are one decision, not four. In the panel
    -- the members are on top, everything else below.
    --
    -- 'label' is the tile name, 'hint' the line below it. A service joins a
    -- group by setting group = '<id>'.
    ServiceGroups = {
        mainpaint = {
            label = 'Primary paint',
            hint  = 'Choose the finish',
        },
        secondpaint = {
            label = 'Secondary paint',
            hint  = 'Choose the finish',
        },
        powertrain_engine = {
            label = 'Engine',
            hint  = 'Choose the tier',
        },
        powertrain_gearbox = {
            label = 'Transmission',
            hint  = 'Choose the tier',
        },
        powertrain_brakes = {
            label = 'Brakes',
            hint  = 'Choose the tier',
        },
        powertrain_armour = {
            label = 'Armour',
            hint  = 'Choose the protection class',
        },
        chassis = {
            label = 'Suspension',
            hint  = 'Choose the version',
        },
        protection_wax = {
            label = 'Car wax',
            hint  = 'Choose how long it lasts',
        },
        protection_seal = {
            label = 'Paint sealant',
            hint  = 'Choose the protection level',
        },
    },

    Carry = {
        -- Which part the mechanic carries if the service says nothing else.
        -- That is the PROP choice and has nothing to do with the posture -
        -- 'byZone' further down decides that.
        byArea = {
            tires  = 'wheel',
            engine = 'engine',
            body   = 'part',
            -- Paint is brought as a CAN, not as a gun. 'spray' (the spray gun)
            -- stays the tool for the spraying step itself (Carry.toolFor) -
            -- carried in the box posture it looked like a box without a box.
            paint  = 'paintcan',
        },

        -- The postures by their names. A service can force one of them via
        -- 'posture = ...'.
        postures = {
            crouch   = ANIM_CROUCH,
            forward  = ANIM_FORWARD,
            stand    = ANIM_STAND,
            bay      = ANIM_BAY,
            panel    = ANIM_PANEL,
            overhead = ANIM_OVERHEAD,
        },

        -- WHICH POSTURE BELONGS TO WHICH SPOT ON THE VEHICLE.
        --
        -- The zones are the same as in Work, which already says where
        -- each part sits. That is the right basis: the posture follows from WHERE
        -- the work happens, not from which shelf the part came from. Hung on the
        -- shelf, the mechanic would hammer on headlights and windows (both from
        -- the bodywork shelf) and lean into the engine bay for the suspension.
        byZone = {
            engine   = 'bay',      -- leaning into the engine bay
            front    = 'stand',    -- headlights, grille, bumper
            rear     = 'stand',    -- rear bumper, spoiler, plate
            boot     = 'stand',    -- boot
            exhaust  = 'crouch',   -- low, at the rear
            roof     = 'stand',
            fuel     = 'stand',
            cabin    = 'stand',    -- through the open driver door
            flank    = 'stand',    -- side skirts, wraps, windows in general
            door_fl  = 'stand',
            door_fr  = 'stand',
            door_rl  = 'stand',
            door_rr  = 'stand',
            under    = 'crouch',   -- if the vehicle is up, 'overheadAnim'
                                   -- applies anyway
            wheel_fl = 'crouch',
            wheel_fr = 'crouch',
            wheel_rl = 'crouch',
            wheel_rr = 'crouch',
        },

        -- Bone the prop hangs off while walking. 28422 is IK_R_Hand, the right hand
        -- itself; 57005 is PH_R_Hand, the grip point a little further out.
        defaultBone = 28422,

        -- Bone for the prop in the SECOND hand. 60309 is PH_L_Hand, the left -
        -- the same the large parts hang on when carried with two hands.
        offhandBone = 60309,

        -- Animation while walking with a part.
        -- A preset can name its own 'walkAnim' (same shape). This one is the
        -- box posture with both arms - right for bumper, hood and engine part,
        -- wrong for everything carried with one hand.
        walkAnim = { dict = 'anim@heists@box_carry@', clip = 'idle', flag = 49 },

        -- Fallback animation when installing, if the preset below names none.
        -- 'fixing_a_player' is the one for work ON the vehicle - 'fixing_a_ped'
        -- would be for work on a person. It is crouched: right for a car on the
        -- ground, wrong for one overhead.
        --
        -- Whoever sees it everywhere probably only has presets without 'anim'.
        workAnim = ANIM_CROUCH,

        -- Applies instead as soon as the vehicle is up on the lift. With the
        -- arms raised (see ANIM_OVERHEAD above), so working under a raised car
        -- is visible.
        overheadAnim = ANIM_OVERHEAD,

        -- From this platform height on, the overhead animation is used (metres).
        overheadFrom = 0.9,

        -- How long picking a part off the shelf takes, in milliseconds.
        pickupTime = 3000,

        -- The diagnostic device the mechanic holds while reading out.
        scanner = {
            model = '@carscanner',
            pos   = { x = 0.0696, y = 0.0300, z = 0.0000 },
            rot   = { x = -71.02, y = 2.00, z = 0.00 },
            bone  = 28422,
        },

        -- Our own props (stream/) have their own origins - the offsets below
        -- are therefore neutral and want to be adjusted once in game. The
        -- imp_prop_* entries come from the base game and carry proven values;
        -- they are already right.
        --
        -- NOTE: a prop with pos/rot at 0,0,0 hangs at the model's origin and
        -- thus almost never in the hand. Measure in game with a prop editor.
        --
        -- An offset always applies ONLY to the animation it was measured with:
        -- another hand posture means other numbers. Whoever swaps an 'anim'
        -- re-measures the preset for it.
        --
        -- 'anim' is the posture in which this part is worked on. Without an
        -- entry workAnim above applies - which makes every job look the same.
        -- Always measure IN this posture, otherwise the part sits off.
        presets = {
            -- ─────────────────────────────────────────────────────────────
            -- THE MODELS ARE FROM THE PROP PACK.
            --
            -- The numbers are CONVERTED from the older values, not measured in
            -- game: from the dimensions of both models (their bounding box) the
            -- offset is shifted so the new part sits with its centre where the
            -- old one's centre was. The prop pack models mostly have their
            -- origin on the GROUND instead of the centre - with the old numbers
            -- they would have hung next to the hand.
            --
            -- Where the new model lies differently in space, the rotation is
            -- adjusted: the wheel has its axis on X instead of Y (90 degrees
            -- around Z), the torque wrench lies lengthwise on Y instead of
            -- upright on Z (90 degrees around X). For 'spoiler', 'engine' and
            -- 'turbo' the old models were from the base game, whose dimensions
            -- are not available here - there it is assumed their origin was in
            -- the centre.
            --
            -- The spray gun carries the values from the prop pack itself.
            --
            -- ALL STARTING VALUES: verify with /mechanic_grip (Config.Debug).
            -- The old line is a comment above each entry.
            -- ─────────────────────────────────────────────────────────────

            -- BODY PARTS, own models.
            --
            -- The usual values for a BOX in the posture 'anim@heists@box_carry@'
            -- put the model origin 25 cm above the left hand's grip point, i.e.
            -- in front of the chest. For a box that is right: its origin is in
            -- the centre. A vehicle door has its origin at the hinge and is over
            -- a metre large - it would stand as a huge surface in front of the
            -- mechanic instead of hanging in his hands. Hence separate values
            -- per part.
            --
            -- The posture stays the two-handed box posture for ALL five: no own
            -- 'walkAnim', so Config.Carry.walkAnim above applies. Nobody carries
            -- a door or a hood one-handed. (The preset's own 'walkAnim' only
            -- applies to the paint can.)
            --
            -- NOTE, NOT MEASURED YET: the values below are starting values,
            -- separate per part, because a pipe lies differently in the hand
            -- than a surface. They must be adjusted in game under 'box_carry'.
            -- Bone 60309 is PH_L_Hand.

            -- Bumpers: curved beams, across in front of the body - that is what
            -- the box posture is made for. Only lower than the box, because the
            -- origin of these models does not sit in the centre.
            -- old: bumper/rear = 'ina_rear_bumper', pos (0.0250, 0.0800, 0.1000)
            bumper   = { model = '@part_bumper_front', pos = { x = 0.2416, y = -0.1335, z = 0.0467 }, rot = { x = -145.00, y = 290.00, z = 0.00 }, bone = 60309 },
            rear     = { model = '@part_bumper_rear',  pos = { x = 0.2393, y = 0.2126, z = 0.2880 },  rot = { x = -145.00, y = 290.00, z = 0.00 }, bone = 60309 },

            -- Surfaces: hood and door stand UPRIGHT with the surface towards the
            -- body, otherwise a square metre of sheet metal sticks out forward.
            --
            -- They need DIFFERENT rotations, because the models lie differently
            -- in their own origin:
            --
            --   ina_car_door    already stands UPRIGHT (height on Z, length on -Y,
            --                   thickness on X, origin at the hinge).
            --   ina_car_bonnet  lies FLAT (width 1.94 m on X, length 1.43 m on +Y,
            --                   thickness only on Z, origin centred at the hinge
            --                   edge).
            --
            -- The same rotation on both would mean: the door stands, the hood
            -- lies - as sheet metal across in the air. The hood therefore gets
            -- its own rotation that brings it into the same position as the
            -- door: thickness to the side, width horizontal in front of the
            -- body, length downwards. Z is 10 cm higher than the door, because
            -- the hood is 16 cm longer and would otherwise drag on the ground.
            --
            -- The rotation is derived from the model dimensions, not measured:
            -- it NEEDS checking in game, under 'anim@heists@box_carry@'. Which
            -- preset is carrying is in the log (client/work/carry.lua, 'carried:
            -- <model> (shelf ..., bone ..., offset ...)') - that shows which line
            -- here is meant when re-measuring.
            --
            -- Now 'ina_part_hood' and 'ina_part_door_glass'. Both lie in the same
            -- axes as their predecessors (hood flat, door upright), so the
            -- rotation stays - only the origin sits differently: for the hood
            -- centred instead of at the hinge edge, for the door on the ground
            -- instead of at half height.
            -- old: hood = 'ina_car_bonnet', pos (0.0300, 0.0800, -0.0500)
            -- old: door = 'ina_car_door',   pos (0.0300, 0.0800, 0.0500)
            hood     = { model = '@part_hood',       pos = { x = -0.0783, y = 0.0800, z = 0.6905 }, rot = { x = 90.00, y = 0.00, z = 90.00 }, bone = 60309 },
            door     = { model = '@part_door_glass', pos = { x = -0.1352, y = 0.6382, z = 0.6653 }, rot = { x = -90.00, y = 0.00, z = 180.00 }, bone = 60309 },

            -- Pipe, carried lengthwise across in front of the body.
            -- old: 'ina_exhaust', pos (0.0250, 0.1000, 0.0000)
            exhaust  = { model = '@part_muffler',    pos = { x = 0.0329, y = 0.1000, z = -0.0388 }, rot = { x = -90.00, y = 0.00, z = 90.00 },  bone = 60309 },
            -- 'wheel' gives the hold position for ALL wheel parts, also those from
            -- Config.Wheels.props. There is no own 'tire' preset here: tyre work
            -- never runs through Carry.run.
            -- old: wheel = 'ina_rim',           pos (-0.0500, 0.1600, 0.3200), rot (-130.00, -55.00, 150.00)
            -- old: brake = 'ina_brake_caliper', pos (0.0696, 0.0192, 0.0000)
            -- old: oil   = 'ina_oilcan',        pos (0.3649, 0.0311, 0.0716)
            wheel    = { model = '@part_wheel',     pos = { x = -0.2101, y = 0.4184, z = 0.4406 }, rot = { x = 31.77, y = 115.70, z = -72.43 }, bone = 60309 },
            brake    = { model = '@part_brake_kit', pos = { x = 0.0648, y = -0.1618, z = -0.0972 }, rot = { x = -62.01, y = -3.00, z = -5.00 }, bone = 28422 },
            oil      = { model = '@part_oil_can',   pos = { x = 0.3764, y = -0.0096, z = 0.0570 }, rot = { x = -168.03, y = 88.00, z = -78.03 }, bone = 28422 },
            -- Measured under the spray motion (Services.paint,
            -- 'sprayAnim'); whoever changes the animation re-measures. Bone 28422
            -- is IK_R_Hand and stays right.
            -- The sponge for the car wash. Values and prop taken from the emote
            -- 'clean' of rpemotes-reborn (AnimationList.lua) - they are measured
            -- there, and the same hand holds the same part.
            sponge   = { model = '@prop_sponge_01',   pos = { x = 0.0, y = 0.0, z = -0.01 },       rot = { x = 90.0, y = 0.0, z = 0.0 },      bone = 28422 },

            -- The spray gun from the prop pack. Its nozzle point is in
            -- Services.paint ('sprayEffect.nozzle'). The compressor
            -- hose hangs on this gun (Config.Decor.compressor) - whoever enters
            -- another model here gets the hose on that one.
            -- old: 'ina_car_spray', pos (0.0886, 0.0400, -0.0027), rot (0.0, -3.0, -174.01), bone 36029
            --
            -- LEFT hand (bone 36029, IK_L_Hand): the spray motion raises the
            -- left; on the right (prop pack, 57005) the gun hung wrong. pos/rot
            -- measured with a prop editor; the bone chosen there does not apply,
            -- it stays 36029.
            -- Prop pack values (57005): pos 0.10/0.02/-0.03, rot -80/0/-95
            spray    = { model = '@mech_spraygun', pos = { x = 0.0392, y = 0.0349, z = -0.0022 }, rot = { x = 87.00, y = 88.98, z = -168.05 }, bone = 36029 },

            -- The paint can on the way from the shelf to the vehicle
            -- (byArea.paint).
            --
            -- Base game model, carried one-handed on the right arm - the posture
            -- is the one with the jerry can, arm loosely down. Bone 57005 is
            -- PH_R_Hand, the grip point.
            --
            -- NOT MEASURED YET: pos/rot are a starting value. Adjust in game under
            -- exactly this walkAnim, otherwise the can floats next to the hand.
            paintcan = {
                model    = '@prop_cs_spray_can',
                pos      = { x = 0.1200, y = 0.0200, z = -0.0300 },
                rot      = { x = -90.0, y = 0.0, z = 0.0 },
                bone     = 57005,
                walkAnim = { dict = 'move_weapon@jerrycan@generic', clip = 'idle', flag = 49 },
            },
            -- The wrench is a TOOL, not a part: it moves through all three
            -- postures, depending on where the work is. The 'anim' here is only
            -- the fallback in case it is grabbed without a part - standing
            -- forward is the least conspicuous for that.
            --
            -- Its offset is to be measured under 'mini@repair'. Both clips of
            -- this dict (crouched and standing) have the same hand grip, so one
            -- value applies to two postures. Only overhead (ANIM_OVERHEAD) the
            -- hand grips differently - if the wrench hangs too crooked there,
            -- the preset deserves an own overhead offset, not the animation a
            -- compromise.
            -- old: 'ina_torque_wrench', pos (0.0149, -0.0577, -0.0455), rot (-57.02, 50.00, 3.98)
            wrench   = { model = '@part_torque_wrench', pos = { x = 0.1434, y = 0.0533, z = 0.0072 }, rot = { x = 20.48, y = 26.43, z = -50.88 }, bone = 28422 },

            -- Base game, values taken from production. 'part' stays like this:
            -- for a generic body part the prop pack has nothing more fitting
            -- than the bumper, and 'bumper' already carries that.
            part     = { model = '@imp_prop_impexp_front_bumper_01a', pos = { x = 0.0, y = -0.1, z = 0.014 },      rot = { x = 102.0, y = -6.0, z = -182.0 } },
            -- old: spoiler = 'imp_prop_impexp_spoiler_01a',     pos (0.0, -0.1, 0.014)
            -- old: engine  = 'imp_prop_impexp_engine_part_01a', pos (0.0, 0.0, -0.191)
            -- old: turbo   = 'imp_prop_impexp_exhaust_01',      pos (0.0, 0.0, -0.191)
            spoiler  = { model = '@part_spoiler',    pos = { x = -0.0318, y = -0.3207, z = 0.0713 }, rot = { x = 102.0, y = -6.0, z = -182.0 } },
            engine   = { model = '@part_air_filter', pos = { x = -0.0010, y = 0.0000, z = -0.2989 }, rot = { x = 0.0, y = 0.0, z = 0.0 } },
            turbo    = { model = '@part_turbo',      pos = { x = -0.0213, y = -0.0160, z = -0.3000 }, rot = { x = 0.0, y = 0.0, z = 0.0 } },
        },
    },

    -- The condition display at the wheel.
    --
    -- Without it, whoever enters gets one message ("maintenance due: engine
    -- oil") and nothing after that. How bad the car is only shows again in the
    -- workshop.
    --
    -- Why here and not in the server HUD: a typical HUD resource is escrow
    -- encrypted and offers no display point to extend. An own window in
    -- te_mechanic's existing NUI is the way that survives an update of the
    -- foreign HUD.
    VehicleHud = {
        enabled = true,

        -- Plate and mileage: the corner and its distance from the screen edge
        -- in vh. The same unit as the server HUD, so both sit the same at any
        -- resolution.
        --
        -- Top left can be tight: a server HUD may put time and date there
        -- itself (roughly 4 vh to 7.5 vh), with its notifications from 15 vh.
        -- These two lines sit in between. Without a background any overlap
        -- shows immediately.
        position = 'top-left',
        offset = { y = 9, x = 2 },

        -- The tile row with inspection sticker and wear. By default above the
        -- server HUD's speedometer: its block reaches up to about 12.5 vh,
        -- plus the 0.75 vh the strip under a tile reaches down. Whoever
        -- switches the speedometer off sets y to 4 here.
        iconPosition = 'bottom-right',
        iconOffset = { y = 15, x = 4 },

        -- From which state a part gets a tile:
        -- 'worn' (from 60 %), 'critical' (from 85 %) or 'failed' (from 100 %).
        --
        -- NOT all twelve parts: a row in which everything always lights up
        -- nobody reads after three days. It should stand out when something is
        -- added.
        showFrom = 'worn',

        -- At most this many tiles. Anything beyond that is a case for the
        -- workshop anyway, not for a glance while driving.
        maxEntries = 4,

        showMileage = true,
        showInspection = true,
    },

    -- Cleaning a vehicle, without an order.
    --
    -- An employee should be able to clean a car at any time - via the eye
    -- option on the vehicle, without an order, without a paint booth and
    -- without an invoice. That is handwork with bucket and cloth, not the wash
    -- from 'Services'.
    --
    -- The paid car wash stays next to it: it runs in the booth, goes once
    -- around the car and costs. This one is the quick wipe in between.
    Cleaning = {
        enabled = true,

        -- How long wiping takes (milliseconds). Short: it is a gesture, not a
        -- work service. 'Config.TimeScale' does NOT apply here - this is no
        -- order step.
        duration = 8000,

        -- How close you must stand to the vehicle.
        distance = 2.5,

        -- The same posture as for waxing (Protection): wiping is
        -- wiping. Swapping it only changes the look.
        anim = { dict = 'timetable@maid@cleaning_surface@base', clip = 'base', flag = 49 },
    },

    -- The workshop tablet in hand.
    --
    -- Whoever opens the tablet should also hold it. Otherwise the mechanic
    -- stands there with empty hands staring into nothing while a panel is open
    -- in front of him - to everyone else it looks as if he does nothing.
    --
    -- 'prop_cs_tablet' is the tablet from the story, and the tourist map is
    -- the posture for it: both hands in front of the body, looking down. A
    -- phone animation only holds one hand at the ear and does not fit.
    --
    -- The offsets are ESTIMATES and to be re-measured in game - as with every
    -- other prop here. Bone 28422 is IK_R_Hand.
    Tablet = {
        enabled = true,
        model   = '@prop_cs_tablet',
        anim    = { dict = 'amb@world_human_tourist_map@male@base', clip = 'base' },
        bone    = 28422,
        pos     = { x = 0.02, y = 0.02, z = -0.02 },
        rot     = { x = 20.0, y = 160.0, z = 0.0 },
    },

    -- Vehicle lift.
    --
    -- The height is shared as a target value, never as a movement: the server says
    -- "this lift is at 1.2", every machine raises its own copy of the platform. So
    -- everybody sees the same thing without a position going over the network
    -- twenty times a second.
    Lift = {
        -- How far the platform travels upwards, in metres.
        maxHeight = 1.6,
        -- One press of the fine adjustment.
        step = 0.1,
        -- Travel speed in metres per second. Slower looks heavier, but makes the
        -- mechanic wait - somewhere around half a metre is a good compromise.
        speed = 0.45,
        -- Preset working heights offered in the lift menu.
        presets = {
            { label = 'Lowered',        height = 0.0 },
            { label = 'Wheel height',   height = 0.6 },
            { label = 'Working height', height = 1.2 },
            { label = 'Underbody',      height = 1.6 },
        },
        -- Work that needs the vehicle in the air. A step whose service is listed
        -- here is refused while the lift is down, and the lift is raised to the
        -- given height before the work starts.
        workHeights = {
            wheels     = 0.6,
            rearwheels = 0.6,
            tires      = 0.6,
            tire       = 0.6,
            exhaust    = 1.6,
            sideskirt  = 1.6,
            hydraulics = 1.6,
            suspension = 1.6,
        },
        -- Working height per ZONE, for everything not listed individually above.
        --
        -- A lift is there to get UNDER the vehicle. Everything else is done on the
        -- lowered car: whoever swaps the engine opens the hood and reaches in from
        -- above - at 1.2 m the engine bay hangs above head height, and the
        -- mechanic visibly screws into the void.
        --
        -- The zones are the same as in Work, i.e. the same information
        -- from which standing spot, posture and open door follow. Hence ONE entry
        -- per spot on the vehicle is enough instead of one per service: engine
        -- tiers 1 to 4, turbo, air filter and strut braces all sit in the zone
        -- 'engine' and thus all go down - without each having to be added to
        -- 'workHeights'.
        --
        -- Order: 'workHeights' (per service) before this table (per zone)
        -- before 'defaultWorkHeight'.
        zoneHeights = {
            engine   = 0.0,   -- hood open, reach in from above
            front    = 0.0,   -- bumper, grille, headlights, radiator
            rear     = 0.0,   -- bumper, spoiler
            boot     = 0.0,
            cabin    = 0.0,   -- you have to reach in through the door
            flank    = 0.0,   -- side skirts, fenders, wraps
            door_fl  = 0.0,   -- door work is done standing
            door_fr  = 0.0,
            door_rl  = 0.0,
            door_rr  = 0.0,
            roof     = 0.0,   -- otherwise overhead
            fuel     = 0.0,

            -- High, because the work is done from BELOW.
            under    = 1.6,
            exhaust  = 1.6,

            -- Wheel height: the wheel must hang free and still stay at grip height.
            wheel_fl = 0.6,
            wheel_fr = 0.6,
            wheel_rl = 0.6,
            wheel_rr = 0.6,
        },

        -- Default for a step that needs the lift but is in neither table above.
        defaultWorkHeight = 1.2,

        -- Vehicle types worked on without a lift.
        --
        -- A boat, a helicopter and a plane fit on no lift - for them the rule is
        -- dropped entirely: work happens where they stand. That applies to EVERY
        -- work step that otherwise requires the lift.
        --
        -- 14 boat  15 helicopter  16 plane
        skipClasses = {
            [14] = true,
            [15] = true,
            [16] = true,
        },
    },

    -- Dent persistence.
    --
    -- Off by default: sampling the bodywork is possible but never perfect - fine
    -- dents are lost and supercars barely deform at all, so a car looks SIMILAR
    -- after unparking, not identical. Switch it on once somebody has looked at the
    -- result in game and decided it is good enough.
    Deformation = {
        enabled = false,
        -- Radius of the damage sphere used when reapplying. Larger looks smoother
        -- but smears the dent over a wider area.
        radius = 0.6,
    },
    -- GTA's factory paints, sorted by colour family.
    --
    -- A paint index says nothing on its own: "colour 117" helps nobody choose. No
    -- native returns the actual colour of an index - so the mapping is a table
    -- here.
    --
    -- 'finish' is the paint type and comes from the name GTA itself gives:
    -- metallic, matte, chrome, util (utility paint), worn or plain. The catalog
    -- can filter by it.
    --
    -- If an index is missing from this table, it simply does not appear in the
    -- catalog. Adding one is safe: 'index' is the value the game gets.
    --
    -- 'paintType' is the paint type GTA knows: 0 normal, 1 metallic, 2 pearl,
    -- 3 matte, 4 metal, 5 chrome. It is set BEFORE the colour and also affects a
    -- freely mixed custom colour - which is why the finish sits above the colour
    -- picker in the catalog, not below.
    --
    -- 'worn', 'util' and 'plain' are not paint types of their own but names GTA
    -- gives its factory colours. They filter the palette and leave the paint
    -- type on normal - a worn custom colour does not exist in the game.
    -- The paint type of the chameleon paint.
    --
    -- Chameleon is not another colour index but a paint type of its own: set
    -- through 'SetVehicleColours' it comes out as ordinary paint, the colour then
    -- does not shift with the viewing angle. client/vehicle/install.lua therefore
    -- sets it through 'SetVehicleModColor_1' with this number.
    --
    -- OPEN: the paint is first set like any other colour through
    -- 'SetVehicleColours' - that reliably works. This number is set in addition
    -- afterwards, in case the paint type is needed.
    --
    -- 7 is a guess and did not work on its own. 'nil' skips the step entirely.
    -- /mechanic_chameleon measures which number is right on the vehicle
    -- (client/debug/chameleon.lua) - the command tries the candidates one after
    -- another and restores the original state afterwards.
    ChameleonPaintType = 7,

    PaintFinishes = {
        { id = 'metallic', label = 'Metallic',     paintType = 1 },
        { id = 'matte',    label = 'Matte',        paintType = 3 },
        { id = 'chrome',   label = 'Chrome',       paintType = 5 },
        { id = 'worn',     label = 'Worn',         paintType = 0 },
        { id = 'util',     label = 'Utility',      paintType = 0 },
        { id = 'plain',    label = 'Plain',        paintType = 0 },
    },

    PaintColors = {

        {
            group = 'black',
            label = 'Black',
            colors = {
                { index = 0, finish = 'metallic', label = 'Metallic Black' },
                { index = 2, finish = 'metallic', label = 'Metallic Black Steel' },
                { index = 12, finish = 'matte', label = 'Matte Black' },
                { index = 1, finish = 'metallic', label = 'Metallic Graphite Black' },
                { index = 3, finish = 'metallic', label = 'Metallic Dark Silver' },
                { index = 11, finish = 'metallic', label = 'Metallic Anthracite Grey' },
                { index = 15, finish = 'util', label = 'Util Black' },
                { index = 16, finish = 'util', label = 'Util Black Poly' },
                { index = 21, finish = 'worn', label = 'Worn Black' },
                { index = 147, finish = 'plain', label = 'Black' },
            },
        },

        {
            group = 'grey',
            label = 'Grey',
            colors = {
                { index = 156, finish = 'plain', label = 'Default Alloy' },
                { index = 5, finish = 'metallic', label = 'Metallic Blue Silver' },
                { index = 7, finish = 'metallic', label = 'Metallic Shadow Silver' },
                { index = 4, finish = 'metallic', label = 'Metallic Silver' },
                { index = 6, finish = 'metallic', label = 'Metallic Steel Grey' },
                { index = 8, finish = 'metallic', label = 'Metallic Stone Silver' },
                { index = 9, finish = 'metallic', label = 'Metallic Midnight Silver' },
                { index = 10, finish = 'metallic', label = 'Metallic Gunmetal' },
                { index = 13, finish = 'matte', label = 'Matte Grey' },
                { index = 14, finish = 'matte', label = 'Matte Light Grey' },
                { index = 17, finish = 'util', label = 'Util Dark Silver' },
                { index = 18, finish = 'util', label = 'Util Silver' },
                { index = 19, finish = 'util', label = 'Util Gunmetal' },
                { index = 20, finish = 'util', label = 'Util Shadow Silver' },
                { index = 22, finish = 'worn', label = 'Worn Graphite' },
                { index = 23, finish = 'worn', label = 'Worn Silver Grey' },
                { index = 24, finish = 'worn', label = 'Worn Silver' },
                { index = 25, finish = 'worn', label = 'Worn Blue Silver' },
                { index = 26, finish = 'worn', label = 'Worn Shadow Silver' },
                { index = 66, finish = 'metallic', label = 'Metallic Harbor Blue' },
                { index = 93, finish = 'metallic', label = 'Metallic Champagne' },
                { index = 144, finish = 'plain', label = 'Hunter Green' },
            },
        },

        {
            group = 'white',
            label = 'White',
            colors = {
                { index = 111, finish = 'metallic', label = 'Metallic White' },
                { index = 121, finish = 'worn', label = 'Worn Off White' },
                { index = 112, finish = 'metallic', label = 'Metallic Frost White' },
                { index = 106, finish = 'metallic', label = 'Metallic Sun Bleached Sand' },
                { index = 107, finish = 'metallic', label = 'Metallic Cream' },
                { index = 113, finish = 'worn', label = 'Worn Honey Beige' },
                { index = 122, finish = 'util', label = 'Util Off White' },
                { index = 131, finish = 'matte', label = 'Matte White' },
                { index = 132, finish = 'worn', label = 'Worn White' },
                { index = 134, finish = 'plain', label = 'Pure White' },
            },
        },

        {
            group = 'red',
            label = 'Red',
            colors = {
                { index = 27, finish = 'metallic', label = 'Metallic Red' },
                { index = 28, finish = 'metallic', label = 'Metallic Torino Red' },
                { index = 29, finish = 'metallic', label = 'Metallic Formula Red' },
                { index = 30, finish = 'metallic', label = 'Metallic Blaze Red' },
                { index = 31, finish = 'metallic', label = 'Metallic Graceful Red' },
                { index = 32, finish = 'metallic', label = 'Metallic Garnet Red' },
                { index = 33, finish = 'metallic', label = 'Metallic Desert Red' },
                { index = 34, finish = 'metallic', label = 'Metallic Cabernet Red' },
                { index = 35, finish = 'metallic', label = 'Metallic Candy Red' },
                { index = 39, finish = 'matte', label = 'Matte Red' },
                { index = 40, finish = 'matte', label = 'Matte Dark Red' },
                { index = 43, finish = 'util', label = 'Util Red' },
                { index = 44, finish = 'util', label = 'Util Bright Red' },
                { index = 46, finish = 'worn', label = 'Worn Red' },
                { index = 143, finish = 'metallic', label = 'Metallic Black Red' },
                { index = 150, finish = 'metallic', label = 'Metallic Lava Red' },
            },
        },

        {
            group = 'orange',
            label = 'Orange',
            colors = {
                { index = 36, finish = 'metallic', label = 'Metallic Sunrise Orange' },
                { index = 38, finish = 'metallic', label = 'Metallic Orange' },
                { index = 41, finish = 'matte', label = 'Matte Orange' },
                { index = 123, finish = 'worn', label = 'Worn Orange' },
                { index = 124, finish = 'worn', label = 'Worn Light Orange' },
                { index = 130, finish = 'worn', label = 'Worn Orange' },
                { index = 138, finish = 'plain', label = 'Orange' },
            },
        },

        {
            group = 'yellow',
            label = 'Yellow',
            colors = {
                { index = 42, finish = 'matte', label = 'Matte Yellow' },
                { index = 88, finish = 'metallic', label = 'Metallic Taxi Yellow' },
                { index = 89, finish = 'metallic', label = 'Metallic Race Yellow' },
                { index = 91, finish = 'metallic', label = 'Metallic Yellow Bird' },
                { index = 126, finish = 'worn', label = 'Worn Taxi Yellow' },
            },
        },

        {
            group = 'green',
            label = 'Green',
            colors = {
                { index = 53, finish = 'metallic', label = 'Metallic Green' },
                { index = 49, finish = 'metallic', label = 'Metallic Dark Green' },
                { index = 50, finish = 'metallic', label = 'Metallic Racing Green' },
                { index = 51, finish = 'metallic', label = 'Metallic Sea Green' },
                { index = 52, finish = 'metallic', label = 'Metallic Olive Green' },
                { index = 55, finish = 'matte', label = 'Matte Lime Green' },
                { index = 56, finish = 'util', label = 'Util Dark Green' },
                { index = 57, finish = 'util', label = 'Util Green' },
                { index = 58, finish = 'worn', label = 'Worn Dark Green' },
                { index = 59, finish = 'worn', label = 'Worn Green' },
                { index = 92, finish = 'metallic', label = 'Metallic Lime' },
                { index = 125, finish = 'metallic', label = 'Metallic Securicor Green' },
                { index = 128, finish = 'matte', label = 'Matte Green' },
                { index = 133, finish = 'worn', label = 'Worn Olive Army Green' },
                { index = 151, finish = 'matte', label = 'Matte Forest Green' },
                { index = 152, finish = 'matte', label = 'Matte Olive Drab' },
                { index = 155, finish = 'matte', label = 'Matte Foliage Green' },
            },
        },

        {
            group = 'blue',
            label = 'Blue',
            colors = {
                { index = 70, finish = 'metallic', label = 'Metallic Bright Blue' },
                { index = 69, finish = 'metallic', label = 'Metallic Nautical Blue' },
                { index = 82, finish = 'matte', label = 'Matte Dark Blue' },
                { index = 80, finish = 'util', label = 'Util Maui Blue Poly' },
                { index = 54, finish = 'metallic', label = 'Metallic Gasoline Blue Green' },
                { index = 60, finish = 'worn', label = 'Worn Sea Wash' },
                { index = 61, finish = 'metallic', label = 'Metallic Midnight Blue' },
                { index = 62, finish = 'metallic', label = 'Metallic Dark Blue' },
                { index = 63, finish = 'metallic', label = 'Metallic Saxony Blue' },
                { index = 64, finish = 'metallic', label = 'Metallic Blue' },
                { index = 65, finish = 'metallic', label = 'Metallic Mariner Blue' },
                { index = 67, finish = 'metallic', label = 'Metallic Diamond Blue' },
                { index = 68, finish = 'metallic', label = 'Metallic Surf Blue' },
                { index = 73, finish = 'metallic', label = 'Metallic Ultra Blue' },
                { index = 74, finish = 'metallic', label = 'Metallic Light Blue' },
                { index = 75, finish = 'util', label = 'Util Dark Blue' },
                { index = 77, finish = 'util', label = 'Util Blue' },
                { index = 78, finish = 'util', label = 'Util Sea Foam Blue' },
                { index = 79, finish = 'util', label = 'Util Lightning Blue' },
                { index = 83, finish = 'matte', label = 'Matte Blue' },
                { index = 84, finish = 'matte', label = 'Matte Midnight Blue' },
                { index = 85, finish = 'worn', label = 'Worn Dark Blue' },
                { index = 86, finish = 'worn', label = 'Worn Blue' },
                { index = 87, finish = 'worn', label = 'Worn Light Blue' },
                { index = 127, finish = 'plain', label = 'Police Blue' },
                { index = 140, finish = 'plain', label = 'Blue' },
                { index = 141, finish = 'metallic', label = 'Metallic Black Blue' },
                { index = 146, finish = 'metallic', label = 'Metallic Very Dark Blue' },
                { index = 157, finish = 'plain', label = 'Epsilon Blue' },
            },
        },

        {
            group = 'purple',
            label = 'Purple',
            colors = {
                { index = 145, finish = 'metallic', label = 'Metallic Purple' },
                { index = 148, finish = 'matte', label = 'Matte Purple' },
                { index = 71, finish = 'metallic', label = 'Metallic Purple Blue' },
                { index = 72, finish = 'metallic', label = 'Metallic Spinnaker Blue' },
                { index = 76, finish = 'util', label = 'Util Midnight Blue' },
                { index = 81, finish = 'util', label = 'Util Bright Blue' },
                { index = 142, finish = 'metallic', label = 'Metallic Black Purple' },
                { index = 149, finish = 'matte', label = 'Matte Dark Purple' },
            },
        },

        {
            group = 'pink',
            label = 'Pink',
            colors = {
                { index = 135, finish = 'plain', label = 'Hot Pink' },
                { index = 136, finish = 'plain', label = 'Salmon Pink' },
                { index = 137, finish = 'metallic', label = 'Metallic Vermillion Pink' },
            },
        },

        {
            group = 'brown',
            label = 'Brown',
            colors = {
                { index = 109, finish = 'util', label = 'Util Medium Brown' },
                { index = 108, finish = 'util', label = 'Util Brown' },
                { index = 94, finish = 'metallic', label = 'Metallic Pueblo Beige' },
                { index = 45, finish = 'util', label = 'Util Garnet Red' },
                { index = 47, finish = 'worn', label = 'Worn Golden Red' },
                { index = 48, finish = 'worn', label = 'Worn Dark Red' },
                { index = 90, finish = 'metallic', label = 'Metallic Bronze' },
                { index = 95, finish = 'metallic', label = 'Metallic Dark Ivory' },
                { index = 96, finish = 'metallic', label = 'Metallic Choco Brown' },
                { index = 97, finish = 'metallic', label = 'Metallic Golden Brown' },
                { index = 98, finish = 'metallic', label = 'Metallic Light Brown' },
                { index = 99, finish = 'metallic', label = 'Metallic Straw Beige' },
                { index = 100, finish = 'metallic', label = 'Metallic Moss Brown' },
                { index = 101, finish = 'metallic', label = 'Metallic Biston Brown' },
                { index = 102, finish = 'metallic', label = 'Metallic Beechwood' },
                { index = 103, finish = 'metallic', label = 'Metallic Dark Beechwood' },
                { index = 104, finish = 'metallic', label = 'Metallic Choco Orange' },
                { index = 105, finish = 'metallic', label = 'Metallic Beach Sand' },
                { index = 110, finish = 'util', label = 'Util Light Brown' },
                { index = 114, finish = 'worn', label = 'Worn Brown' },
                { index = 115, finish = 'worn', label = 'Worn Dark Brown' },
                { index = 116, finish = 'worn', label = 'Worn Straw Beige' },
                { index = 129, finish = 'matte', label = 'Matte Brown' },
                { index = 153, finish = 'matte', label = 'Matte Desert Brown' },
                { index = 154, finish = 'matte', label = 'Matte Desert Tan' },
            },
        },

        {
            group = 'gold',
            label = 'Gold',
            colors = {
                { index = 37, finish = 'metallic', label = 'Metallic Classic Gold' },
                { index = 158, finish = 'plain', label = 'Pure Gold' },
                { index = 159, finish = 'chrome', label = 'Brushed Gold' },
                { index = 160, finish = 'plain', label = 'Light Gold' },
            },
        },

        {
            group = 'chrome',
            label = 'Chrome',
            colors = {
                { index = 117, finish = 'chrome', label = 'Brushed Steel' },
                { index = 118, finish = 'chrome', label = 'Brushed Black Steel' },
                { index = 119, finish = 'chrome', label = 'Brushed Aluminium' },
                { index = 120, finish = 'chrome', label = 'Chrome' },
            },
        },
    },

    -- Approximate RGB values per colour family, for the spray mist in the paint
    -- booth.
    --
    -- Deliberately only one colour per family and not per paint index: GTA does
    -- not reveal which RGB is behind a given index (see the note in
    -- client/vehicle/variants.lua), and guessing would give a table with 160
    -- wrong rows. For a mist that hangs in the air for a second the family is
    -- enough: it should look red when red is painted.
    --
    -- Free colours do not need this - there the RGB is known and used directly.
    PaintGroupRgb = {
        black  = { r = 30,  g = 30,  b = 32  },
        grey   = { r = 130, g = 133, b = 138 },
        white  = { r = 235, g = 235, b = 235 },
        red    = { r = 175, g = 30,  b = 30  },
        orange = { r = 225, g = 120, b = 30  },
        yellow = { r = 235, g = 205, b = 45  },
        green  = { r = 45,  g = 140, b = 60  },
        blue   = { r = 40,  g = 85,  b = 180 },
        purple = { r = 110, g = 55,  b = 160 },
        pink   = { r = 220, g = 105, b = 165 },
        brown  = { r = 110, g = 80,  b = 55  },
        gold   = { r = 200, g = 165, b = 70  },
        chrome = { r = 190, g = 195, b = 200 },
    },

    -- What GTA can do per colour slot at all.
    --
    -- Not every slot supports the same choice: a paint finish can only be set for
    -- primary and secondary (SetVehicleModColor_1/_2), tyre smoke and neon know
    -- no palette index at all, and xenon has its own short colour list instead of
    -- the 160 factory colours.
    --
    --   palette   The factory palette from Config.PaintColors (index 0-159).
    --   rgb       Free colour picker. Only where a native accepts RGB.
    --   finish    Paint finish (paint type 0-5). Primary and secondary only.
    --   presets   Name of a list from Config.ColorPresets.
    --   maxIndex  Upper bound of the index when it is NOT the factory palette.
    --
    -- The natives behind it, so it is clear what works when adding:
    --   primary/secondary  SetVehicleColours + SetVehicleCustomPrimary/Secondary,
    --                      paint type through SetVehicleModColor_1/_2
    --   pearlescent/wheel  SetVehicleExtraColours - index only
    --   interior           SetVehicleInteriorColour - index only
    --   dashboard          SetVehicleDashboardColour - index only
    --   tiresmoke          SetVehicleTyreSmokeColor - RGB only
    --   neon               SetVehicleNeonLightsColour - RGB only
    --   xenon              SetVehicleXenonLightsColor - own list, index 0-12
    ColorTargets = {
        primary     = { palette = true, rgb = true, finish = true },
        secondary   = { palette = true, rgb = true, finish = true },
        pearlescent = { palette = true },
        -- 'chameleon' adds the chameleon paints as an extra palette group. Only
        -- here, because the wheel colour uses the same index space as the main
        -- paint but has no chameleon service of its own. The indices come at
        -- runtime, see 'withChameleonGroup' in client/vehicle/variants.lua.
        wheel       = { palette = true, chameleon = true },
        interior    = { palette = true },
        dashboard   = { palette = true },
        tiresmoke   = { rgb = true, presets = 'tiresmoke' },
        neon        = { rgb = true, presets = 'neon' },
        xenon       = { presets = 'xenon', maxIndex = 12 },
    },

    -- Named standard colours for the slots without a factory palette.
    --
    -- An entry with 'index' sends that index to the game, the swatch next to it
    -- is only illustration. An entry without 'index' sends the RGB itself - there
    -- the swatch is exactly what comes out.
    --
    -- NOTE for xenon: the indices 0-12 are the game's colour list, the RGB next
    -- to them are measured approximations for display. To make them prettier,
    -- change the RGB - the index stays, otherwise something else lights up.
    ColorPresets = {
        tiresmoke = {
            { label = 'White',    rgb = { r = 254, g = 254, b = 254 } },
            { label = 'Black',    rgb = { r = 1,   g = 1,   b = 1   } },
            { label = 'Red',      rgb = { r = 255, g = 30,  b = 30  } },
            { label = 'Orange',   rgb = { r = 255, g = 130, b = 30  } },
            { label = 'Yellow',   rgb = { r = 255, g = 225, b = 50  } },
            { label = 'Green',    rgb = { r = 40,  g = 220, b = 80  } },
            { label = 'Blue',     rgb = { r = 0,   g = 80,  b = 255 } },
            { label = 'Violet',   rgb = { r = 150, g = 40,  b = 220 } },
            { label = 'Pink',     rgb = { r = 255, g = 60,  b = 180 } },
        },

        neon = {
            { label = 'White',    rgb = { r = 255, g = 255, b = 255 } },
            { label = 'Red',      rgb = { r = 255, g = 0,   b = 0   } },
            { label = 'Orange',   rgb = { r = 255, g = 128, b = 0   } },
            { label = 'Yellow',   rgb = { r = 255, g = 255, b = 0   } },
            { label = 'Green',    rgb = { r = 0,   g = 255, b = 0   } },
            { label = 'Turquoise', rgb = { r = 0,   g = 255, b = 255 } },
            { label = 'Blue',     rgb = { r = 0,   g = 0,   b = 255 } },
            { label = 'Violet',   rgb = { r = 140, g = 0,   b = 255 } },
            { label = 'Pink',     rgb = { r = 255, g = 0,   b = 190 } },
        },

        xenon = {
            { index = 0,  label = 'White',          rgb = { r = 245, g = 247, b = 255 } },
            { index = 1,  label = 'Blue',           rgb = { r = 30,  g = 99,  b = 255 } },
            { index = 2,  label = 'Electric blue',  rgb = { r = 47,  g = 210, b = 255 } },
            { index = 3,  label = 'Mint green',     rgb = { r = 77,  g = 255, b = 195 } },
            { index = 4,  label = 'Lime green',     rgb = { r = 156, g = 255, b = 61  } },
            { index = 5,  label = 'Yellow',         rgb = { r = 255, g = 226, b = 77  } },
            { index = 6,  label = 'Golden yellow',  rgb = { r = 255, g = 176, b = 32  } },
            { index = 7,  label = 'Orange',         rgb = { r = 255, g = 122, b = 31  } },
            { index = 8,  label = 'Red',            rgb = { r = 255, g = 42,  b = 31  } },
            { index = 9,  label = 'Rose',           rgb = { r = 255, g = 143, b = 184 } },
            { index = 10, label = 'Pink',           rgb = { r = 255, g = 47,  b = 168 } },
            { index = 11, label = 'Violet',         rgb = { r = 166, g = 77,  b = 255 } },
            { index = 12, label = 'Blacklight',     rgb = { r = 107, g = 59,  b = 255 } },
        },
    },

    -- The factory colour of the xenon light, index 255. It is NOT in the list
    -- above: that list is also the choice of the catalog service 'Xenon', where
    -- 'maxIndex = 12' applies (Config.ColorTargets.xenon). The vehicle menu shows
    -- it as the first swatch before the thirteen others. As above the RGB is only
    -- for display - a slightly blue white, the way xenon glows from the factory.
    XenonStandard = { index = 255, label = 'Standard', rgb = { r = 214, g = 226, b = 255 } },

    -- Which neon tubes light up. Not a colour and not a mod slot, but four
    -- switches: SetVehicleNeonLightEnabled with 0 left, 1 right, 2 front,
    -- 3 rear. The colour of the tubes is a separate service in services/paint.
    --
    -- The choice only applies at install: it becomes the tubes in the tuning
    -- state ('rgb_state.zones'), and after that the driver switches them himself
    -- in the vehicle menu (see TuningStore.applyService).
    --
    -- The order is the order in the catalog, the index is the position in this
    -- list - so append entries, do not insert.
    NeonLayouts = {
        { label = 'Off',           sides = {} },
        { label = 'Sides only',    sides = { 0, 1 } },
        { label = 'Front & rear',  sides = { 2, 3 } },
        { label = 'All around',    sides = { 0, 1, 2, 3 } },
    },

    -- The design of the licence plate. PURE LOOKS - the plate text stays
    -- untouched, it is the vehicle's identifier.
    --
    -- 'index' is the value GTA understands ('SetVehicleNumberPlateTextIndex');
    -- the order of this list does not depend on it. Reordering, renaming or
    -- leaving out a design changes nothing in the result - it only disappears
    -- from the choice.
    --
    -- The labels are GTA's default assignment. To be more precise, try them once
    -- in game and rename them here; the customer sees the plate when choosing
    -- anyway.
    PlateDesigns = {
        { label = 'Blue on white',      index = 0 },
        { label = 'Yellow on black',    index = 1 },
        { label = 'Yellow on blue',     index = 2 },
        { label = 'Blue on white (2)',  index = 3 },
        { label = 'Blue on white (3)',  index = 4 },
        { label = 'North Yankton',      index = 5 },
    },

    -- Names of the horns. The game has NONE for them, not even internally:
    -- 'GetModTextLabel' returns 'nil' for slot 14. Without this table the catalog
    -- would only show 'Variant 1 ... 59'.
    --
    -- The names follow the ones commonly used by tuning scripts, so players read
    -- familiar names - nothing is invented here.
    --
    -- The list is the same for every vehicle in GTA, so one table is enough.
    -- 'Stock' (index -1) is a button of its own above the list and deliberately
    -- missing here.
    HornNames = {
        [0] = 'Truck Horn',
        [1] = 'Cop Horn',
        [2] = 'Clown Horn',
        [3] = 'Musical Horn 1',
        [4] = 'Musical Horn 2',
        [5] = 'Musical Horn 3',
        [6] = 'Musical Horn 4',
        [7] = 'Musical Horn 5',
        [8] = 'Sad Trombone',
        [9] = 'Classical Horn 1',
        [10] = 'Classical Horn 2',
        [11] = 'Classical Horn 3',
        [12] = 'Classical Horn 4',
        [13] = 'Classical Horn 5',
        [14] = 'Classical Horn 6',
        [15] = 'Classical Horn 7',
        [16] = 'Scale - Do',
        [17] = 'Scale - Re',
        [18] = 'Scale - Mi',
        [19] = 'Scale - Fa',
        [20] = 'Scale - Sol',
        [21] = 'Scale - La',
        [22] = 'Scale - Ti',
        [23] = 'Scale - Do 2',
        [24] = 'Jazz Horn 1',
        [25] = 'Jazz Horn 2',
        [26] = 'Jazz Horn 3',
        [27] = 'Jazz Horn Loop',
        [28] = 'Star Spangled Banner 1',
        [29] = 'Star Spangled Banner 2',
        [30] = 'Star Spangled Banner 3',
        [31] = 'Star Spangled Banner 4',
        [32] = 'Classical Horn 8 Loop',
        [33] = 'Classical Horn 9 Loop',
        [34] = 'Classical Horn 10 Loop',
        [35] = 'Classical Horn 8',
        [36] = 'Classical Horn 9',
        [37] = 'Classical Horn 10',
        [38] = 'Funeral Loop',
        [39] = 'Funeral',
        [40] = 'Spooky Loop',
        [41] = 'Spooky',
        [42] = 'San Andreas Loop',
        [43] = 'San Andreas',
        [44] = 'Liberty City Loop',
        [45] = 'Liberty City',
        [46] = 'Festive 1 Loop',
        [47] = 'Festive 1',
        [48] = 'Festive 2 Loop',
        [49] = 'Festive 2',
        [50] = 'Festive 3 Loop',
        [51] = 'Festive 3',
        [52] = 'Air Horn 1',
        [53] = 'Air Horn 2',
        [54] = 'Air Horn 3',
        [55] = 'Air Horn 4',
        [56] = 'Air Horn 5',
        [57] = 'Air Horn 6',
        [58] = 'Air Horn 7',
    },
    -- Every workshop on the server. Add as many as you like - legal or illegal.
    --
    -- The script never checks for a specific job name. Whether a workshop sells the
    -- legal or the illegal catalog is decided by 'kind' alone, so a new criminal
    -- workshop costs one entry here and no code at all.
    --
    -- Fields:
    --   label      Name shown to players.
    --   kind       'legal'   sees the legal catalog
    --              'illegal' sees the illegal catalog instead
    --              'all'     sees both - a workshop with a legal business and a
    --                        back-room department. It may do everything the
    --                        other two may, including issuing AND forging the
    --                        inspection sticker.
    --   classes    'all' or a list of GTA vehicle classes this workshop accepts.
    --              Currently every workshop takes everything, but the restriction
    --              stays built in: a bike-only shop is one edit away.
    --              0 Compact  1 Sedan  2 SUV  3 Coupe  4 Muscle  5 SportClassic
    --              6 Sport    7 Super  8 Motorcycle  9 Offroad  10 Industrial
    --              11 Utility 12 Van   13 Cycle  14 Boat  15 Heli  16 Plane
    --              17 Service 18 Emergency 19 Military 20 Commercial 21 Train
    --   showBlip   Draw a map blip for this workshop.
    --   duty       Job grade from which an employee counts as "on duty" for the
    --              night-time fallback (see Fallback).
    --   manage     From which grade someone may DECIDE for the workshop:
    --              discount agreements with factions, contracts, prices.
    --              Without it 'duty' applies, then everyone on duty may - for a
    --              workshop with several people put the boss grade here.
    --              From this grade on someone also counts as workshop management:
    --              all orders, and releasing, cancelling or completing those of
    --              colleagues. The boss grade of the job may do that anyway.
    --   stations   Where the work happens. Each entry needs coords and heading.
    --              The ORDER matters: a lift is addressed by its position in this
    --              list, so inserting a station in the middle renames the lifts
    --              behind it. Append, do not insert.
    --
    --              A station may be pickier than the workshop: 'classes' on the
    --              ENTRY restricts what may go on this one lift. Without it the
    --              lift takes everything. The bike lift therefore gets
    --              'classes = { 8 }' and rejects everything else.
    --
    --              NOTE: the server does not know the GTA vehicle class, the
    --              native for it only exists on the client. It therefore checks
    --              more coarsely (car / motorbike / boat / heli / plane /
    --              train). A bike-only lift is thus tight; a compacts-only lift
    --              accepts any car server-side.
    --
    --              A lift consists of TWO parts:
    --
    --                { type = 'lift', coords = { x = , y = , z = , w = },
    --                  prop = { case = 'ina_carlift', platform = 'ina_lift',
    --                           offsetZ = 0.0, caseOffsetZ = 0.0 } }
    --
    --                case      The case. Stands fixed on the ground.
    --                platform  The part that goes up. Only this one moves.
    --
    --              Both models live in stream/ of this resource and are
    --              registered through the .ytyp in the fxmanifest. Swapped?
    --              Then the case goes up and the platform stays down - swap
    --              the two names.
    --
    --              'offsetZ' raises the platform against the ground,
    --              'caseOffsetZ' the case - needed when a model is stuck in
    --              the ground or floats. Each part can be left out.
    --
    --              'hideMap' hides a copy already present in the map at the
    --              same spot ('radius' sets the search radius). Only needed if
    --              the map already has a lift there.
    --
    --              NOTE for models from a third-party map: a model can only be
    --              spawned if the map registers its '.ytyp' via
    --              DLC_ITYP_REQUEST in the fxmanifest. Without that the model
    --              exists in the map, but CreateObject cannot get it - the
    --              entry here then has no effect (with a message in the client
    --              console). /mechanic_prop in debug mode gives the model hash
    --              of an object.
    --
    --              WITHOUT 'prop' the lift still works: the vehicle rises,
    --              there is just nothing visible beneath it.
    --
    --              THE PROP PACK LIFTS consist of more than two parts. Instead
    --              of 'case' and 'platform' only the kind is given:
    --
    --                prop = { kind = 'twopost' }   two-post lift, arms swing
    --                                              under the vehicle
    --                prop = { kind = 'hdlift' }    red 25 t lift, deck at 46 cm
    --                prop = { kind = 'scissor' }   scissor lift, deck at 20 cm,
    --                                              only lifts to 1.5 m
    --
    --              The same three in ORANGE: 'twopost_orange',
    --              'scissor_orange', 'hdlift_orange'. Same geometry.
    --
    --              What belongs to which kind is in shared/liftkinds.lua. The
    --              coordinate is, as always, the GROUND under the lift centre.
    --              On a lift with a deck the vehicle is driven up before the
    --              lift picks it up.
    --   compressor On a paint booth: 'false' for no compressor, a point { x, y, z, w } puts
    --              it exactly there. Without it, it stands next to the booth
    --              according to Config.Decor.compressor.
    --
    --              'decor = false' on an entry leaves out the prop that
    --              Config.Decor.station places for this station type (for the
    --              paint booth the booth itself). For spots where the map
    --              already has one - otherwise the second stands in the middle
    --              of it.
    --   toolCarts  Parking spots of the tool carts, one cart per entry. This is
    --              NOT a station: no work step sends anyone there, the cart
    --              just stands there until someone pulls it to the vehicle. The
    --              order matters as for 'stations' - append, do not insert.
    --              Without an entry the workshop has no cart, and without a
    --              cart no work can be done there
    --              (Config.Decor.toolCart.required).
    --   props      Freely placed props, purely decorative. One model on the
    --              ground per entry:
    --
    --                { model = 'ina_part_engine_stand', coords = { x = , y = , z = , w = heading } },
    --                { model = 'ina_mech_worklight', coords = { ... }, light = true },
    --
    --              All parts of the prop pack work (ina_part_*, ina_mech_*).
    --              Devices made of several parts - floor jack, work light, tool
    --              cart - get their parts automatically. 'light = true'
    --              switches the work light on, 'onGround = false' keeps the
    --              height as given.
    --   storage    The shelves where parts are fetched. Areas: tires, body,
    --              engine, paint. There is ONE storage per workshop, every
    --              shelf opens the same one. An area is a point OR a list of
    --              points:
    --
    --                tires = { x = , y = , z = },
    --                tires = { { x = , y = , z = }, { x = , y = , z = } },
    --
    --              With several, the mechanic walks to the one that suits him.
    --              The nearest is marked, each one counts.
    --   custody    The workshop garage: where customer vehicles in custody are
    --              kept.
    --
    --              menu   A point with heading { x, y, z, w }. The ox_target for parking and
    --                     opening the garage sits there. The mechanic drives the
    --                     vehicle there.
    --              spawn  A point OR a list of points. Vehicles come out there
    --                     when taken out - several spots mean several vehicles
    --                     out at the same time.
    --
    --              Without 'menu' the first spawn point also counts as the menu
    --              point. That is the simple case: one spot where both happen.
    --   counter    The workshop menu: here the employee opens the tablet, and
    --              the map blip sits here. Without 'catalog' customers also put
    --              their vehicle together at exactly this point.
    --   catalog    Where customers put their vehicle together - a point or a
    --              list. If given, the catalog moves from the menu point to
    --              these spots: five spots side by side mean five customers
    --              configuring at the same time without crowding the counter.
    --              The catalog needs a vehicle in range, so the points belong
    --              where the car stands.

    Workshops = {

        -- The default workshop: on the open apron of the Sandy Shores Airfield, plain GTA map, no building map
        -- needed. Everything stands on the tarmac in the open, so cars drive onto every lift and planes and
        -- helicopters reach their spot on the same apron. More workshops (for building maps) are in
        -- config/workshops.example.lua.
        --
        -- The key is the job name: 'mechanic' exists on a fresh QBCore and Qbox; on ESX create it (README → Jobs).
        --
        -- Every point is relative to 'anchor' (right = metres to the right of the anchor heading, forward = ahead,
        -- turn = heading relative to it, up = height above anchor.z). To move or turn the whole workshop, change
        -- only the anchor. Heights are found on the ground in game: up = 0 means "on the floor here".
        --
        -- The anchor lies between the two te_garage example garages of the airfield, Sandy Shores hangar (car
        -- spot 1738.1, 3286.1) and Sandy Shores hangar (planes, spot 1768.0, 3239.2); its heading 283.5 is the
        -- direction a plane leaves that spot, along the runway. The workshop takes the strip 10 m to either side
        -- of the anchor line; the car spot of the hangar garage is 26 m to the left, the plane spot 26 m to the
        -- right.
        ['mechanic'] = {
            label    = 'Airfield Garage',
            kind     = 'legal',
            classes  = 'all',
            showBlip = true,
            duty     = 0,

            anchor = { x = 1753.05, y = 3262.66, z = 41.3, w = 283.5 },

            -- Lifts in a row along the anchor line, vehicles facing left (turn 90), driven in from the right.
            -- Order: car, car, truck, bike, paint booth, dyno, aircraft. Append new stations, do not insert.
            stations = {
                { type = 'lift', coords = { right = 0.0, forward = -10.0, turn = 90.0 }, prop = { kind = 'twopost' } },   -- 1 car
                { type = 'lift', coords = { right = 0.0, forward = -4.5, turn = 90.0 }, prop = { kind = 'scissor' } },    -- 2 car
                { type = 'lift', coords = { right = 0.0, forward = 6.0, turn = 90.0 }, classes = 'all',
                  prop = { kind = 'hdlift' } },                                                                          -- 3 truck, 19 m deep, 9 m wide
                { type = 'lift', coords = { right = 0.0, forward = -26.0, turn = 90.0 }, classes = { 8 },
                  prop = { case = '@bikers_blift', platform = '@bikers_blift_fuss', offsetZ = 0.0, caseOffsetZ = 0.0 } }, -- 4 bike
                -- Paint booth with its compressor (Decor.compressor places it next to the booth).
                { type = 'paintbooth', coords = { right = 0.0, forward = 20.0, turn = 90.0 } },                       -- 5
                -- Dyno: 2.6 x 4.8 m, the fan stands 4.4 m ahead of it.
                { type = 'dyno', coords = { right = 0.0, forward = -19.0, turn = 90.0 } },                            -- 6
                -- Planes and helicopters: the plane spot of te_garage's hangar garage, radius 20 m.
                { type = 'aircraft', coords = { right = 26.0, forward = 9.0, turn = 0.0 } },                          -- 7
            },

            -- Where the tablet opens and the blip sits: left of the lift row, behind the lifts.
            counter = { right = -9.0, forward = -14.0, up = 1.0, turn = 270.0 },

            -- Customers put their vehicle together in front of the two car lifts, facing them.
            catalog = {
                { right = 6.0, forward = -10.0, up = 1.0, turn = 90.0 },
                { right = 6.0, forward = -4.5, up = 1.0, turn = 90.0 },
            },

            -- Tool carts on the drive-in side, between the stations, outside the lift footprints.
            toolCarts = {
                { right = 4.0, forward = -7.25, turn = 0.0 },    -- between car 1 and car 2
                { right = 4.0, forward = -0.5, turn = 0.0 },     -- between car 2 and the truck lift
                { right = 4.0, forward = -22.5, turn = 0.0 },    -- between dyno and bike lift
                { right = 22.0, forward = 9.0, turn = 0.0 },     -- at the aircraft spot
            },

            -- Shelves behind the lifts, one per area; every shelf opens the same storage.
            storage = {
                tires  = { right = -9.0, forward = -10.0, up = 1.0 },
                body   = { right = -9.0, forward = -4.5, up = 1.0 },
                engine = { right = -9.0, forward = 2.0, up = 1.0 },
                paint  = { right = -9.0, forward = 16.0, up = 1.0 },
            },

            custody = {
                -- The workshop garage: parking point and two spots at the back end of the row.
                menu  = { right = 3.0, forward = -31.0, up = 1.0, turn = 0.0 },
                spawn = {
                    { right = 6.0, forward = -35.0, up = 0.5, turn = 90.0 },
                    { right = 10.0, forward = -35.0, up = 0.5, turn = 90.0 },
                },
                -- A public te_garage example garage on the same airfield.
                returnGarage = 'sandy_shores_hangar',
            },
        },
    },
    -- Everything about money. These numbers decide whether the mechanic job is
    -- worth doing, so expect to adjust them after the first weeks of live use.

    Pricing = {

        -- How the price of a service is calculated.
        --   'vehicleValue' Prices scale with what the car is worth. A brake job on a
        --                  supercar costs more than on a compact. Recommended,
        --                  because it keeps working when new vehicles are added.
        --   'fixed'        Every service costs its configured price on every car.
        base = 'vehicleValue',

        -- Only used with base = 'vehicleValue'.
        -- Final price = service price * (vehicle value / referenceValue) * classFactor
        referenceValue = 50000,

        -- What a vehicle is worth, per model.
        --
        -- This lives here and not on the client because the price scales linearly
        -- with it: a value from the client would let a manipulated client push every
        -- item down to 'minServicePrice' - a full rebuild for a few hundred dollars.
        -- The list is read exclusively in server/vehicle/valuation.lua.
        --
        -- Anything not listed counts as worth 'referenceValue' - every service then
        -- costs exactly its list price. The list does not need to be complete, it
        -- only corrects up and down.
        --
        -- NOTE: a stopgap until a dealership script provides a real price. Then the
        -- value comes from there and this list goes away.
        vehicleValues = {
            -- Super
            adder = 250000, zentorno = 220000, t20 = 240000, osiris = 190000,
            nero = 230000, italigtb = 210000, tyrant = 260000, krieger = 270000,
            -- Sports
            elegy2 = 95000, sultan = 60000, kuruma = 85000, comet2 = 90000,
            jester = 110000, feltzer2 = 100000, banshee = 95000, futo = 45000,
            -- Muscle / Classics
            dominator = 70000, sabregt = 55000, buffalo2 = 65000, stallion = 60000,
            -- Motorcycles
            bati = 45000, akuma = 35000, hakuchou = 55000, shotaro = 120000,
            -- Everyday
            blista = 30000, issi2 = 25000, panto = 20000, asea = 22000,
            -- Commercial and off-road
            rebel2 = 40000, sandking = 60000, mule = 50000, pounder = 80000,
        },

        -- Correction per GTA vehicle class, applied on top. 1.0 means no change.
        -- Use this where the plain vehicle value gives a silly result - a truck is
        -- expensive but has no luxury parts, a bike is simply less work.
        classFactor = {
            [8]  = 0.7,   -- Motorcycle
            [13] = 0.4,   -- Cycle
            [20] = 1.3,   -- Commercial
            [10] = 1.2,   -- Industrial
        },

        -- Never charge less than this for any single service, whatever the maths say.
        minServicePrice = 1000,

        -- Down payment taken from the bank account when the customer accepts an
        -- estimate or places an order himself. Without cover there is no order.
        -- The workshop gets it when the order ends; if the order is cancelled, the
        -- customer gets back what no finished work stands against.
        --
        -- Why this exists: the workshop books parts out of its stock before the work
        -- is finished. Without a deposit the shop carries that cost alone if the
        -- customer walks away.
        deposit = {
            -- 'parts'   Deposit equals the cost of the parts the order needs.
            --           Covers the workshop's real outlay - recommended.
            -- 'percent' A share of the order total, see 'percent' below.
            -- 'fixed'   Always 'amount', regardless of order size.
            -- 'off'     No deposit at all.
            mode = 'parts',

            percent = 50,
            amount  = 5000,

            -- Lower and upper bound for the calculated deposit. 0 disables the bound.
            min = 0,
            max = 0,

            -- Orders below this total need no deposit. Keeps small jobs friction-free.
            minOrder = 10000,

            -- Customer ends custody early or cancels an order the workshop already
            -- accepted: does the deposit stay with the workshop?
            -- true is the point of the deposit, false makes it a pure formality.
            forfeitOnReclaim = true,
        },

        -- Percent added on top of the calculated price.
        surcharge = {
            -- Emergency repair with no workshop on duty. High on purpose: this is
            -- the safety net, not a convenient shortcut.
            fallback = 150,
            -- Customer wants it done now, ahead of other orders.
            rush = 30,
        },

        -- Percent deducted.
        --
        -- At most ONE applies, and the larger one wins: an employee is also a
        -- regular customer but should not get both.
        discount = {
            -- Regular customer: this many billed orders at THIS workshop.
            regular = 10,
            regularFrom = 3,

            -- Employees pay the PURCHASE PRICE of the parts - not a percentage.
            --
            -- A discount on the sale price would also apply to a service without parts,
            -- although it cost the workshop nothing, and on an expensive part it would
            -- still not cover the purchase. The purchase price is the amount at which the
            -- workshop breaks exactly even - that is what "at cost" means.
            --
            -- 'false': employees pay like everyone else.
            employeeAtCost = true,

            -- What the workshop may grant on its own, in percent.
            --
            -- Not a fixed rate but a range: a discount you cannot negotiate is none - it
            -- would just be another price. The mechanic sets it on the order, the server
            -- checks the bounds.
            --
            -- "At most one, and the larger wins" still applies: a regular customer who
            -- already gets 10 % gets no extra 5 % on top. The upper bound is 100 so a
            -- workshop may go as far as giving the work away.
            manualMin = 1,
            manualMax = 100,

            -- Upper bound for AGREED discounts (factions, regular customers).
            --
            -- Higher than the discount on a single order: a contract for a faction's
            -- entire fleet is a different scale than a favour at the counter. 0 would
            -- mean "none allowed".
            agreedMax = 50,
        },

        -- Share of each payment that goes to the workshop account: bills, deposits
        -- and what is charged when custody ends. The rest is dropped - it stands
        -- for the workshop's material and overhead.
        --
        -- 100 means the workshop keeps everything. Buying stock already costs money
        -- (Parts, 'buyPrice'). Changing this changes the margin of the
        -- whole job.
        workshopShare = 80,

        -- The towing fee.
        --
        -- It is NOT billed separately: the tow request is continued as a repair
        -- order, and the fee is a line of its own on it (server/order/lifecycle.lua).
        -- The customer gets ONE invoice and sees on it what he pays for.
        --
        -- Fixed, not based on the vehicle value: a tow truck drives just as far for a
        -- supercar as for a compact.
        towingFee = 2500,

        -- Is the towing fee still due when the tow request does not become a repair
        -- - i.e. the customer declines the estimate?
        --
        -- true (default): yes. The car was towed, it is at the workshop, the trip
        -- happened.
        --
        -- false: the fee is dropped when nothing else was done on the vehicle. It is
        -- then only charged once at least one real work step is finished. Implemented
        -- in ONE place (shared/pricing.lua, 'Pricing.completedValue') - this value is
        -- the whole switch.
        towingFeeOnDecline = true,

        -- NOTE: not read anywhere. The price of the vehicle inspection is a service in
        -- Services.maintenance ('inspection'), like every other price -
        -- changing it here does nothing.
        inspectionFee = 2500,
    },
    -- Spare parts. Every one of these must exist as an item in the inventory (install/items/),
    -- otherwise the workshop cannot complete the step that needs it - the start-up
    -- check in server/core/bootstrap.lua will tell you which one is missing.
    --
    -- Fields:
    --   label       Shown in the catalog and on the quote.
    --   area        Which storage stash it lives in: tires, body, engine or paint.
    --   buyPrice    What one piece is worth. It is NOT the purchase price - that
    --               is set by the ox_inventory shop the workshop buys from (see
    --               server/workshop/api.lua). The value here is only read for two
    --               things: the deposit with 'deposit.mode = parts' and the
    --               salvage budget when scrapping.
    --   minStock    Below this the tablet shows a low stock warning.
    --   kind        Optional, as for services: 'illegal' is only stocked by
    --               workshops allowed to work illegally (restock and low-stock
    --               warning). Without it: everywhere.
    --   wheel       A part every wheel needs one of (tyre, rim). On a motorbike a
    --               service uses at most Config.BikeWheelParts of it, see below.

    -- A motorbike has two wheels. "Replace tyres" takes four tyres from storage
    -- for a car, only this many for a motorbike. Applies to every part with
    -- 'wheel = true'.
    BikeWheelParts = 2,

    -- NOTE on the field 'area': it does NOT say which storage a part is in -
    -- there is only one per workshop (Const.StashId).
    --
    -- What it does say: at which SHELF the mechanic fetches it (coordinates in
    -- Workshops under 'storage') and how it looks in his hand
    -- (Config.Carry.byArea). A part with area = 'tires' is fetched at the tyre
    -- shelf and carried as a wheel - it is booked from the same storage as
    -- everything else.
    Parts = {

        ['mech_tire'] = {
            label = 'Tyre', area = 'tires', buyPrice = 100, minStock = 8, wheel = true,
        },
        ['mech_rim'] = {
            label = 'Rim', area = 'tires', buyPrice = 425, minStock = 4, wheel = true,
        },
        ['mech_brakepad'] = {
            label = 'Brake pads', area = 'tires', buyPrice = 500, minStock = 6,
        },

        ['mech_bumper'] = {
            label = 'Bumper', area = 'body', buyPrice = 500, minStock = 3,
        },
        ['mech_door'] = {
            label = 'Door', area = 'body', buyPrice = 500, minStock = 2,
        },
        ['mech_window'] = {
            label = 'Window', area = 'body', buyPrice = 400, minStock = 4,
        },
        ['mech_hood'] = {
            label = 'Bonnet', area = 'body', buyPrice = 500, minStock = 2,
        },
        ['mech_headlight'] = {
            label = 'Headlight', area = 'body', buyPrice = 325, minStock = 4,
        },
        ['mech_bodykit'] = {
            label = 'Body kit part', area = 'body', buyPrice = 1800, minStock = 2,
        },

        ['mech_oil'] = {
            label = 'Engine oil', area = 'engine', buyPrice = 135, minStock = 10,
        },
        ['mech_filter'] = {
            label = 'Filter', area = 'engine', buyPrice = 115, minStock = 10,
        },
        ['mech_sparkplug'] = {
            label = 'Spark plugs', area = 'engine', buyPrice = 205, minStock = 8,
        },
        ['mech_clutch'] = {
            label = 'Clutch', area = 'engine', buyPrice = 1350, minStock = 2,
        },
        ['mech_battery'] = {
            label = 'Battery', area = 'engine', buyPrice = 525, minStock = 3,
        },
        ['mech_radiator'] = {
            label = 'Radiator', area = 'engine', buyPrice = 855, minStock = 2,
        },
        ['mech_alternator'] = {
            label = 'Alternator', area = 'engine', buyPrice = 500, minStock = 2,
        },
        ['mech_enginepart'] = {
            label = 'Engine part', area = 'engine', buyPrice = 2500, minStock = 2,
        },
        ['mech_gearbox'] = {
            label = 'Transmission part', area = 'engine', buyPrice = 2250, minStock = 1,
        },
        ['mech_suspension'] = {
            label = 'Suspension part', area = 'engine', buyPrice = 1000, minStock = 2,
        },
        -- Nitrous bottle for refilling (Config.Tuning.nos.refillItem). Not 'mech_*':
        -- other scripts hand out the same bottle. Nitrous is illegal work, so the bottle is too.
        -- Price as in the illegal workshop's ox_inventory shop.
        ['nos_bottle'] = {
            label = 'NOS bottle', area = 'engine', buyPrice = 2500, minStock = 4,
            kind = 'illegal',
        },

        ['mech_paint'] = {
            label = 'Paint', area = 'paint', buyPrice = 360, minStock = 6,
        },
        ['mech_primer'] = {
            label = 'Primer', area = 'paint', buyPrice = 180, minStock = 6,
        },
        -- Paint protection, taken over from te_carwax.
        --
        -- Each is ONE item; which tier it is comes from 'metadata.tier' - that is how
        -- the shop sells it and crafting makes it. The storage therefore counts and
        -- books by item AND tier, see 'consumes' on the services in
        -- services/maintenance.lua.
        --
        -- 'tiers' lists which tiers exist, with the purchase price per tier.
        -- Without this list the workshop cannot reorder them.
        ['car_wax'] = {
            label = 'Car wax', area = 'paint', buyPrice = 800, minStock = 3,
            tiers = {
                { tier = 'wax_1d', label = '1-day wax', buyPrice = 800 },
                { tier = 'wax_3d', label = '3-day wax', buyPrice = 1500 },
                { tier = 'wax_7d', label = '7-day wax', buyPrice = 2700 },
            },
        },
        ['paint_sealant'] = {
            label = 'Paint sealant', area = 'paint', buyPrice = 6000, minStock = 2,
            tiers = {
                { tier = 'seal_1', label = 'Basic sealant',        buyPrice = 2700 },
                { tier = 'seal_2', label = 'Premium sealant', buyPrice = 4500 },
                { tier = 'seal_3', label = 'Titanium sealant',     buyPrice = 8000 },
            },
        },

        ['mech_clearcoat'] = {
            label = 'Clear coat', area = 'paint', buyPrice = 220, minStock = 6,
        },
    },

    -- Item names of older versions -> the name now. At start te_mechanic moves these items in every workshop storage
    -- to the new name (count and metadata such as the tier stay), but only when the new item exists in the inventory;
    -- otherwise it warns and leaves them. Items players carry are not touched: rename them in your inventory data.
    -- Empty the list ({}) once every storage is through, or to switch this off.
    LegacyItems = {
        autowachs = 'car_wax',
        lackversiegelung = 'paint_sealant',
        tuner_nos_flasche = 'nos_bottle',
        tuning_modul = 'tuning_module',
    },

    -- Size of the storage. ONE per workshop, not one per shelf.
    --
    -- Parts alone knows two dozen parts, plus wax and sealant tiers
    -- that sit as separate stacks - size it accordingly.
    Storage = {
        slots     = 200,
        -- Grams, as ox_inventory counts. 20 t: a stocked workshop easily holds
        -- several tonnes, a smaller limit would be overfull before anyone adds
        -- anything.
        maxWeight = 20000000,

        -- How close the mechanic must be to a shelf of his workshop to open the
        -- storage from the tablet.
        --
        -- Deliberately larger than 'Config.InteractionDistance' (2.5): the eye on the
        -- shelf is a point you look at - 2.5 m is right there. Here it is only about
        -- whether the mechanic STANDS AT THE STORAGE, without aiming. With 2.5 m he
        -- would seem to stand in front of it and the button would still be grey,
        -- because the shelf coordinate is behind the prop.
        --
        -- Each workshop has EXACTLY ONE shelf point - all four areas share the same
        -- coordinate (Workshops, 'storage'). 10.0 covers the storage
        -- corner of the hall and still ends well before the edge of the property.
        -- Opening the storage from inside the car stays out of reach - that is the
        -- point here.
        reach     = 10.0,
    },
    -- Mileage-based wear. Applies to private and job-owned vehicles only -
    -- rentals and temporary spawns are ignored.
    --
    -- START GENEROUS. Wear is the single feature with the highest annoyance risk:
    -- set the intervals too short and it stops being maintenance and becomes a tax.
    -- Numbers below are deliberately long. Shortening them later is easy, the other
    -- way round upsets everyone who just got used to them.

    Wear = {

        enabled = true,

        -- Kilometres before a service part is fully worn.
        -- Service parts wear with distance and are meant to be replaced on schedule.
        serviceParts = {
            oil       = { label = 'Engine oil',   km = 3000, part = 'mech_oil' },
            filter    = { label = 'Filter',       km = 6000, part = 'mech_filter' },
            sparkplug = { label = 'Spark plugs',  km = 9000, part = 'mech_sparkplug' },
            brakes    = { label = 'Brake pads',   km = 8000, part = 'mech_brakepad' },
            tires     = { label = 'Tyres',        km = 12000, part = 'mech_tire' },
            clutch    = { label = 'Clutch',       km = 20000, part = 'mech_clutch' },
        },

        -- Core parts do not wear with distance. They take damage from crashes and
        -- from service parts that were left worn for too long.
        coreParts = {
            -- 'service' names the service that fixes the WEAR of this part. Without
            -- it that is the service of the same name. For the engine there are two
            -- services, and the overhaul is the responsible one - not fixing acute
            -- damage.
            engine      = { label = 'Engine',        part = 'mech_enginepart',
                            service = 'engine_overhaul' },
            gearbox     = { label = 'Transmission',  part = 'mech_gearbox' },
            brakesystem = { label = 'Brake system',  part = 'mech_brakepad' },
            radiator    = { label = 'Radiator',      part = 'mech_radiator' },
            alternator  = { label = 'Alternator',    part = 'mech_alternator' },
            battery     = { label = 'Battery',       part = 'mech_battery' },
        },

        -- Which core part suffers when a service part is neglected.
        -- This is what makes a cheap oil change worth doing: skip it long enough and
        -- the expensive part behind it starts to break.
        neglectDamages = {
            oil       = 'engine',
            filter    = 'engine',
            sparkplug = 'engine',
            brakes    = 'brakesystem',
            clutch    = 'gearbox',
        },

        -- A service part past 100 percent worn damages its core part this fast,
        -- in percent of core condition per 1000 km.
        neglectDamagePerKm = 4.0,

        -- Multiplier on all wear intervals per vehicle class. Higher means the
        -- vehicle lasts longer. Electric vehicles barely need anything.
        classFactor = {
            [8]  = 0.8,   -- Motorcycle, more exposed
            [10] = 0.7,   -- Industrial, works hard
            [20] = 0.7,   -- Commercial
            [13] = 3.0,   -- Cycle, almost nothing to maintain
        },

        -- Vehicle models that count as electric and need far less maintenance.
        electricModels = {
            'raiden', 'neon', 'imorgon', 'dilettante', 'khamelion',
            'voltic', 'voltic2', 'cyclone', 'tezeract', 'omnisegt',
        },
        electricFactor = 3.0,

        -- Thresholds that turn a wear percentage into a state shown to players.
        states = {
            worn     = 60,
            critical = 85,
            failed   = 100,
        },

        -- What a bad condition does while driving.
        -- All of these are applied once when entering the vehicle, except stutter.
        effects = {
            -- FROM WHICH POINT DAMAGE AFFECTS DRIVING AT ALL.
            --
            -- In percent of condition lost: 25 means the car drives unchanged up to a
            -- quarter of damage or wear, and only above that does the effect grow from
            -- zero to its maximum. Same pattern as 'hardStartFrom' further down. 0
            -- disables the threshold and restores the old behaviour.
            --
            -- WHY: without a threshold the effect applied from the FIRST fraction of a
            -- percent. A tuned van grazing a hydrant lost 0.07 % engine condition and
            -- was capped from then on - and that could not be repaired, because at
            -- 999.3 of 1000 there is no finding a mechanic could work on.
            --
            -- The cap itself is the real nuisance: it is set via
            -- 'GetVehicleEstimatedMaxSpeed', which is the top speed of the STOCK model -
            -- without engine upgrade, without turbo. A tuned car would drop to stock
            -- level at the smallest scratch, however small the deduction.
            effectsFrom = 25,

            -- Percent of power lost at fully failed engine.
            maxPowerLoss = 35,
            -- Percent of top speed lost at fully failed engine.
            maxSpeedLoss = 20,
            -- Percent of braking lost at fully failed brake system.
            maxBrakeLoss = 40,
            -- Percent of grip lost on fully worn tires.
            maxGripLoss = 25,

            -- From which wear level the engine starts to stutter at all.
            --
            -- Without this threshold the chance applied linearly from the FIRST percent,
            -- so an engine at 20 % failed to start roughly every twelfth try. A misfire
            -- belongs to a car that is due - not to a run-in one.
            --
            -- 60 is the same limit at which a part counts as 'worn' and shows up in the
            -- HUD. 0 disables the threshold.
            hardStartFrom = 60,

            -- Chance in percent that the engine needs another try to start,
            -- at fully failed condition. Applies at the UPPER limit; between
            -- 'hardStartFrom' and 100 it grows from zero towards it.
            hardStartChance = 60,
            -- Chance in percent per minute that a critical engine cuts out.
            stallChancePerMinute = 8,
            -- Engine stutters when pulling away. Purely cosmetic, but it runs while
            -- driving - keep the chance low or it just annoys.
            stutterChance = 15,

            -- Chance in percent per minute that a worn tire bursts above 50 km/h.
            tireBurstChancePerMinute = 3,

            -- Smoke from the engine bay once the engine is critical.
            smokeFromPercent = 85,
        },

        -- WHAT A CRASH TAKES.
        --
        -- 'client/vehicle/damage.lua' reports every impact with force and paint
        -- damage; the server books both, so a car does not drive as well after a
        -- heavy crash as before.
        --
        -- Only CORE PARTS. Oil, filter and spark plugs wear by distance, and
        -- 'Wear.recalculate' recomputes their value from the mileage on every trip -
        -- a surcharge on them would be gone with the next kilometre. Core parts on
        -- the other hand stay put.
        crash = {
            -- From which accumulated force anything suffers at all.
            --
            -- The numbers come from measured impacts, not estimates: normal crashes
            -- cause between 10 and 50 points of body loss. A threshold above that
            -- (e.g. 75) means nothing ever arrives.
            fromImpact = 15.0,

            -- From which force the full surcharge applies. Anything above is capped.
            -- 150 is an impact you do not drive on from.
            fullImpact = 150.0,

            -- Highest surcharge from ONE crash, in percentage points of wear. At 10 it
            -- takes about ten heavy crashes to take an engine from new to dead - often
            -- enough to notice, rare enough not to stand in the workshop after every
            -- fender bender.
            maxPerCrash = 10,

            -- Which parts it hits, as a share of 'maxPerCrash'.
            parts = {
                engine      = 1.0,   -- front, gets hit first
                radiator    = 0.9,   -- sits right behind it
                alternator  = 0.5,
                battery     = 0.4,
                gearbox     = 0.4,
                brakesystem = 0.3,   -- sits protected at the wheels
            },
        },

        -- Battery drains while the vehicle is parked. 0 disables it.
        --
        -- REALLY per day: 'markParked' hangs on the real parking event, 'parked_at'
        -- is a Unix timestamp in the database and is compared against 'os.time()'
        -- when the vehicle is taken out (server/vehicle/lifecycle.lua). A server
        -- restart does not reset it - the garage's restore runs as direct SQL and
        -- does not fire the event. Without a timestamp NOTHING is deducted; the
        -- calculation can only deduct too little, never too much.
        batteryDrainPerDay = 3,
    },
    -- Where on the vehicle the work happens.
    --
    -- Standing anywhere within 4 m of the VEHICLE CENTRE (Config.VehicleDistance)
    -- is not enough: the engine could be overhauled from the boot and the exhaust
    -- from the passenger door.
    --
    -- The spot is determined from the vehicle itself, not from a coordinate list
    -- per model:
    --
    --   1. Through the vehicle bone (GetEntityBoneIndexByName). 'engine', 'boot',
    --      'exhaust', 'wheel_lf' and so on sit at the right place on every model
    --      - different on each model, and that is exactly the point.
    --   2. If the bone is missing, through the vehicle bounds
    --      (GetModelDimensions): a share from -1 to 1 in length and width. That
    --      also scales with the vehicle.
    --
    -- From that the standing spot is derived: out of the bounds to the nearest
    -- side, so the marker lies where a person can stand, not inside the body.

    Work = {

        -- How close the mechanic must stand to the spot (metres).
        --
        -- Measured HORIZONTALLY, not in 3D: the mechanic stands on the ground, the
        -- part may be above his head. On a lift at 1.6 m the height alone would eat
        -- up the reach.
        reach = 2.0,

        -- How far the standing spot sticks out of the vehicle bounds (metres).
        -- Too small means the marker is inside the body; too large means you stand
        -- too far away to work on it.
        standoff = 0.7,

        -- Work under the vehicle only happens when it is high enough. From this lift
        -- height the spot for 'under' is in the vehicle centre instead of beside it
        -- - the mechanic walks underneath.
        --
        -- Deliberately the same value as Config.Carry.overheadFrom: the overhead
        -- pose starts there too. Two numbers for the same threshold drift apart.
        underFrom = 0.9,

        -- WHICH DOOR OR LID STAYS OPEN DURING THE WORK.
        --
        -- Whoever works on the engine opens the hood. That is not a gimmick: without
        -- it the mechanic stands in front of a closed car waving his arms, and from
        -- outside nobody can tell that work is going on.
        --
        -- The key is the zone, the same input that decides standing spot and pose. A
        -- zone without an entry leaves everything closed - there is nothing to open
        -- on a bumper or a wheel.
        --
        -- The numbers are the GTA door indices:
        --   0 driver door   1 passenger door   2/3 rear doors
        --   4 hood          5 boot
        --
        -- 'false' keeps everything closed.
        openDoors = {
            engine = 4,   -- hood
            boot   = 5,   -- boot
            cabin  = 0,   -- driver door, the interior is worked on from there

            -- For the door itself, exactly that door opens.
            door_fl = 0,
            door_fr = 1,
            door_rl = 2,
            door_rr = 3,
        },

        -- Whether the check runs at all. 'false' restores the old rule (anywhere at
        -- the vehicle) - the escape hatch in case a model or station misbehaves.
        enabled = true,


        -- The zones. Each describes ONE place on the vehicle.
        --
        --   bones  Bone candidates, the first one present wins. May be left out -
        --          then 'at' applies directly.
        --   at     Fallback as a share of the vehicle bounds: x from -1 (left) to 1
        --          (right), y from -1 (rear) to 1 (front).
        --   out    Where the mechanic steps out of the bounds:
        --            'front'   in front of the vehicle
        --            'rear'    behind it
        --            'left'    left side
        --            'right'   right side
        --            'nearest' the side he is standing on - for everything that works
        --                      from both sides. Saves walking around the car.
        --            'end'     out at the front or rear, depending on where the part
        --                      sits. For the engine: a fixed 'front' would send him
        --                      to the wrong side on a rear-engined car, and the bone
        --                      'engine' knows better.
        --            'center'  the spot itself, without stepping out. Only for
        --                      'under' when the vehicle is up.
        zones = {
            engine   = { bones = { 'engine', 'bonnet' },                    at = {  0.0,  0.8 }, out = 'end'     },
            front    = { bones = { 'bumper_f' },                            at = {  0.0,  1.0 }, out = 'front'   },
            rear     = { bones = { 'bumper_r', 'boot' },                    at = {  0.0, -1.0 }, out = 'rear'    },
            boot     = { bones = { 'boot', 'bumper_r' },                    at = {  0.0, -0.9 }, out = 'rear'    },
            exhaust  = { bones = { 'exhaust', 'exhaust_2' },                at = {  0.0, -1.0 }, out = 'rear'    },
            roof     = { bones = { 'roof' },                                at = {  0.0,  0.0 }, out = 'nearest' },
            fuel     = { bones = { 'petrolcap', 'petroltank' },             at = { -0.9, -0.4 }, out = 'nearest' },

            -- The interior: worked on from the driver door. GTA puts the driver side
            -- on the left, even on right-hand drives.
            cabin    = { bones = { 'door_dside_f', 'seat_dside_f' },        at = { -0.9,  0.2 }, out = 'left'    },

            -- The flank: doors, sills, paint, wrap. 'nearest', because a scratch can
            -- be on either side and the mechanic should not be sent around the car just
            -- because the table picked left.
            flank    = { bones = { 'door_dside_f' },                        at = { -0.9,  0.0 }, out = 'nearest' },

            -- The underbody. If the vehicle is up, the mechanic walks under it (see
            -- 'underFrom'), otherwise he lies down beside it.
            under    = {                                                    at = {  0.0,  0.0 }, out = 'nearest' },

            -- The individual doors.
            --
            -- 'cabin' and 'flank' both sit on the DRIVER SIDE, so every door and window
            -- repair would happen there - even the rear right one. From outside it
            -- would look as if only the driver door were ever done.
            --
            -- Which one it really is comes from the vehicle: see the dynamic zones in
            -- client/work/workspot.lua. If nothing is damaged, 'cabin' or 'flank' still
            -- applies.
            door_fl  = { bones = { 'door_dside_f' },                        at = { -0.9,  0.3 }, out = 'left'    },
            door_fr  = { bones = { 'door_pside_f' },                        at = {  0.9,  0.3 }, out = 'right'   },
            door_rl  = { bones = { 'door_dside_r' },                        at = { -0.9, -0.3 }, out = 'left'    },
            door_rr  = { bones = { 'door_pside_r' },                        at = {  0.9, -0.3 }, out = 'right'   },

            wheel_fl = { bones = { 'wheel_lf' },                            at = { -1.0,  0.7 }, out = 'left'    },
            wheel_fr = { bones = { 'wheel_rf' },                            at = {  1.0,  0.7 }, out = 'right'   },
            wheel_rl = { bones = { 'wheel_lr' },                            at = { -1.0, -0.7 }, out = 'left'    },
            wheel_rr = { bones = { 'wheel_rr' },                            at = {  1.0, -0.7 }, out = 'right'   },
        },


        -- Which zone belongs to which GTA mod slot.
        --
        -- The slot is on the service ('modType') and already says what is installed
        -- - so it is the most reliable source. A service without a slot falls back
        -- to the name table below.
        zoneOfModType = {
            [0]  = 'rear',      -- Spoiler
            [1]  = 'front',     -- front bumper
            [2]  = 'rear',      -- rear bumper
            [3]  = 'flank',     -- side skirts
            [4]  = 'exhaust',   -- exhaust
            -- NOTE: these zones follow the real GTA meaning of the slots, see MOD_SLOTS
            -- in server/vehicle/persistence.lua. If the slots in
            -- Services.cosmetic are wrong, the zones are wrong too (e.g. the
            -- grille would open the driver door).
            [5]  = 'cabin',     -- frame / roll cage
            [6]  = 'front',     -- grille
            [7]  = 'engine',    -- hood
            [8]  = 'flank',     -- fender
            [9]  = 'flank',     -- right fender
            [10] = 'roof',      -- roof
            [11] = 'engine',    -- engine
            [12] = 'wheel_fl',  -- brakes
            [13] = 'under',     -- transmission
            [14] = 'engine',    -- horn
            [15] = 'under',     -- suspension
            [16] = 'cabin',     -- armour
            [18] = 'engine',    -- turbo
            [22] = 'front',     -- Xenon
            [23] = 'wheel_fl',  -- front wheels
            [24] = 'wheel_rl',  -- rear wheels
            [25] = 'rear',      -- plate holder
            [26] = 'flank',     -- lettering (on the side for emergency vehicles)
            [27] = 'cabin',     -- trim
            [28] = 'cabin',     -- ornaments
            [29] = 'cabin',     -- dashboard
            [30] = 'cabin',     -- dials
            [31] = 'cabin',     -- door speakers
            [32] = 'cabin',     -- seats
            [33] = 'cabin',     -- steering wheel
            [34] = 'cabin',     -- shifter
            [35] = 'cabin',     -- plaques
            [36] = 'cabin',     -- speakers
            [37] = 'boot',      -- trunk
            [38] = 'under',     -- hydraulics
            [39] = 'engine',    -- engine block
            [40] = 'engine',    -- air filter
            [41] = 'engine',    -- struts
            [42] = 'flank',     -- arch covers
            [43] = 'roof',      -- antennas
            [44] = 'cabin',     -- interior
            [45] = 'fuel',      -- tank
            [46] = 'flank',     -- windows
            [48] = 'flank',     -- livery
            [49] = 'roof',      -- light bar
        },


        -- Which zone belongs to which service when it has no mod slot.
        --
        -- If a service is in neither table, the old rule applies: anywhere at the
        -- vehicle. Nothing breaks - it just is not more precise.
        zoneOfService = {
            -- Repair
            engine        = 'engine',
            engine_overhaul = 'engine',
            alternator    = 'engine',
            battery       = 'engine',
            radiator      = 'engine',
            brakesystem   = 'wheel_fl',
            gearbox       = 'under',
            axle          = 'under',
            body          = 'flank',
            dents         = 'flank',
            paintdamage   = 'flank',
            door          = 'cabin',
            window        = 'flank',
            headlight     = 'front',
            tire          = 'wheel_fl',
            prep          = 'flank',

            -- Maintenance
            oil           = 'under',
            filter        = 'engine',
            sparkplug     = 'engine',
            clutch        = 'under',
            brakes        = 'wheel_fl',
            tires         = 'wheel_fl',
            fullservice   = 'under',
            inspection    = 'cabin',

            -- Performance
            controlunit        = 'cabin',
            remove_controlunit = 'cabin',
            antilag            = 'engine',
            remove_antilag     = 'engine',
            esp                = 'cabin',
            remove_esp         = 'cabin',
            nitro              = 'boot',
            remove_nitro       = 'boot',
            stancer            = 'under',
            remove_stancer     = 'under',
            lift_kit           = 'under',
            remove_lift_kit    = 'under',
            tire_profile        = 'wheel_fl',
            tireletters         = 'wheel_fl',
            remove_tireletters  = 'wheel_fl',
            remove_tire_profile = 'wheel_fl',

            -- Looks and paint, unless the paint booth is responsible
            neon          = 'under',
            remove_neon   = 'under',
            underglow     = 'under',
            xenoncolor    = 'front',
            remove_xenon  = 'front',
            wheelcolor    = 'wheel_fl',
            tiresmoke     = 'wheel_rl',
            interior      = 'cabin',
            dashboard     = 'cabin',

            -- Illegal
            change_vin        = 'engine',
            rollback_mileage  = 'cabin',
            forge_inspection  = 'cabin',
            repair_no_record  = 'flank',
        },
    },
    -- Workshop custody: the shop keeps a customer vehicle for longer than one
    -- session, parks it in its own garage and can take it out again at any time.
    --
    -- The owner of the vehicle never changes. Custody only means the car sits in
    -- the workshop garage and the workshop holds a key.

    Custody = {

        enabled = true,

        -- After this long the custody ends by itself and the vehicle returns to the
        -- garage it came from. Catches orders nobody ever finished.
        -- PLACEHOLDER - replace once we know how long real jobs take.
        -- TEST VALUE, production 168 (one week).
        limitHours = 168,

        -- Warn customer and workshop this many hours before the limit is reached.
        -- Must stay below 'limitHours'. TEST VALUE, production 24.
        warnBeforeExpiryHours = 24,

        -- How long after billing an order still claims "its" vehicle when it is put
        -- into the workshop garage.
        --
        -- The normal order of events is: complete, bill, THEN park it so the customer
        -- can pick it up. At that point the order is already done - without this
        -- window no custody would be created and the vehicle would sit in the garage
        -- without an order.
        --
        -- Not unlimited, otherwise an old order would grab a vehicle weeks later that
        -- was parked there for a completely different reason.
        deliverWithinHours = 24,

        -- How many minutes the workshop keeps its key for the customer's car after billing,
        -- so the mechanic can still park it for pickup. Ends early once the car is parked or
        -- handed over; cancelled orders have no such time. 0 = the key goes with the billing.
        keyGraceMinutes = 15,

        -- Customer may end custody whenever they want.
        -- Turning this off lets a workshop hold a vehicle indefinitely, which is a
        -- support ticket waiting to happen.
        allowReclaim = true,

        -- A reclaim with finished work: the customer pays it first (bank, then cash);
        -- what he agreed to and cannot pay keeps the vehicle until he can. Work he did
        -- NOT agree to keeps it until he accepts the estimate, or until
        -- 'reclaimFreeAfterHours' have passed: then he gets it back and pays only the
        -- agreed part (0 = never). 'limitHours' ends custody in any case.
        -- true lets the vehicle go at once, charging only what was agreed and can be paid.
        reclaimWithoutPayment = false,
        reclaimFreeAfterHours = 48,

        -- Completed work is billed when custody ends, no matter how it ends
        -- (reclaim, expiry or cancelled order). Without this the customer can have
        -- the work done and simply drive away.
        billOnEnd = true,

        -- How long to wait after parking before checking whether the vehicle is
        -- really gone.
        --
        -- Needed because te_garage's 'ParkVehicle' ALWAYS returns true, even when it
        -- aborts. The only reliable evidence is the vehicle itself. Too short means
        -- false alarms, too long means the mechanic waits.
        parkCheckMs = 1500,

        -- Where the vehicle goes when custody ends.
        --
        -- Not meant to be optional: during custody the car sits in the WORKSHOP
        -- GARAGE, which the customer cannot access - that is the point. If it stayed
        -- there afterwards it would be lost to the owner and the workshop would have
        -- to hand it out manually.
        --
        -- Must be a garage te_garage knows and the customer may use, i.e. a public
        -- one.
        returnGarage = 'legion_square',

        -- Map blip of the workshop garage. te_garage draws it itself (see 'draw' in
        -- server/core/bootstrap.lua); te_mechanic only passes these values.
        --
        -- 357 is the garage icon, 3 is blue - so it looks like a garage and not like
        -- something foreign on the map.
        blipSprite = 357,
        blipColour = 3,

        -- Keep the vehicle listed in the customer's own garage while in custody,
        -- marked as "in custody at <workshop>". Turning this off makes vehicles
        -- appear to vanish.
        showInCustomerGarage = true,
    },
    -- Paint protection: wax and sealant.
    --
    -- Part of the workshop order flow (te_carwax is not needed): the
    -- customer orders in the catalog, the mechanic works through the step, and it
    -- is charged on the invoice. The routine at the vehicle is unchanged - walk
    -- around the car once and apply at every point.
    --
    -- IMPORTANT, deliberately unchanged:
    --   * The protection state lives in the table 'te_vehicle_protection' (plate ->
    --     JSON with the keys 'wax', 'seal_tier' and 'seal_exp', see
    --     server/vehicle/protection.lua), shared with te_carwax.
    --   * The state bags are still called 'te_wax', 'te_seal_tier', 'te_seal_exp'.
    --   * The items 'car_wax' and 'paint_sealant' (the names te_carwax uses) are
    --     told apart by 'metadata.tier'.
    -- So any wax a player has on the car keeps working, and nothing needs to be
    -- migrated.
    Protection = {
        enabled = true,

        -- How often the protection re-applies while someone is driving (milliseconds).
        --
        -- Dirt changes orders of magnitude slower than a few times per second; below
        -- 2000 the difference is invisible, the load is not.
        dirtCheckInterval = 2500,

        -- The dirt level wax pushes the vehicle to. 0 is spotless.
        dirtLevel = 0.0,

        -- The points that are worked on - once around the vehicle.
        --
        --   side  Which side the point is on. The distance comes from the model
        --         dimensions, not from a fixed number: a bus is wider than a
        --         compact car.
        points = {
            { id = 'bonnet', side = 'front' },
            { id = 'boot',   side = 'back'  },
            { id = 'left',   side = 'left'  },
            { id = 'right',  side = 'right' },
        },

        -- Distance of the point from the bodywork (metres).
        pointPadding = 0.6,

        -- How far a point may be from the vehicle centre at most.
        -- Tighter for helicopters and planes: rotors and wings inflate the model
        -- dimensions, the point would otherwise end up far beside the fuselage.
        pointMaxOffset = 3.5,
        pointMaxOffsetAir = 2.5,

        -- How close you must stand to the point for it to count (metres, measured
        -- horizontally only - depending on the model the vehicle origin is far above
        -- or below head height).
        reachDistance = 0.8,

        -- How far the vehicle may move before the work is aborted.
        moveTolerance = 1.0,

        -- Applying starts on arrival, not on a key press. Every walk around a vehicle
        -- in the workshop works this way (see the paint booth), and two different
        -- controls for the same movement would be one too many.

        -- Mist from the spray gun while working on a point. Uses the paint booth
        -- effect (Config.PaintBooth.sprayEffect).
        spray = true,

        -- In which colour. The particle is made to be tinted and comes out DARK
        -- without a colour - so a light colour is required here, not cosmetic. A
        -- slight blue reads as water, so does pure white.
        sprayColour = { r = 225, g = 240, b = 255 },

        -- What is held in the LEFT hand while polishing. The name is a preset from
        -- 'Config.Carry.presets'. The right hand already holds the spray gun. nil
        -- leaves the hand empty.
        --
        -- If the sponge sits crooked, give the preset an 'offhandPos' and
        -- 'offhandRot'; without them its normal values apply.
        offhand = 'sponge',


        -- The working pose. Swapping it only changes the look.
        anim = { dict = 'timetable@maid@cleaning_surface@base', clip = 'base', flag = 1 },

        -- After taking a vehicle out, some garages restore the parked dirt level over
        -- several frames. The protection therefore keeps re-applying for a while.
        takeOut = { attempts = 12, interval = 500 },

        -- When expired entries are removed from the database.
        cleanupHour = 4,   -- hour (server time) of the nightly cleanup; nil = never
    },
    -- Tuning: everything that comes from te_tuner.
    --
    -- While both resources may run side by side, they write to the SAME table,
    -- and te_tuner keeps it in memory - two writers would mean guaranteed data
    -- loss.
    --
    -- Hence this switch:
    --
    --   false  te_tuner does the work, te_mechanic only sells it (through the
    --          bridge). Nothing in here starts.
    --   true   te_mechanic does everything itself. te_tuner MUST then be removed
    --          from server.cfg - both at once does not work.
    Tuning = {
        enabled = true,

        -- Table from te_tuner. Deliberately the same name and columns: a car with
        -- nitrous keeps it across the switch, there is nothing to migrate - and if
        -- te_tuner ever came back on, it would read the same values.
        table = 'te_mechanic_tuning',

        -- May an ordinary driver switch his installed tuning OFF?
        --
        -- false: he may recolour and rearrange - neon colour, tubes, saved colours,
        -- own patterns, xenon colour - but not switch off underglow, xenon and
        -- antilag. Reason: whoever simply switches his illegal tuning off at a
        -- traffic stop is no longer recognisable as tuned for the police. Whoever
        -- wants to get rid of the lights has them removed at the workshop - the
        -- removal resets the state cleanly (TuningStore.remove).
        --
        -- true (default): every driver switches everything himself, e.g. through a
        -- phone/CarPlay app.
        --
        -- The switch applies in all three places at once: server check
        -- (server/vehicle/tuning.lua, 'tuningSet'), keys K and U
        -- (client/vehicle/carmenu.lua) and the vehicle menu
        -- (web/src/features/vehicle/VehiclePanel.jsx, field 'mayDisable').
        -- An illegal tuner on duty (Permissions.canTune) and the workshop are not
        -- affected - they still switch everything.
        customerMayDisable = true,

        -- Backfires. The limits are the same as in te_tuner; what the customer may
        -- adjust is stored per vehicle in the table.
        burst = {
            MinPops = 2,
            MaxPops = 4,
            MinDelayMs = 160,
            MaxDelayMs = 240,
            ScaleJitterMin = 0.9,
            ScaleJitterMax = 1.3,
            MinRPM = 0.55,
            MaxRPM = 0.95,
        },

        -- Limits no customer may exceed. Extreme values look broken and sync
        -- badly - which is why they live here and not in the UI.
        limits = {
            -- Kept tight on purpose. The editor turns ONE slider into ±value per
            -- wheel - ±1.2 is 2.4 m of track width - ±0.5 rad is 28.6 degrees of
            -- camber, and 'wheelSize = 0.1' leaves the car sitting on the rim
            -- stubs. A car set down like that collides constantly, and
            -- client/vehicle/damage.lua turns body damage into engine damage - the
            -- car falls apart while standing still.
            --
            -- Existing profiles are clamped on READ (Tuning.sanitize,
            -- server/vehicle/tuning.lua), so nothing old survives a restart.
            wheelOffset   = { min = -1.2, max = 1.2 },
            wheelRotation = { min = -0.20, max = 0.20 },
            wheelWidth    = { min = 0.6,   max = 1.6  },
            wheelSize     = { min = 0.7,   max = 1.5  },
            height        = { min = -0.2, max = 0.2 },
            burstPops     = { min = 2,    max = 10 },
            burstDelayMs  = { min = 140,  max = 350 },
            burstJitter   = { min = 0.85, max = 2.0 },
            burstRpm      = { min = 0.10, max = 1.00 },
        },

        -- How many neon colour slots a vehicle can store (save a colour and recall
        -- it with one click). The running patterns are below.
        neonProfiles = 4,

        -- The neon animations from te_tuner. They only run on the machine that
        -- switches them on, and only while someone sits in the vehicle - a toy at
        -- the wheel, not a stored state.
        --
        --   steps  Per step: which tubes are on (left/right/front/rear) and how
        --          long that lasts (ms). 'all' means all four.
        neonAnimations = {
            {
                id = 'blink', label = 'Blink',
                steps = {
                    { zones = 'all', wait = 400 },
                    { zones = {},    wait = 400 },
                },
            },
            {
                id = 'sides', label = 'Sides and ends',
                steps = {
                    { zones = { 'left', 'right' }, wait = 350 },
                    { zones = {},                  wait = 350 },
                    { zones = { 'front', 'rear' }, wait = 350 },
                    { zones = {},                  wait = 350 },
                },
            },
            {
                id = 'chase', label = 'Chaser',
                steps = {
                    { zones = { 'front' }, wait = 200 },
                    { zones = { 'right' }, wait = 200 },
                    { zones = { 'rear' },  wait = 200 },
                    { zones = { 'left' },  wait = 200 },
                },
            },
            {
                id = 'heartbeat', label = 'Heartbeat',
                steps = {
                    { zones = 'all', wait = 120 },
                    { zones = {},    wait = 100 },
                    { zones = 'all', wait = 120 },
                    { zones = {},    wait = 600 },
                },
            },
        },

        -- The own neon patterns the driver builds himself in the vehicle menu.
        --
        -- The format is te_tuner's ('patterns 5-8'): the slots are called '5' to '8'
        -- there and live in 'rgb_profiles.custom_presets'. The same keys and limits
        -- here, so saved patterns from te_tuner keep working unchanged.
        --
        --   firstSlot/slots  The slots: 5, 6, 7, 8.
        --   maxSteps         Steps per pattern. te_tuner allowed 24 - fewer would
        --                    mean cutting old patterns on the first save.
        --   durationMs       How long a step is lit.
        --   pauseMs          How long all tubes are off afterwards.
        neonPatterns = {
            firstSlot = 5,
            slots = 4,
            maxSteps = 24,
            durationMs = { min = 50, max = 5000, default = 400 },
            pauseMs = { min = 0, max = 5000, default = 0 },
        },

        -- The suspension is the only part with real running costs: GTA pulls the
        -- wheel offsets back on every physics step, so they must be set again
        -- constantly. These numbers are the brake on that.
        stance = {
            -- How far a vehicle may be at most for its suspension to be held at
            -- all (metres). Further away nobody sees it.
            range = 50.0,

            -- How many vehicles are held at most at the same time. At a car meet
            -- this is the number that counts: the nearest that many get their
            -- suspension, the rest stand on stock values.
            maxVehicles = 12,

            -- How often to search for vehicles in range (ms). That is the
            -- expensive part - so it runs rarely.
            scanIntervalMs = 2000,

            -- How often the wheel offsets are re-applied (ms). 0 means every
            -- frame. Anything above visibly flickers.
            holdIntervalMs = 0,

            -- From this distance only every second pass is applied, from twice
            -- the value only every fourth (metres). A car 40 m away does not
            -- visibly flicker at the lower rate, but it saves half the work.
            fullRateRange = 20.0,

            -- How often everything else (width, size, camber, height) is set again
            -- while a freshly streamed vehicle has not taken it yet (ms), and how
            -- many attempts at most.
            retryIntervalMs = 150,
            maxTries = 40,
        },

        -- Nitrous: how much a bottle refills and with what.
        nos = {
            refillItem = 'nos_bottle',
            refillTo = 100.0,
            refillTime = 6000,
        },

        -- The control unit is the prerequisite for antilag - as in te_tuner, and
        -- without this link it would be a service that costs money and does
        -- nothing. Set to false, antilag can be sold without it.
        controlUnitRequired = true,

        -- What depends on the control unit.
        --
        -- Removing the control unit takes ALL electronic modules along - antilag,
        -- ESP, nitrous and neon - as in te_tuner. Without this cascade the control
        -- unit would vanish while the modules stayed "installed" and neon and
        -- nitrous kept working.
        --
        -- The suspension is deliberately NOT in the list: it is mechanics, not a
        -- control unit module, and a lowered car does not rise again because
        -- someone removes the electronics.
        --
        -- Empty list means: no cascade, every module stands alone.
        controlUnitModules = { 'antilag', 'esp', 'nos', 'rgb_control' },

        -- The ESP module. Two things:
        --
        -- 1. Passively a stability aid. Set once on entering, never in a loop. The
        --    values are deliberately tame: it should make the car easier to
        --    control, not faster.
        -- 2. The drift mode by key, as in te_tuner (default: left shift,
        --    rebindable in the FiveM key bindings). Only with ESP installed, only at
        --    the wheel and not while nitrous is pushing.
        esp = {
            enabled = true,
            -- Lateral grip and traction loss at low speed. Factors on the
            -- model's stock value, not absolute numbers.
            tractionLateral = 1.08,
            lowSpeedGrip = 0.85,

            drift = {
                enabled = true,

                -- MORE POWER while the mode is on.
                --
                -- Uses 'SetVehicleEnginePowerMultiplier' with 150.0, as te_tuner's
                -- drift mode does ('SetVehicleCheatPowerIncrease' with 1.25 was far
                -- too weak to hold a continuous drift). That is the same axis the wear
                -- works on (Config.Wear.effects.maxPowerLoss = 35, negative there) -
                -- 150 means "clearly more", and it is the value players know.
                --
                -- It is RESET through 'Handling.restorePower', to the WEAR VALUE.
                -- te_tuner resets to 0.0 here - that would be wrong for us, because
                -- 0.0 means "no loss" and a worn engine would drive like new after
                -- the drift.
                powerMultiplier = 150.0,

                -- How long nothing happens after a toggle (ms). Against key bounce
                -- and rapid fire.
                cooldownMs = 600,

                -- Boost only while sliding, speed cap in the mode.
                maxSpeedKmh      = 150.0,
                startMaxKmh      = 120.0,
                boostAngleOn     = 12.0,
                boostAngleOff    = 8.0,
                boostAngleMax    = 100.0,
                boostMinKmh      = 15.0,
                boostHoldMs      = 500,
                suspectNearCapMs = 5000,

                -- Classes without drift mode: motorbikes, bicycles, boats,
                -- helicopters, planes, trains.
                blockedClasses = { [8] = true, [13] = true, [14] = true, [15] = true, [16] = true, [21] = true },

                -- ── Step 1: bring the vehicle into the driftable window ───────
                --
                -- From te_tuner (there 'ElegyDriftCaps'). The idea: a drift mode
                -- cannot work on stock values, because add-ons are all over the
                -- place. First every vehicle is pulled into the window of the Elegy -
                -- the reference drift car - THEN the boosts are applied on top.
                --
                -- 'max' = the starting value may not be higher (too much grip, power,
                -- stiffness), 'min' = not lower (too little slip or inertia). Without
                -- a direction there is no limit on that side.
                --
                -- WHY THIS MUST BE COMPLETE: with only a few upper bounds an add-on
                -- with e.g.
                --
                --   fDriveBiasFront            0.70  stays 0.70  (instead of 0.25)
                --   fLowSpeedTractionLossMult  0.50  becomes -0.07 (instead of 0.43)
                --
                -- would stay mostly front-wheel drive in drift mode (front-wheel drive
                -- does not turn in), and the negative value means the tyres never
                -- break loose at low speed. Cars whose stock values are already in the
                -- window notice neither, which makes this easy to miss in testing.
                --
                -- Suspension and anti-roll bars are deliberately NOT in here: they
                -- visibly change the vehicle height and would interfere with the
                -- stancer.
                clamp = {
                    fSteeringLock                   = { max = 40.0 },
                    fBrakeForce                     = { max = 1.0 },
                    fBrakeBiasFront                 = { max = 0.55 },
                    fHandBrakeForce                 = { max = 0.7 },
                    fTractionCurveMax               = { max = 2.7 },
                    fTractionCurveMin               = { max = 2.55 },
                    fTractionCurveLateral           = { max = 22.5 },
                    fTractionSpringDeltaMax         = { max = 0.15 },
                    fCamberStiffnesss               = { max = 0.0 },
                    fTractionBiasFront              = { max = 0.475 },
                    fDriveBiasFront                 = { max = 0.25 },   -- 0.7 on an add-on = front-wheel drive
                    fMass                           = { max = 1450.0 }, -- 2000 on an add-on = too sluggish
                    -- The only cap with a relative floor beneath it.
                    --
                    -- 148 is the value of AN ELEGY, and for an Elegy it is right.
                    -- On a vehicle designed for 231 the same absolute cap takes a
                    -- third of the gearing away: every gear ends earlier, the car
                    -- is already at the top right after shifting up and stops
                    -- pulling - a power loss while drifting after each upshift.
                    --
                    -- 'maxFactor' raises the cap to 70 % of the stock value if that
                    -- is more: 231 -> 162 instead of 148. A stock car with 150
                    -- notices nothing, a drift car is still clearly slowed - just no
                    -- longer to Elegy level.
                    fInitialDriveMaxFlatVel         = { max = 148.0, maxFactor = 0.7 },
                    fLowSpeedTractionLossMult       = { min = 1.0 },    -- 0.5 on an add-on = tyres do not spin
                    fTractionLossMult               = { min = 1.0 },    -- 0.5 on an add-on = too much grip
                    fDriveInertia                   = { min = 1.0 },    -- 0.5 on an add-on = power comes too instantly
                    fClutchChangeRateScaleUpShift   = { min = 6.0 },
                    fClutchChangeRateScaleDownShift = { min = 6.0 },
                },

                -- Inertia only UPWARDS: more inertia = calmer steering.
                -- Elegy 1 / 1.4 / 1.6; an add-on with 1 / 1 / 1.3 steers nervously.
                inertiaMin = { x = 1.0, y = 1.4, z = 1.6 },

                -- Drag upwards to the Elegy value: less is more sensitive, and
                -- add-ons like to sit at 4.
                --
                -- te_tuner also added +90.22 to this field. That is NOT taken over:
                -- with it the floor could never apply (4 + 90.22 is always above
                -- 10.25), so the two contradict each other. Of the two, the floor is
                -- the declared one - "set to Elegy minimum" - the addition the
                -- undocumented one. To restore the old behaviour literally, add
                -- 'dragAdd = 90.22' here.
                dragMin = 10.25,

                -- ── Step 2: boosts on the clamped base ────────────────────────
                --
                -- From te_tuner, 'Config.Drift.HandlingModifiers'. Values unchanged.
                handling = {
                    { field = 'fDriveInertia',             add = 0.31 },
                    { field = 'fSteeringLock',             add = 22.0 },
                    { field = 'fTractionCurveMax',         add = -1.1 },
                    { field = 'fTractionCurveMin',         add = -0.4 },
                    { field = 'fTractionCurveLateral',     add = 2.5 },
                    { field = 'fLowSpeedTractionLossMult', add = -0.57 },
                },
            },
        },

        -- What you hear and see of the tuning.
        --
        -- All of it comes with the base game: 'core' is GTA's own particle
        -- library, the '*_exhaust_pops' are sounds from the Tuners DLC, the
        -- bones are standard. No streamed files and no third resource needed.
        effects = {
            -- How long it stays quiet after a burst (milliseconds).
            cooldownMs = 300,

            -- Size of the flames. The burst value is multiplied by it.
            particleScale = 0.7,

            particles = {
                small = { { asset = 'core', name = 'veh_sm_car_small_backfire' } },
                large = { { asset = 'core', name = 'veh_backfire' } },
            },

            -- Nitrous purge. A looped effect while the key is held. 0.6 as in
            -- te_tuner - at 1.2 there was a wall of steam in front of the car.
            purge = { asset = 'core', name = 'ent_sht_steam', scale = 0.6 },

            nitro = {
                -- How many percent of fill one second of full throttle costs.
                drainPerSecond = 12.0,
                -- How strong the boost is. 1.0 would be no difference.
                --
                -- Works through 'SetVehicleCheatPowerIncrease' and the torque
                -- multiplier as in te_tuner, not through the power multiplier
                -- (that one carries the wear, see Handling).
                power = 1.6,
                -- Torque during the boost. Without it, 'power' applies.
                torque = 1.6,

                -- How often the fill level goes to the server while driving (ms).
                --
                -- Every sync is a database write. At 1000 that would be twenty
                -- upserts per second with twenty players boosting at the same time
                -- - the same mistake as syncing mileage too often.
                --
                -- 5000 means: whoever loses the connection mid-boost gets at most
                -- five seconds of consumption for free. That is the price, and it is
                -- worth it.
                syncIntervalMs = 5000,

                -- The flame from the exhaust while the boost runs. A looped effect,
                -- stopped when the key is released.
                ptfx = { asset = 'veh_xs_vehicle_mods', name = 'veh_nitrous', scale = 0.6 },

                -- The sound on ignition. From the base game, no file of its own.
                sound = { name = 'Flare', set = 'DLC_HEISTS_BIOLAB_FINALE_SOUNDS' },
            },

            -- Where GTA has the exhaust on a vehicle. If none of these bones exist
            -- and no profile is set, the flame comes out at the rear - better in
            -- the wrong place than not at all.
            exhaustBones = {
                'exhaust', 'exhaust_2', 'exhaust_3', 'exhaust_4',
                'exhaust_5', 'exhaust_6', 'exhaust_7', 'exhaust_8',
                'exhaust_9', 'exhaust_10', 'exhaust_11', 'exhaust_12',
                'exhaust_13', 'exhaust_14', 'exhaust_15', 'exhaust_16',
            },

            -- The game's backfire sounds. One is picked for every bang, so the
            -- same burst never sounds the same twice.
            sounds = {
                'zr350_exhaust_pops', 'calico_exhaust_pops', 'comet6_exhaust_pops',
                'cypher_exhaust_pops', 'dominator7_exhaust_pops', 'futo2_exhaust_pops',
                'jester4_exhaust_pops', 'remus_exhaust_pops', 'rt3000_exhaust_pops',
                'tailgater2_exhaust_pops', 'tuner_hatch01_exhaust_pops',
                'tuner_hatch02_exhaust_pops', 'tuner_hatch03_exhaust_pops',
                'tuner_hatch04_exhaust_pops', 'tuner_muscle01_exhaust_pops',
                'vectre_exhaust_pops', 'warrener2_exhaust_pops',
                'calico_exhaust_pops_upgrade', 'comet6_exhaust_pops_upgrade',
                'cypher_exhaust_pops_upgraded', 'dominator7_exhaust_pops_upgrade',
                'jester4_exhaust_pops_upgrade', 'remus_exhaust_pops_upgraded',
                'rt3000_exhaust_pops_upgrade', 'tailgater2_exhaust_pops_upgraded',
                'tuner_hatch02_exhaust_pops_upgraded', 'tuner_hatch03_exhaust_pops_upgrade',
                'tuner_hatch04_exhaust_pops_upgraded', 'vectre_exhaust_pops_upgrade',
                'zr350_exhaust_pops_upgraded', 'cypher_limiter_pops',
                'remus_limiter_pops', 'tailgater2_limiter_pops',
                'tuner_hatch02_limiter_pops', 'tuner_hatch04_limiter_pops',
                'tuner_muscle01_limiter_pops', 'vectre_limiter_pops',
                'warrener2_limiter_pops', 'rt3000_upgraded_limiter_pops',
                'tuner_hatch03_upgraded_limiter_pops',
            },
        },
    },
    -- The night-time safety net.
    --
    -- Tuning always needs a mechanic - that is the point of the job. But a player
    -- whose car will not move cannot wait for the next shift, so repair and towing
    -- have a way out. It is deliberately expensive and deliberately basic.
    --
    -- ALL THREE NUMBERS BELOW ARE PLACEHOLDERS. Replace them once you know how
    -- often workshops are actually staffed.

    Fallback = {

        -- OFF by default.
        --
        -- Without it there is no safety net for the night: whoever wrecks their car
        -- and finds no workshop on duty is out of luck, which teaches careful driving.
        --
        -- What this switches off: the paid roadside fallback ('/notausgang',
        -- 'te_mechanic:fallbackState'). TOWING is not affected -
        -- server/modules/towing.lua reads 'towTimeoutMinutes' further down
        -- independently of this switch.
        enabled = false,

        -- No workshop of the matching kind on duty for this long before the
        -- fallback becomes available.
        -- TEST VALUE, production 30.
        unstaffedMinutes = 30,

        -- The surcharge lives in Pricing under surcharge.fallback - it is a
        -- price surcharge like the one for illegal work, and two places holding the
        -- same number drift apart sooner or later.

        -- Where a player can use the fallback. Empty list means anywhere.
        locations = {
            { label = 'Gas station',          coords = { x = 265.0, y = -1261.0, z = 29.3 }, radius = 25.0 },
            { label = 'Workshop forecourt',   coords = { x = -205.0, y = -1300.0, z = 31.3 }, radius = 30.0 },
        },

        -- What the fallback actually restores. Keep this minimal: the car should
        -- drive, not look serviced.
        restores = {
            engine  = true,
            body    = true,
            tires   = true,
            -- Cosmetic damage, wear and the service book stay untouched on purpose.
            wear    = false,
            paint   = false,
        },

        -- Engine and body health the vehicle is left at. Not full health - this is
        -- a patch job, and the customer should still want a proper repair.
        restoreHealth = 600.0,

        -- How long the player works on the vehicle (milliseconds). Longer than an
        -- emergency repair with a kit: it is the work a workshop would otherwise do.
        duration = 45000,

        -- How long the fallback holds before the vehicle falls apart again.
        --
        -- The fallback timer runs on the SERVER and uses the same marker as the
        -- emergency repair (server/vehicle/wear.lua). A client thread would die on
        -- reconnect, restart and despawn, and the car would keep driving forever.
        --
        -- It returns to the state BEFORE the repair, not to a fixed value. 0 turns
        -- the clock off; an impact can still break the fallback (see
        -- 'breakOnImpact').
        -- TEST VALUE, production 45.
        holdsMinutes = 45,

        -- The accumulated impact force at which a crash breaks the fallback
        -- immediately.
        --
        -- HIGHER than for the emergency repair (Config.SelfRepair.breakOnImpact = 40),
        -- and that is the point: the fallback is 45 seconds of paid work, costs real
        -- money and only exists while no workshop is on duty. Breaking it as easily as
        -- a 15-second roadside patch leaves players stranded at night with nobody to
        -- help. A real crash still breaks it. 0 switches it off.
        breakOnImpact = 60.0,

        -- Top speed after the fallback, in km/h. 0 is OFF - unlike the emergency
        -- repair (100 there) the fallback has never throttled. It is here in case
        -- that should change; the mechanism is the same as for the emergency repair.
        speedLimit = 0,

        -- How long a tow request nobody accepted may stay open before the vehicle
        -- goes to the impound.
        --
        -- 0 = NEVER (default).
        --
        -- As a safety net the fallback acts as a penalty: whoever breaks down at
        -- night while no workshop is staffed finds their vehicle in the impound,
        -- for a fee, without having done anything wrong. With 0 the request stays
        -- open until someone accepts it, and the customer can withdraw it at the
        -- vehicle.
        --
        -- To get the fallback back, put a number of minutes here -
        -- 'Towing.expire' (server/modules/towing.lua) reads it as is and only treats
        -- 0 as "never".
        towTimeoutMinutes = 0,
    },

    -- Towing itself.
    --
    -- Lives here and not in Pricing because it is about flow and
    -- ranges, not money: the towing fee is a price and stays with the prices
    -- ('Config.Pricing.towingFee'); the switch for the impound fallback is in the
    -- block above ('towTimeoutMinutes').
    Towing = {
        -- How far the customer may be from the broken-down vehicle to call. The
        -- server additionally checks 25 m - this is the tighter check, so the dialog
        -- does not open for a vehicle the server would then reject.
        callDistance = 10.0,

        -- How close the vehicle must be to the workshop to count as delivered.
        -- Delivered at the custody spot, otherwise at the counter.
        deliverDistance = 25.0,

        -- How often to check whether it has arrived. Runs ONLY while this mechanic is
        -- towing a vehicle.
        deliverCheckMs = 2000,

        -- Map marker at the mechanic. 380 is the tow truck, 5 is yellow.
        blipSprite = 380,
        blipColour = 5,
    },
    -- Vehicle inspection.
    --
    -- The name is deliberate: a neutral "vehicle inspection" and "inspection
    -- sticker", never the name of a real-world institution.
    -- All player-facing wording lives in locales/, not here.

    Inspection = {

        enabled = false,

        -- How long a passed inspection is valid, in real days.
        -- TEST VALUE, production 30.
        validDays = 30,

        -- Remind the owner this many days before it runs out.
        -- Must stay below 'validDays', otherwise every fresh sticker is an immediate
        -- reminder. TEST VALUE, production 3.
        remindBeforeDays = 3,

        -- Remind about the sticker when entering the vehicle.
        --
        -- Off: the HUD already shows whether the sticker is valid, a message on every
        -- entry says the same again. The reminder about due services
        -- ('wear.service_due') is not affected.
        remindOnEnter = false,

        -- Only legal workshops may issue a real inspection sticker.
        legalOnly = true,

        -- A vehicle fails the inspection if any of these is true.
        failsOn = {
            -- Any core part at or below this condition in percent.
            corePartBelow = 40,
            -- Any service part worn beyond this percent.
            servicePartAbove = 90,
            -- Body or engine health below this.
            bodyHealthBelow   = 700.0,
            engineHealthBelow = 700.0,
            -- Broken windows, doors or burst tires.
            brokenWindows = true,
            brokenDoors   = true,
            burstTires    = true,
        },

        -- Police can read the sticker. Without this the whole mechanic is pointless,
        -- so it stays on unless the police stop doing checks entirely.
        policeCanCheck = true,

        -- Jobs allowed to read a sticker, with the minimum grade.
        inspectorJobs = {
            ['police'] = 0,
            ['oilrig'] = 0,
        },

        -- Forged stickers from illegal workshops.
        forgery = {
            enabled = true,
            -- Costs this much more than a real inspection.
            -- NOTE: not read anywhere. The price of the forged sticker is a fixed number
            -- in Services.illegal - change it there, not here.
            priceMultiplier = 2.0,
            -- Chance in percent that a police check spots the forgery.
            detectionChance = 50,
            -- A forged sticker is valid for the same time as a real one.
            -- TEST VALUE, production 30.
            validDays = 30,
        },
    },
    Services = {

        -- Cosmetic bodywork. All of this is standard GTA tuning: the game stores it
        -- with the vehicle, so it costs nothing to keep and needs no extra machinery.
        --
        -- Fields shared by every service file:
        --   label     Shown in the catalog.
        --   modType   GTA mod slot. See the FiveM native docs for SetVehicleMod.
        --   price     Base price before the vehicle value and class factors from
        --             Pricing are applied.
        --   parts     Items taken from storage when the step is completed.
        --   station   Where the work has to happen: 'lift', 'paintbooth', 'dyno'
        --             or nil for anywhere in the workshop.
        --   duration  How long the work animation runs, in milliseconds.
        --   kind      'illegal' only in illegal workshops, 'all' in both.
        --             Without it the work is normal and therefore legal.
        --
        --   variants  Whether the customer picks WHICH one - and of what sort:
        --
        --             'mod'     The slot's parts, read off the vehicle itself. How many
        --                       there are differs per model, so nothing is listed here.
        --             'wheels'  Like 'mod', plus the rim category (sport, offroad, ...).
        --             'tint'    Window tint levels, a fixed list of five.
        --             'livery'  Paint schemes the model brings with it.
        --             'color'   A colour. Needs 'target', see services/paint.lua.
        --
        --             Leave it out and the service is a plain yes/no - that is the right
        --             answer for anything with a fixed modIndex (the performance stages)
        --             or handled by another resource.
        --
        --   modIndex  Fixes the variant. Only for services WITHOUT 'variants', where
        --             there is exactly one sensible part - never both at once.
        --
        --   tool      What the mechanic works with: 'wrench' or 'spray'. Optional -
        --             without it everything in the paint booth gets the spray gun,
        --             everything else the torque wrench.
        --
        --   carry     Which prop the mechanic carries from the shelf. Optional: without
        --             it the shape is picked from the storage area the part comes from
        --             (Config.Carry.byArea). Only set it where a specific shape looks
        --             better than the generic one. A service with no 'parts' has nothing
        --             to fetch and ignores this entirely.


        cosmetic = {

            ['spoiler']      = { label = 'Spoiler',          modType = 0,  variants = 'mod', price = 2500,  parts = { mech_bodykit = 1 }, duration = 6000, carry = 'spoiler' },
            ['frontbumper']  = { label = 'Front bumper',     modType = 1,  variants = 'mod', price = 1000,  parts = { mech_bumper = 1 },  duration = 7500, carry = 'bumper' },
            ['rearbumper']   = { label = 'Rear bumper',      modType = 2,  variants = 'mod', price = 1000,  parts = { mech_bumper = 1 },  duration = 7500, carry = 'rear' },
            ['sideskirt']    = { label = 'Side skirts',      modType = 3,  variants = 'mod', price = 2500,  parts = { mech_bodykit = 1 }, duration = 6000, station = 'lift' },
            ['exhaust']      = { label = 'Exhaust',          modType = 4,  variants = 'mod', price = 2500,  parts = { mech_bodykit = 1 }, duration = 9000, station = 'lift', carry = 'exhaust' },
            -- NOTE: the GTA slot numbers must match the native numbering (see ESX
            -- GetVehicleProperties): 5 frame, 6 grille, 7 hood, 8 fender, 9 right fender,
            -- 10 roof, 11 engine, 12 brakes.
            --
            -- A slot one too high installs the neighbouring part instead - e.g. a
            -- cosmetic "right fender" on 11 would install an ENGINE upgrade, a "roof" on
            -- 12 BRAKES, at a fraction of their price. The work zone also follows the
            -- slot, so a wrong slot shows the wrong work animation.
            ['rollcage']     = { label = 'Roll cage',        modType = 5,  variants = 'mod', price = 2500, parts = { mech_bodykit = 1 }, duration = 12500 },
            ['grille']       = { label = 'Grille',           modType = 6,  variants = 'mod', price = 2500,  parts = { mech_bodykit = 1 }, duration = 5000 },
            ['hood']         = { label = 'Bonnet',           modType = 7,  variants = 'mod', price = 1000,  parts = { mech_hood = 1 },    duration = 7500, carry = 'hood' },
            ['fender']       = { label = 'Fender',           modType = 8,  variants = 'mod', price = 1000,  parts = { mech_bumper = 1 }, duration = 7000 },
            ['rightfender']  = { label = 'Right fender', modType = 9,  variants = 'mod', price = 1000,  parts = { mech_bumper = 1 }, duration = 7000 },
            ['roof']         = { label = 'Roof',             modType = 10, variants = 'mod', price = 1000,  parts = { mech_bumper = 1 }, duration = 8000 },

            ['plateholder']  = { label = 'Plate holder', modType = 25, variants = 'mod', price = 500, duration = 3000 },
            -- Slots many emergency and add-on models use for their attachments: e.g. a
            -- lettering in 26, MDT and screens in 29, the light bar in 49. Prices like
            -- the interior parts next to them.
            ['vanityplate']  = { label = 'Vanity plate',      modType = 26, variants = 'mod', price = 400, duration = 4000 },
            -- Only the PLATE, not the text - that is the vehicle's identifier.
            -- 'legalOnly': illegal workshops do not offer this. Price based on the plate
            -- holder next to it.
            ['platedesign']  = { label = 'Plate design', variants = 'layout', layout = 'plate',
                                 legalOnly = true, price = 500, duration = 3000 },
            ['trimdesign']   = { label = 'Trim design',       modType = 27, variants = 'mod', price = 400, duration = 4000 },
            ['ornaments']    = { label = 'Ornaments',         modType = 28, variants = 'mod', price = 400, duration = 4000 },
            -- NOT 'dashboard': that is already the dashboard COLOUR (paint.lua), and
            -- Pricing.findService would find the wrong one depending on the order - the
            -- dashboard colour could no longer be installed.
            ['dashboardtrim'] = { label = 'Dashboard',        modType = 29, variants = 'mod', price = 500, duration = 4500 },
            ['dialdesign']   = { label = 'Dials',             modType = 30, variants = 'mod', price = 500, duration = 4500 },
            ['doorspeakers'] = { label = 'Door speakers',     modType = 31, variants = 'mod', price = 500, duration = 5000 },
            ['seats']        = { label = 'Seats',             modType = 32, variants = 'mod', price = 600, duration = 6000 },
            ['steeringwheel']= { label = 'Steering wheel',    modType = 33, variants = 'mod', price = 450, duration = 5000 },
            ['shifter']      = { label = 'Shifter',           modType = 34, variants = 'mod', price = 500, duration = 4000 },
            ['plaques']      = { label = 'Plaques',           modType = 35, variants = 'mod', price = 350, duration = 3000 },
            ['speakers']     = { label = 'Speakers',          modType = 36, variants = 'mod', price = 500, duration = 6000 },
            ['trunk']        = { label = 'Trunk',             modType = 37, variants = 'mod', price = 750, duration = 5000 },
            ['hydraulics']   = { label = 'Hydraulics',        modType = 38, variants = 'mod', price = 3000, parts = { mech_suspension = 2 }, duration = 15000, station = 'lift' },
            ['engineblock']  = { label = 'Engine block',      modType = 39, variants = 'mod', price = 1750, duration = 7000 },
            ['airfilter']    = { label = 'Air filter',        modType = 40, variants = 'mod', price = 1100, duration = 5000 },
            ['struts']       = { label = 'Strut brace',       modType = 41, variants = 'mod', price = 1400, parts = { mech_suspension = 1 }, duration = 7500 },
            ['archcover']    = { label = 'Arch covers',       modType = 42, variants = 'mod', price = 400, parts = { mech_tire = 1 }, duration = 6000 },
            ['aerials']      = { label = 'Aerials',           modType = 43, variants = 'mod', price = 250, duration = 3000 },
            ['trim']         = { label = 'Interior trim',     modType = 44, variants = 'mod', price = 600, duration = 5500 },
            ['tank']         = { label = 'Tank',              modType = 45, variants = 'mod', price = 500, duration = 7000 },

            ['windows']      = { label = 'Window tint', modType = 46, variants = 'tint',   price = 750, parts = { mech_window = 1 }, duration = 5000 },
            ['livery']       = { label = 'Livery',             modType = 48, variants = 'livery', price = 2500, duration = 9000, station = 'paintbooth' },
            ['lightbar']     = { label = 'Light bar',          modType = 49, variants = 'mod',    price = 750,  duration = 5000 },
            -- Vehicle extras: roof rack, bull bar, antenna, roof sign.
            --
            -- NO 'modType'. Extras are not a mod slot but separate model parts
            -- ('SetVehicleExtra'). Only the vehicle knows which it has; if it has none,
            -- the catalog hides the tile.
            ['extras']       = { label = 'Extras',             variants = 'extra',  price = 1250, duration = 7500, station = 'lift' },

            ['wheels']       = { label = 'Rims',        modType = 23, variants = 'wheels', price = 2500, parts = { mech_rim = 4 }, duration = 7500, station = 'lift' },
            ['rearwheels']   = { label = 'Rear wheels', modType = 24, variants = 'mod',    price = 1250,  parts = { mech_rim = 2 }, duration = 6000, station = 'lift' },

            -- The lettering on the tyre sidewall. Two services instead of a choice: the
            -- game only knows on or off, and applying is work just like removing - both
            -- cost, both take time.
            ['tireletters']  = { label = 'Tyre lettering', tyreLetters = true,
                                 price = 1250, duration = 750, station = 'lift' },
            ['remove_tireletters'] = { label = 'Remove tyre lettering', order = 90,
                                 tyreLetters = false, price = 250, duration = 4000, station = 'lift',
                                 kind = 'all', catalogCategory = 'removal' },

            ['horn']         = { label = 'Horn',              modType = 14, variants = 'mod', price = 375, duration = 3500 },

            -- Which neon tubes are installed and lit. Not a mod slot but four switches -
            -- the choices are in Config.NeonLayouts. The colour is a separate service in
            -- services/paint.lua.
            --
            -- The install IS the neon system ('tuning.feature = rgb'). If it only set the
            -- four switches in the vehicle properties, the neon in the tuning state would
            -- know nothing about it: no switch in the vehicle menu, and as soon as the car
            -- got any other tuning (ESP was enough) the tuning state would switch the
            -- purchased lights off. The choice now becomes the tubes in the tuning state,
            -- see TuningStore.applyService.
            --
            -- Illegal work: only in workshops allowed to work illegally, and there on the
            -- 'illegal' page - together with the neon colour.
            ['underglow']    = { label = 'Neon tubes', variants = 'layout', layout = 'neon',
                                 price = 4000, parts = { mech_bodykit = 1 }, station = 'lift', duration = 10000,
                                 tuning = { feature = 'rgb' },
                                 kind = 'illegal', catalogCategory = 'illegal' },

            -- A switch, not a slot: the game only knows xenon on or off. The colour is
            -- a separate service in services/paint.lua.
            --
            -- The install also unlocks the xenon state in tuning ('installed'). If only
            -- the colour service did that, buying just the headlights would give xenon
            -- without a switch or colour choice in the vehicle menu.
            ['xenon']        = { label = 'Xenon headlights', modType = 22, toggle = true, price = 600, parts = { mech_headlight = 2 }, duration = 6000,
                                 tuning = { feature = 'xenon' } },
        },

        -- Paintwork. Everything here happens in the paint booth.
        --
        -- RGB and xenon colours are handled by te_tuner, which already has them.
        -- We sell the job through the catalog and let te_tuner do the work. Nothing
        -- gets rebuilt here.
        --
        -- Colour services carry 'variants = color' and a 'target' saying WHICH colour
        -- of the vehicle they change. The customer picks either one of the game's paint
        -- indices or a free colour by hex code; 'rgbOnly' drops the index list for
        -- services where a preset makes no sense.
        --
        -- The three bridged entries ('bridge = tuner') hand the picked colour to
        -- te_tuner as-is. It decides what to do with it - we only sell the job.

        -- 'group' combines several services into ONE tile. Factory paint, chameleon
        -- and custom colour are three orders but one decision: the paint type of the
        -- main paint. They are therefore at the very top of the panel, above the
        -- colour picker - the paint type decides how an RGB colour looks in the end.
        --
        -- 'order' sets the order of the tiles. Without it the catalog sorts
        -- alphabetically, and then the dashboard colour comes before the main paint.


        paint = {

            -- Factory colours only. Free mixing is under 'custom_rgb', which is worth
            -- the surcharge - both on one service would mean the same result at two
            -- prices.
            ['primary'] = {
                label = 'Factory paint',
                group = 'mainpaint',
                order = 1,
                paletteOnly = true,
                price = 4000,
                parts = { mech_paint = 2, mech_primer = 1, mech_clearcoat = 1 },
                station = 'paintbooth',
                duration = 22500,
                variants = 'color',
                target = 'primary',
                -- Areas the mechanic walks around and sprays, one after another.
                -- Same principle te_carwax already uses.
                spraySections = { 'front', 'left', 'right', 'rear' },
            },

            -- Secondary paint, built like the main paint: factory colour and custom
            -- colour as two orders under one tile.
            --
            -- Chameleon is deliberately missing here: the shifting paints sit in the
            -- FIRST colour slot, the second only gives the base colour. Selling it
            -- there would sell the customer nothing.
            ['secondary'] = {
                label = 'Factory paint',
                group = 'secondpaint',
                order = 2,
                paletteOnly = true,
                price = 3500,
                parts = { mech_paint = 1, mech_clearcoat = 1 },
                station = 'paintbooth',
                duration = 15000,
                variants = 'color',
                target = 'secondary',
                spraySections = { 'front', 'left', 'right', 'rear' },
            },

            ['secondary_rgb'] = {
                label = 'Custom colour',
                group = 'secondpaint',
                order = 2.1,
                price = 3500,
                parts = { mech_paint = 1, mech_clearcoat = 1 },
                station = 'paintbooth',
                duration = 17500,
                variants = 'color',
                target = 'secondary',
                rgbOnly = true,
                spraySections = { 'front', 'left', 'right', 'rear' },
            },

            ['pearlescent'] = {
                label = 'Pearlescent',
                order = 3,
                price = 2500,
                parts = { mech_paint = 1, mech_clearcoat = 2 },
                station = 'paintbooth',
                spraySections = { 'front', 'left', 'right', 'rear' },   -- pearlescent covers the whole paint
                duration = 17500,
                variants = 'color',
                target = 'pearlescent',
            },

            ['interior'] = {
                label = 'Interior colour',
                order = 4,
                price = 1000,
                parts = { mech_paint = 1 },
                station = 'paintbooth',
                spraySections = { 'left' },   -- from the driver door, not all around
                duration = 10000,
                variants = 'color',
                target = 'interior',
            },

            ['dashboard'] = {
                label = 'Dashboard colour',
                order = 6,
                price = 1250,
                parts = { mech_paint = 1 },
                station = 'paintbooth',
                spraySections = { 'left' },   -- from the driver door, not all around
                duration = 9000,
                variants = 'color',
                target = 'dashboard',
            },

            ['wheelcolor'] = {
                label = 'Wheel colour',
                order = 5,
                price = 1000,
                parts = { mech_paint = 1 },
                station = 'paintbooth',
                spraySections = { 'front', 'left', 'right', 'rear' },   -- one wheel per corner
                duration = 11000,
                variants = 'color',
                target = 'wheel',
            },

            -- Freely mixed colour. The colour itself costs nothing, the surcharge is
            -- the mixing work.
            --
            -- Deliberately NOT through te_tuner: paint type and colour must come from
            -- the same hand, otherwise the customer picks matte and gets gloss.
            ['custom_rgb'] = {
                label = 'Custom colour',
                group = 'mainpaint',
                order = 1.2,
                price = 2500,
                parts = { mech_paint = 2, mech_clearcoat = 1 },
                station = 'paintbooth',
                spraySections = { 'front', 'left', 'right', 'rear' },   -- the custom colour is the main paint
                duration = 25000,
                variants = 'color',
                target = 'primary',
                rgbOnly = true,
            },

            -- Colour-shifting paint from the newer DLC palettes. Built into the game,
            -- no extra assets needed.
            --
            -- 'chameleon' is its own kind, not a colour: these paints sit at their own
            -- indices outside the normal 0-159 palette. Sold as an ordinary colour they
            -- come out as plain paint.
            ['chameleon'] = {
                label = 'Chameleon',
                group = 'mainpaint',
                order = 1.1,
                price = 6000,
                parts = { mech_paint = 3, mech_clearcoat = 2 },
                station = 'paintbooth',
                spraySections = { 'front', 'left', 'right', 'rear' },   -- chameleon paint is the main paint
                duration = 30000,
                variants = 'chameleon',
                target = 'primary',
            },

            -- Tyre smoke only takes RGB (SetVehicleTyreSmokeColor), there is no palette
            -- index for it. The usual standard colours are presets in
            -- Config.ColorPresets.tiresmoke, free mixing still works alongside.
            ['tiresmoke'] = {
                label = 'Tyre smoke',
                order = 7,
                price = 1250,
                station = 'lift',
                duration = 6000,
                variants = 'color',
                target = 'tiresmoke',
            },

            -- Tyre smoke GONE AGAIN.
            --
            -- Without this entry there is no way back: the smoke is a colour without a
            -- palette, so also without "no colour", and mod slot 20 could only be
            -- switched off by rolling back an order.
            --
            -- Without 'variants', because there is nothing to pick - the same shape as
            -- a repair. 'removes' switches the slot off in client/vehicle/install.lua
            -- instead of setting a colour.
            ['tiresmoke_remove'] = {
                label = 'Remove tyre smoke',
                order = 7.1,
                price = 250,
                station = 'lift',
                duration = 4000,
                target = 'tiresmoke',
                removes = true,
            },

            ['neon'] = {
                label = 'Neon colour',
                order = 8,
                price = 6000,
                parts = { mech_bodykit = 1 },
                station = 'lift',
                duration = 15000,
                variants = 'color',
                target = 'neon',
                rgbOnly = true,
                bridge = 'tuner',
                -- Only the colour. The lights themselves are installed by 'underglow' -
                -- they must be installed or in the same order (Availability). If the
                -- colour installed the whole neon too, two services would fight over the
                -- same tubes.
                tuning = { feature = 'rgb', colorOnly = true },
                -- Belongs to the underglow and like it is illegal work.
                kind = 'illegal',
                catalogCategory = 'illegal',
            },

            -- Xenon has its own colour list (index 0-12), NOT the 160 factory colours.
            -- Sending a palette index to te_tuner would give a random result.
            -- Removes the whole underglow - tubes and colour. Since install and colour
            -- are one system, nothing could be left on its own. The id stays
            -- 'remove_neon': it is stored in old orders and drafts.
            ['rgb_control'] = {
                label = 'RGB control',
                order = 8,
                price = 5000,
                station = 'lift',
                duration = 10000,
                tuning = { feature = 'rgb_control', requires = { 'controlunit', 'rgb' } },
                kind = 'illegal',
                catalogCategory = 'illegal',
            },

            ['remove_rgb_control'] = {
                label = 'Remove RGB control',
                order = 90,
                price = 1000,
                station = 'lift',
                duration = 7500,
                tuning = { feature = 'rgb_control', remove = true },
                kind = 'all',
                catalogCategory = 'removal',
            },

            ['remove_neon'] = {
                label = 'Remove neon tubes',
                order = 90,
                price = 1500,
                station = 'lift',
                duration = 10000,
                tuning = { feature = 'rgb', remove = true },
                kind = 'all',
                catalogCategory = 'removal',
            },

            -- The headlights themselves come out too (mod 22), not just the colour:
            -- since the install unlocks the xenon state, a "reset" that leaves the lamps
            -- in would be half a removal.
            ['remove_xenon'] = {
                label = 'Remove xenon headlights',
                order = 90,
                price = 500,
                station = 'lift',
                duration = 5000,
                tuning = { feature = 'xenon', remove = true },
                kind = 'all',
                catalogCategory = 'removal',
            },

            ['xenoncolor'] = {
                label = 'Xenon',
                order = 9,
                price = 750,
                station = 'lift',
                duration = 5000,
                variants = 'color',
                target = 'xenon',
                bridge = 'tuner',
                -- Only the colour, as with neon. The headlights are installed by
                -- 'xenon'. The service stays although the driver now picks the colour
                -- himself: it is stored in old orders and drafts, and some prefer to have
                -- it done.
                tuning = { feature = 'xenon', colorOnly = true },
            },
        },

        -- Performance parts.
        --
        -- Fixed stages only, never free sliders. A slider lets somebody build a car that
        -- cannot be beaten in its class, and after that every race is decided before it
        -- starts. Stages keep the spread predictable.
        --
        -- 'group' combines the stages of an assembly into ONE tile. Four engine
        -- stages as four equal tiles next to brakes and transmission would be a wall
        -- of text in which the assemblies get lost.
        --
        -- The suspension lives here too: it is performance, not a section of its
        -- own.


        performance = {

            ['engine1'] = { label = 'Engine tier 1', group = 'powertrain_engine', order = 1, modType = 11, modIndex = 0, price = 4000, parts = { mech_enginepart = 1 }, station = 'lift', duration = 10000 },
            ['engine2'] = { label = 'Engine tier 2', group = 'powertrain_engine', order = 1, modType = 11, modIndex = 1, price = 7500, parts = { mech_enginepart = 2 }, station = 'lift', duration = 15000 },
            ['engine3'] = { label = 'Engine tier 3', group = 'powertrain_engine', order = 1, modType = 11, modIndex = 2, price = 15000, parts = { mech_enginepart = 3 }, station = 'lift', duration = 20000 },
            ['engine4'] = { label = 'Engine tier 4', group = 'powertrain_engine', order = 1, modType = 11, modIndex = 3, price = 22500, parts = { mech_enginepart = 4 }, station = 'lift', duration = 25000 },

            -- All three stages 35 s, split across the four wheels (about 9 s per
            -- wheel). The walk around the car is the same for every stage, so the
            -- duration does not grow with the price.
            ['brakes1'] = { label = 'Brakes tier 1', group = 'powertrain_brakes', order = 3, modType = 12, modIndex = 0, price = 2500,  parts = { mech_brakepad = 2 }, station = 'lift', duration = 12500, carry = 'brake' },
            ['brakes2'] = { label = 'Brakes tier 2', group = 'powertrain_brakes', order = 3, modType = 12, modIndex = 1, price = 5000, parts = { mech_brakepad = 3 }, station = 'lift', duration = 12500, carry = 'brake' },
            ['brakes3'] = { label = 'Brakes tier 3', group = 'powertrain_brakes', order = 3, modType = 12, modIndex = 2, price = 7500, parts = { mech_brakepad = 4 }, station = 'lift', duration = 12500, carry = 'brake' },

            ['transmission1'] = { label = 'Transmission tier 1', group = 'powertrain_gearbox', order = 2, modType = 13, modIndex = 0, price = 4000, parts = { mech_gearbox = 1 }, station = 'lift', duration = 10000 },
            ['transmission2'] = { label = 'Transmission tier 2', group = 'powertrain_gearbox', order = 2, modType = 13, modIndex = 1, price = 7500, parts = { mech_gearbox = 1 }, station = 'lift', duration = 10000 },
            ['transmission3'] = { label = 'Transmission tier 3', group = 'powertrain_gearbox', order = 2, modType = 13, modIndex = 2, price = 12500, parts = { mech_gearbox = 2 }, station = 'lift', duration = 10000 },

            ['turbo'] = { order = 4, label = 'Turbo', modType = 18, toggle = true, price = 22500, parts = { mech_enginepart = 4 }, station = 'lift', duration = 17500, carry = 'turbo' },

            -- The dyno.
            --
            -- It installs nothing: it measures what IS installed and gives the tuning a
            -- verifiable number to argue about. Hence no 'modType', no parts - only a
            -- station and a duration.
            --
            -- The duration comes from Config.Dyno.runTime, not from here: the progress
            -- bar and the measurement must have the same length.
            ['dyno'] = {
                label = 'Dyno run',
                order = 9,
                price = 5000,
                station = 'dyno',
                duration = 20000,
            },

            -- Armour, nitrous, antilag, ESP and control unit are illegal work: with
            -- kind = 'illegal' they only appear in workshops allowed to work illegally,
            -- and 'catalogCategory' moves them to the 'illegal' page there. The file
            -- stays the same - technically they are still performance parts.
            --
            -- 80 % and 100 % do not exist on every model: how many stages slot 16 has
            -- only the vehicle knows. The catalog hides the tiles where the index is
            -- missing (client/ui/catalog.lua, 'fixedMods').
            ['armour1'] = { label = 'Armour 20%',     group = 'powertrain_armour', order = 6, modType = 16, modIndex = 0, price = 6500,  parts = { mech_bodykit = 2 }, station = 'lift', duration = 7500, kind = 'illegal', catalogCategory = 'illegal' },
            ['armour2'] = { label = 'Armour 40%',     group = 'powertrain_armour', order = 6, modType = 16, modIndex = 1, price = 10000,  parts = { mech_bodykit = 3 }, station = 'lift', duration = 12500, kind = 'illegal', catalogCategory = 'illegal' },
            ['armour3'] = { label = 'Armour 60%',     group = 'powertrain_armour', order = 6, modType = 16, modIndex = 2, price = 12500,  parts = { mech_bodykit = 4 }, station = 'lift', duration = 12500, kind = 'illegal', catalogCategory = 'illegal' },
            ['armour4'] = { label = 'Armour 80%',     group = 'powertrain_armour', order = 6, modType = 16, modIndex = 3, price = 17500,  parts = { mech_bodykit = 5 }, station = 'lift', duration = 15000, kind = 'illegal', catalogCategory = 'illegal' },
            ['armour5'] = { label = 'Armour 100%', group = 'powertrain_armour', order = 6, modType = 16, modIndex = 4, price = 25000, parts = { mech_bodykit = 6 }, station = 'lift', duration = 20000, kind = 'illegal', catalogCategory = 'illegal' },

            -- Sold through the catalog, installed by te_tuner.
            ['nitro'] = {
                order = 5,
                label = 'NOS',
                price = 45000,
                parts = { mech_enginepart = 1 },
                station = 'lift',
                duration = 20000,
                bridge = 'tuner',
                tuning = { feature = 'nos', requires = { 'controlunit' } },
                kind = 'illegal',
                catalogCategory = 'illegal',
            },

            ['antilag'] = {
                order = 5,
                label = 'Pops & Bangs (backfires)',
                price = 30000,
                parts = { mech_enginepart = 1 },
                station = 'lift',
                duration = 20000,
                bridge = 'tuner',
                tuning = { feature = 'antilag', requires = { 'controlunit' } },
                mobile = { item = 'tuning_module', kind = 'antilag' },
                kind = 'illegal',
                catalogCategory = 'illegal',
            },

            ['esp'] = {
                order = 7,
                label = 'ESP module',
                price = 20000,
                station = 'lift',
                duration = 10000,
                bridge = 'tuner',
                tuning = { feature = 'esp', requires = { 'controlunit' } },
                mobile = { item = 'tuning_module', kind = 'esp' },
                kind = 'illegal',
                catalogCategory = 'illegal',
            },

            ['controlunit'] = {
                order = 7,
                label = 'Control unit',
                price = 20000,
                station = 'lift',
                duration = 10000,
                bridge = 'tuner',
                tuning = { feature = 'controlunit' },
                kind = 'illegal',
                catalogCategory = 'illegal',
            },

            -- Removal.
            --
            -- A removal is work, not a buy-back: the customer pays for it, and the part
            -- is gone afterwards. Whoever has to get a vehicle de-tuned - the police for
            -- example - brings it to a workshop and has it done there, like anyone else.
            -- There is no way around it.
            --
            -- These tiles only appear when the part is actually installed.
            --
            -- kind = 'all': only the illegal workshop may install, but EVERY workshop
            -- may REMOVE - otherwise the police would have to go to the illegal shop for
            -- de-tuning. All removals are on their own page 'removal', whatever file
            -- they come from.
            ['remove_nitro'] = {
                label = 'Remove NOS',
                order = 90,
                price = 5000,
                station = 'lift',
                duration = 10000,
                tuning = { feature = 'nos', remove = true },
                kind = 'all',
                catalogCategory = 'removal',
            },

            ['remove_antilag'] = {
                label = 'Remove Pops & Bangs',
                order = 90,
                price = 3000,
                station = 'lift',
                duration = 10000,
                tuning = { feature = 'antilag', remove = true },
                kind = 'all',
                catalogCategory = 'removal',
            },

            ['remove_esp'] = {
                label = 'Remove ESP module',
                order = 90,
                price = 2000,
                station = 'lift',
                duration = 7500,
                tuning = { feature = 'esp', remove = true },
                kind = 'all',
                catalogCategory = 'removal',
            },

            ['remove_controlunit'] = {
                label = 'Remove control unit',
                order = 90,
                price = 1500,
                station = 'lift',
                duration = 7500,
                tuning = { feature = 'controlunit', remove = true },
                kind = 'all',
                catalogCategory = 'removal',
            },

            -- Armour is not a tuning module but mod slot 16. Removing means index -1
            -- there, i.e. stock. Whether anything is installed at all is told by the
            -- slot on the vehicle (client/ui/catalog.lua, 'fixedMods').
            ['remove_armour'] = {
                label = 'Remove armour',
                order = 90,
                modType = 16,
                modIndex = -1,
                price = 3000,
                station = 'lift',
                duration = 15000,
                kind = 'all',
                catalogCategory = 'removal',
            },

            -- Three removals instead of one. A single "remove suspension" would take
            -- all three services away at once - including those the customer paid extra
            -- for and wanted to keep.
            ['remove_stancer'] = {
                label = 'Remove stance kit',
                order = 90,
                price = 2000,
                station = 'lift',
                duration = 15000,
                tuning = { feature = 'stancer', remove = true, unlocks = { 'offsets', 'camber' } },
                kind = 'all',
                catalogCategory = 'removal',
            },

            ['remove_lift_kit'] = {
                label = 'Remove lift kit',
                order = 90,
                price = 2500,
                station = 'lift',
                duration = 12500,
                tuning = { feature = 'stancer', remove = true, unlocks = { 'height' } },
                kind = 'all',
                catalogCategory = 'removal',
            },

            ['remove_tire_profile'] = {
                label = 'Remove tyre profile',
                order = 90,
                price = 3000,
                station = 'lift',
                duration = 10000,
                tuning = { feature = 'stancer', remove = true, unlocks = { 'wheels' } },
                kind = 'all',
                catalogCategory = 'removal',
            },

            -- Suspension.
            --
            -- WITHOUT 'group', for two reasons:
            --
            --   1. A group 'chassis' would hold four services that do NOT exclude each
            --      other - a car can have suspension, stance kit, lift kit and tyre
            --      profile at the same time. But in a group only ONE member is orderable
            --      (CatalogPanel, 'pickMember'): clicking the stance kit would drop the
            --      tyre profile from the order.
            --   2. The three stancer services are illegal work (see below), so they are
            --      on a different catalog page than the suspension. A group is formed per
            --      tab - it would be torn apart.
            --
            -- 'order = 8' stays the same everywhere, so they still stand together in
            -- their respective tab.
            --
            -- NOTE: Config.ServiceGroups.chassis is therefore not
            -- read by anything.
            ['suspension'] = {
                label = 'Suspension',
                order = 8,
                modType = 15,
                variants = 'mod',
                price = 3000,
                parts = { mech_suspension = 2 },
                station = 'lift',
                duration = 15000,
            },

            -- Stance kit, lift kit and tyre profile are illegal work.
            --
            -- They belong together technically: the same column 'stancer', the same
            -- bridge 'tuner', the same profile. And the sliders they unlock may only be
            -- used by an illegal tuner on duty anyway (Permissions.canTune). A legal
            -- workshop would sell a suspension nobody there can adjust.
            --
            -- The suspension (mod slot 15) above stays legal work - it is an ordinary
            -- add-on part and has nothing to do with the stancer.
            --
            -- The three removals further up stay 'kind = all' on the 'removal' page:
            -- every workshop may remove, otherwise the police would have to go to the
            -- illegal shop to undo it.
            ['stancer'] = {
                label = 'Stance kit',
                order = 8,
                kind = 'illegal',
                catalogCategory = 'illegal',
                price = 15000,
                parts = { mech_suspension = 4 },
                station = 'lift',
                duration = 30000,
                bridge = 'tuner',
                -- 'unlocks' says WHICH sliders this service unlocks.
                --
                -- All three suspension services set the same column 'stancer' - that
                -- could not change without rebuilding the table from te_tuner. What
                -- tells them apart therefore lives in the profile: whoever only buys the
                -- tyre profile only gets its two sliders, and "remove suspension" no
                -- longer takes all three services at once.
                --
                -- The values are in shared/tuning.lua under Tuning.StancerPart.
                tuning = { feature = 'stancer', unlocks = { 'offsets', 'camber' } },

                -- The limits for all sliders live centrally in Tuning under
                -- 'limits'. Two places with the same numbers drift apart.
            },

            ['lift_kit'] = {
                label = 'Lift kit',
                order = 8,
                kind = 'illegal',
                catalogCategory = 'illegal',
                price = 20000,
                parts = { mech_suspension = 4 },
                station = 'lift',
                duration = 22500,
                bridge = 'tuner',
                tuning = { feature = 'stancer', unlocks = { 'height' } },
                -- Only makes sense on vehicles that can carry it.
                classes = { 2, 9, 10, 11, 12, 20 },
            },

            ['tire_profile'] = {
                label = 'Tyre profile',
                order = 8,
                kind = 'illegal',
                catalogCategory = 'illegal',
                price = 9000,
                parts = { mech_tire = 4 },
                station = 'lift',
                duration = 12500,
                bridge = 'tuner',
                tuning = { feature = 'stancer', unlocks = { 'wheels' } },
            },

        },

        -- Repair work. These services are not ordered from the catalog by the customer;
        -- the mechanic creates them from a diagnosis.


        repair = {

            -- Actually restores the vehicle when the step is worked through.
            --
            -- 'repairs' really restores the vehicle during the step. That defines the
            -- state before the first touch: nobody works on a wreck, and a wheel taken
            -- off during a change is guaranteed to come back.
            ['prep'] = {
                label = 'Repair before modification',
                price = 2500,
                station = 'lift',
                duration = 15000,
                repairs = true,
            },

            -- 'restores' says WHAT a repair really touches on the vehicle.
            --
            -- Without this field a repair runs through completely - parts booked,
            -- invoice issued - and the car leaves the workshop unchanged.
            --
            -- The values are in client/vehicle/repairs.lua. Without the field the
            -- service does nothing on the vehicle; for radiator, alternator, battery,
            -- transmission and brake system that is right - they are pure wear numbers
            -- and are reset server-side through Wear.repairCore.

            -- TWO services for the engine, because there are two states.
            --
            -- 'engine' fixes the acute damage: the seized piston after a crash, read
            -- from the engine health. The wear stays - a patched-up engine with
            -- 180,000 km is whole afterwards, but not new. That is what 'keepsWear' is
            -- for.
            --
            -- 'engine_overhaul' does the opposite: the engine is overhauled after many
            -- kilometres. That resets the wear ('repairsCore') and takes the acute
            -- damage along - an overhauled engine is new. That is why it costs more
            -- than patching.
            ['engine'] = {
                restores = 'engine',
                keepsWear = true,
                label = 'Fix engine damage',
                price = 3500,
                parts = { mech_enginepart = 1 },
                station = 'lift',
                duration = 20000,
            },

            ['engine_overhaul'] = {
                restores = 'engine',
                catalogCategory = 'maintenance',
                order = 209,
                repairsCore = 'engine',
                label = 'Overhaul engine',
                price = 7500,
                parts = { mech_enginepart = 2 },
                station = 'lift',
                duration = 22500,
            },

            -- 'posture' is the body posture while working. Without it, it follows from
            -- the place on the vehicle (Config.Carry.byZone); here it is explicit,
            -- because straightening sheet metal is the ONLY work where someone swings a
            -- hammer.
            --
            -- Tying the hammer to the body shelf would give it to every service from
            -- that shelf - down to headlights and side windows.
            ['body'] = {
                restores = 'body',
                label = 'Straighten body',
                price = 3000,
                parts = { mech_bodykit = 1 },
                station = 'lift',
                duration = 15000,
                posture = 'panel',
            },

            ['dents'] = {
                restores = 'dents',
                label = 'Remove dents',
                price = 1500,
                station = 'lift',
                duration = 15000,
                posture = 'panel',
            },

            ['paintdamage'] = {
                -- Paint is a number, not a visible scratch. 'resets' does not fit: it
                -- checks against Config.Wear.serviceParts, and paint is not a part that
                -- wears by kilometres. A flag of its own, evaluated in
                -- server/order/steps.lua.
                resetsPaint = true,
                label = 'Touch up paint damage',
                price = 1000,
                parts = { mech_paint = 1, mech_clearcoat = 1 },
                station = 'paintbooth',
                duration = 15000,
            },

            ['window'] = {
                restores = 'window',
                label = 'Replace window',
                price = 600,
                parts = { mech_window = 1 },
                station = 'lift',
                duration = 9000,
                -- One window from storage and its price per broken window, but ONE
                -- step for all. 'mergeUnits' combines them, see Order.buildSteps.
                perUnit = true,
                mergeUnits = true,
            },

            ['door'] = {
                restores = 'door',
                label = 'Replace door',
                price = 1000,
                parts = { mech_door = 1 },
                station = 'lift',
                duration = 11000,
                perUnit = true,
                carry = 'door',
            },

            ['tire'] = {
                -- A new tyre is new, including its wear.
                --
                -- Without 'resets', 'wear.tires' would keep its old value after the
                -- change. From 85 % 'rollBurst' (client/vehicle/handling.lua) regularly
                -- bursts a tyre above 50 km/h - the freshly paid set would be due again
                -- immediately.
                --
                -- This is covered because the step goes around ALL four wheels anyway
                -- (client/work/steps.lua, 'runWheels') - no wear is reset that was not
                -- actually replaced.
                resets = 'tires',
                label = 'Change tyres',
                price = 500,
                parts = { mech_tire = 1 },
                station = 'lift',
                duration = 10000,
                perUnit = true,
            },

            ['headlight'] = {
                restores = 'headlight',
                label = 'Replace headlight',
                price = 400,
                parts = { mech_headlight = 1 },
                station = 'lift',
                duration = 6000,
                perUnit = true,
            },

            ['radiator'] = {
                label = 'Replace radiator',
                catalogCategory = 'maintenance',
                order = 210,
                price = 1250,
                parts = { mech_radiator = 1 },
                station = 'lift',
                duration = 15000,
            },

            ['alternator'] = {
                label = 'Replace alternator',
                catalogCategory = 'maintenance',
                order = 211,
                price = 900,
                parts = { mech_alternator = 1 },
                station = 'lift',
                duration = 15000,
            },

            ['battery'] = {
                label = 'Replace battery',
                catalogCategory = 'maintenance',
                order = 212,
                price = 750,
                parts = { mech_battery = 1 },
                station = 'lift',
                duration = 7500,
            },

            ['gearbox'] = {
                label = 'Repair transmission',
                catalogCategory = 'maintenance',
                order = 213,
                price = 3000,
                parts = { mech_gearbox = 1 },
                station = 'lift',
                duration = 25000,
            },

            ['brakesystem'] = {
                label = 'Repair brake system',
                catalogCategory = 'maintenance',
                order = 214,
                price = 1500,
                parts = { mech_brakepad = 2 },
                station = 'lift',
                duration = 15000,
            },

            ['axle'] = {
                restores = 'axle',
                label = 'Align axle',
                price = 3000,
                parts = { mech_suspension = 2 },
                station = 'lift',
                duration = 22500,
            },
        },

        -- Scheduled maintenance. These are the small, frequent jobs that keep a
        -- workshop busy between the big rebuilds.


        maintenance = {

            ['oil'] = {
                label = 'Oil change',
                carry = 'oil',
                price = 350,
                parts = { mech_oil = 1 },
                station = 'lift',
                duration = 12500,
                resets = 'oil',
            },

            ['filter'] = {
                label = 'Filter change',
                carry = 'oil',
                price = 500,
                parts = { mech_filter = 1 },
                station = 'lift',
                duration = 9000,
                resets = 'filter',
            },

            ['sparkplug'] = {
                label = 'Replace spark plugs',
                carry = 'wrench',
                price = 500,
                parts = { mech_sparkplug = 1 },
                station = 'lift',
                duration = 11000,
                resets = 'sparkplug',
            },

            ['brakes'] = {
                label = 'Replace brake pads',
                carry = 'brake',
                price = 4500,
                parts = { mech_brakepad = 4 },
                station = 'lift',
                duration = 17500,
                resets = 'brakes',
            },

            -- No 'carry' here: tyre work has its own choreography in
            -- client/work/wheels.lua and takes its props from Config.Wheels.props.
            ['tires'] = {
                label = 'Replace tyres',
                price = 1000,
                parts = { mech_tire = 4 },
                station = 'lift',
                duration = 20000,
                resets = 'tires',
            },

            ['clutch'] = {
                label = 'Replace clutch',
                price = 2500,
                parts = { mech_clutch = 1 },
                station = 'lift',
                duration = 25000,
                resets = 'clutch',
            },

            -- Not orderable anywhere: the "maintenance" page is hidden in the catalog
            -- (Config.Catalog.hiddenCategories), and "read out vehicle" offers the four
            -- items one by one. Kept on purpose - the package is not needed.
            ['fullservice'] = {
                label = 'Major service',
                carry = 'oil',
                price = 5000,
                parts = { mech_oil = 1, mech_filter = 1, mech_sparkplug = 1, mech_brakepad = 4 },
                station = 'lift',
                duration = 35000,
                -- Resets several service parts at once, cheaper than booking each.
                resets = { 'oil', 'filter', 'sparkplug', 'brakes' },
            },

            -- The inspection deliberately has NO station: it happens at the vehicle,
            -- wherever it stands - a walk around it.
            --
            -- A fault diagnosis is no orderable service: reading out faults hangs off the
            -- target eye on the vehicle (client/work/diagnosis.lua), so an order step
            -- would be pure animation.
            --
            -- Whoever adds it as a service must give it an effect first - otherwise
            -- 'checkHasEffect' in server/core/bootstrap.lua rejects it at start.
            -- Like the full service it is not in the catalog (maintenance hidden). The
            -- inspection is off anyway (Config.Inspection.enabled); once switched on it
            -- needs a visible page again.
            ['inspection'] = {
                label = 'Vehicle inspection',
                price = 2000,
                duration = 15000,
                legalOnly = true,
                inspects = true,
            },
        },

        -- Special work: paint protection.
        --
        -- Wax and sealant do not belong under "maintenance": maintenance is what a
        -- vehicle NEEDS - oil, filter, brakes - recognisable by a wear value behind
        -- it. Paint protection is not needed, it is an ordered extra and lasts a
        -- fixed time.
        --
        -- A section of its own instead of one more line in maintenance, because the
        -- two sell differently: the customer asks for the oil change, the workshop
        -- offers the wax.


        special = {

            -- Car wash.
            --
            -- Cheap, quick and without a part: water and soap are overhead, not stock.
            -- It lives here and not under maintenance because it is the same as wax and
            -- sealant - care the customer orders, not something the vehicle needs.
            --
            -- In the paint booth, like wax and sealant: the water connection is there,
            -- and the tool cart is not needed (Config.Decor.toolCart.skipStations).
            ['wash'] = {
                label = 'Car wash',
                order = 18,
                price = 500,
                station = 'paintbooth',
                duration = 12500,
                restores = 'dirt',

                -- NO painting, even though the same routine is behind it: different
                -- label, different movement, no paint mist, no drying time.
                -- Evaluated in client/stations/paintbooth.lua.
                wash = true,

                -- Sponge instead of spray gun. 'Carry.toolFor' takes this field before
                -- the station rule, which would otherwise return 'spray'.
                tool = 'sponge',

                -- Once all around, not just front and back: for washing that is the
                -- whole point.
                spraySections = { 'front', 'left', 'right', 'rear' },
            },

            -- Paint protection, taken over from te_carwax.
            --
            -- 'protection' turns it into a protection order: the mechanic walks around
            -- the vehicle once and applies at every point, then the time runs.
            --
            -- 'consumes' takes the product from the WORKSHOP STORAGE, like any other part
            -- - removed when the step starts, put back on reset or skip. Unlike 'parts'
            -- the item name is not enough: the three tiers are the same item and differ
            -- only in 'metadata.tier'. Storage, ordering and shortage list therefore
            -- count them separately, see 'tiers' in Parts.
            --
            -- (The workshop buys the product and earns the margin; the mechanic does not
            -- bring anything himself.)
            --
            --   duration       How long the protection lasts, in seconds.
            --   pointDuration  How long a single point takes, in milliseconds.
            --   dirtCap        Sealant only: how dirty the car can get at most.
            --   washStrength   Sealant only: how strongly decals are washed off.

            -- Wax and sealant belong in the paint booth. Without a station they would
            -- work anywhere - even out on the street. The walk around the vehicle
            -- stays, it just happens where painting happens; a tool cart is not needed
            -- there anyway (Config.Decor.toolCart.skipStations).
            ['wax_1d'] = {
                label = '1-day wax',
                group = 'protection_wax',
                order = 20,
                price = 1250,
                station = 'paintbooth',
                duration = 10000,
                consumes = { item = 'car_wax', tier = 'wax_1d' },
                protection = { type = 'wax', duration = 86400, pointDuration = 5000 },
            },

            ['wax_3d'] = {
                label = '3-day wax',
                group = 'protection_wax',
                order = 20,
                price = 2000,
                station = 'paintbooth',
                duration = 14000,
                consumes = { item = 'car_wax', tier = 'wax_3d' },
                protection = { type = 'wax', duration = 259200, pointDuration = 7000 },
            },

            ['wax_7d'] = {
                label = '7-day wax',
                group = 'protection_wax',
                order = 20,
                price = 3500,
                station = 'paintbooth',
                duration = 20000,
                consumes = { item = 'car_wax', tier = 'wax_7d' },
                protection = { type = 'wax', duration = 604800, pointDuration = 10000 },
            },

            ['seal_1'] = {
                label = 'Basic sealant',
                group = 'protection_seal',
                order = 21,
                price = 3500,
                station = 'paintbooth',
                duration = 10000,
                consumes = { item = 'paint_sealant', tier = 'seal_1' },
                protection = {
                    type = 'sealant', tier = 1, duration = 1209600,
                    pointDuration = 5000, dirtCap = 7.5, washStrength = 0.5,
                },
            },

            ['seal_2'] = {
                label = 'Premium sealant',
                group = 'protection_seal',
                order = 21,
                price = 6000,
                station = 'paintbooth',
                duration = 15000,
                consumes = { item = 'paint_sealant', tier = 'seal_2' },
                protection = {
                    type = 'sealant', tier = 2, duration = 1209600,
                    pointDuration = 7500, dirtCap = 3.0, washStrength = 0.8,
                },
            },

            ['seal_3'] = {
                label = 'Titanium sealant',
                group = 'protection_seal',
                order = 21,
                price = 12500,
                station = 'paintbooth',
                duration = 20000,
                consumes = { item = 'paint_sealant', tier = 'seal_3' },
                protection = {
                    type = 'sealant', tier = 3, duration = 1209600,
                    pointDuration = 10000, dirtCap = 1.0, washStrength = 0.93,
                },
            },

        },

        -- Services only an illegal workshop offers.
        --
        -- Nothing here is a new criminal mechanic. It puts what the server already has
        -- into a place where it can be sold, and adds the paperwork side of it.
        -- Do not invent new crimes in this file.
        --
        -- Availability is decided by the workshop's 'kind' in Workshops,
        -- never by a job name. A second illegal shop is one config entry, not code.


        -- Two switches that appear on several services here:
        --
        --   needsRegistration  The service writes to the vehicle table. On a vehicle
        --                      without a row there (world vehicle, admin spawn) it
        --                      would have nothing to act on - Lifecycle.create then
        --                      rejects the order when it is created.
        --   skipServiceBook    No entry in the service book (Steps.logToServiceBook).
        --                      A new VIN or a rolled-back odometer in the history
        --                      would be the opposite of what the customer pays for.

        illegal = {

            ['change_vin'] = {
                label = 'Change VIN',
                price = 30000,
                station = 'lift',
                duration = 30000,
                kind = 'illegal',
                changesVin = true,
                needsRegistration = true,
                skipServiceBook = true,
            },

            ['rollback_mileage'] = {
                label = 'Roll back mileage',
                price = 20000,
                station = 'lift',
                duration = 20000,
                kind = 'illegal',
                -- How far back the mileage can be turned in one go, in kilometres.
                -- 0 means all the way to zero.
                maxRollbackKm = 0,
                rollsBackMileage = true,
                needsRegistration = true,
                skipServiceBook = true,
            },

            ['forge_inspection'] = {
                label = 'Forge inspection sticker',
                price = 8500,
                station = 'lift',
                duration = 15000,
                kind = 'illegal',
                forges = true,
                needsRegistration = true,
                skipServiceBook = true,
            },

            ['repair_no_record'] = {
                label = 'Repair without record',
                price = 12000,
                station = 'lift',
                duration = 22500,
                kind = 'illegal',
                -- Without 'repairs' this would be a paid service that never touches the
                -- vehicle - the customer would pay and drive off with the same damage.
                repairs = true,
                -- No service book entry, no report. Evaluated in
                -- client/work/paperwork.lua.
                skipServiceBook = true,
            },

            -- What the legal workshop may not touch: side skirts, roll cages, spoilers
            -- without approval. Technically an add-on part like any other - what is
            -- illegal is the workshop, not the sheet metal.
            ['unpapered_mods'] = {
                label = 'Modification without papers',
                -- Without 'modType' the service would only book out 2x mech_bodykit and do
                -- nothing else.
                modType = 8,
                variants = 'mod',
                price = 20000,
                parts = { mech_bodykit = 2 },
                station = 'lift',
                duration = 22500,
                kind = 'illegal',
                skipServiceBook = true,
            },

            -- The only service that destroys a vehicle for good. Its row in the vehicle
            -- table is deleted, so it is gone from every garage of every character -
            -- there is no undo. The mechanic has to confirm it in the game.
            ['scrap'] = {
                label = 'Scrap vehicle',
                price = 0,
                station = 'lift',
                duration = 45000,
                kind = 'illegal',
                scraps = true,
                -- The row in the vehicle table is deleted. Without a row there is nothing
                -- to scrap (server/modules/scrap.lua then reports "vehicle not found" after
                -- the work is already done).
                needsRegistration = true,
                -- Parts recovered from a scrapped vehicle, as a share of its value.
                -- The vehicle is gone afterwards.
                salvagePercent = 25,
                -- Never more than this many parts, whatever the budget allows.
                salvageMaxParts = 24,
                -- What can come out of a car. Anything not listed here is not
                -- recoverable, however much budget is left.
                salvage = {
                    'mech_tire', 'mech_rim', 'mech_brakepad',
                    'mech_bumper', 'mech_door', 'mech_hood', 'mech_headlight',
                    'mech_battery', 'mech_alternator', 'mech_radiator',
                    'mech_enginepart', 'mech_gearbox', 'mech_suspension',
                },
            },
        },
    },

    -- Paint booth behaviour.
    PaintBooth = {
        -- How long the booth waits for a mechanic who should walk to a section
        -- (milliseconds). After that the step aborts instead of hanging in an
        -- endless loop.
        walkTimeout = 180000,

        -- Particle effect while spraying. Looks good, costs GPU time on weaker
        -- machines - keep the scale modest rather than filling the room with fog.
        --
        -- The effect is attached to the spray gun and re-fired in a rhythm.
        -- Reason: 'ent_sht_*' are single bursts with a fixed lifetime. Started as a
        -- looped effect they stop smoking halfway without any way to query it - the
        -- effect still counts as present.
        sprayEffect = {
            dict  = 'core',
            name  = 'ent_sht_steam',
            scale = 0.6,

            -- Where the mist comes out and where it points - both in the axes of the
            -- PROP, not the world and not the ped. The effect is attached to the model
            -- and turns with it, so the values apply regardless of how the gun sits
            -- in the hand.
            --
            -- If the jet comes out sideways instead of at the front, the axis is
            -- wrong: the model's origin need not be where you expect. Then put
            -- 'nozzle' on the right axis (try X/Y/Z) and turn 'nozzleRot' by the same
            -- quarter turn - otherwise the mist comes out correctly but still flies in
            -- the old direction.
            -- Calibrated in the pose used while painting
            -- ('amb@world_human_security_shine_torch@male@base').
            -- Exit point and direction belong together: turning 'nozzleRot' from 90 to
            -- -90 moves the jet to the other side - then 'nozzle' must follow,
            -- otherwise the mist comes out on the right and flies to the left.
            --
            -- For the prop pack spray gun ('ina_mech_spraygun',
            -- Config.Carry.presets.spray): its barrel points to +Y, the nozzle sits
            -- 13 cm forward and 4.5 cm up. Without rotation the effect points to +Z - a
            -- quarter turn around X puts it on +Y. Not yet checked in game.
            -- old (ina_car_spray): nozzle (-0.2500, -0.050, 0.0000), nozzleRot (0.00, -90.00, 0.00)
            nozzle = { x = 0.0000, y = 0.1300, z = 0.0450 },
            nozzleRot = { x = -90.00, y = 0.00, z = 0.00 },

            -- Tint the mist in the target colour. NOTE: not every effect takes a
            -- colour - strongly tinted or dark particles keep their own look. If the
            -- mist stays white, no other value here helps, only another effect: light,
            -- smoke-like particles tint best.
            tinted = true,
        },
        -- How often the mist is renewed, in milliseconds. It is not stacked but
        -- replaced: fire a new one, remove the old one. Too large and the mist
        -- breaks off in between, too small costs needless GPU time.
        sprayInterval = 1000,

        -- The spraying movement.
        --
        -- It is the base game security guard's torch pose: the ped stands upright,
        -- the RIGHT arm is stretched forward at chest height, the hand wraps around a
        -- pistol grip, and the arm sways slightly - exactly the movement of someone
        -- working over a surface. One-handed, which fits the prop: it is attached to
        -- a bone in the right hand.
        --
        -- Four dead ends, so nobody walks them again:
        --
        --   The jerry can ('weapons@misc@jerrycan@' / 'fire'): the grip is right,
        --   but the arm goes forward AND DOWN and the ped leans with it - it reads
        --   as pouring, not spraying.
        --
        --   The leaf blower ('amb@world_human_gardener_leaf_blower@base') has the
        --   nicest sweeping motion but is TWO-HANDED: the left hand grabs at nothing
        --   next to a small spray gun. It would be the better choice if the prop
        --   ever gets a longer body.
        --
        --   Wiping animations (cleaner) hold the hand flat and open - a prop tips
        --   over in it.
        --
        --   The graffiti animation does grip, but as around a spray can: the palm
        --   faces forward, the grip lies across the gun.
        --
        -- The pose is the decision, the prop offsets are measurements - do not swap
        -- the pose back just to avoid re-measuring.
        --
        -- STILL OPEN therefore: Config.Carry.presets.spray was calibrated for the
        -- jerry can pose; with this one the gun hangs slightly off. Measuring only
        -- works in game.
        --
        -- Flag 49 instead of 1: 1 is only "repeat", 49 is 1 + 16 (upper body only,
        -- the legs stay normal) + 32. That 32 makes the animation interruptible is
        -- caught by the re-steering in Progress.run - so it does not drop after a
        -- few seconds.
        sprayAnim = { dict = 'amb@world_human_security_shine_torch@male@base',
                      clip = 'base', flag = 49 },

        -- The CAR WASH moves differently from a spray gun.
        --
        -- Both movements are the common 'clean' and 'clean2' emotes, so it looks
        -- like what a player would pick by hand. At the front you wipe over the hood
        -- ('clean'), at the sides and rear you stand beside it ('clean2').
        --
        -- One entry per section, 'default' for everything without its own.
        washAnim = {
            front   = { dict = 'timetable@floyd@clean_kitchen@base', clip = 'base', flag = 49 },
            default = { dict = 'amb@world_human_maid_clean@',        clip = 'base', flag = 49 },
        },

        -- How long turning to the vehicle takes, in milliseconds. The mechanic
        -- turns to the car before he starts - otherwise he sprays in the direction
        -- he just came from. 0 disables turning.
        turnTime = 700,

        -- Distance the mechanic has to be within to spray a section.
        sectionDistance = 1.2,
        -- Drying time at the end, in milliseconds. NOTE: it applies to EVERY paint
        -- step - an order with primary, secondary and pearlescent colour waits three
        -- times. 0 disables it entirely.
        dryingTime = 8000,
        -- Close the booth door while spraying.
        closeDoor = true,
    },

    -- Rolling road. Measures power and torque and shows a curve.
    -- Runs only while measuring, so it costs nothing when idle.
    Dyno = {
        enabled = true,
        -- Length of one run in milliseconds.
        runTime = 30000,
        -- Sample this often during the run for the curve.
        sampleIntervalMs = 500,

        -- The dyno revs the engine itself: nobody sits in the vehicle to hit
        -- the throttle.
        --
        -- 'idleRpm' is the idle at which the ramp starts, 'rampShare' the share
        -- of the run over which it goes up to the limiter - the rest holds at the
        -- top. GTA only knows RPM as 0.0 to 1.0.
        idleRpm = 0.2,
        rampShare = 0.75,

        -- How 0.0 to 1.0 is converted into a displayable RPM. GTA has no real
        -- rated RPM, this is a display value.
        redline = 8000,

        -- Scale of the displayed power (PS); the torque follows it. GTA has no
        -- horsepower, only mass and drive force. With 3.4 a stock Blista shows
        -- about 215, a Sultan 320, a Zentorno 640. Display only, the car drives
        -- the same.
        powerFactor = 3.4,

        -- Place the dyno rig at every 'dyno' station: base plate, rollers,
        -- console and fan; the rollers turn as soon as a vehicle with a running
        -- engine stands on them. The base plate is 7 m long and 34 cm high - the
        -- vehicle drives up onto it.
        --
        -- To add one, append a station (at the END of the list, otherwise the lift
        -- numbers shift):
        --   { type = 'dyno', coords = { x = , y = , z = , w = heading } },
        -- z is the ground, heading the direction the vehicle faces.
        rig = true,
    },

    -- The price belongs on the service, like every other price - see 'dyno' in
    -- Config.Services.performance above.

    -- What the player may do at the roadside himself - without a workshop.
    --
    -- STRICT. An easy roadside repair (free light tier, no limit, no lock, no
    -- price, and a fallback in a client thread that does not survive a
    -- reconnect) makes the workshop pointless.
    --
    -- What applies:
    --
    --   1. EVERY tier costs a repair kit. Nothing is free.
    --   2. ONCE per vehicle. After that it is locked until a workshop has really
    --      repaired engine or body ('clearedBy' below).
    --   3. The fallback lives on the SERVER (wear data of the vehicle table, key
    --      'selfrepair') and survives reconnect, restart and despawn.
    --   4. It costs engine wear. The workshop visit is not avoided, only
    --      postponed.
    --   5. Afterwards a speed limit applies.
    --
    -- It is triggered from the target eye on the vehicle
    -- (client/stations/targets.lua) or through '/roadsiderepair'. Both paths go
    -- through the same checks.
    SelfRepair = {

        -- true: a simple repair kit. At the eye on every vehicle, fully repairs
        -- it, without lock, fallback, wear or speed limit. false: the strict
        -- emergency repair below.
        legacy = {
            enabled = true,
            duration = 10000,
        },

        -- What counts as a repair kit.
        --
        -- 'fixkit' IS THE REPAIR KIT - the item players actually carry (shops,
        -- crafting).
        --
        -- 'repair_kit' stays in the list, but at the back: should one be in an
        -- inventory somewhere, it should count. The first one the player really
        -- carries is consumed - which makes it 'fixkit'.
        items = { 'fixkit', 'repair_kit' },

        -- How far the player may be from the vehicle. The same value as at the
        -- eye (Config.InteractionDistance); the server checks more generously,
        -- because the player moves during the progress bar.
        distance = 2.5,
        serverDistance = 8.0,

        -- From which condition an emergency repair is offered at all.
        --
        -- Without this limit the option would be on EVERY own vehicle, even a brand
        -- new one - and a misclick would cost a repair kit, ten points of engine
        -- wear and the lock, without repairing anything. The worse value of engine
        -- and body must be BELOW it.
        fromHealth = 900.0,

        -- The tiers. Decided by the WORSE value of engine and body, on the server
        -- - the client only says it wants to try.
        --
        -- 'restoreEngine' and 'restoreBody' are TARGET VALUES, not increments.
        -- They never lower an already better value. The body is deliberately lower
        -- than the engine: the car drives again but still looks battered - that is
        -- meant to show.
        light = {
            threshold = 800.0,
            duration  = 15000,
            restoreEngine = 950.0,
            restoreBody   = 850.0,
        },
        medium = {
            threshold = 400.0,
            duration  = 25000,
            restoreEngine = 650.0,
            restoreBody   = 450.0,
        },
        -- Below 'medium.threshold' nothing works any more. Then it has to be
        -- towed.

        -- How long an emergency repair holds, in minutes - the same number for
        -- EVERY tier.
        --
        -- Afterwards the vehicle falls back to exactly the state it had BEFORE the
        -- repair. Not to a fixed value: a fixed value would be a penalty for light
        -- damage and a gift for a wreck. The starting value is in the marker on the
        -- server.
        -- 0 disables the fallback.
        holdsMinutes = 20,

        -- FROM WHICH FORCE AN IMPACT BREAKS THE EMERGENCY REPAIR IMMEDIATELY.
        --
        -- A makeshift body does not survive a second hit. Whoever crashes into
        -- something is right back where he was - without waiting for
        -- 'holdsMinutes'.
        --
        -- Meant is an impact, not a scratch: measured values are between 10 and 50
        -- points of body loss (see Config.Wear.crash.fromImpact, which only books
        -- wear from 15). 40 matches hitting a guard rail at speed, not bumping
        -- something while parking.
        -- 0 disables it.
        breakOnImpact = 40.0,

        -- The floor for the fallback, whatever triggered it.
        --
        -- PURE SAFEGUARD: an engine at 0 catches fire and the vehicle explodes. The
        -- reset only goes to the state BEFORE the emergency repair anyway, and that
        -- is never below 400 because of 'medium.threshold' - so the floor normally
        -- never applies. It applies if someone lowers the thresholds above, and
        -- that is exactly why it is here.
        --
        -- It never raises a value: if the car is already worse at the moment of the
        -- fallback, it stays that way.
        decayFloor = 250.0,

        -- What an emergency repair costs the engine in WEAR, in percentage points
        -- on 'wear.engine'.
        --
        -- That is the price for it doing anything at all: ten points only come
        -- back down with an engine overhaul, and until then the car drives
        -- noticeably worse (Config.Wear.effects). The existing wear mechanics, no
        -- counter of its own.
        engineWear = 10,

        -- Top speed after an emergency repair, in km/h. Applies until the proper
        -- repair - so also after the fallback, and anew after every re-entry. 0
        -- disables it.
        speedLimit = 100,

        -- With a burst or missing tyre nobody starts working. There is no spare
        -- wheel - a flat is a job for the workshop, full stop.
        blockOnBurstTyre = true,

        -- Up to which wheel index to search.
        --
        -- GTA uses 0/1 at the front and 4/5 at the rear, six-wheelers also use 2/3,
        -- heavy tractors go up to 7. A wheel the model does not have reports "not
        -- burst" - so the large number is harmless.
        maxTyreIndex = 7,

        -- WHAT LIFTS THE LOCK AGAIN.
        --
        -- A FINISHED work step in a workshop that really touches engine or body.
        -- Compared with the fields on the service further up in this file:
        --
        --   restores     'engine', 'body' - the acute damage
        --   repairsCore  'engine'         - the engine overhaul
        --   repairs      true             - the restoration before a rebuild
        --
        -- An oil change or a new window does not lift the lock.
        clearedBy = {
            restores    = { engine = true, body = true, all = true },
            repairsCore = { engine = true },
            repairs     = true,
        },
    },
}
