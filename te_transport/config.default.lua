local Config = {}

-- Language of the texts in the game and in the route planner: 'en' or 'de' (locales/<lang>.json).
Config.Locale = 'en'

-- Map of the route planner. No map image ships with the resource (GTA map tiles belong to Rockstar).
--   image   nil: the planner draws a neutral grid, and while it is open every station and bank is a
--           blip on the map of the pause menu. Your own image: put it under html/assets/, add it to files in
--           fxmanifest.lua and give the path relative to html/ (e.g. 'assets/map.png'), or any URL the NUI can load.
--   bounds  the world area your image shows (GTA coordinates of its left/right/bottom/top edges);
--           the defaults are the whole map.
Config.Map = {
    image  = nil,
    bounds = { minX = -4151, maxX = 4854, minY = -5104, maxY = 8415 },
}

-- Names of the chat commands: transport (opens the route planner). Every command answers to its English name and
-- to the name of the language (command.<name> in locales/). Here, keyed by the English name, a name of your own
-- replaces the name of the language: { transport = 'convoy' }, per language { transport = { de = 'konvoi' } };
-- false turns a command off; _english = false drops the English names.
Config.Commands = {}

-- The job that runs transports, and its minimum grade, for starting AND carrying out a transport and
-- for securing a robbed one. The name is an example: put in the job of your security company.
Config.Job = {
    Name = 'security',
    MinRank = 3,
}

-- Where the vehicle spawns and where it is returned at the end.
Config.SpawnPoint = { x = -7.0, y = -671.0, z = 32.3 }
Config.SpawnHeading = 186.0

-- Delivery banks: one bank employee at every point. The driver chooses exactly one in the route
-- planner; only there the cargo can be handed over (checked on the server).
Config.DeliveryPedModel = 'ig_bankman'
---@class TransportDeliveryPoint
---@field id string
---@field label string
---@field coords vector4 xyz = position of the employee, w = heading
Config.DeliveryPoints = {
    { id = 'pacific',        label = 'Pacific Standard',      coords = { x = 255.0334, y = 275.0683, z = 104.6274, w = 337.6704 } },
    { id = 'fleeca_legion',  label = 'Fleeca Legion Square',  coords = { x = 149.46, y = -1042.09, z = 29.37, w = 340.0 } },
    { id = 'fleeca_hawick',  label = 'Fleeca Hawick Ave',     coords = { x = 313.1844, y = -280.2087, z = 54.1647, w = 343.7645 } },
    { id = 'fleeca_delperro', label = 'Fleeca Del Perro',     coords = { x = -1212.6353, y = -332.2806, z = 37.7809, w = 26.9087 } },
    { id = 'fleeca_ocean',   label = 'Fleeca Great Ocean Hwy', coords = { x = -2961.1851, y = 482.1169, z = 15.6970, w = 90.4659 } },
    { id = 'fleeca_route68', label = 'Fleeca Route 68',       coords = { x = 1175.4996, y = 2708.2949, z = 38.0879, w = 180.8694 } },
    { id = 'blaine_savings', label = 'Blaine County Savings', coords = { x = -111.7104, y = 6470.7017, z = 31.6267, w = 136.3712 } },
}

-- Levels: the value of the cargo follows the NUMBER of stations where a case was picked up, not which
-- ones. Level 0 is the start value (when driving off). Every station with a case raises the level by
-- one and sets the value to Config.Levels[new level]; above the highest level it stays there.
-- Add [5] = …, [6] = … as you like.
Config.Levels = {
    [0] = 10000,
    [1] = 50000,
    [2] = 120000,
    [3] = 200000,
    [4] = 300000,
}

-- Station pool: the driver chooses freely which and how many to visit. The highest level needs at
-- least Config.MaxLevel stations in the pool.
--   coords = where the case is picked up; chance = chance in % that the station has a case today.
---@class TransportStation
---@field id string
---@field label string
---@field coords vector3|vector4
---@field chance number
Config.Stations = {
    { id = 'l1', label = 'Gas station Mirror Park', coords = { x = 1159.4658, y = -313.9707, z = 69.2050 }, chance = 85 },
    { id = 'l2', label = 'Workshop Hawick', coords = { x = 553.0, y = -168.0, z = 54.49 }, chance = 80 },
    { id = 'l3', label = 'Ammu-Nation Hawick', coords = { x = 254.9949, y = -46.3526, z = 69.9410 }, chance = 75 },
    { id = 'l4', label = 'Gas station El Burro Heights', coords = { x = 1208.9500, y = -1402.5700, z = 35.2200 }, chance = 100 },
    { id = 'l5', label = '24/7 Senora Fwy', coords = { x = 1734.9373, y = 6420.8428, z = 35.0372, w = 330.5060 }, chance = 85 },
    { id = 'l6', label = '24/7 Grapseed Main St', coords = { x = 1707.9473, y = 4920.4556, z = 42.0637, w = 324.4974 }, chance = 85 },
    { id = 'l7', label = '24/7 Sandy Niland Ave', coords = { x = 1959.3062, y = 3749.0020, z = 32.3437, w = 34.4252 }, chance = 85 },
    { id = 'l8', label = '24/7 Senora Hwy', coords = { x = 2672.8096, y = 3286.6228, z = 55.2411, w = 61.8979 }, chance = 85 },
    { id = 'l9', label = '24/7 Palomino Fwy', coords = { x = 2549.2869, y = 384.9132, z = 108.6229, w = 90.8169 }, chance = 85 },
    { id = 'l10', label = '24/7 Route 68', coords = { x = 1169.2849, y = 2717.8049, z = 37.1577, w = 269.0608 }, chance = 85 },
    { id = 'l11', label = '24/7 Route 68', coords = { x = 546.4133, y = 2662.8398, z = 42.1565, w = 187.1271 }, chance = 85 },
    { id = 'l12', label = '24/7 Barbareno Rd', coords = { x = -3250.0039, y = 1004.3188, z = 12.8307, w = 78.9801 }, chance = 85 },
    { id = 'l13', label = '24/7 Ineseno Road', coords = { x = -3047.8840, y = 585.5585, z = 7.9089, w = 106.0583 }, chance = 85 },
    { id = 'l14', label = '24/7 Paleto Blvd', coords = { x = 168.9596, y = 6644.7529, z = 31.7106, w = 314.9630 }, chance = 85 },
    { id = 'l15', label = '24/7 Clinton Ave', coords = { x = 378.2294, y = 333.4130, z = 103.5664, w = 347.1641 }, chance = 85 },
    { id = 'l16', label = '24/7 Banham Canyon Dr', coords = { x = -1829.1735, y = 798.7268, z = 138.1913, w = 131.3829 }, chance = 85 },
    { id = 'l17', label = '24/7 Prosperity St', coords = { x = -1478.9424, y = -375.3474, z = 39.1634, w = 222.5032 }, chance = 85 },
    { id = 'l18', label = '24/7 San Andreas Ave', coords = { x = -1220.7529, y = -916.1393, z = 11.3263, w = 118.6721 }, chance = 85 },
    { id = 'l19', label = '24/7 Palomino Ave', coords = { x = -709.7587, y = -904.1885, z = 19.2156, w = 87.8601 }, chance = 85 },
    { id = 'l20', label = '24/7 El Rancho Blvd', coords = { x = 1126.7487, y = -980.1682, z = 45.4158, w = 9.1339 }, chance = 85 },
    { id = 'l21', label = '24/7 Innocence Blvd', coords = { x = 28.2028, y = -1339.1322, z = 29.4970, w = 1.8392 }, chance = 85 },
    { id = 'l22', label = '24/7 Davis Ave', coords = { x = -43.4265, y = -1748.3440, z = 29.4210, w = 52.7695 }, chance = 85 },
    { id = 'l23', label = 'Ammu-Nation Popular Ave', coords = { x = 808.9653, y = -2158.9951, z = 29.6190, w = 355.9992 }, chance = 85 },
    { id = 'l24', label = 'Ammu-Nation Elgin Ave', coords = { x = 23.7996, y = -1105.9447, z = 29.7970, w = 157.3424 }, chance = 85 },
    { id = 'l25', label = 'Ammu-Nation Morningwood Blvd', coords = { x = -1304.4468, y = -395.8132, z = 36.6958, w = 76.3881 }, chance = 85 },
    { id = 'l26', label = 'Ammu-Nation Palomino Fwy', coords = { x = 2566.7153, y = 292.6156, z = 108.7349, w = 355.9979 }, chance = 85 },
    { id = 'l27', label = 'Ammu-Nation Algonquin Blvd', coords = { x = 1693.1687, y = 3761.8999, z = 34.7053, w = 222.4678 }, chance = 85 },
    { id = 'l28', label = 'Ammu-Nation Route 68', coords = { x = -1118.0293, y = 2700.6165, z = 18.5541, w = 220.0306 }, chance = 85 },
    { id = 'l29', label = 'Ammu-Nation Great Ocean Hwy', coords = { x = -330.7109, y = 6085.8843, z = 31.4548, w = 218.5455 }, chance = 85 },
}

-- Share of the cargo value paid to the business account of Config.Job.Name (te_bridge area `society`);
-- the rest is lost, the driver gets nothing personally. The same for secured money security hands in.
Config.PayoutPercent = 50
-- How far the van may stand from the chosen bank when cases are taken out (a car park, not the point).
Config.DeliveryVehicleRadius = 50.0
Config.DeliveryDurationSmall = 15000 -- ms
Config.DeliveryDurationMax = 20000   -- ms, at the highest level

-- How far from the van somebody may walk with a case in the hands. Further away (or dead, or disconnected) the case goes
-- back to where it was taken from: the trunk or the station.
Config.CaseRange = 150.0

-- Vehicle: robustness is set per vehicle when it spawns (client/main.lua), not in a handling file for
-- every vehicle of the model.
Config.Vehicle = {
    model = 'stockade',
    platePrefix = 'CT',
    bodyHealthMultiplier = 3.0,   -- times the max health of the normal vehicle
    fragilityMultiplier = 0.15,   -- lower = harder to deform and damage
    tireHealth = 1500.0,          -- well above normal, tyres do not burst at once
    properties = {
        plateIndex = 1,
        dirtLevel = 0.0,
        color1 = 0,
        color2 = 0,
        windowTint = 0,
        modTurbo = true,
        modBulletProofTires = false,
        extras = {},
    },
}

-- The defuse windows are SHORTER than burnWait/countdown on purpose: in the last part the charge cannot
-- be stopped any more. Both windows start when the placing is FINISHED (end of the progress bar).
Config.Thermite = {
    item = 'thermite',
    placeWait = 5000,       -- ms until the thermite sticks
    burnWait = 180000,      -- ms until the door is burnt open (3 min)
    defuseWindow = 120000,  -- ms, removing possible up to 2 min after placing
}

Config.C4 = {
    item = 'c4_bomb',
    placeDuration = 50000,  -- ms, the player is frozen and cannot cancel
    countdown = 300000,     -- ms until it goes off (5 min)
    defuseWindow = 240000,  -- ms, defusing possible up to 4 min after placing
}

-- Number of money piles the value is split into after the doors are open.
Config.LootPropCount = 6
Config.LootPropModel = 'hei_prop_heist_cash_pile'
-- Loot is paid as black money where the framework has it (ESX), else as this item (nil = none).
Config.LootItem = 'markedbills'
-- How the item carries the value of a pile:
--   'worth'  one piece with the value in its metadata `worth`, as QBCore scripts expect it of markedbills. The item
--            must not stack in qb-inventory (unique = true), or the value of all but one pile is lost.
--   'amount' as many pieces as the pile is worth, for an item of (nearly) no weight that counts as money
Config.LootItemMode = 'worth'

-- Police alert (te_bridge area `dispatch`).
Config.DispatchCode = '10-91'
Config.DispatchJobs = { 'police' }

return Config
