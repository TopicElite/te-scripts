-- Station heights come from the floor in game, not from a typed z: a config point may be the floor or a player's
-- standing height, and a workshop moved by its anchor has one z for every point. Lifts, dyno, paint booth and decor
-- of a workshop are only built once its points are measured, so props, the vehicle on the lift and the work spots
-- all use the same height.
--
-- Far from the player no collision is loaded and every probe misses: a workshop waits until somebody comes near.
-- Near the workshop the map may still be streaming in, so the config height is only taken after SETTLE_WAIT_MS inside
-- SETTLE_RANGE without a floor for every point: a workshop built once stays at its height for the whole session.
--
-- A large station on a sloping floor (truck lift, paint booth, dyno) is measured at its centre and at the four
-- corners of its model and takes the highest of them: on the centre height the uphill corners sank into the ground,
-- and a vehicle on a platform that is partly under the floor collides with the floor instead of the platform. The
-- downhill side then stands a little above the floor, which a lift on its feet does in reality too.

StationGround = {}

local MEASURE_RANGE = 150.0
local SETTLE_RANGE = 30.0
local SETTLE_WAIT_MS = 15000

local settled = {}   -- [workshopId] = true
local nearSince = {}   -- [workshopId] = game timer when the player came inside SETTLE_RANGE
local grounded = setmetatable({}, { __mode = 'k' })   -- [table holding the point] = { [key] = true }

--- One measurement, no waiting (te_bridge imports/ground.lua: map, interiors and props as floors). Only a floor
--- that was really found counts; its guess without one would sink every station by a metre.
local function measure(x, y, z)
    local foot, found = TE.ground.find(x, y, z)
    return found and foot or nil
end

--- The model whose outline a station covers, or nil for stations without a prop of their own.
local function footprintModel(station)
    if station.type == Const.Station.LIFT then
        local kind = LiftKinds.of(station)
        return kind and kind.base or (station.prop and station.prop.case)
    elseif station.type == Const.Station.PAINTBOOTH then
        local decor = Config.Decor and Config.Decor.station and Config.Decor.station.paintbooth
        return decor and decor.model
    elseif station.type == Const.Station.DYNO then
        return Config.Models.mech_dyno_base
    end
    return nil
end

--- The corners of the station's model around the point, or nil while the model is not loaded yet.
local function corners(station, c)
    local model = footprintModel(station)
    if not model then return {} end

    local hash = type(model) == 'number' and model or joaat(model)
    if not IsModelInCdimage(hash) then return {} end
    if not HasModelLoaded(hash) then
        RequestModel(hash)
        return nil
    end

    local min, max = GetModelDimensions(hash)
    local heading = math.rad((c.w or 0.0) + (station.prop and station.prop.headingOffset or 0.0))
    local cos, sin = math.cos(heading), math.sin(heading)
    local list = {}
    for _, corner in ipairs({ { min.x, min.y }, { max.x, min.y }, { max.x, max.y }, { min.x, max.y } }) do
        local x, y = corner[1], corner[2]
        list[#list + 1] = { c.x + x * cos - y * sin, c.y + x * sin + y * cos }
    end
    return list
end

--- The floor under a station: the highest of centre and corners, nil until all of them have one.
local function measureStation(station, c)
    local foot = measure(c.x, c.y, c.z)
    if not foot then return nil end

    local outline = corners(station, c)
    if not outline then return nil end

    local low = foot
    for _, corner in ipairs(outline) do
        local height = measure(corner[1], corner[2], c.z)
        if not height then return nil end
        foot = math.max(foot, height)
        low = math.min(low, height)
    end

    if foot - low > 0.05 then
        Log.debug('Station %s at %.1f, %.1f: floor %.2f to %.2f, built on %.2f',
            tostring(station.type), c.x, c.y, low, foot, foot)
    end
    return foot
end

--- The points of a workshop whose height something is built on: stations and tool cart spots.
local function points(workshop)
    local list = {}
    for _, station in ipairs(workshop.stations or {}) do
        if station.coords then list[#list + 1] = { owner = station, key = 'coords', station = station } end
    end
    for index in ipairs(workshop.toolCarts or {}) do
        list[#list + 1] = { owner = workshop.toolCarts, key = index }
    end
    return list
end

local function nearest(workshop, origin)
    local best = math.huge
    for _, point in ipairs(points(workshop)) do
        local c = point.owner[point.key]
        best = math.min(best, #(origin - vector3(c.x, c.y, c.z)))
    end
    return best
end

--- Measures every point; true when all of them have a floor. A point keeps its config height until it has one.
local function settle(workshop, force)
    local all = true
    for _, point in ipairs(points(workshop)) do
        local c = point.owner[point.key]
        local done = grounded[point.owner] or {}
        grounded[point.owner] = done
        if not done[point.key] then
            local foot
            if point.station then foot = measureStation(point.station, c) else foot = measure(c.x, c.y, c.z) end
            if foot then
                point.owner[point.key] = type(c) == 'vector4' and vector4(c.x, c.y, foot, c.w) or vector3(c.x, c.y, foot)
                done[point.key] = true
            else
                all = false
            end
        end
    end
    return all or force
end

--- Whether the workshop may be built now. Measures it when the player is near enough.
function StationGround.ready(workshopId)
    if settled[workshopId] then return true end
    local workshop = Config.Workshops[workshopId]
    if not workshop then return false end

    local distance = nearest(workshop, GetEntityCoords(PlayerPedId()))
    if distance > MEASURE_RANGE then return false end

    local now = GetGameTimer()
    nearSince[workshopId] = distance <= SETTLE_RANGE and (nearSince[workshopId] or now) or nil
    local waited = nearSince[workshopId] and now - nearSince[workshopId] >= SETTLE_WAIT_MS

    if settle(workshop, waited) then
        settled[workshopId] = true
        Log.debug('Workshop %s: station heights measured', workshopId)
    end
    return settled[workshopId] == true
end
