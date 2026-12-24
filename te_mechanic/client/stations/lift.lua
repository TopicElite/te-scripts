Lift = {}

-- The height is shared as a target value, not as a movement. The server says
-- "this lift is at 1.2", every machine moves its own copy of the platform there,
-- so everyone sees the same thing without a position going over the network
-- twenty times a second.
--
-- Map props are client-local entities, which is why the state bag hangs on the
-- workshop and not on the prop. A platform that is meant to move is replaced
-- by our own object, because objects baked into an MLO sometimes refuse to be
-- moved at all, and they do it silently.
--
-- The vehicle is moved by whichever machine owns it. Everybody else sees that
-- through the normal entity sync; nobody has to agree on anything but the
-- number in the state bag.

local BAG = Const.StateBag.LIFT

local lifts = {}

local function stationsOf(workshopId)
    local workshop = Config.Workshops[workshopId]
    return workshop and workshop.stations or {}
end

local function liftEntry(key)
    if not lifts[key] then
        lifts[key] = { current = 0.0, target = 0.0, props = nil, moving = false }
    end
    return lifts[key]
end

local function basePosition(station)
    return vector3(station.coords.x, station.coords.y, station.coords.z)
end

-- The model may be given as a name or as a raw hash, because a prop picked out
-- of an existing map is often only known by its hash - see the /mechanic_prop
-- helper in client/stations/targets.lua.
local function modelHash(model)
    return type(model) == 'number' and model or joaat(model)
end

local function hideMapProp(station, model)
    local prop = station.prop
    if not prop or not prop.hideMap or not model then return end

    local base = basePosition(station)
    local existing = GetClosestObjectOfType(base.x, base.y, base.z,
        prop.radius or 3.0, model, false, false, false)

    if existing ~= 0 then
        SetEntityVisible(existing, false, false)
        SetEntityCollision(existing, false, false)
    end
end

-- Archetypes from our own stream folder are not registered the instant the
-- resource starts, so a single check is too early and reports a perfectly good
-- model as broken. Note that only IsModelValid is asked: IsModelInCdimage looks
-- in the GAME files and answers false for anything we stream ourselves.
local function waitForModel(hash, timeoutMs)
    if IsModelValid(hash) then return true end

    local deadline = GetGameTimer() + (timeoutMs or 15000)

    while GetGameTimer() < deadline do
        Wait(250)
        if IsModelValid(hash) then return true end
    end

    return false
end

-- The check exists because lib.requestModel raises on an unknown model, and a
-- raise inside the state handler would take the whole lift down over a cosmetic
-- detail.
--- A lift part may face the other way than the lift.
---
--- Otherwise the orientation comes from 'coords.w' and applies to both parts,
--- but that is aligned to the VEHICLE, not to the prop. A truck lift, for
--- example, needs its rails turned by 180 degrees while the frame and the
--- vehicle's standing spot stay where they are.
local function headingFor(station, offset)
    return ((station.coords.w or 0.0) + (offset or 0.0)) % 360.0
end

local function spawnAt(station, model, offsetZ, headingOffset)
    if not model then return nil end

    local hash = modelHash(model)

    if not waitForModel(hash) then
        Log.warn('Lift prop %s never became a valid model - is it in stream/ '
            .. 'and is its .ytyp declared in the fxmanifest? The lift keeps '
            .. 'working, it is only invisible', tostring(model))
        return nil
    end

    if not TE.requestModel(hash, 10000) then
        Log.debug('Lift prop %s could not be loaded in time',
            tostring(model))
        return nil
    end

    hideMapProp(station, hash)

    local base = basePosition(station)
    local object = CreateObjectNoOffset(hash, base.x, base.y, base.z + (offsetZ or 0.0),
        false, false, false)

    SetEntityHeading(object, headingFor(station, headingOffset))
    FreezeEntityPosition(object, true)
    SetEntityAsMissionEntity(object, true, true)
    SetModelAsNoLongerNeeded(hash)

    return object
end

-- ─────────────────────────────────────────────────────────────────────
-- THE INA LIFTS
--
-- A station with 'prop = { kind = ... }' builds its lift from several parts;
-- the geometry is in shared/liftkinds.lua. The base frame stands fixed on the
-- ground, everything movable hangs on it and is re-attached on every height
-- change, so the parts stay together even if one piece could not be loaded.
--
-- The height comes from the same state bag as for the old lifts, and the
-- controls are the same. Only what you see is new.
-- ─────────────────────────────────────────────────────────────────────

local function attach(child, parent, x, y, z, rx, ry, rz)
    if not child or not parent then return end
    if not DoesEntityExist(child) or not DoesEntityExist(parent) then return end

    AttachEntityToEntity(child, parent, 0, x, y, z, rx, ry, rz,
        false, false, true, false, 2, true)
end

--- The parts of a lift kind: slot in the table and model.
local function kindSlots(kind)
    local slots = {}

    if kind.carriage then slots[#slots + 1] = { 'carriage', kind.carriage } end

    for index in ipairs(kind.arms or {}) do
        slots[#slots + 1] = { 'arm' .. index, kind.arm }
    end

    for _, field in ipairs({ 'armA', 'armB', 'platform', 'console' }) do
        if kind[field] then slots[#slots + 1] = { field, kind[field] } end
    end

    return slots
end

local function createKindProps(station, kind, existing)
    local props = existing or {}
    local headingOffset = station.prop.headingOffset

    if not (props.base and DoesEntityExist(props.base)) then
        props.base = spawnAt(station, kind.base, 0.0, headingOffset)
    end

    if not props.base then return props end

    for _, slot in ipairs(kindSlots(kind)) do
        local name, model = slot[1], slot[2]

        if not (props[name] and DoesEntityExist(props[name])) then
            props[name] = spawnAt(station, model, 0.0, headingOffset)

            -- Frozen, it cannot be attached, and once attached, the attachment
            -- holds it in place.
            if props[name] then FreezeEntityPosition(props[name], false) end
        end
    end

    -- The scissor lift's control panel never moves; it is attached once.
    if props.console and kind.consoleOffset then
        local offset = kind.consoleOffset
        attach(props.console, props.base, offset.x, offset.y, offset.z,
            0.0, 0.0, kind.consoleHeading or 0.0)
    end

    return props
end

local function kindComplete(kind, props)
    if not (props.base and DoesEntityExist(props.base)) then return false end

    for _, slot in ipairs(kindSlots(kind)) do
        local object = props[slot[1]]
        if not (object and DoesEntityExist(object)) then return false end
    end

    return true
end

--- Set all movable parts to the current height.
local function poseKind(kind, entry)
    local props = entry.props
    local base = props and props.base
    if not base or not DoesEntityExist(base) then return end

    local height = math.max(0.0, math.min(entry.current or 0.0, kind.maxHeight))

    if kind.carriage then
        attach(props.carriage, base, 0.0, 0.0, height, 0.0, 0.0, 0.0)

        local swing = entry.swing or 0.0

        for index, arm in ipairs(kind.arms) do
            attach(props['arm' .. index], props.carriage, arm.x, arm.y, kind.armZ,
                0.0, 0.0, arm.park + (arm.work - arm.park) * swing)
        end
    elseif kind.armA then
        -- Both scissors rotate around the same point; the upper one sits higher
        -- by the lift height together with the platform. The angle follows from that.
        local ratio = (kind.zTop + height - kind.zBottom) / kind.armLength
        local angle = math.deg(math.asin(math.max(-1.0, math.min(1.0, ratio))))

        attach(props.armA, base, 0.0, kind.pinY, kind.zBottom, angle, 0.0, 0.0)
        attach(props.armB, base, 0.0, kind.pinY, kind.zTop + height, -angle, 0.0, 0.0)
        attach(props.platform, base, 0.0, 0.0, height, 0.0, 0.0, 0.0)
    else
        attach(props.platform, base, 0.0, 0.0, height, 0.0, 0.0, 0.0)
    end
end

--- Where the arms of the 2-post lift want to go right now: under the vehicle,
--- as soon as one is picked up or the lift is not all the way down.
local function swingTarget(entry)
    if entry.netId or (entry.current or 0.0) > 0.005 or (entry.target or 0.0) > 0.005 then
        return 1.0
    end

    return 0.0
end

local function propsComplete(station, props)
    if not props then return false end

    local kind = LiftKinds.of(station)
    if kind then return kindComplete(kind, props) end

    local prop = station.prop
    if prop.case and not (props.case and DoesEntityExist(props.case)) then return false end
    if prop.platform and not (props.platform and DoesEntityExist(props.platform)) then return false end

    return true
end

--- A lift is two objects: the case stays bolted to the floor, the platform is
--- the part that travels. Only the platform is moved - lifting the case as well
--- would raise the whole machine off the ground.
local function createProps(station, existing)
    local prop = station.prop
    if not prop then return nil end

    local kind = LiftKinds.of(station)
    if kind then return createKindProps(station, kind, existing) end

    local props = existing or {}

    if prop.case and not (props.case and DoesEntityExist(props.case)) then
        props.case = spawnAt(station, prop.case, prop.caseOffsetZ or 0.0,
            prop.caseHeadingOffset)
    end

    if prop.platform and not (props.platform and DoesEntityExist(props.platform)) then
        props.platform = spawnAt(station, prop.platform, prop.offsetZ or 0.0,
            prop.headingOffset)
    end

    return props
end

local function positionPlatform(station, entry)
    local kind = LiftKinds.of(station)
    if kind then return poseKind(kind, entry) end

    local platform = entry.props and entry.props.platform
    if not platform or not DoesEntityExist(platform) then return end

    local base = basePosition(station)
    SetEntityCoordsNoOffset(platform, base.x, base.y,
        base.z + (entry.current or 0.0) + (station.prop.offsetZ or 0.0), false, false, false)
end

local function vehicleOf(entry)
    if not entry.netId then return nil end
    if not NetworkDoesNetworkIdExist(entry.netId) then return nil end

    local vehicle = NetworkGetEntityFromNetworkId(entry.netId)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    -- And really THE vehicle, not just any one that inherited the net id.
    -- Without this line 'moveVehicle' could pull a stranger's car onto the
    -- lift; see 'Const.LiftHolds'.
    if not Const.LiftHolds(entry, vehicle) then return nil end

    return vehicle
end

-- How high the vehicle's origin sits above its tyres.
--
-- Measured at the wheels: wheel centre minus tyre radius is the contact point.
-- The bottom of the model box is not used because on tall off-roaders it lies
-- far below the tyres (20 cm and more): such a car standing on the scissor
-- lift's deck would count as "in front of it", and once picked up it would
-- float above the deck. Without a measurable wheel the model box remains the
-- fallback.
local WHEEL_BONES = { 'wheel_lf', 'wheel_rf', 'wheel_lr', 'wheel_rr' }

local function groundOffset(vehicle)
    local origin = GetEntityCoords(vehicle)
    local lowest = nil

    for index, name in ipairs(WHEEL_BONES) do
        local bone = GetEntityBoneIndexByName(vehicle, name)

        if bone and bone ~= -1 then
            local radius = GetVehicleWheelTireColliderSize(vehicle, index - 1)
            if not radius or radius < 0.05 then
                radius = GetVehicleWheelTireColliderSize(vehicle, 0)
            end

            if radius and radius >= 0.05 then
                local contact = GetWorldPositionOfEntityBone(vehicle, bone).z - radius
                if not lowest or contact < lowest then lowest = contact end
            end
        end
    end

    if lowest then return origin.z - lowest end

    local minimum = GetModelDimensions(GetEntityModel(vehicle))
    return -minimum.z
end

-- Only the machine that owns the vehicle moves it. Everyone else would fight
-- the entity sync and produce exactly the jitter this design avoids.
local function moveVehicle(entry, height)
    local vehicle = vehicleOf(entry)
    if not vehicle then return end

    if NetworkGetEntityOwner(vehicle) ~= PlayerId() then return end

    local base = entry.vehicleBase
    if not base then return end

    -- A car that left is not pulled back when the lift is lowered or emptied.
    if not Const.LiftNear(base, vehicle) then return end

    -- On a lift with a deck the wheels stand ON the deck, calculated from the
    -- model. The height measured when picking up is no good there: a truck
    -- that hung at an angle with one wheel on the rail or the frame would be
    -- held at exactly that height and float above the deck.
    local z = base.z

    -- Measured once per vehicle (see 'groundOffset'): when lifting, the wheels
    -- stay where they are, so a new measurement is not needed.
    if entry.deckZ then
        entry.groundOffset = entry.groundOffset or groundOffset(vehicle)
        z = entry.deckZ + entry.groundOffset
    end

    -- Set the heading EVERY time. Setting it only once when picking up, and only
    -- if control over the vehicle came within a second, left the vehicle as
    -- crooked as it was parked.
    if entry.heading then SetEntityHeading(vehicle, entry.heading) end

    SetEntityCoordsNoOffset(vehicle, base.x, base.y, z + height, false, false, false)
end

-- Driving onto a lift means ending up ON it: straightened out and lined up with
-- the platform, not left at whatever angle it was parked at.
local function alignVehicle(entry)
    local vehicle = vehicleOf(entry)
    if not vehicle then return end

    if NetworkGetEntityOwner(vehicle) ~= PlayerId() then
        NetworkRequestControlOfEntity(vehicle)

        local deadline = GetGameTimer() + 1000
        while NetworkGetEntityOwner(vehicle) ~= PlayerId() and GetGameTimer() < deadline do
            Wait(0)
        end
    end

    if entry.heading then SetEntityHeading(vehicle, entry.heading) end
    moveVehicle(entry, entry.current or 0.0)
end

local function animate(key, station)
    local entry = liftEntry(key)
    if entry.moving then return end

    entry.moving = true

    -- The 2-post lift swings in its arms first and then lifts, and lowers
    -- first before turning the arms away again. Without arms 'swinging' is
    -- always false and everything works as with the old lifts.
    local kind = LiftKinds.of(station)
    local arms = kind and kind.arms ~= nil
    local swingStep = arms and 0.05 / (kind.swingTime or 1.2) or 0.0

    local function swinging()
        return arms and math.abs((entry.swing or 0.0) - swingTarget(entry)) > 0.001
    end

    CreateThread(function()
        local stepSize = Config.Lift.speed * 0.05

        while math.abs(entry.current - entry.target) > 0.005 or swinging() do
            if swinging() then
                local want = swingTarget(entry)
                local swing = entry.swing or 0.0

                entry.swing = math.abs(want - swing) <= swingStep and want
                    or swing + (want > swing and swingStep or -swingStep)
            end

            -- Up only once the arms are under the car.
            --
            -- With the same tolerance as 'swinging' and NOT '>= 1.0': 24 steps of
            -- 0.05/1.2 add up to 0.9999999..., 'swinging' already reports "done",
            -- and the value never reaches exactly 1.0. The 2-post lifts would stay
            -- at 0.00 m and the automatic steps would abort after 15 s.
            local mayMove = not arms or (entry.swing or 0.0) >= 0.999
                or entry.target < entry.current

            if mayMove and math.abs(entry.current - entry.target) > 0.005 then
                local delta = entry.target - entry.current
                local move = math.min(math.abs(delta), stepSize) * (delta > 0 and 1 or -1)

                entry.current = entry.current + move
                moveVehicle(entry, entry.current)
            end

            positionPlatform(station, entry)
            Wait(50)
        end

        entry.current = entry.target
        positionPlatform(station, entry)
        moveVehicle(entry, entry.current)
        entry.moving = false
    end)
end

-- All lifts, looked up once.
--
-- 'stationFor' would otherwise loop over ALL workshops × all stations, for
-- every key on every height change anywhere on the map, on every machine. The
-- mapping never changes, so it is built once.
local stationIndex = nil

local function stationFor(key)
    if not stationIndex then
        stationIndex = {}

        for workshopId in pairs(Config.Workshops) do
            for index, station in ipairs(stationsOf(workshopId)) do
                if station.type == Const.Station.LIFT then
                    stationIndex[Const.LiftKey(workshopId, index)] = station
                end
            end
        end
    end

    return stationIndex[key]
end

local function applyState(state)
    for key, shared in pairs(state or {}) do
        if type(shared) == 'table' and type(shared.height) == 'number' then
            local station = stationFor(key)

            if station then
                local entry = liftEntry(key)
                local arrived = entry.netId ~= shared.netId

                entry.netId = shared.netId
                -- Everything as a FLOAT. Through the state bag '270.0' arrives as the
                -- integer 270, and a Lua integer passed to a native with a float
                -- parameter arrives as the wrong bit pattern, practically 0.
                -- 'SetEntityHeading(vehicle, 270)' turned a truck to 0 degrees, across
                -- the lift. Headings with decimals were never affected.
                entry.vehicleBase = shared.base and vector3(
                    (tonumber(shared.base.x) or 0) + 0.0,
                    (tonumber(shared.base.y) or 0) + 0.0,
                    (tonumber(shared.base.z) or 0) + 0.0) or nil
                entry.heading = tonumber(shared.heading) and (tonumber(shared.heading) + 0.0) or nil

                local kind = LiftKinds.of(station)
                if arrived then entry.groundOffset = nil end
                entry.deckZ = kind and (kind.deck or 0.0) > 0.0
                    and station.coords.z + kind.deck or nil

                -- TAKE OVER MODEL AND PLATE AS WELL.
                --
                -- Without these two lines the protection against recycled net ids on
                -- the client is ineffective. 'Const.LiftHolds' only checks both
                -- attributes IF they are on the entry; if they are missing, the entry
                -- deliberately stays valid so a restart does not clear all lifts. If
                -- 'applyState' copied only netId, base, heading and height, both
                -- attributes would stay nil, the leniency for old entries would become
                -- the rule instead of the exception, and 'vehicleOf' would return any
                -- vehicle that inherited the number.
                --
                -- The server writes them to the state bag (server/workshop/stations.lua,
                -- 'the SECOND ATTRIBUTE next to the net id'), and 'Stations.sweep' uses
                -- them; the client that actually MOVES the vehicle must read them too.
                --
                -- Otherwise 'alignVehicle' pulls a stranger's car, occupants included,
                -- onto the lift.
                entry.model = shared.model
                entry.plate = shared.plate

                entry.target = shared.height
                if not entry.props then entry.props = createProps(station) end

                local vehicle = vehicleOf(entry)
                if vehicle and Const.LiftNear(entry.vehicleBase, vehicle) then
                    SetVehicleUndriveable(vehicle, true)
                    FreezeEntityPosition(vehicle, true)
                end

                -- In its own thread: alignVehicle waits for entity ownership,
                -- and a state bag handler is no place to block.
                if arrived then CreateThread(function() alignVehicle(entry) end) end

                animate(key, station)
            end
        end
    end

    -- A lift that vanished from the state bag was released. The vehicle rides
    -- the platform down first and is only let go at the bottom - unfreezing it
    -- in mid-air would drop it.
    for key, entry in pairs(lifts) do
        if not (state or {})[key] and (entry.netId or entry.current > 0.005) then
            entry.target = 0.0

            local station = stationFor(key)
            if station then animate(key, station) end

            CreateThread(function()
                while entry.moving do Wait(50) end

                local vehicle = vehicleOf(entry)
                if vehicle then
                    FreezeEntityPosition(vehicle, false)
                    SetVehicleUndriveable(vehicle, false)
                end

                entry.netId = nil
                entry.vehicleBase = nil

                -- Only now may the arms of the 2-post lift swing aside again: while
                -- 'netId' was set, 'swingTarget' kept them under the car.
                if station then animate(key, station) end
            end)
        end
    end
end

function Lift.heightAt(workshopId, index)
    local entry = lifts[Const.LiftKey(workshopId, index)]
    return entry and entry.current or 0.0
end

function Lift.vehicleOn(workshopId, index)
    local state = GlobalState[BAG] or {}
    local key = Const.LiftKey(workshopId, index)
    local shared = state[key]
    if not shared or not shared.netId then return nil end

    -- The same three questions as the server ('isLoaded' in server/workshop/stations.lua): right car, marked, still here.
    local vehicle = vehicleOf(shared)
    if not vehicle or Lift.carrying(vehicle) ~= key or not Const.LiftNear(shared.base, vehicle) then return nil end

    return vehicle
end

--- Which lift a vehicle is standing on, read off the vehicle itself.
function Lift.carrying(vehicle)
    if not vehicle or vehicle == 0 then return nil end

    local key = Entity(vehicle).state[BAG]
    return type(key) == 'string' and key or nil
end

--- The station index behind a lift key, but only if it belongs to this
--- workshop - a vehicle parked on a competitor's lift is not our business.
function Lift.indexOf(key, workshopId)
    local workshop, index = key:match('^(.+)_(%d+)$')
    if not workshop or workshop ~= workshopId then return nil end

    return tonumber(index)
end

--- Waits until the platform has actually arrived. The height is a target value,
--- so asking for it and starting to work in the same breath would have the
--- mechanic under a car that is still on its way up.
---
--- In BOTH directions: waiting only for '>= target' would report every
--- lowering as done right away, while the lift is still moving and the
--- mechanic is already at the job. Since there are steps that go down
--- (engine, see Config.Lift.zoneHeights), the distance to the target counts.
function Lift.waitForHeight(workshopId, index, height, timeoutMs)
    local deadline = GetGameTimer() + (timeoutMs or 15000)

    -- To what the lift can do. The scissor lift ends at 1.5 m and the server
    -- caps there (LiftKinds.maxHeight); waiting for 1.6 would mean waiting
    -- fifteen seconds for something that never comes.
    local station = stationsOf(workshopId)[index]
    if station then height = math.min(height, LiftKinds.maxHeight(station)) end

    while math.abs(Lift.heightAt(workshopId, index) - height) > 0.02 do
        if GetGameTimer() > deadline then
            Log.debug('Lift %s/%s did not reach %.2f m, stands at %.2f m',
                workshopId, tostring(index), height, Lift.heightAt(workshopId, index))
            return false
        end

        Wait(100)
    end

    return true
end

function Lift.isRaised(vehicle, minimum)
    local key = Lift.carrying(vehicle)
    if not key then return false end

    local entry = lifts[key]
    return entry ~= nil and entry.current >= (minimum or 0.1) - 0.01
end

function Lift.place(workshopId, index, vehicle)
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        Log.debug('Lift %s/%s: pick-up refused, mechanic is sitting in the vehicle',
            workshopId, tostring(index))
        return false, 'lift.leave_vehicle'
    end

    -- Asked here as well as on the server, and asked more precisely: only the
    -- client has GetVehicleClass, so a lift restricted to a specific class is
    -- enforced exactly here. The server repeats the question in the coarser
    -- terms it can see - this half is comfort, that half is the rule.
    local station = stationsOf(workshopId)[index]

    local vehicleClass = GetVehicleClass(vehicle)

    if station and not Classes.stationAccepts(station, vehicleClass) then
        -- Two cases, two messages: whoever stands at the car lift with a
        -- motorcycle should not have to guess where to take it.
        if vehicleClass == Classes.BIKE_CLASS then
            return false, 'lift.bike_lift_only'
        end

        return false, 'lift.no_bike_lift'
    end

    -- On a lift with a deck the vehicle does NOT have to be driven up first.
    -- A check "is it already on top?" would reject every attempt, because the
    -- bottom edge always reads as ground height, even on the deck. That check
    -- dates from when the height at pick-up was the base height, which it no
    -- longer is: 'moveVehicle' puts the wheels on lifts with a deck at 'deckZ',
    -- and the spot is the station's (Stations.place). So a car in front of the
    -- ramp ends up correctly on the deck.
    local kind = station and LiftKinds.of(station)

    if kind and (kind.deck or 0.0) > 0.0 then
        local bottom = GetEntityCoords(vehicle).z - groundOffset(vehicle)

        Log.debug('Lift %s/%s: pick-up onto the deck (bottom edge %.2f, ground %.2f)',
            workshopId, tostring(index), bottom, station.coords.z)
    end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    if not netId or netId == 0 then return false, 'general.vehicle_not_found' end

    -- The class is sent along: the server has no 'GetVehicleClass' and sees
    -- only 'automobile' for a misconfigured add-on motorcycle, so it would
    -- reject a motorcycle that already passed up here. What the server does
    -- with it and why that is acceptable is described at
    -- 'Classes.stationAcceptsReported' (shared/classes.lua).
    local response = TE.callback.await('te_mechanic:liftPlace', index, netId, vehicleClass)
    if not response or not response.ok then
        Log.debug('Lift %s/%s: pick-up refused - %s', workshopId, tostring(index),
            tostring(response and response.reason or 'no response'))
        return false, response and response.reason or 'general.internal_error'
    end

    Log.debug('Lift %s/%s picked up %s', workshopId, tostring(index), tostring(netId))
    return true
end

function Lift.setHeight(workshopId, index, height)
    local response = TE.callback.await('te_mechanic:liftHeight', index, height)

    if not response or not response.ok then
        Log.debug('Lift %s/%s: height %.2f refused - %s', workshopId, tostring(index),
            height, tostring(response and response.reason or 'no response'))
        return false, response and response.reason or 'general.internal_error'
    end

    Log.debug('Lift %s/%s moving to %.2f m', workshopId, tostring(index), height)
    return true, response.height
end

function Lift.raise(workshopId, index)
    return Lift.setHeight(workshopId, index,
        Lift.heightAt(workshopId, index) + Config.Lift.step)
end

function Lift.lower(workshopId, index)
    return Lift.setHeight(workshopId, index,
        Lift.heightAt(workshopId, index) - Config.Lift.step)
end

function Lift.release(workshopId, index)
    local response = TE.callback.await('te_mechanic:liftRelease', index)
    if not response or not response.ok then
        return false, response and response.reason or 'general.internal_error'
    end

    return true
end

--- Working height for a step, so the mechanic does not have to guess.
---
--- Three levels, from the most specific to the most general:
---
---   1. 'workHeights'  per service: the exception, when a single job is out
---                     of line.
---   2. 'zoneHeights'  per zone: the rule. Where the part sits is already in
---                     Config.Work, and the height follows from it:
---                     underbody high, engine bay all the way down.
---   3. 'defaultWorkHeight'
---
--- Checking for 0.0 would be wrong here: it is a valid working height (fully
--- lowered), and in Lua it is truthy, hence '~= nil' and not 'or'.
function Lift.heightFor(serviceId)
    local explicit = Config.Lift.workHeights[serviceId]
    if explicit ~= nil then return explicit end

    -- Through the same zone as standing spot and posture. Query 'WorkSpot'
    -- instead of assuming it: this file loads before client/work/workspot.lua.
    if WorkSpot and Pricing then
        local zone = WorkSpot.zoneFor(Pricing.findService(serviceId), serviceId)
        local byZone = zone and (Config.Lift.zoneHeights or {})[zone]

        if byZone ~= nil then return byZone end
    end

    return Config.Lift.defaultWorkHeight
end

AddStateBagChangeHandler(BAG, 'global', function(_, _, value)
    if type(value) ~= 'table' then return end
    applyState(value)
end)

local function forEachLift(handler)
    for workshopId in pairs(Config.Workshops) do
        for index, station in ipairs(stationsOf(workshopId)) do
            if station.type == Const.Station.LIFT and station.prop then
                handler(Const.LiftKey(workshopId, index), station, workshopId)
            end
        end
    end
end

-- Over ALL parts, not just case and platform: an INA lift has up to six,
-- and each of them would otherwise have been deleted as a leftover.
local function isOwnProp(object)
    for _, entry in pairs(lifts) do
        for _, own in pairs(entry.props or {}) do
            if own == object then return true end
        end
    end

    return false
end

-- A restart that did not get to clean up leaves its platforms standing. They are
-- local objects, so nobody else clears them either - the next start would put a
-- second lift inside the first.
--
-- Skipped when hideMap is set: there the object at those coordinates belongs to
-- the map, and deleting somebody else's scenery is not our business.
local function removeStrays(station)
    if station.prop.hideMap then return end

    local base = basePosition(station)
    local radius = (station.prop.radius or 3.0) + Config.Lift.maxHeight
    local models = {}
    local kind = LiftKinds.of(station)
    local names = kind and LiftKinds.models(kind) or { station.prop.case, station.prop.platform }

    for _, model in pairs(names) do
        models[modelHash(model)] = true
    end

    for _, object in pairs(GetGamePool('CObject')) do
        if models[GetEntityModel(object)] and not isOwnProp(object)
            and #(base - GetEntityCoords(object)) <= radius
        then
            SetEntityAsMissionEntity(object, true, true)
            DeleteObject(object)
        end
    end
end

-- The platform belongs to the workshop, not to the job: it stands there whether
-- a car is on it or not. Creating it only on first use would mean the lift pops
-- into existence the moment somebody drives up.
--- Set up the lifts that are close enough.
---
--- Creating ALL lifts of ALL workshops at start without a distance check
--- contradicts the reasoning client/stations/decor.lua gives for exactly the
--- same problem: a prop created in an unloaded part of the map does not
--- survive there reliably. With any number of workshops the cost would also
--- grow with the config.
local function createPlatforms()
    local origin = GetEntityCoords(PlayerPedId())
    local range = Config.Decor and Config.Decor.spawnDistance or 150.0
    local built = 0

    forEachLift(function(key, station, workshopId)
        local entry = liftEntry(key)

        if not propsComplete(station, entry.props) and station.coords
            and #(origin - basePosition(station)) <= range
            and StationGround.ready(workshopId)
        then
            removeStrays(station)
            entry.props = createProps(station, entry.props)
            positionPlatform(station, entry)
            built = built + 1
        end
    end)

    return built
end

local function removePlatforms()
    for _, entry in pairs(lifts) do
        for slot, object in pairs(entry.props or {}) do
            if DoesEntityExist(object) then
                SetEntityAsMissionEntity(object, true, true)
                DeleteObject(object)
            end
            entry.props[slot] = nil
        end
        entry.props = nil
    end
end

local function reportLifts()
    local ped = PlayerPedId()
    local origin = GetEntityCoords(ped)
    local models = {}

    print(('[te_mechanic] Player at vector3(%.4f, %.4f, %.4f), interior %d')
        :format(origin.x, origin.y, origin.z, GetInteriorFromEntity(ped)))

    forEachLift(function(key, station)
        local entry = lifts[key] or {}
        local props = entry.props or {}
        local base = basePosition(station)

        print(('  %s: %.1f m away, height %.2f, interior at standing spot %d'):format(
            key, #(origin - base), entry.current or 0.0,
            GetInteriorAtCoords(base.x, base.y, base.z)))

        -- The INA lifts have other parts than case and platform.
        local kind = LiftKinds.of(station)
        local slots = { { 'case', station.prop.case }, { 'platform', station.prop.platform } }

        if kind then
            slots = { { 'base', kind.base } }
            for _, slot in ipairs(kindSlots(kind)) do slots[#slots + 1] = slot end
        end

        for _, pair in ipairs(slots) do
            local slot, model = pair[1], pair[2]

            if model then
                models[modelHash(model)] = model
                local object = props[slot]

                if object and DoesEntityExist(object) then
                    local position = GetEntityCoords(object)

                    print(('    %-8s %s: handle %d, %.2f m from standing spot, visible %s, interior %d'):format(
                        slot, tostring(model), object, #(base - position),
                        tostring(IsEntityVisible(object)), GetInteriorFromEntity(object)))
                else
                    print(('    %-8s %s: NO OBJECT, model %s'):format(
                        slot, tostring(model),
                        IsModelValid(modelHash(model)) and 'valid' or 'INVALID'))
                end
            end
        end
    end)

    for _, object in pairs(GetGamePool('CObject')) do
        local model = models[GetEntityModel(object)]

        if model then
            local position = GetEntityCoords(object)
            local distance = #(origin - position)

            if distance <= 40.0 then
                print(('  in pool: %s handle %d at vector3(%.4f, %.4f, %.4f), %.1f m away, visible %s'):format(
                    tostring(model), object, position.x, position.y, position.z,
                    distance, tostring(IsEntityVisible(object))))
            end
        end
    end
end

-- On a fresh join this handler runs while the game is still on the loading
-- screen. Objects created there are dropped again, so the platforms wait for
-- the session to be live.
AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    if Config.Debug then Command('mechanic_lifts', reportLifts) end

    CreateThread(function()
        while not NetworkIsSessionStarted() or not DoesEntityExist(PlayerPedId()) do
            Wait(500)
        end

        createPlatforms()
        applyState(GlobalState[BAG])

        -- Keep filling in while a lift is missing or one of its two halves has
        -- vanished. Whoever drives to a workshop should find it there, and
        -- whoever never goes there does not pay for the props.
        while true do
            Wait(5000)

            if createPlatforms() > 0 then applyState(GlobalState[BAG]) end
        end
    end)
end)

--- Release a vehicle from the lift: unfreeze it and make it drivable again.
local function releaseVehicle(vehicle, base)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end

    -- First back to the height at which it was picked up. The platform is
    -- already gone at stop, and a car falling from two metres takes damage,
    -- which the customer then holds against the workshop.
    if base then
        SetEntityCoordsNoOffset(vehicle, base.x, base.y, base.z, false, false, false)
    end

    FreezeEntityPosition(vehicle, false)
    SetVehicleUndriveable(vehicle, false)
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    removePlatforms()

    local freed = {}

    for _, entry in pairs(lifts) do
        local vehicle = vehicleOf(entry)

        if vehicle then
            releaseVehicle(vehicle, entry.vehicleBase)
            freed[vehicle] = true
        end
    end

    -- And the same again over the vehicle pool.
    --
    -- 'lifts' alone is not enough: the table is empty if the state bag has
    -- already lost the entry or the entity was not streamed at the wrong
    -- moment. Then exactly the vehicle that stood on the lift would stay
    -- frozen, and since nobody knows after the restart that it ever stood
    -- there, nobody unfreezes it either. That is how vehicles end up that can
    -- no longer be moved.
    --
    -- The state bag hangs on the VEHICLE and is still there, so it is the more
    -- reliable source.
    for _, vehicle in pairs(GetGamePool('CVehicle')) do
        if not freed[vehicle] and Lift.carrying(vehicle) then
            releaseVehicle(vehicle, nil)
        end
    end
end)
