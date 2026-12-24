-- Example workshops, NOT loaded: te_mechanic only reads config/config.default.lua and your config/config.lua.
--
-- These three workshops were built for building maps (MLOs) that are not part of te_mechanic or of GTA V. Every
-- point stands inside such a map: on the plain GTA map the lifts would stand in walls or in the open air. Use one
-- only together with a matching building map, and check every point in game.
--
--   bennys     needs a matching building map (workshop hall, roof helipad); one aircraft point at the airport
--   peters     needs a matching building map (workshop hall with paint booths and a heli hangar)
--   deadframe  needs a matching building map (illegal workshop hall); kind 'illegal'
--
-- To use one: copy its entry (and its storage list from the top of this file) into Workshops of your
-- config/config.lua. Workshops replaces the default list as a whole, so copy the default workshop 'mechanic' too if
-- you want to keep it. The table key is the job name of the workshop and the name of its stash and business
-- account: keep it, and saved orders, stock and money stay where they are.
--
-- custody.returnGarage names a garage of te_garage ('bennys_motorworks', 'peters', 'deadframe'). These are not in
-- te_garage's example garages: add them to te_garage, or put a public garage there (e.g. 'legion_square').

local BENNYS_STORAGE = {
            { x = -324.4740, y = -157.8470, z = 38.70 },   -- in front of the storage door (hall)
            { x = -323.4680, y = -164.1000, z = 38.70 },   -- in front of the wall shelves
            { x = -317.7940, y = -159.7810, z = 38.70 },   -- in front of the shelf rows
            { x = -328.6440, y = -131.1890, z = 54.22 },   -- at the helipad
            { x = -1681.6799, y = -3121.4250, z = 13.9903 },  -- at the airport
}

local PETERS_STORAGE = {
            { x = 1896.3607, y = 3105.2036, z = 46.32 },
            { x = 1898.2632, y = 3107.2581, z = 46.32 },
            { x = 1900.1656, y = 3109.3125, z = 46.32 },
            { x = 1915.7303, y = 3038.4754, z = 46.35 },  -- heli hangar, in front of the tall tool cabinet
}

return {
    Workshops = {

        -- needs a matching building map
        ['bennys'] = {
            label   = 'Ride Out Customs',
            kind    = 'legal',
            classes = 'all',
            showBlip = true,
            duty    = 0,

            -- Points for the workshop MLO. Ground of the hall 37.70, click tiles
            -- 37.718.
            --
            -- Counter: parts counter under the gallery, PC side.
            counter = { x = -325.6070, y = -160.3780, z = 38.7000, w = 195.0 },

            -- Six spots in the hall, 4.45 m in front of car lifts 1-6, facing the
            -- lift. Plus the helipad (roof) and the airport spot.
            catalog = {
                { x = -346.6560, y = -99.7580, z = 38.7000, w = 341.0 },
                { x = -341.9280, y = -101.3860, z = 38.7000, w = 341.0 },
                { x = -337.2000, y = -103.0140, z = 38.7000, w = 341.0 },
                { x = -332.4730, y = -104.6420, z = 38.7000, w = 341.0 },
                { x = -327.7450, y = -106.2700, z = 38.7000, w = 341.0 },
                { x = -323.0180, y = -107.8980, z = 38.7000, w = 341.0 },
                { x = -328.1460, y = -143.6770, z = 54.3500, w = 341.0 },   -- helipad on the roof
                -- The second spot for planes and helis, at the airport.
                { x = -1648.4434, y = -3136.3293, z = 13.9922, w = 331.2426 },
            },

            -- Order: 2 truck, 10 car (north wall from west to east), 3 paint
            -- booths, helipad, airport. The lift occupation only lives in
            -- GlobalState, so after a restart a new numbering is fine.
            stations = {
                -- Truck 1 and 2: orange 25 t lift, spot 9.2 m wide / 19.6 m deep.
                -- Heading 341: driven up from the hall, front to the north wall.
                { type = 'lift', coords = { x = -359.9717, y = -90.3612, z = 37.718, w = 341.0 },
                  classes = 'all', prop = { kind = 'hdlift_orange' } },                                                     -- truck 1
                { type = 'lift', coords = { x = -351.2729, y = -93.3564, z = 37.718, w = 341.0 },
                  classes = 'all', prop = { kind = 'hdlift_orange' } },                                                     -- truck 2

                -- Car 1-10, alternating two-post and scissor (orange), control side to the hall.
                { type = 'lift', coords = { x = -343.567, y = -91.250, z = 37.718, w = 341.0 }, prop = { kind = 'twopost_orange' } },  -- car 1
                { type = 'lift', coords = { x = -338.982, y = -92.829, z = 37.718, w = 341.0 }, prop = { kind = 'scissor_orange' } },  -- car 2
                { type = 'lift', coords = { x = -334.112, y = -94.506, z = 37.718, w = 341.0 }, prop = { kind = 'twopost_orange' } },  -- car 3
                { type = 'lift', coords = { x = -329.526, y = -96.085, z = 37.718, w = 341.0 }, prop = { kind = 'scissor_orange' } },  -- car 4
                { type = 'lift', coords = { x = -324.657, y = -97.762, z = 37.718, w = 341.0 }, prop = { kind = 'twopost_orange' } },  -- car 5
                { type = 'lift', coords = { x = -320.071, y = -99.341, z = 37.718, w = 341.0 }, prop = { kind = 'scissor_orange' } },  -- car 6
                { type = 'lift', coords = { x = -315.202, y = -101.017, z = 37.718, w = 341.0 }, prop = { kind = 'twopost_orange' } }, -- car 7
                { type = 'lift', coords = { x = -310.616, y = -102.596, z = 37.718, w = 341.0 }, prop = { kind = 'scissor_orange' } }, -- car 8
                { type = 'lift', coords = { x = -305.747, y = -104.273, z = 37.718, w = 341.0 }, prop = { kind = 'twopost_orange' } }, -- car 9
                { type = 'lift', coords = { x = -301.161, y = -105.852, z = 37.718, w = 341.0 }, prop = { kind = 'scissor_orange' } }, -- car 10

                -- Three paint booths at the east wall. Driven in from the hall, front
                -- to the east wall (257.8). Booth and compressor are part of the MLO ->
                -- both off here.
                { type = 'paintbooth', coords = { x = -313.083, y = -145.244, z = 37.72, w = 257.8 },
                  decor = false, compressor = false },
                { type = 'paintbooth', coords = { x = -310.975, y = -135.469, z = 37.72, w = 257.8 },
                  decor = false, compressor = false },
                { type = 'paintbooth', coords = { x = -308.866, y = -125.694, z = 37.72, w = 257.8 },
                  decor = false, compressor = false },

                -- Helipad on the roof (surface 53.35). Radius 20 m, no props.
                { type = 'aircraft', coords = { x = -328.146, y = -143.677, z = 53.35, w = 341.0 } },
                -- Second spot for planes and helicopters, at the airport. Work happens
                -- at the nearer of the two spots.
                { type = 'aircraft', coords = { x = -1648.4434, y = -3136.3293, z = 13.9922, w = 331.2426 } },
            },

            -- Tool carts on the click tiles, outside all lift footprints and the MLO
            -- fittings per spot: behind the two truck lifts (in front of the
            -- workbench), at three car spot borders (long side north-south) and in
            -- the east corner behind car 10.
            toolCarts = {
                { x = -358.2490, y = -82.4400, z = 38.218, w = 341.0 },   -- behind truck 1
                { x = -349.5500, y = -85.4360, z = 38.218, w = 341.0 },   -- behind truck 2
                { x = -340.5290, y = -92.5610, z = 38.218, w = 251.0 },   -- border car 1/2
                { x = -321.6180, y = -99.0720, z = 38.218, w = 251.0 },   -- border car 5/6
                { x = -302.7080, y = -105.5840, z = 38.218, w = 251.0 },  -- border car 9/10
                { x = -299.1550, y = -109.2400, z = 38.218, w = 341.0 },  -- east corner behind car 10
                -- At the airport. Height half a metre below the measured player
                -- height 13.9922, as above.
                { x = -1659.4890, y = -3136.6345, z = 13.4922, w = 239.5493 },
            },

            -- ONE storage, every point opens the same one: the parts store under the
            -- gallery (door to the hall, wall shelves, shelf rows), plus a point at
            -- the helipad and one at the airport.
            storage = { tires = BENNYS_STORAGE, body = BENNYS_STORAGE, engine = BENNYS_STORAGE, paint = BENNYS_STORAGE },

            custody = {
                -- On the facade between gate 1 and gate 2, outside the restricted
                -- areas in front of the gates.
                menu = { x = -380.0850, y = -120.3340, z = 38.6800, w = 119.4 },

                -- Marked yard spots #30 and #31 opposite gate 1, facing the gate.
                spawn = {
                    { x = -392.2190, y = -120.2730, z = 38.0000, w = 299.3 },
                    { x = -390.6060, y = -123.1530, z = 38.0000, w = 299.3 },
                },

                -- Where the vehicle goes when custody ends. See the explanation in
                -- the next workshop.
                returnGarage = 'bennys_motorworks',
            },
        },

        -- needs a matching building map
        ['peters'] = {
            label   = 'Peters Auto Repair',
            -- 'legal': illegal work belongs to the illegal workshops. ('all' lets
            -- one workshop carry both catalogs, handy for testing.)
            kind    = 'legal',
            classes = 'all',
            showBlip = false,
            duty    = 0,

            -- Points for the workshop MLO (hall floor 45.32, click tiles 45.34).
            --
            -- Counter: desk in the workshop office in the front building (glass door
            -- in the partition wall). Height = desk top.
            counter = { x = 1824.6376, y = 3149.5410, z = 46.1000, w = 227.2 },

            -- Five catalog spots in the driveway in front of lifts 6-10, facing the
            -- lift. Plus the heli hangar.
            catalog = {
                { x = 1858.8178, y = 3130.1559, z = 46.3200, w = 137.2 },
                { x = 1863.4036, y = 3125.9094, z = 46.3200, w = 137.2 },
                { x = 1867.9894, y = 3121.6629, z = 46.3200, w = 137.2 },
                { x = 1872.5752, y = 3117.4164, z = 46.3200, w = 137.2 },
                { x = 1877.1610, y = 3113.1699, z = 46.3200, w = 137.2 },
                { x = 1911.4884, y = 3043.9027, z = 46.3500, w = 317.2 },
            },

            -- Order: 10 car lifts (left/NW to right/SE), 2 truck lifts, 4 paint
            -- booths, heli. The lift occupation only lives in GlobalState, so after
            -- a restart a new numbering is fine.
            stations = {
                -- Car 1-10 at the back wall, spacing 6.25 m, ground = click tiles.
                -- Heading 317.2: front to the middle of the hall (reversed in), that is
                -- how the spots are built. Alternating two-post and scissor.
                { type = 'lift', coords = { x = 1828.7546, y = 3143.6843, z = 45.34, w = 317.2 }, prop = { kind = 'twopost_orange' } },  -- car 1
                { type = 'lift', coords = { x = 1833.3404, y = 3139.4378, z = 45.34, w = 317.2 }, prop = { kind = 'scissor_orange' } },  -- car 2
                { type = 'lift', coords = { x = 1837.9262, y = 3135.1913, z = 45.34, w = 317.2 }, prop = { kind = 'twopost_orange' } },  -- car 3
                { type = 'lift', coords = { x = 1842.5120, y = 3130.9448, z = 45.34, w = 317.2 }, prop = { kind = 'scissor_orange' } },  -- car 4
                { type = 'lift', coords = { x = 1847.0978, y = 3126.6983, z = 45.34, w = 317.2 }, prop = { kind = 'twopost_orange' } },  -- car 5
                { type = 'lift', coords = { x = 1851.6836, y = 3122.4518, z = 45.34, w = 317.2 }, prop = { kind = 'scissor_orange' } },  -- car 6
                { type = 'lift', coords = { x = 1856.2694, y = 3118.2053, z = 45.34, w = 317.2 }, prop = { kind = 'twopost_orange' } },  -- car 7
                { type = 'lift', coords = { x = 1860.8553, y = 3113.9588, z = 45.34, w = 317.2 }, prop = { kind = 'scissor_orange' } },  -- car 8
                { type = 'lift', coords = { x = 1865.4411, y = 3109.7122, z = 45.34, w = 317.2 }, prop = { kind = 'twopost_orange' } },  -- car 9
                { type = 'lift', coords = { x = 1870.0269, y = 3105.4657, z = 45.34, w = 317.2 }, prop = { kind = 'scissor_orange' } },  -- car 10

                -- Truck 1 and 2: the COMPACT orange truck lift ('lkwlift_orange',
                -- shared/liftkinds.lua). Driven in through the SE gates over the ramps,
                -- front to the hall (47.2).
                --
                -- Built for these spots: the large hdlift (8.7 x 16.9 m) would stand in
                -- the middle of the spot fittings. The compact one has posts at
                -- +-1.78 / +-5.40 m and runways of 11.4 m, which leaves the stairs,
                -- stands, tool cart, jack, truck wheel and oil pan of the MLO free.
                { type = 'lift', coords = { x = 1880.6539, y = 3098.6916, z = 45.34, w = 47.2 },
                  classes = 'all', prop = { kind = 'lkwlift_orange' } },                                             -- truck 1
                { type = 'lift', coords = { x = 1885.7497, y = 3104.1945, z = 45.34, w = 47.2 },
                  classes = 'all', prop = { kind = 'lkwlift_orange' } },                                             -- truck 2

                -- Four drive-through booths of the MLO (front to the street). The booth
                -- is part of the map -> 'decor = false'. Compressor in the free gap next
                -- to each booth, not in the control desk or emergency door.
                { type = 'paintbooth', coords = { x = 1862.3886, y = 3156.0154, z = 45.34, w = 317.2 }, decor = false,
                  compressor = { x = 1864.5802, y = 3153.3045, z = 45.32, w = 227.2 } },
                { type = 'paintbooth', coords = { x = 1867.4513, y = 3151.3273, z = 45.34, w = 317.2 }, decor = false,
                  compressor = { x = 1869.7163, y = 3148.5484, z = 45.32, w = 227.2 } },
                { type = 'paintbooth', coords = { x = 1885.7945, y = 3134.3412, z = 45.34, w = 317.2 }, decor = false,
                  compressor = { x = 1883.1477, y = 3136.9285, z = 45.32, w = 47.2 } },
                { type = 'paintbooth', coords = { x = 1890.8573, y = 3129.6531, z = 45.34, w = 317.2 }, decor = false,
                  compressor = { x = 1887.9862, y = 3131.6303, z = 45.32, w = 47.2 } },

                -- Heli tuning hangar (middle, gate to NE). Radius 20 m, no props.
                { type = 'aircraft', coords = { x = 1911.4884, y = 3043.9027, z = 45.35, w = 317.2 } },
            },

            -- Six tool carts right in front of the click tiles at the borders
            -- between two lifts: 3.1 m from each lift centre, i.e. next to the
            -- posts/ramps, not on the driveway, and not in the MLO fittings behind
            -- the spots. Long side parallel to the wall.
            toolCarts = {
                { x = 1833.7653, y = 3144.4959, z = 45.82, w = 317.2 },  -- between car 1 and 2
                { x = 1842.9369, y = 3136.0029, z = 45.82, w = 317.2 },  -- between car 3 and 4
                { x = 1852.1085, y = 3127.5099, z = 45.82, w = 317.2 },  -- between car 5 and 6
                { x = 1856.6943, y = 3123.2634, z = 45.82, w = 317.2 },  -- between car 6 and 7
                { x = 1861.2801, y = 3119.0169, z = 45.82, w = 317.2 },  -- between car 7 and 8
                { x = 1870.4518, y = 3110.5239, z = 45.82, w = 317.2 },  -- between car 9 and 10
            },

            -- Parts store at the SE gable: in front of three of the heavy-duty
            -- shelves (aisle behind the parts counter), plus the tool cabinet in the
            -- heli hangar. ONE storage, every point opens the same one.
            storage = { tires = PETERS_STORAGE, body = PETERS_STORAGE, engine = PETERS_STORAGE, paint = PETERS_STORAGE },

            custody = {
                -- Customer forecourt, kerb between the two "pickup" bays.
                menu = { x = 1903.5432, y = 3130.9896, z = 46.30, w = 317.2 },

                -- The two pickup bays (3.5 x 6 m), facing the street.
                spawn = {
                    { x = 1904.7052, y = 3134.8200, z = 45.80, w = 317.2 },
                    { x = 1907.2733, y = 3132.4420, z = 45.80, w = 317.2 },
                },

                -- Where the vehicle goes when custody ends - on pickup by the
                -- customer, on cancellation or when the time limit runs out. Must be
                -- a garage te_garage knows.
                returnGarage = 'peters',
            },
        },

        -- needs a matching building map
        ['deadframe'] = {
            label   = 'Deadframe',
            kind    = 'illegal',
            classes = 'all',
            showBlip = false,
            duty    = 0,

            counter = { x = 901.2651, y = -2495.0486, z = 29.1718, w = 4.9527 },

            catalog = {
                { x = 904.5847, y = -2524.5554, z = 28.3227, w = 88.8320 },
                { x = 905.2812, y = -2514.1116, z = 28.3227, w = 4.4283 },
                { x = 924.5333, y = -2519.9451, z = 28.3228, w = 266.5694 },
            },

            stations = {
                { type = 'lift',       coords = { x = 915.3108, y = -2509.1580, z = 27.3228, w = 355.5 },
                  prop = { kind = 'twopost' },
                },
                -- A two-post lift like the two next to it (a truck lift is too big
                -- for the hall, a scissor lift does not fit the MLO). Coordinates are
                -- the hall floor 27.3228 (the measured player height was 28.3228). All
                -- three lifts of the row at heading 355.5, fitted in game. Without
                -- 'classes = all': cars only.
                { type = 'lift',       coords = { x = 922.7222, y = -2509.9784, z = 27.3228, w = 355.5 },
                  prop = { kind = 'twopost' },
                },
                { type = 'lift',       coords = { x = 930.4699, y = -2510.4265, z = 27.3228, w = 355.5 },
                  prop = { kind = 'twopost' },
                },
                -- Bike lift. Height 27.32 like all lifts in this hall (the measured
                -- 28.3227 is where you stand yourself) - otherwise the plate floats a
                -- metre above the ground.
                { type = 'lift', coords = { x = 912.7307, y = -2524.5728, z = 27.3227, w = 84.8627 },
                  classes = { 8 },
                  prop = { case = '@bikers_blift', platform = '@bikers_blift_fuss',
                           offsetZ = 0.0, caseOffsetZ = 0.0 }
                },
                -- No paint booths (this workshop does not paint). Without a booth the
                -- catalog greys out everything that needs one (paint, wash, wax,
                -- sealant, paint damage) - server/catalog/availability.lua.
            },

            toolCarts = {
                { x = 910.5192, y = -2505.7461, z = 27.8227, w = 87.0 },
                { x = 910.4874, y = -2506.6891, z = 27.8227, w = 87.0 },
                { x = 910.4556, y = -2507.6320, z = 27.8227, w = 87.0 },
                { x = 910.4239, y = -2508.5750, z = 27.8227, w = 87.0 },
                { x = 910.3921, y = -2509.5180, z = 27.8227, w = 87.0 },
            },

            storage = {
                tires  = { x = 901.2642, y = -2495.0483, z = 29.1718 },
                body   = { x = 901.2642, y = -2495.0483, z = 29.1718 },
                engine = { x = 901.2642, y = -2495.0483, z = 29.1718 },
                paint  = { x = 901.2642, y = -2495.0483, z = 29.1718 },
            },

            custody = {
                menu = { x = 891.7429, y = -2538.4092, z = 28.4296, w = 359.6980 },
                spawn = {
                    { x = 916.8190, y = -2536.0645, z = 28.3016, w = 109.9177 },
                    { x = 922.9849, y = -2544.4133, z = 28.3016, w = 81.7871 }
                },

                returnGarage = 'deadframe',
            },
        },

        -- A second illegal workshop. Uncomment once the location is decided -
        -- nothing else needs to change anywhere in the script.
        -- ['midnight'] = {
        --     label    = 'Midnight',
        --     kind     = 'illegal',
        --     classes  = 'all',
        --     showBlip = false,
        --     duty     = 0,
        --     counter  = { x = 0.0, y = 0.0, z = 0.0, w = 0.0 },
        --     stations = {},
        --     toolCarts = { { x = 0.0, y = 0.0, z = 0.0, w = 0.0 } },
        --     storage  = {},
        --     custody  = { spawn = { x = 0.0, y = 0.0, z = 0.0, w = 0.0 } },
        -- },
    },
}
