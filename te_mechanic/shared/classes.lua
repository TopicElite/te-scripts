Classes = {}


-- GTA class 8 is two-wheelers. 'GetVehicleType' also knows 'quadbike' and
-- 'bicycle', which are in the same class.
Classes.BIKE_CLASS = 8

-- Class 18 is emergency vehicles - and that includes police and rescue
-- motorbikes. They do NOT carry class 8, so they cannot be told apart from an
-- emergency car. That is why they may go on both kinds of lift.
Classes.EMERGENCY_CLASS = 18

local BIKE_TYPES = {
    bike     = true,
    quadbike = true,
    bicycle  = true,
}

function Classes.workshopAccepts(workshopId, vehicleClass)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return false end
    if workshop.classes == 'all' then return true end

    for _, allowed in ipairs(workshop.classes) do
        if allowed == vehicleClass then return true end
    end
    return false
end

--- A single station may be pickier than its workshop: a bike lift is built for
--- two wheels and a car on it would look absurd. No list means no restriction,
--- so every station that does not say otherwise keeps taking everything.
--- Does this station accept a vehicle of this GTA class?
---
--- Motorbikes are the one case where the rule applies in BOTH directions:
--- they belong on the bike lift, and nothing else belongs on the bike lift. A
--- lift without its own 'classes' therefore takes everything EXCEPT class 8 -
--- otherwise the rule would only be half applied, because the car lifts have
--- no restriction.
function Classes.stationAccepts(station, vehicleClass)
    if type(station) ~= 'table' then return true end

    -- 'classes = all' literally means everything, two-wheelers included. A
    -- truck lift can be like that (Config.Workshops): anything with wheels
    -- stands on two rails.
    if station.classes == 'all' then return true end

    -- Emergency vehicles may go anywhere, see EMERGENCY_CLASS.
    if vehicleClass == Classes.EMERGENCY_CLASS then return true end

    -- Without its own list a LIFT is an ordinary car lift: everything except
    -- two-wheelers, which belong on the bike lift.
    --
    -- Only the lift. Applying the rule to EVERY station type would make every
    -- paint booth without a class list reject every motorbike: the mechanic
    -- stands in the booth with the bike and keeps getting told to put it in the
    -- booth, because 'allOfType' (client/work/station.lua) finds no matching
    -- station.
    --
    -- A booth or a dyno has no physical reason to reject a two-wheeler - unlike
    -- two rails it would fall over on.
    if station.classes == nil then
        if station.type ~= Const.Station.LIFT then return true end

        return vehicleClass ~= Classes.BIKE_CLASS
    end

    for _, allowed in ipairs(station.classes) do
        if allowed == vehicleClass then return true end
    end
    return false
end

-- The server has no GetVehicleClass - that native is client-side only. What it
-- does have is GetVehicleType, which sorts the same vehicles into far fewer
-- boxes. This maps our configured classes onto those boxes so the decision can
-- be made where it belongs, on the server, instead of trusting a number a
-- client sends along.
local SERVER_TYPES = {
    [8]  = 'bike',
    [13] = 'bicycle',
    [14] = 'boat',
    [15] = 'heli',
    [16] = 'plane',
    [21] = 'train',
}

function Classes.serverType(vehicleClass)
    return SERVER_TYPES[vehicleClass] or 'automobile'
end

--- The same question as stationAccepts, asked with what the server can see.
--- Coarser by nature: a lift that lists only compacts still takes every car,
--- because to the server they are all 'automobile'. It reliably keeps a car off
--- a bike lift, which is what the restriction exists for.
--- The same for the server, which only knows 'GetVehicleType'.
---
--- Here the rule deliberately applies in ONE direction only: the bike lift
--- takes two-wheelers (including quads, which GTA lists as 'quadbike').
--- Whether a two-wheeler may also go on a car lift is decided by the client
--- alone - only it knows the class and so sees whether a police or rescue
--- motorbike is in front of it (class 18, not 8). 'GetVehicleType' says 'bike'
--- to both. If the server kept two-wheelers off car lifts here, it would hit
--- the emergency motorbikes too.
function Classes.stationAcceptsType(station, vehicleType)
    if type(station) ~= 'table' or not station.classes then return true end
    if station.classes == 'all' then return true end

    -- An unknown type is not a reason to block a lift.
    if type(vehicleType) ~= 'string' or vehicleType == '' then return true end

    local isBike = BIKE_TYPES[vehicleType] == true

    for _, allowed in ipairs(station.classes) do
        if Classes.serverType(allowed) == vehicleType then return true end
        if allowed == Classes.BIKE_CLASS and isBike then return true end
    end
    return false
end

--- The class the client reported, as long as it can be one at all.
local function reportedClass(claimed)
    if type(claimed) ~= 'number' or claimed ~= claimed then return nil end

    local class = math.floor(claimed)
    if class < 0 or class >= Const.VehicleClassCount then return nil end

    return class
end

--- The same question with BOTH inputs: the class according to the client and
--- the type according to the server. Meant for the server, which can only
--- determine the second itself.
---
--- The reason: an add-on motorbike may report 'GetVehicleType() ==
--- "automobile"' server-side while the client correctly sees it as class 8.
--- The bike lift ('classes = { 8 }') would reject it although the client let
--- it through.
---
--- The class comes from the client and is therefore not trustworthy. It may
--- only STEP IN here, never contradict:
---
---   * If the server says yes, that settles it - the class is not even looked
---     at.
---   * If the server says no, it only counts for 'automobile'. That is the
---     catch-all of 'GetVehicleType' (see SERVER_TYPES): anything the server
---     cannot classify - a misconfigured add-on for example - ends up there.
---     For 'bike', 'boat', 'heli' and the others the server KNOWS something,
---     and then it wins.
---
--- What remains is exactly one direction in which a forged value can act: put
--- a vehicle on the bike lift that does not belong there (every other lift
--- takes 'automobile' anyway). That is acceptable - it only decides which
--- vehicle stands on which lift, costs nothing, grants no rights or items, and
--- only a mechanic on duty at this workshop can send it anyway
--- (server/workshop/stations.lua, 'operator'). The opposite way - a real
--- motorbike onto a car lift by false claim - is closed, because the server
--- sees 'bike' there and wins.
function Classes.stationAcceptsReported(station, vehicleType, claimedClass)
    if Classes.stationAcceptsType(station, vehicleType) then return true end

    if vehicleType ~= 'automobile' then return false end

    local class = reportedClass(claimedClass)
    if not class then return false end

    return Classes.stationAccepts(station, class)
end

function Classes.serviceAllowsClass(service, vehicleClass)
    if not service.classes then return true end

    for _, allowed in ipairs(service.classes) do
        if allowed == vehicleClass then return true end
    end
    return false
end

function Classes.workshopsFor(vehicleClass, kind)
    local matching = {}

    for id, workshop in pairs(Config.Workshops) do
        local kindMatches = Const.KindMatches(workshop.kind, kind)
        if kindMatches and Classes.workshopAccepts(id, vehicleClass) then
            matching[#matching + 1] = id
        end
    end
    return matching
end

function Classes.factor(vehicleClass)
    return Config.Pricing.classFactor[vehicleClass] or 1.0
end

function Classes.wearFactor(vehicleClass)
    return Config.Wear.classFactor[vehicleClass] or 1.0
end
