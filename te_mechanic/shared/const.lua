Const = {}

Const.OrderState = {
    OPEN      = 'open',
    ACCEPTED  = 'accepted',
    WORKING   = 'working',
    DONE      = 'done',
    BILLED    = 'billed',
    CANCELLED = 'cancelled',
}

Const.OrderType = {
    TUNING     = 'tuning',
    REPAIR     = 'repair',
    SERVICE    = 'service',
    TOW        = 'tow',
    INSPECTION = 'inspection',
}

Const.StepState = {
    PENDING = 'pending',
    ACTIVE  = 'active',
    DONE    = 'done',
    SKIPPED = 'skipped',
    BLOCKED = 'blocked',
}

Const.WorkshopKind = {
    LEGAL   = 'legal',
    ILLEGAL = 'illegal',
    ALL     = 'all',
}

--- Do two kinds match? 'all' is both and therefore matches on either side: a
--- workshop with 'all' is missing from no list, and a service with 'all' is
--- in both catalogs.
function Const.KindMatches(workshopKind, wanted)
    if not wanted then return true end
    if workshopKind == Const.WorkshopKind.ALL then return true end
    if wanted == Const.WorkshopKind.ALL then return true end

    return workshopKind == wanted
end

Const.Station = {
    LIFT       = 'lift',
    PAINTBOOTH = 'paintbooth',
    DYNO       = 'dyno',
    STORAGE    = 'storage',
    -- The fixed spot for helicopters and planes (Config.Aircraft).
    AIRCRAFT   = 'aircraft',
}

-- The shelves in the workshop.
--
-- There is ONE storage per workshop (Const.StashId) - the shelves remain as
-- walking targets and as order: a tyre is fetched at the tyre shelf, a fender
-- at the body shelf, and carried accordingly (Config.Carry.byArea).
Const.StorageArea = {
    TIRES  = 'tires',
    BODY   = 'body',
    ENGINE = 'engine',
    PAINT  = 'paint',
}

Const.DepositMode = {
    PARTS   = 'parts',
    PERCENT = 'percent',
    FIXED   = 'fixed',
    OFF     = 'off',
}

Const.PriceBase = {
    VEHICLE_VALUE = 'vehicleValue',
    FIXED         = 'fixed',
}

Const.WearState = {
    OPTIMAL  = 'optimal',
    WORN     = 'worn',
    CRITICAL = 'critical',
    FAILED   = 'failed',
}

--- Which services may store the TYRE STATE.
---
--- The tyre change changes the tyre through the choreography in
--- client/work/wheels.lua and not through 'Install.apply'. The server only
--- lets a finished service write the damage state if it carries an effect
--- field (server/vehicle/persistence.lua). Without one, the freshly changed
--- tyre would be turned back to the stored, burst state on save and be flat
--- again after the next spawn.
---
--- So 'tire' carries 'resets = tires' (Config.Services.repair) and is
--- therefore not in 'NO_EFFECT_OK' (server/core/bootstrap.lua) - and this
--- list gives the tyre keys the second way in.
---
--- ONLY the two where a tyre is actually PAID for. 'wheels' and 'rearwheels'
--- also take the wheel off, but that would be too broad: 'repairWheel'
--- (client/work/wheels.lua) repairs every removed tyre, whatever service was
--- sold, and allowing it here would make that side effect permanent. A set
--- of rims would repair four burst tyres for free.
---
--- The brakes are missing for the same reason. They do repair the tyre on
--- the vehicle - they take the wheel off - but that side effect is NOT meant
--- to be saved. It only lasts until the next park and spawn, and that is
--- intended.
---
--- Who fetches his part from the shelf himself is a DIFFERENT question and
--- lives below in 'Const.WheelCarry'.
Const.TyreServices = {
    tire       = true,   -- change tyre (repair, per tyre)
    tires      = true,   -- replace tyres (maintenance, all four)
}

--- Who fetches his part from the shelf himself instead of having it brought.
---
--- Here so client and server share the same source. It is deliberately
--- LARGER than 'Const.TyreServices': pure rim work takes the wheel off too.
Const.WheelCarry = {
    tire       = true,
    tires      = true,
    wheels     = true,
    rearwheels = true,
}

-- Which tyre index belongs to which wheel.
--
-- GTA counts in TWO different ways:
--
--   The WHEEL natives ('SetVehicleWheelXOffset', 'SetVehicleWheelHealth',
--   'SetVehicleWheelYRotation') count the wheels as the model has them:
--   0 front left, 1 front right, 2 rear left, 3 rear right.
--
--   The TYRE natives ('IsVehicleTyreBurst', 'SetVehicleTyreFixed',
--   'SetVehicleTyreBurst') leave two slots free between front and rear axle
--   for the middle axle of a six-wheeler: 0/1 front, 4/5 rear.
--
-- Passing the wheel index into a tyre native therefore repairs two
-- non-existent tyres at the rear of a four-wheeler - and leaves the two real
-- ones flat. The same mapping is in 'WHEEL_BONES' (client/vehicle/damage.lua)
-- and in 'Config.SelfRepair.maxTyreIndex'.
--
-- 'wheelCount' is the number of wheels on the model. From six wheels both
-- sides count the same - the gap 2/3 is then taken by the middle axle - and
-- the conversion is dropped. Without it the four-wheeler applies: the wheel
-- work in client/work/wheels.lua only knows four slots anyway.
local FOUR_WHEEL_TYRE = { [0] = 0, [1] = 1, [2] = 4, [3] = 5 }

-- A two-wheeler counts its WHEELS 0 front, 1 rear - but its TYRES 0 front
-- and 4 rear, like every other vehicle. The four-wheel table maps 1 to 1 and
-- thus hits the phantom tyre of the front axle: the rear tyre of a motorbike
-- would stay flat although the customer paid for it.
local TWO_WHEEL_TYRE = { [0] = 0, [1] = 4 }

function Const.TyreIndex(wheel, wheelCount)
    local count = wheelCount or 4

    -- From six wheels both sides count the same: the gap 2/3 is then taken
    -- by the middle axle, and the conversion is dropped.
    if count > 4 then return wheel end
    if count <= 2 then return TWO_WHEEL_TYRE[wheel] or wheel end

    return FOUR_WHEEL_TYRE[wheel] or wheel
end

--- ONE plate, ONE spelling.
---
--- GTA writes every plate it sets in UPPER case. What is in the database does
--- not necessarily: plates with lowercase letters exist. A comparison between
--- the two sides can then never match - this affected workshop keys, wear,
--- vehicle value, paint protection, repair and 'Permissions.standsAt'.
---
--- UPPER and not lower, because the entity dictates the truth: 'plate' in the
--- database can be normalised, 'GetVehicleNumberPlateText' cannot.
---
--- Towards the database this is harmless: MySQL compares strings in the
--- default collation case-insensitively, so 'WHERE plate = "YCD6LCMI"' also
--- finds 'ycd6lcmi'.
---
--- Returns nil when nothing usable came in - NOT the empty string: two empty
--- plates would otherwise be equal, and a comparison that matches by accident
--- is worse than one that fails.
function Const.Plate(value)
    if type(value) ~= 'string' then return nil end

    local trimmed = value:gsub('^%s+', ''):gsub('%s+$', '')
    if trimmed == '' then return nil end

    return trimmed:upper()
end

--- Are these the same plate?
---
--- Normalises BOTH sides. That is the point: applying 'Const.Plate' to only
--- one side is not enough when the other side comes raw from the database or
--- the client.
---
--- Whoever compares should not have to ask whether the other value already
--- went through normalisation - nobody can answer that without tracing the
--- call chain back.
---
--- Two empty plates are NOT equal: 'Const.Plate' returns nil for both, and a
--- comparison that matches by accident would be worse than one that fails.
function Const.SamePlate(a, b)
    local left = Const.Plate(a)
    if not left then return false end

    return left == Const.Plate(b)
end

Const.VehicleClassCount = 22

Const.StateBag = {
    LIFT      = 'mechanic:lift',
    CART      = 'mechanic:cart',
    CUSTODY   = 'mechanic:custody',
    WEAR      = 'mechanic:wear',
    ORDER     = 'mechanic:order',
}

Const.GarageIdPrefix = 'mechanic_custody_'
Const.StashIdPrefix  = 'mechanic_'

-- Lifts are addressed by workshop and station index, because a map prop cannot
-- carry a state bag of its own.
function Const.LiftKey(workshop, station)
    return ('%s_%d'):format(workshop, station)
end

--- Two model hashes equal, whatever their sign.
---
--- The server puts the hash into the state bag, the client compares it with
--- its own - and the two sides do not return a hash above 2^31 the same way:
--- one as a negative number, the other as a positive one. Without this, the
--- comparison fails for such models (e.g. a truck whose lift then never
--- grabs it).
function Const.SameModel(a, b)
    a, b = tonumber(a), tonumber(b)
    if not a or not b then return false end

    return math.floor(a) % 4294967296 == math.floor(b) % 4294967296
end

--- Does the lift still carry THE VEHICLE it picked up?
---
--- The net id alone does not answer that. GTA reuses them - every few
--- minutes - and 'DoesEntityExist' says yes to a recycled handle. Without
--- this, scrapping a car on the lift would make it pull the next car that
--- inherited the number up to itself.
---
--- Checked against model AND plate, both recorded at pickup. If either is
--- missing, the entry predates this check - it still applies then, so a
--- restart does not clear all lifts.
---
--- Runs on BOTH sides: the server cleans up with it ('Stations.sweep'), the
--- client decides with it which vehicle it moves ('vehicleOf' in
--- client/stations/lift.lua).
function Const.LiftHolds(entry, vehicle)
    if type(entry) ~= 'table' then return false end
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end

    if entry.model ~= nil and not Const.SameModel(GetEntityModel(vehicle), entry.model) then
        return false
    end

    if entry.plate ~= nil
        and not Const.SamePlate(GetVehicleNumberPlateText(vehicle), entry.plate)
    then
        return false
    end

    return true
end

--- Is the vehicle still at the lift? Measured flat, the platform may be up. Twice the reach of picking up, because the
--- origin of a long vehicle moves when it is lined up.
function Const.LiftNear(base, vehicle)
    if type(base) ~= 'table' and type(base) ~= 'vector3' then return true end

    local at = GetEntityCoords(vehicle)
    local dx, dy = at.x - base.x, at.y - base.y
    local reach = Config.VehicleDistance * 2

    return dx * dx + dy * dy <= reach * reach
end

-- The tool cart is addressed the same way and for the same reason: it is a
-- client-local prop, so the state hangs on the workshop and the station index.
function Const.CartKey(workshop, index)
    return ('%s_cart_%d'):format(workshop, index)
end

function Const.CustodyGarageId(workshop)
    return Const.GarageIdPrefix .. workshop
end

--- The reverse: which workshop does this garage id belong to?
---
--- Needed because te_garage only reports the id when parking, not whom it
--- belongs to. Returns nothing if it is not a workshop garage - then it was
--- an ordinary garage and is none of te_mechanic's business.
---
--- Checked against the workshop list, not just the prefix: otherwise every
--- foreign garage whose id happens to start like that would be a workshop.
function Const.WorkshopOfCustodyGarage(garageId)
    if type(garageId) ~= 'string' then return nil end

    local prefix = Const.GarageIdPrefix
    if garageId:sub(1, #prefix) ~= prefix then return nil end

    local workshop = garageId:sub(#prefix + 1)
    return Config.Workshops[workshop] and workshop or nil
end

--- The custody of a workshop, in one form.
---
--- 'custody' may be written in two ways, and both are allowed:
---
---   custody = { spawn = vector4(...) }                  one spot, everything there
---   custody = { menu = vector4(...), spawn = { ... } }  menu and spots separate
---
--- The second is the normal case for a real workshop garage: the menu is at
--- the gate, the vehicles come out further back, and several spots mean
--- several vehicles out at the same time.
---
--- Without this function every reader would have to tell both forms apart
--- itself - and with a spawn LIST 'spawn.x' returns nothing, so the towing
--- service would lose its delivery point.
---
--- @return vector4|nil menu point, @return table list of spawn points
--- Where a towed vehicle counts as delivered: the counter, the custody points
--- and every work place. One list for the client hint and the server check.
function Const.DeliveryPoints(workshop)
    local points = {}

    local function add(point)
        if type(point) ~= 'table' and type(point) ~= 'vector3' and type(point) ~= 'vector4' then
            return
        end
        if type(point.x) ~= 'number' or type(point.y) ~= 'number' then return end

        points[#points + 1] = vector3(point.x, point.y, point.z or 0.0)
    end

    add(workshop.counter)

    -- Two values: the menu point and the retrieval spots. Both belong here.
    local menu, spawns = Const.CustodyPoints(workshop)
    add(menu)
    for _, spawn in ipairs(spawns or {}) do add(spawn) end

    for _, station in ipairs(workshop.stations or {}) do add(station.coords) end

    return points
end

function Const.CustodyPoints(workshop)
    local custody = workshop and workshop.custody
    if type(custody) ~= 'table' then return nil, {} end

    local raw = custody.spawn
    local spawns = {}

    -- A single point is not an error, only the short form. Only real lists
    -- may be indexed: 'vector4[1]' throws.
    if type(raw) == 'table' and raw[1] ~= nil then
        for _, point in ipairs(raw) do spawns[#spawns + 1] = point end
    elseif raw ~= nil then
        spawns[1] = raw
    end

    return custody.menu or spawns[1], spawns
end

--- Where customers put their vehicle together. Empty list if the workshop has
--- no points of its own - then the catalog stays at the menu point.
---
--- @return table list of catalog points
function Const.CatalogPoints(workshop)
    local raw = workshop and workshop.catalog
    local points = {}

    if type(raw) == 'table' and raw[1] ~= nil then
        for _, point in ipairs(raw) do points[#points + 1] = point end
    elseif raw ~= nil then
        points[1] = raw
    end

    return points
end

--- The station a catalog point belongs to: the one whose centre is nearest to
--- the point, flat, and at most Config.Catalog.stationReach away.
---
--- @return table|nil station, number|nil its index
function Const.CatalogStation(workshop, point)
    if not workshop or not point then return nil end

    local reach = Config.Catalog and Config.Catalog.stationReach or 8.0
    local best, bestIndex, bestDistance = nil, nil, reach

    for index, station in ipairs(workshop.stations or {}) do
        local c = station.coords
        if c then
            local distance = math.sqrt((c.x - point.x) ^ 2 + (c.y - point.y) ^ 2)
            if distance <= bestDistance then
                best, bestIndex, bestDistance = station, index, distance
            end
        end
    end

    return best, bestIndex
end

--- The shelves of a storage area, as a list.
---
--- An area may be one point or a list of points:
---
---   tires = vector3(...)                       one tyre shelf
---   tires = { vector3(...), vector3(...) }     two, the mechanic chooses
---
--- It stays ONE storage (Const.StashId) - every point opens the same one.
--- Several points only mean several ways to the stock, e.g. one at the front
--- and one at the back of the hall.
---
--- @return table list of shelf points, empty without an entry
function Const.StoragePoints(workshop, area)
    local raw = workshop and type(workshop.storage) == 'table' and workshop.storage[area]
    local points = {}

    if type(raw) == 'table' and raw[1] ~= nil then
        for _, point in ipairs(raw) do points[#points + 1] = point end
    elseif raw then
        points[1] = raw
    end

    return points
end

--- The storage of a workshop. ONE stash per workshop.
---
--- The shelves are not affected: they stay where they are
--- (Config.Workshops[x].storage), and the mechanic still walks to the tyre
--- shelf to fetch a tyre. They all point into the same storage.
function Const.StashId(workshop)
    return Const.StashIdPrefix .. workshop
end

-- A storage entry is normally an item. For wax and sealant three tiers of
-- the same item sit in the same slot, told apart only by 'metadata.tier'.
-- Ordering, stock and warning therefore need them separately - hence this
-- composite key.
function Const.PartKey(item, tier)
    if not tier then return item end

    return ('%s#%s'):format(item, tier)
end

function Const.SplitPartKey(key)
    if type(key) ~= 'string' then return nil, nil end

    local item, tier = key:match('^(.-)#(.+)$')
    if item then return item, tier end

    return key, nil
end

--- The tiers of a part, or nil for everything ordinary.
function Const.TiersOf(item)
    local part = Config.Parts[item]
    return part and part.tiers or nil
end

function Const.TierOf(item, tier)
    for _, entry in ipairs(Const.TiersOf(item) or {}) do
        if entry.tier == tier then return entry end
    end
    return nil
end

local function buildLookup(source)
    local lookup = {}
    for _, value in pairs(source) do
        lookup[value] = true
    end
    return lookup
end

local validOrderState  = buildLookup(Const.OrderState)
local validOrderType   = buildLookup(Const.OrderType)
local validStepState   = buildLookup(Const.StepState)
local validStorageArea = buildLookup(Const.StorageArea)

function Const.IsOrderState(value)  return validOrderState[value] == true end
function Const.IsOrderType(value)   return validOrderType[value] == true end
function Const.IsStepState(value)   return validStepState[value] == true end
function Const.IsStorageArea(value) return validStorageArea[value] == true end
