local Config = {}

-- General settings. The vehicles are in vehicles.lua, the parking spots where they wait in spots.lua,
-- the yards that take them in yards.lua.


-- More output in the console.
Config.Debug = false

-- Language of the texts in the game: 'en' or 'de' (locales/).
Config.Locale = 'en'

-- The broker. After every server start he stands at one of these places.
Config.Broker = {
    model    = 's_m_m_autoshop_01',
    scenario = 'WORLD_HUMAN_CLIPBOARD',
    places = {
        { x = 2674.0967, y = 1704.4559, z = 24.4882, w = 268.7498, label = 'Palmer-Taylor power station' },
        { x = -1148.9746, y = -1979.6483, z = 13.1606, w = 110.6734, label = 'LSIA hangars' },
    },
}

-- Reputation with the broker. More reputation, more expensive vehicles on offer. Tiers in ascending
-- order; `from` is the reputation a tier starts at.
Config.Reputation = {
    tiers = {
        { from = 0,   label = 'Errand boy' },
        { from = 60,  label = 'Wrench' },
        { from = 200, label = 'Pro' },
        { from = 450, label = 'Legend' },
    },

    -- Reputation per delivery by tier of the vehicle, times the condition factor of the inspection.
    gain = { 8, 11, 14, 18 },

    -- Reputation a failed order costs (cancelled, time up, vehicle destroyed).
    loss = 6,
}

-- The order book: every player sees this many offers. They stay for `refresh` seconds, then the broker
-- deals new ones.
Config.Offers = {
    count   = 3,
    refresh = 20 * 60,
}

-- How long an accepted order runs, in seconds. Afterwards it has failed; the vehicle stays and goes
-- once nobody is near.
Config.OrderTime = 45 * 60

-- An order is kept this many seconds when the connection drops.
Config.ReconnectGrace = 20 * 60

-- At most this many orders per character and server start (0 = no limit).
Config.MaxOrdersPerRestart = 0

-- Payout account (te_bridge): 'black', 'cash' or 'bank'. Frameworks without black money (QBCore,
-- Qbox) need 'cash' or 'bank'.
Config.PayoutAccount = 'black'

-- Police. These jobs get the reports and count for the minimum on duty.
Config.Police = {
    jobs = { 'police', 'sheriff' },

    -- Minimum of officers on duty per tier of the vehicle.
    minimum = { 3, 3, 4, 5 },

    -- May players with one of these jobs take orders themselves?
    canSteal = false,

    -- Code and title of the police alert (te_bridge area `dispatch`).
    code  = '10-60',
    title = 'Vehicle theft',

    -- Without a tracker a witness calls with this chance.
    witnessChance = 0.5,
}

-- Hints to the location, given once the thief is this close to the vehicle. The server works out the
-- distances; the client never learns the exact position.
Config.Hints = {
    street = 450.0,   -- street name
    close  = 120.0,   -- small circle on the map and the full plate
    circle = 45.0,    -- radius of that circle
    check  = 2500,    -- ms between two checks
}

-- Tracker. An offer carries one with the chance of its tier.
Config.Tracker = {
    chance = { 0.35, 0.55, 0.75, 0.9 },

    -- Seconds between two trackings for the police, and the circle around it.
    interval = 12,
    radius   = 90.0,

    -- Removing: bonnet, vehicle stands still, minigame. A failed try locks for this many seconds.
    retry = 25,

    -- The minigame (te_bridge area `minigame`). rounds = sequences one after another, start = length
    -- of the first, misses = mistakes that are forgiven.
    game = { rounds = 3, start = 3, pads = 6, misses = 1, seconds = 45 },
}

-- Inspection at the yard. Condition of body and engine (0-1000).
Config.Inspection = {
    radius = 5.0,

    -- Deduction in percent per started 100 points below 1000.
    bodyPerHundred   = 5,
    enginePerHundred = 6,

    -- Below this the yard does not take the vehicle at all.
    minEngine = 250,

    -- There is no being late: once the time is up the order is gone. Every minute left at delivery
    -- adds this bonus in percent, at most earlyBonusMax.
    earlyBonusPerMinute = 0.5,
    earlyBonusMax       = 10,

    -- With an officer this close the yard waits.
    policeRadius = 150.0,
}

-- Plates of the order vehicles: two digits, three letters, three digits.
Config.PlatePattern = '11AAA111'

-- A vehicle of a failed order only goes when nobody is closer than this.
Config.DespawnDistance = 150.0

-- Names of the chat commands: carsteal (admin: status of all orders) and carstealpoint (admin: the own position).
-- Every command answers to its English name and to the name of the language (command.<name> in locales/). Here,
-- keyed by the English name, a name of your own replaces the name of the language: { carsteal = 'orders' }, per
-- language { carsteal = { de = 'auftraege' } }; false turns a command off; _english = false drops the English
-- names. Permission: ACE command.carsteal and command.carstealpoint (the English names), for every spelling.
Config.Commands = {}
-- What the broker looks for. tier is the reputation tier from which a vehicle is offered
-- (1 = Errand boy ... 4 = Legend); pay is the payout in flawless condition.

Config.Vehicles = {
    -- everyday
    { model = 'blista',     label = 'Blista',          tier = 1, pay = 3800 },
    { model = 'asea',       label = 'Asea',            tier = 1, pay = 4000 },
    { model = 'ingot',      label = 'Ingot',           tier = 1, pay = 4200 },
    { model = 'primo',      label = 'Primo',           tier = 1, pay = 4300 },
    { model = 'stanier',    label = 'Stanier',         tier = 1, pay = 4500 },
    { model = 'rhapsody',   label = 'Rhapsody',        tier = 1, pay = 4600 },
    { model = 'fugitive',   label = 'Fugitive',        tier = 1, pay = 5000 },
    { model = 'tailgater',  label = 'Tailgater',       tier = 1, pay = 5200 },

    -- Sports and muscle
    { model = 'futo',       label = 'Futo',            tier = 2, pay = 8500 },
    { model = 'sultan',     label = 'Sultan',          tier = 2, pay = 9200 },
    { model = 'dominator',  label = 'Dominator',       tier = 2, pay = 9800 },
    { model = 'gauntlet',   label = 'Gauntlet',        tier = 2, pay = 10200 },
    { model = 'feltzer2',   label = 'Feltzer',         tier = 2, pay = 11000 },
    { model = 'jester',     label = 'Jester',          tier = 2, pay = 11800 },
    { model = 'banshee',    label = 'Banshee',         tier = 2, pay = 12400 },

    -- upper class
    { model = 'felon',      label = 'Felon',           tier = 3, pay = 13200 },
    { model = 'oracle2',    label = 'Oracle XS',       tier = 3, pay = 13800 },
    { model = 'exemplar',   label = 'Exemplar',        tier = 3, pay = 14400 },
    { model = 'cognoscenti',label = 'Cognoscenti',     tier = 3, pay = 15000 },
    { model = 'superd',     label = 'Super Diamond',   tier = 3, pay = 15600 },
    { model = 'windsor',    label = 'Windsor',         tier = 3, pay = 16400 },

    -- supercars
    { model = 'infernus',   label = 'Infernus',        tier = 4, pay = 19500 },
    { model = 'vacca',      label = 'Vacca',           tier = 4, pay = 20500 },
    { model = 'osiris',     label = 'Osiris',          tier = 4, pay = 22500 },
    { model = 't20',        label = 'T20',             tier = 4, pay = 24000 },
    { model = 'zentorno',   label = 'Zentorno',        tier = 4, pay = 25500 },
}

-- Paints the broker chooses from: GTA paint number and the name shown in the order.
Config.Paints = {
    { id = 0,   label = 'Black' },
    { id = 4,   label = 'Silver' },
    { id = 111, label = 'White' },
    { id = 28,  label = 'Red' },
    { id = 64,  label = 'Blue' },
    { id = 50,  label = 'Dark green' },
    { id = 42,  label = 'Yellow' },
    { id = 96,  label = 'Brown' },
    { id = 7,   label = 'Grey' },
}
-- Parking spots where order vehicles wait: x, y, z and heading. The server picks one where no player
-- is closer than Config.Spots.clear right now. Sorted north to south, from Paleto Bay to the port.

Config.Spots = {
    clear = 120.0,
    list = {
        { x = 73.49, y = 6636.48, z = 31.92, w = 330.4 },
        { x = -81.19, y = 6563.34, z = 31.49, w = 51.2 },
        { x = -48.54, y = 6545.32, z = 31.46, w = 310.7 },
        { x = 17.98, y = 6507.68, z = 31.49, w = 142.7 },
        { x = 6.15, y = 6482.95, z = 31.29, w = 137.9 },
        { x = -25.39, y = 6444.53, z = 31.43, w = 145.9 },
        { x = -215.44, y = 6350.27, z = 31.55, w = 20.4 },
        { x = -171.76, y = 6277.47, z = 31.49, w = 39.3 },
        { x = -193.39, y = 6225.09, z = 31.49, w = 312.3 },
        { x = -284.73, y = 6134.04, z = 31.50, w = 355.2 },
        { x = -350.48, y = 6105.54, z = 31.44, w = 14.1 },
        { x = -771.53, y = 5574.76, z = 33.49, w = 15.3 },
        { x = -508.98, y = 5266.82, z = 80.61, w = 59.2 },
        { x = 2430.36, y = 4983.77, z = 45.88, w = 136.7 },
        { x = 2351.81, y = 4877.86, z = 41.83, w = 56.1 },
        { x = 1705.90, y = 4826.99, z = 42.02, w = 185.8 },
        { x = 1720.10, y = 4705.15, z = 42.59, w = 280.5 },
        { x = 1947.21, y = 4637.08, z = 40.57, w = 259.2 },
        { x = 1969.74, y = 3838.01, z = 32.00, w = 205.8 },
        { x = 949.36, y = 3617.86, z = 32.56, w = 314.9 },
        { x = 335.28, y = 3410.80, z = 36.66, w = 132.0 },
        { x = 188.49, y = 2797.21, z = 45.66, w = 98.7 },
        { x = 463.84, y = 2597.90, z = 43.27, w = 197.8 },
        { x = 561.49, y = 2592.12, z = 42.86, w = 222.5 },
        { x = 394.43, y = 2584.77, z = 43.52, w = 231.6 },
        { x = 2725.48, y = 1392.03, z = 24.53, w = 0.7 },
        { x = 2725.29, y = 1370.19, z = 24.52, w = 3.6 },
        { x = 2675.34, y = 1352.14, z = 24.52, w = 172.8 },
        { x = 2727.57, y = 1347.42, z = 24.52, w = 57.9 },
        { x = 2747.43, y = 1331.24, z = 24.52, w = 269.5 },
        { x = 2700.22, y = 1330.32, z = 24.52, w = 233.0 },
        { x = -1308.92, y = 278.22, z = 64.01, w = 143.7 },
        { x = -1308.66, y = 251.84, z = 62.28, w = 125.4 },
        { x = 1125.26, y = 246.86, z = 80.86, w = 287.3 },
        { x = -194.07, y = 215.47, z = 87.83, w = 322.1 },
        { x = 604.05, y = 118.20, z = 92.90, w = 60.9 },
        { x = 294.28, y = 74.48, z = 99.87, w = 66.6 },
        { x = -1981.46, y = -298.35, z = 48.11, w = 325.8 },
        { x = -2025.44, y = -357.53, z = 48.04, w = 135.4 },
        { x = -2027.14, y = -483.87, z = 11.66, w = 234.6 },
        { x = -1207.72, y = -657.76, z = 40.36, w = 85.7 },
        { x = -1226.51, y = -669.53, z = 40.32, w = 183.1 },
        { x = -1638.51, y = -837.83, z = 10.01, w = 43.4 },
        { x = -1662.47, y = -868.64, z = 8.95, w = 143.4 },
        { x = -1688.75, y = -899.51, z = 8.19, w = 140.1 },
        { x = 380.62, y = -1304.05, z = 43.55, w = 237.6 },
        { x = -1220.54, y = -1327.34, z = 4.43, w = 25.7 },
        { x = 456.18, y = -1362.93, z = 43.55, w = 196.1 },
        { x = 391.79, y = -1446.64, z = 29.38, w = 298.6 },
        { x = 158.85, y = -1453.40, z = 29.14, w = 44.1 },
        { x = 191.98, y = -1457.78, z = 29.14, w = 321.9 },
        { x = 241.48, y = -1503.60, z = 29.14, w = 131.7 },
        { x = 159.45, y = -1507.01, z = 29.14, w = 315.2 },
        { x = 147.97, y = -1516.97, z = 29.14, w = 62.3 },
        { x = 460.04, y = -1698.12, z = 29.28, w = 200.0 },
        { x = 560.47, y = -1793.21, z = 29.20, w = 77.4 },
        { x = 993.77, y = -1944.88, z = 31.01, w = 77.9 },
        { x = 995.51, y = -1957.24, z = 30.77, w = 0.3 },
        { x = 840.57, y = -1984.66, z = 29.30, w = 258.3 },
        { x = 1112.35, y = -2292.12, z = 30.47, w = 198.0 },
        { x = 786.34, y = -2521.97, z = 20.83, w = 305.5 },
        { x = 84.10, y = -2529.37, z = 6.00, w = 24.8 },
        { x = -801.77, y = -2693.51, z = 13.81, w = 134.4 },
        { x = -333.34, y = -2741.63, z = 6.03, w = 173.0 },
        { x = -479.10, y = -2771.96, z = 6.00, w = 211.9 },
    },
}
-- Yards. Every order names one of them, at least Config.YardMinDistance away from the parking spot of
-- the vehicle. The points are on drivable ground; buildings, gates or containers around them have not
-- been checked in the game yet.

Config.YardMinDistance = 1200.0

Config.Yards = {
    { label = 'Depot Cypress Flats',    coords = { x = 982.40, y = -2546.97, z = 28.30 } },
    { label = 'Container yard Elysian',    coords = { x = 276.94, y = -2507.10, z = 6.43 } },
    { label = 'Cargo hall LSIA',          coords = { x = -1102.42, y = -2149.50, z = 13.29 } },
    { label = 'Backyard Vespucci',        coords = { x = -1102.13, y = -1508.00, z = 4.69 } },
    { label = 'Beach car park Chumash',   coords = { x = -3035.50, y = 142.26, z = 11.61 } },
    { label = 'Rest stop Route 68',          coords = { x = 1064.14, y = 2666.94, z = 39.55 } },
    { label = 'Scrapyard Sandy Shores', coords = { x = 1500.10, y = 3760.46, z = 33.95 } },
    { label = 'Barn Grapeseed',         coords = { x = 2545.34, y = 4658.62, z = 34.08 } },
    { label = 'Workshop yard Paleto Bay',   coords = { x = -99.25, y = 6482.64, z = 31.19 } },
}

return Config
