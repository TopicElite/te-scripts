local Config = {}

Config.Debug = false

-- Language of the texts in the game: 'en' or 'de' (locales/<lang>.json).
Config.Locale = 'en'

-- Jobs that may treat a vehicle, per vehicle class (GetVehicleClass). A class without an entry
-- cannot be treated. The job names are examples: put in the jobs of your workshops.
local WORKSHOPS = { 'mechanic' }
Config.JobsByClass = {}
for class = 0, 21 do Config.JobsByClass[class] = WORKSHOPS end

-- Services. `jobs` (optional) narrows a service down to these jobs, on top of the class check.
--
-- Items: `item` is the inventory item that is used up. All waxes share one item and all sealants
-- another; which one it is comes from the metadata: the shop or the crafting recipe has to set
-- metadata.tier = <service id>, e.g.
--   { name = 'car_wax', metadata = { tier = 'wax_1d', label = '1 day car wax' } }
Config.Services = {
    { id = 'wax_1d', type = 'wax', label = '1 day wax', duration = 86400,  pointDuration = 5000,  item = 'car_wax' },
    { id = 'wax_3d', type = 'wax', label = '3 day wax', duration = 259200, pointDuration = 7000,  item = 'car_wax' },
    { id = 'wax_7d', type = 'wax', label = '7 day wax', duration = 604800, pointDuration = 10000, item = 'car_wax' },

    { id = 'seal_1', type = 'sealant', label = 'Basic sealant',   duration = 1209600, tier = 1, dirtCap = 7.5, washStrength = 0.5,  pointDuration = 5000,  item = 'paint_sealant' },
    { id = 'seal_2', type = 'sealant', label = 'Premium sealant', duration = 1209600, tier = 2, dirtCap = 3.0, washStrength = 0.8,  pointDuration = 7500,  item = 'paint_sealant' },
    { id = 'seal_3', type = 'sealant', label = 'Titan sealant',   duration = 1209600, tier = 3, dirtCap = 1.0, washStrength = 0.93, pointDuration = 10000, item = 'paint_sealant' },
}

-- The points around the vehicle the player works off one after the other.
Config.WaxPoints = {
    { id = 'bonnet', side = 'front', emote = 'clean'  },
    { id = 'boot',   side = 'back',  emote = 'clean2' },
    { id = 'left',   side = 'left',  emote = 'clean2' },
    { id = 'right',  side = 'right', emote = 'clean2' },
}
Config.WaxPointPadding      = 0.6
Config.WaxPointMaxOffset    = 3.5   -- largest distance of a point from the vehicle (normal vehicles)
Config.WaxPointMaxOffsetAir = 2.5   -- the same for helicopters and planes (class 15/16)

Config.DirtCheckInterval        = 300
Config.DirtLevel                = 0.0
Config.MaxDistance              = 6.0
Config.VehicleDistanceTolerance = 1.0
Config.RateLimitApplyMs         = 2000
Config.RateLimitStatusMs        = 500

Config.WaxPointReachDistance    = 0.8
Config.WaxVehicleMoveTolerance  = 1.0
Config.WaxCancelKey             = 73   -- X
Config.WaxConfirmKey            = 38   -- E: press on the point to start the step

-- Expired entries are removed once a day at this hour (server time).
Config.CleanupHour = 4

return Config
