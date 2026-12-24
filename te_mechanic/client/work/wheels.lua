Wheels = {}

-- A wheel change is five handgrips, not one progress bar: unbolt, take the
-- wheel off, break the tyre off the rim, fit the new one, bolt it back on.
-- Which prop is in the mechanic's hands says where in that sequence he is.

-- Which wheel belongs to which zone (Config.Work). GTA counts
-- 0 front left, 1 front right, 2 rear left, 3 rear right.
--
-- Fixed offsets (±1.1 across, ±1.4 along) only fit a mid-size car: on a
-- Sandking they sat inside the underbody, on a Blista far beside the car. The
-- zones use the bones 'wheel_lf' and siblings and so fit every model.
local WHEEL_ZONES = {
    [0] = 'wheel_fl',
    [1] = 'wheel_fr',
    [2] = 'wheel_rl',
    [3] = 'wheel_rr',
}

-- Fallback when Config.Work is switched off (Config.Work.enabled) or a
-- model has no wheel bones.
local WHEEL_OFFSETS = {
    [0] = vector3(-1.1, 1.4, -0.3),
    [1] = vector3(1.1, 1.4, -0.3),
    [2] = vector3(-1.1, -1.4, -0.3),
    [3] = vector3(1.1, -1.4, -0.3),
}

local carried = nil

-- Which wheels are currently off, and how they sat before. The layout of an
-- entry is described further down, at 'marksOf'.
local detached = {}

local function wheelSpot(vehicle, index)
    local spot = WorkSpot.forZone(vehicle, WHEEL_ZONES[index])
    if spot then return spot end

    local offset = WHEEL_OFFSETS[index] or vector3(0.0, 0.0, 0.0)
    return GetOffsetFromEntityInWorldCoords(vehicle, offset.x, offset.y, offset.z)
end

local function detachProp()
    if not carried then return end

    DeleteEntity(carried)
    carried = nil
end

--- Puts one of the three wheel props in the mechanic's hands, replacing
--- whatever he held before.
local function holdPart(part)
    detachProp()

    -- An entry may be a string (just the model) or a table with its own hold
    -- position. Without one, the shared one from 'Config.Carry.presets.wheel' applies.
    local entry = Config.Wheels.props[part] or Config.Wheels.props.complete
    local own = type(entry) == 'table' and entry or nil

    local model = joaat(own and own.model or entry)
    if not TE.requestModel(model, 3000) then return false end

    local preset = Config.Carry.presets.wheel
    local pos = (own and own.pos) or preset.pos
    local rot = (own and own.rot) or preset.rot
    local bone = (own and own.bone) or preset.bone or Config.Carry.defaultBone

    local ped = PlayerPedId()

    carried = CreateObject(model, GetEntityCoords(ped), true, true, false)

    AttachEntityToEntity(carried, ped,
        GetPedBoneIndex(ped, bone),
        pos.x, pos.y, pos.z,
        rot.x, rot.y, rot.z,
        true, true, false, true, 1, true)

    SetModelAsNoLongerNeeded(model)
    return true
end

-- The wheel is moved out of sight, not broken off. BreakOffVehicleWheel with
-- deleteWheel really does delete it, and GTA has no native that puts one back -
-- setting the wheel health afterwards was a hope, not a fix, and it left
-- customers driving away on three wheels.
--
-- Sliding it to the centre of the axle hides it inside the bodywork and is a
-- single number to undo, which is what taking a wheel off looks like anyway:
-- it is somewhere else, not gone.
-- Two numbers hide a wheel, and both are read off the car first so putting it
-- back is writing the same numbers again: slid to the centre of the axle it
-- disappears sideways, tipped onto its side it stops sticking out below.
--
-- The key is the vehicle AND the wheel. Keyed by wheel index alone, the
-- measured values were shared between cars (every car has a wheel 0): working
-- on two cars in a row wrote back to one what was measured on the other.
--
-- An entry is
--   { netId = .., model = .., taken = .., wheels = { [index] = {offset, rotation} } }

--- The marks by which a vehicle can be recognised later.
---
--- 'DoesEntityExist' alone does NOT guard against reused handles, because a
--- recycled handle does exist. The network id detects the swap, but a purely
--- local vehicle has none, and then only the existence check would remain. So
--- the model is checked too: not proof, but it catches most mix-ups and costs
--- nothing.
local function marksOf(vehicle)
    if not DoesEntityExist(vehicle) then return nil, nil end

    local id = nil

    if NetworkGetEntityIsNetworked(vehicle) then
        local net = NetworkGetNetworkIdFromEntity(vehicle)
        if net ~= 0 then id = net end
    end

    return id, GetEntityModel(vehicle)
end

--- Does this handle still point to the car the marks were taken from?
---
--- The model must match. The network id only when BOTH sides have one:
--- 'NetworkGetEntityIsNetworked' can read 'false' for a single frame, and the
--- car would suddenly count as a different one, leaving its removed wheel lying
--- flat forever.
local function sameVehicle(vehicle, marks)
    if not marks or marks.model == nil then return false end

    local netId, model = marksOf(vehicle)
    if model == nil or model ~= marks.model then return false end

    return marks.netId == nil or netId == nil or netId == marks.netId
end

--- Records the marks of a vehicle so it can be recognised later.
---
--- The work flow takes them once before the first handgrip and passes them on
--- to 'repairWheel'.
function Wheels.identityOf(vehicle)
    local netId, model = marksOf(vehicle)
    if model == nil then return nil end

    return { netId = netId, model = model }
end

--- The entry for a vehicle.
---
--- The second return value 'stale' says WHY there is none: 'true' means there
--- was one, but it belongs to another car, and then the caller must not touch
--- this vehicle at all. Without this distinction a missing entry could not be
--- told apart from a foreign one, and 'putWheelBack' would have moved the wheel
--- of a total stranger's car.
---
--- CAUTION: 'stale' is reported only ONCE; the call that reports it removes the
--- entry right away. Anyone asking afterwards gets 'no entry'. That is why
--- 'repairWheel' carries its own proof ('sameVehicle') and does not rely on
--- this flag.
local function entryFor(vehicle)
    local entry = detached[vehicle]
    if not entry then return nil, false end

    if not sameVehicle(vehicle, entry) then
        detached[vehicle] = nil
        return nil, true
    end

    return entry, false
end

local function takenWheels(vehicle)
    local entry = entryFor(vehicle)

    if not entry then
        local netId, model = marksOf(vehicle)
        entry = { netId = netId, model = model, taken = GetGameTimer(), wheels = {} }
        detached[vehicle] = entry
    end

    return entry.wheels
end

local function takeWheelOff(vehicle, index)
    if not Config.Wheels.detach then return end

    -- No vehicle, no marks, and an entry without marks would later match ANY car
    -- that inherits this handle. Better none at all.
    if not DoesEntityExist(vehicle) then return end

    local wheels = takenWheels(vehicle)

    -- Already off? Then do NOT measure again.
    --
    -- Otherwise the hidden position is recorded as the original value, and
    -- 'hiddenRotation' is a quarter turn. 'putWheelBack' would then bolt the wheel
    -- back on lying flat, permanently: the hold loop in client/vehicle/tuning.lua
    -- never touches a camber of 0, so it cannot remove the 90 degrees either.
    if wheels[index] then return end

    -- The wheel natives do nothing until the mod kit is active.
    SetVehicleModKit(vehicle, 0)

    wheels[index] = {
        offset   = GetVehicleWheelXOffset(vehicle, index),
        rotation = GetVehicleWheelYRotation(vehicle, index),
    }

    SetVehicleWheelXOffset(vehicle, index, Config.Wheels.hiddenOffset or 0.0)

    if Config.Wheels.hiddenRotation then
        SetVehicleWheelYRotation(vehicle, index, Config.Wheels.hiddenRotation)
    end
end

--- Is this wheel currently in the mechanic's hands?
---
--- The suspension hold loop asks this so it does not pull a removed wheel back
--- onto the car.
function Wheels.isDetached(vehicle, index)
    local entry = detached[vehicle]
    return entry ~= nil and entry.wheels[index] ~= nil
end

--- Resets the remembered original value of a wheel to stock.
---
--- Used by 'resetStancer' (client/vehicle/tuning.lua): if the suspension is
--- removed while a wheel is off, the reset sets the other three wheels to stock
--- and leaves the removed one alone. Without this call 'putWheelBack' would
--- write the old stance offset back to it right afterwards, and the car would
--- stand on three stock wheels and one stanced one until it respawns.
function Wheels.neutralise(vehicle)
    local entry = entryFor(vehicle)
    if not entry then return end

    for _, original in pairs(entry.wheels) do
        original.offset = 0.0
        original.rotation = 0.0
    end
end

--- How long an intermediate step at the wheel runs.
---
--- The duration of the service divided by the number of intermediate steps,
--- but never below 'Config.Wheels.minPhase'. An animation that breaks off after
--- a second and jumps to the next reads as a bug, not as work, and with four
--- wheels that shows four times.
local function phaseLength(duration, count)
    local minimum = (Config.Wheels or {}).minPhase or 0
    return math.max(math.floor((duration or 0) / count), minimum)
end

--- The tyre index for a wheel. See 'Const.TyreIndex': wheel natives and tyre
--- natives count differently.
local function tyreOf(vehicle, index)
    return Const.TyreIndex(index, GetVehicleNumberOfWheels(vehicle))
end

--- Repairs wheel and tyre. Call ONLY after a fully completed work step.
---
--- Deliberately separate from fitting: for the brake service the wheel has to
--- be back on the car before the last phase (otherwise the mechanic bolts into
--- thin air), but the repair only happens once that phase is through. Doing
--- both in one function meant cancelling during the last phase still gave the
--- repair, repeatable at will without paying.
--- 'marks' are the marks the caller took BEFORE the work ('Wheels.identityOf').
--- This cannot be checked through the entry: 'putWheelBack' removes it on the
--- way here, and after that "no entry" can no longer be told apart from
--- "foreign car". Without its own marks this function repaired the tyres of a
--- stranger's car whenever GTA reassigned the handle during the work.
local function repairWheel(vehicle, index, marks)
    if not sameVehicle(vehicle, marks) then return end

    SetVehicleModKit(vehicle, 0)
    SetVehicleWheelHealth(vehicle, index, 1000.0)

    -- 'SetVehicleWheelHealth' takes the WHEEL index, 'SetVehicleTyreFixed' the
    -- TYRE index, and at the rear they differ (Const.TyreIndex). Using the wheel
    -- index for both fixed tyres 2 and 3 (the middle axle of a six-wheeler, which
    -- the car does not have) and left the real rear tyres (4 and 5) flat.
    SetVehicleTyreFixed(vehicle, tyreOf(vehicle, index))
end

--- Repairs all four wheels, at the VERY END of the work.
---
--- 'marks' are the vehicle's marks, taken BEFORE the first handgrip
--- ('Wheels.identityOf'), so nothing happens to a handle GTA has reassigned
--- in the meantime.
---
--- Why at the end and not per wheel: the flow goes through the four wheels one
--- after the other, and repairing each finished wheel right away meant whoever
--- cancelled at the fourth wheel got three tyres for free, repeatable at will
--- without paying.
function Wheels.repairAll(vehicle, indices, marks)
    for _, index in ipairs(indices) do
        repairWheel(vehicle, index, marks)
    end
end

--- Puts a removed wheel back on the car.
---
--- Only undoes the hidden position; repairing is separate ('repairWheel'), so
--- cancelling during the last phase does not end in a free repair.
local function putWheelBack(vehicle, index)
    -- 'stale' means: there was an entry, but it belongs to another car. Then touch
    -- nothing here.
    local entry, stale = entryFor(vehicle)
    if stale then return end

    local wheels = entry and entry.wheels
    local original = wheels and wheels[index]

    -- No entry means nothing was ever hidden on this car
    -- ('Config.Wheels.detach = false'). Then there is nothing to undo.
    if not original then return end

    SetVehicleModKit(vehicle, 0)
    SetVehicleWheelXOffset(vehicle, index, original.offset)
    SetVehicleWheelYRotation(vehicle, index, original.rotation)

    wheels[index] = nil
    if next(wheels) == nil then detached[vehicle] = nil end
end

--- The last resort: put back everything that is still off.
---
--- Without repair. This function runs when a work step is cancelled and when
--- the resource stops; in both cases no work was finished.
function Wheels.restoreAll()
    for vehicle, entry in pairs(detached) do
        if DoesEntityExist(vehicle) then
            -- Collect the wheel numbers first, then fit: 'putWheelBack' removes its
            -- own entry, and iterating over the table while doing so is exactly the
            -- loop Lua does not guarantee.
            local indices = {}
            for index in pairs(entry.wheels) do indices[#indices + 1] = index end
            for _, index in ipairs(indices) do putWheelBack(vehicle, index) end
        end

        if detached[vehicle] then detached[vehicle] = nil end
    end
end

--- How long a wheel may be off at most before the sweeper puts it back on by
--- itself. The longest work on a wheel is far below this.
local STUCK_AFTER_MS = 120000

--- Cleans up what was left behind.
---
--- Every regular path through 'Wheels.brake' and 'Wheels.replace' puts the
--- wheel back, including every cancel. What no 'fail()' catches is a real
--- runtime error midway: the thread dies, 'abort()' never runs, and the entry
--- stays.
---
--- Two things happen then, and this pass helps against both:
---
---   The wheel stays hidden. 'isDetached' keeps reporting 'true', the suspension
---   hold loop never touches it again, and the customer drives off on three
---   wheels (visible on this client). So after 'STUCK_AFTER_MS' it is put back,
---   without repair: the work was not finished.
---
---   The vehicle disappears and the handle is reassigned. The check in
---   'entryFor' (network id and model) guards against that; here it is only
---   triggered regularly. The same pattern cleans up 'neonLit' and 'xenonLit'
---   in client/vehicle/tuning.lua, for the same reason.
function Wheels.sweep()
    local now = GetGameTimer()

    for vehicle in pairs(detached) do
        local live = entryFor(vehicle)

        if live and now - (live.taken or now) > STUCK_AFTER_MS then
            local indices = {}
            for index in pairs(live.wheels) do indices[#indices + 1] = index end

            -- Count what REALLY went back on, not what was attempted: if
            -- 'putWheelBack' recognises the entry as foreign at the first wheel,
            -- all others do nothing, and the log would still report the full count.
            local done = 0

            for _, index in ipairs(indices) do
                putWheelBack(vehicle, index)
                if not Wheels.isDetached(vehicle, index) then done = done + 1 end
            end

            if done > 0 then
                Log.debug('Wheel work: %d stuck wheel(s) put back on', done)
            end
        end
    end
end

-- Its own timer for this, as the fallback.
--
-- Normally the suspension scan triggers 'Wheels.sweep' much more often
-- (client/vehicle/tuning.lua, every two seconds). But that does not run when
-- 'Config.Tuning.enabled' is off, and then the wheel work would have no
-- sweeper. Cleanup belongs to the module that owns the table, so it has its
-- own slow timer here. 'sweep' is idempotent; running it twice costs nothing.
CreateThread(function()
    while true do
        Wait(30000)
        Wheels.sweep()
    end
end)

local function step(label, duration, vehicle, index)
    local anim = Carry.workAnim(vehicle, 'wheel')
    local release = Carry.holdStill()

    local done = Progress.run({
        duration = duration,
        label = label,
        disable = { move = true, car = true, combat = true },
        anim = { dict = anim.dict, clip = anim.clip },

        -- Turn towards the wheel he is working on. The vehicle centre would be
        -- about 40 degrees off here: at the front left wheel he looked diagonally
        -- at the passenger door.
        face = WorkSpot.partForZone(vehicle, WHEEL_ZONES[index]) or vehicle,
    })

    release()
    return done
end

--- Brake work on ONE wheel.
---
--- Brake pads are changed at every wheel, and every wheel has to come off for
--- it. Fitting the brake at a single spot (the front left wheel, where the mod
--- slot's zone points) silently gave it to the rest of the vehicle.
---
--- Not via 'Wheels.replace': that flow is a TYRE change (tyre off the rim, new
--- one on), which has nothing to do with a brake. Only the handgrips around it
--- are shared.
---
--- He already carries the part: he fetches the pads once from the shelf like
--- any other service (Carry.run) and walks round the four wheels with them.
--- So no prop of its own here; two attached parts would be one too many.
function Wheels.brake(vehicle, index, duration, tools)
    local coords = wheelSpot(vehicle, index)
    local position = L('wheels.position_' .. index)

    if not Carry.walkTo(coords, Config.Wheels.reach, L('wheels.go_to', position), true) then
        return false, 'carry.cancelled'
    end

    -- As with the wheel change, only the first wheel asks for the tool, and
    -- only once he stands in front of it.
    if tools then
        local ready, reason = tools()
        if not ready then return false, reason end
    end

    local phase = phaseLength(duration, 3)

    -- Cancel: the wheel goes back on the car, but nothing is repaired; the
    -- work was not finished.
    local function fail()
        putWheelBack(vehicle, index)
        Carry.holdTool('wrench')
        return false, 'carry.cancelled'
    end

    if not step(L('wheels.removing', position), phase, vehicle, index) then return fail() end

    takeWheelOff(vehicle, index)

    -- Both hands on the brake: the wrench goes away, the pads stay.
    Carry.dropTool()

    if not step(L('brakes.working', position), phase, vehicle, index) then return fail() end

    -- The wheel must go back on the car HERE: the last phase is bolting it on,
    -- and without a wheel the mechanic would bolt into thin air.
    -- The repair only comes afterwards: whoever cancels while bolting on has
    -- not finished the work.
    putWheelBack(vehicle, index)
    Carry.holdTool('wrench')

    if not step(L('wheels.fitting', position), phase, vehicle, index) then return fail() end

    -- The repair does NOT happen here but only once all four wheels are done
    -- ('Wheels.repairAll' from client/work/steps.lua). Otherwise a mechanic who
    -- cancels at the fourth wheel would have repaired three tyres for free.
    return true
end

-- Standing at the wheel is not a silent precondition: the mechanic is led to
-- each wheel in turn and told which one it is.
function Wheels.replace(vehicle, index, duration, tools, fetch)
    local coords = wheelSpot(vehicle, index)
    local position = L('wheels.position_' .. index)

    -- One trip to the shelf per wheel. Nobody carries four tyres around the car
    -- at once, so each wheel fetches its own, and that is why the wheel change
    -- is not part of the fetch walk the step flow does once up front.
    if fetch then
        local ok, reason = fetch()
        if not ok then return false, reason or 'carry.cancelled' end

        -- Put the carried part down: from here on the wheel props decide what is
        -- in his hand.
        Carry.drop()
    end

    -- Measured horizontally, not in 3D: the wheel change requires the lift, and
    -- raised to 1.6 m the height alone counted more than the reach of 1.5 m;
    -- the mechanic could then stand nowhere close enough.
    if not Carry.walkTo(coords, Config.Wheels.reach, L('wheels.go_to', position), true) then
        return false, 'carry.cancelled'
    end

    -- Only the first wheel asks for the tool, and only once he stands in front
    -- of it: the walk around the car is not work, and the far side of a long
    -- vehicle easily lies outside the cart's reach.
    --
    -- What 'tools' then checks is in client/work/steps.lua: first the tool cart,
    -- then the work spot. In this order, because fetching the cart pulls him
    -- away from the spot.
    if tools then
        local ready, reason = tools()
        if not ready then return false, reason end
    end

    local phase = phaseLength(duration, 5)

    -- As in the brake step: back on the car, but not repaired.
    local function fail()
        detachProp()
        putWheelBack(vehicle, index)
        Carry.holdTool('wrench')
        return false, 'carry.cancelled'
    end

    if not step(L('wheels.loosening', position), phase, vehicle, index) then return fail() end

    -- Off the car and into his hands: both need both hands, so the wrench goes.
    Carry.dropTool()

    if not step(L('wheels.removing', position), phase, vehicle, index) then return fail() end

    takeWheelOff(vehicle, index)
    holdPart('complete')

    if not step(L('wheels.stripping', position), phase, vehicle, index) then return fail() end
    holdPart('rim')

    if not step(L('wheels.mounting_tyre', position), phase, vehicle, index) then return fail() end
    holdPart('complete')

    if not step(L('wheels.fitting', position), phase, vehicle, index) then return fail() end

    detachProp()
    putWheelBack(vehicle, index)
    Carry.holdTool('wrench')

    -- For the repair see 'Wheels.brake': only once all four are done.
    return true
end

function Wheels.markers(vehicle)
    for index in pairs(WHEEL_ZONES) do
        local coords = wheelSpot(vehicle, index)
        DrawMarker(Config.Marker.type, coords.x, coords.y, coords.z,
            0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.25, 0.25, 0.25,
            Config.Marker.color.r, Config.Marker.color.g, Config.Marker.color.b,
            Config.Marker.color.a, false, false, 2, true, nil, nil, false)
    end
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    detachProp()
    Wheels.restoreAll()
end)
