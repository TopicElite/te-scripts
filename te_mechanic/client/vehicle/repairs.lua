Repairs = {}

-- What a repair service really does to the vehicle.
--
-- Without this the order completes, parts are booked out and the invoice goes
-- out, but the car leaves the workshop with the same shattered windows and the
-- same engine health.
--
-- GTA makes it hard in two places:
--
--   Windows, engine, body and deformation have their own natives. They are
--   clean, hit exactly what is meant and are wired up directly here.
--
--   Doors and headlights have NO way of being repaired individually. There is
--   only SetVehicleFixed, which repairs the whole vehicle. So everything else
--   that is broken is written down first and restored afterwards, everything
--   except the one part that was paid for.
--
-- **Two limits remain and are accepted deliberately.** Both go in the harmless
-- direction: the customer gets more than he paid for.
--
--   Deformation cannot be read and so cannot be restored. Whoever has a door
--   replaced gets the dents removed as well.
--
--   Doors and headlights know no "damaged but attached"; there is only fully
--   intact or torn off. So after a door repair ALL damaged doors are intact.
--
-- The alternative would be not being able to repair doors at all.

local function valid(vehicle)
    return vehicle and vehicle ~= 0 and DoesEntityExist(vehicle)
end

--- Which doors and lids this vehicle HAS at all.
---
--- Same trap as with the windows: a two-seater has no rear doors, yet the
--- Furia reported "3x affected".
---
--- 0 and 1 are the front doors, 2 and 3 the rear ones, 4 the bonnet, 5 the
--- boot. Bonnet and boot stay in deliberately: they can be torn off and then
--- need repairing, even though they are not doors.
-- Which bone belongs to which door.
--
-- 0/1 front, 2/3 rear, 4 the bonnet, 5 the tailgate. client/vehicle/carmenu.lua
-- uses the same names for the door buttons in the vehicle menu, where the
-- question "does this door exist at all?" was already solved correctly.
local DOOR_BONES = {
    [0] = 'door_dside_f', [1] = 'door_pside_f',
    [2] = 'door_dside_r', [3] = 'door_pside_r',
    [4] = 'bonnet',       [5] = 'boot',
}

--- The assumption when nothing better can be determined.
local function assumedDoors(vehicle)
    local list = { 0, 1, 4, 5 }

    if valid(vehicle)
        and GetVehicleModelNumberOfSeats(GetEntityModel(vehicle)) > 2
    then
        list[#list + 1] = 2
        list[#list + 1] = 3
    end

    return list
end

--- The doors this vehicle REALLY has.
---
--- Same story as with the windows, one assembly further: guessing the doors
--- from the seat count is not enough. 'IsVehicleDoorDamaged' reports a door
--- that does not exist as damaged anyway: the readout counts it, the customer
--- pays, and it can never be repaired, so the vehicle inspection kept failing
--- on "doors" for a flawless car.
---
--- The bone answers the question reliably, and the vehicle menu has long done
--- it that way for its door buttons.
function Repairs.doors(vehicle)
    if not valid(vehicle) then return assumedDoors(vehicle) end

    local found = {}

    for index = 0, 5 do
        local bone = DOOR_BONES[index]

        if bone and GetEntityBoneIndexByName(vehicle, bone) ~= -1 then
            found[#found + 1] = index
        end
    end

    -- No hit does not mean "vehicle without doors" but "the bones could not be
    -- read". Then better the old assumption than a list with nothing to repair:
    -- finding too little is the worse mistake, because then the mechanic does
    -- not see the damage.
    if #found == 0 then return assumedDoors(vehicle) end

    return found
end

--- Which windows this vehicle HAS at all.
---
--- 'IsVehicleWindowIntact' is not suitable for that, and assuming it is causes
--- two bugs:
---
--- A window the model does not have reports 'not intact', so the readout would
--- show "8x affected" on a car with six windows. And after 'SetVehicleFixed' the
--- same window reports 'intact'; concluding it was just repaired and smashing it
--- again would make a DOOR repair break every window.
---
--- 0 and 1 are the front side windows, 2 and 3 the rear ones, 6 the windscreen,
--- 7 the rear window; GTA practically never uses 4 and 5.
--- Rear side windows exist when there are rear seats.
--- The assumption when nothing better can be determined.
local function assumedWindows(vehicle)
    local list = { 0, 1, 6, 7 }

    if valid(vehicle)
        and GetVehicleModelNumberOfSeats(GetEntityModel(vehicle)) > 2
    then
        list[#list + 1] = 2
        list[#list + 1] = 3
    end

    return list
end

-- Determined once per model. The answer depends on the model, not on the
-- individual vehicle.
local windowsByModel = {}

--- Which windows this model REALLY has, measured, not guessed.
---
--- The test 'IsVehicleWindowIntact' cannot do alone: 'FixVehicleWindow' once,
--- then ask again. A real window is intact afterwards, a made-up one stays
--- 'not intact'. If it was broken before, it is smashed again right away, so the
--- vehicle's state stays untouched.
---
--- Why this is needed: assuming EVERY model has windows 0, 1, 6 and 7 breaks
--- models without 7. That window reports 'not intact' permanently, the readout
--- counts it as damage, the customer pays, and it is still there afterwards;
--- it can never be repaired.
local function probeWindows(vehicle)
    local found = {}

    for index = 0, 7 do
        if IsVehicleWindowIntact(vehicle, index) then
            found[#found + 1] = index
        else
            FixVehicleWindow(vehicle, index)

            if IsVehicleWindowIntact(vehicle, index) then
                found[#found + 1] = index

                -- Reset the state: it was broken, it stays broken. Otherwise merely
                -- reading would already repair the windows.
                SmashVehicleWindow(vehicle, index)
            end
        end
    end

    return found
end

function Repairs.windows(vehicle)
    if not valid(vehicle) then return assumedWindows(vehicle) end

    local model = GetEntityModel(vehicle)

    if IsThisModelABike(model) or IsThisModelABicycle(model) or IsThisModelAQuadbike(model) then
        return {}
    end

    local cached = windowsByModel[model]

    if not cached then
        cached = probeWindows(vehicle)

        -- Not a single hit does not mean "vehicle without windows" but "the test
        -- did not take effect", e.g. because this client has no control over the
        -- vehicle and 'FixVehicleWindow' only writes to the local copy. Then
        -- better the old assumption than a list with nothing to repair: finding
        -- too little is the worse mistake, because then the mechanic does not
        -- see the damage.
        if #cached == 0 then return assumedWindows(vehicle) end

        windowsByModel[model] = cached
    end

    -- A copy: callers must not be able to change the remembered list.
    local list = {}
    for i = 1, #cached do list[i] = cached[i] end

    return list
end

--- Everything about damage that can be read. Deformation is missing, see above.
local function capture(vehicle)
    local snapshot = {
        engine = GetVehicleEngineHealth(vehicle),
        body   = GetVehicleBodyHealth(vehicle),
        tank   = GetVehiclePetrolTankHealth(vehicle),
        windows = {},
        doors = {},
        tyres = {},
    }

    for _, index in ipairs(Repairs.windows(vehicle)) do
        if not IsVehicleWindowIntact(vehicle, index) then
            snapshot.windows[#snapshot.windows + 1] = index
        end
    end

    for _, index in ipairs(Repairs.doors(vehicle)) do
        if IsVehicleDoorDamaged(vehicle, index) then
            snapshot.doors[#snapshot.doors + 1] = index
        end
    end

    for index = 0, 7 do
        if IsVehicleTyreBurst(vehicle, index, false) then
            snapshot.tyres[#snapshot.tyres + 1] = {
                index = index,
                -- A tyre on the rim is a different state from one that is just flat.
                -- Without the distinction every burst tyre becomes rim damage on
                -- restore.
                onRim = IsVehicleTyreBurst(vehicle, index, true),
            }
        end
    end

    return snapshot
end

--- Re-applies the recorded damage, except for the one part that was just
--- replaced.
--- Re-applies the recorded damage, except for what was paid for.
---
--- 'paid' counts per kind how many units the customer paid for: with two paid
--- windows, two stay intact and the rest is smashed again.
local function restore(vehicle, snapshot, paid)
    SetVehicleEngineHealth(vehicle, snapshot.engine)
    SetVehicleBodyHealth(vehicle, snapshot.body)
    SetVehiclePetrolTankHealth(vehicle, snapshot.tank)

    -- The snapshot only contains windows the model has ('Repairs.windows'), so
    -- they are smashed again here without further checks. A check 'is it
    -- intact now?' was meant to tell real windows from made-up ones and did the
    -- exact opposite.
    local windows = paid.window or 0

    for _, index in ipairs(snapshot.windows) do
        if windows > 0 then
            windows = windows - 1
        else
            SmashVehicleWindow(vehicle, index)
        end
    end

    -- Doors are NOT broken again.
    --
    -- 'SetVehicleDoorBroken(vehicle, index, false)' is not "dent it again", it
    -- TEARS THE DOOR OFF: whoever had one door replaced got the car back with the
    -- other damaged doors lying on the ground. There is no native for "damaged
    -- but attached".
    --
    -- So after a door repair all damaged doors stay intact. The customer gets
    -- more than he paid for, which is the harmless direction, and the diagnosis
    -- simply finds no door damage afterwards.

    -- In the wheel step all tyres stay intact. After 'SetVehicleFixed' it can
    -- no longer be told which of them belonged to the missing wheel, and a wheel
    -- that is back on but flat would not be a finished step. The same deliberate
    -- generosity as with the doors above.
    if paid.tire then return end

    for _, tyre in ipairs(snapshot.tyres) do
        SetVehicleTyreBurst(vehicle, tyre.index, tyre.onRim, 1000.0)
    end
end

--- The parts that have their own way. They touch nothing except what they
--- are meant to.
local DIRECT = {
    engine = function(vehicle)
        SetVehicleEngineHealth(vehicle, 1000.0)
        SetVehicleUndriveable(vehicle, false)
        return true
    end,

    body = function(vehicle)
        SetVehicleBodyHealth(vehicle, 1000.0)
        SetVehiclePetrolTankHealth(vehicle, 1000.0)
        return true
    end,

    dents = function(vehicle)
        SetVehicleDeformationFixed(vehicle)
        return true
    end,

    -- Washing. Dirt in GTA is a value from 0 to 15; 'WashDecalsFromVehicle'
    -- also removes the dirt and impact decals. Paint, stickers and wraps stay
    -- untouched; they are not decals in this sense.
    dirt = function(vehicle)
        SetVehicleDirtLevel(vehicle, 0.0)
        WashDecalsFromVehicle(vehicle, 1.0)
        return true
    end,

    -- The suspension. A bent axle has no value of its own in GTA; what you
    -- notice is the state of the wheels: the vehicle pulls, the tyres are
    -- crooked, it no longer drives straight.
    --
    -- So "align axle" repairs the four wheels and leaves everything else alone.
    -- Without this the service did literally NOTHING (no 'restores', no core
    -- part in Config.Wear.coreParts, no 'resets').
    --
    -- Two loops and not one, because GTA counts two different ways: WHEEL health
    -- goes by wheel index (0 to 3 on a four-wheeler), the TYRE by tyre index
    -- (0/1 front, 4/5 rear, see Const.TyreIndex). Running both over 0 to 3
    -- aligned the axle but left both rear tyres flat.
    --
    -- The tyre loop runs to 7 instead of converting: 'SetVehicleTyreFixed' on a
    -- tyre the model does not have does nothing, the same reasoning as for
    -- 'Config.SelfRepair.maxTyreIndex'. That way a six-wheeler also gets its
    -- middle axle.
    axle = function(vehicle)
        for index = 0, 3 do
            SetVehicleWheelHealth(vehicle, index, 1000.0)
        end

        for index = 0, 7 do
            SetVehicleTyreFixed(vehicle, index)
        end

        return true
    end,

    -- Tyres go through the wheel change (client/work/wheels.lua) and never
    -- arrive here. The entry stays anyway so a call from elsewhere does not
    -- reach into nothing.
    tire = function(vehicle)
        for index = 0, 7 do
            if IsVehicleTyreBurst(vehicle, index, false) then
                SetVehicleTyreFixed(vehicle, index)
                return true
            end
        end
        return true
    end,
}

--- What is still to be repaired on this vehicle.
---
--- Doors, windows and headlights are NOT repaired in the step but queued here
--- and carried out in one go at the end of the order.
---
--- The reason is 'SetVehicleFixed': GTA has no way to repair a single door, so
--- the whole vehicle is repaired and everything else is broken again afterwards.
--- Per step that would be an intervention on the WHOLE vehicle, and each one a
--- chance to hit something nobody paid for, such as every window on a door
--- repair.
---
--- Once at the end is also more honest: the customer sees his vehicle in the
--- state he paid for, not intact in between and then dented again.
local queued = { vehicle = nil, paid = {} }

--- Queues one paid unit.
function Repairs.queue(vehicle, what, units)
    if queued.vehicle and queued.vehicle ~= vehicle then
        -- Another vehicle starts: finish the previous one first, otherwise its
        -- repair stays open forever.
        Repairs.flush()
    end

    queued.vehicle = vehicle
    queued.paid[what] = (queued.paid[what] or 0) + math.max(1, math.floor(tonumber(units) or 1))

    return true
end

--- Carries out everything queued. Returns whether there was anything to do.
function Repairs.applyPaid(vehicle, paid)
    if not vehicle or not valid(vehicle) or not next(paid) then return false end

    local snapshot = capture(vehicle)

    SetVehicleFixed(vehicle)
    SetVehicleDeformationFixed(vehicle)
    restore(vehicle, snapshot, paid)

    for what, count in pairs(paid) do
        Log.debug('Repaired at end of order: %s x%d', what, count)
    end

    return true
end

function Repairs.flush()
    local vehicle = queued.vehicle
    local paid = queued.paid
    queued.vehicle, queued.paid = nil, {}
    return Repairs.applyPaid(vehicle, paid)
end

--- The parts for which GTA knows no individual way.
--- The parts repaired in one go at the end of the order.
---
--- Door and headlight, because GTA knows no individual way for them. The window
--- would have one ('FixVehicleWindow') but is here anyway: otherwise it would be
--- intact in the middle of the order and break again at the next door step.
local INDIRECT = { door = true, headlight = true, window = true }

--- Re-attaches a torn-off wheel.
---
--- Not via 'restores' and so not in 'Repairs.apply' either: the tyre change
--- runs through the choreography in client/work/wheels.lua and never arrives
--- there. This is called at the end of the wheel change.
---
--- 'putWheelBack' is not enough for that: it slides a hidden wheel back into
--- place, and a wheel that is really off no longer has a place. GTA only has
--- 'SetVehicleFixed' for that, so the same detour as for door and headlight:
--- remember everything, repair fully, break the rest again.
function Repairs.restoreMissingWheels(vehicle)
    if not valid(vehicle) then return false end
    if #Damage.missingWheels(vehicle) == 0 then return false end

    local snapshot = capture(vehicle)

    SetVehicleFixed(vehicle)

    -- 'paid.tire' and not 'kind': 'restore' asks the table for the KIND
    -- ('paid.window', 'paid.tire'), not for a field called 'kind'. With
    -- '{ kind = "tire" }', 'paid.tire' was nil and the lines below slashed every
    -- tyre that was flat before 'SetVehicleFixed' again, at the end of the wheel
    -- change, right after the customer paid for the tyres.
    restore(vehicle, snapshot, { tire = 1 })

    Log.debug('Missing wheel re-attached via SetVehicleFixed')
    return true
end

--- Carries out a repair service. 'what' comes from 'restores' on the service,
--- see Config.Services.repair.
function Repairs.apply(vehicle, what, units)
    if not valid(vehicle) or type(what) ~= 'string' then return false end

    if what == 'all' then
        SetVehicleFixed(vehicle)
        SetVehicleDeformationFixed(vehicle)

        for index = 0, 7 do
            SetVehicleTyreFixed(vehicle, index)
        end
        return true
    end

    local direct = DIRECT[what]
    if direct then return direct(vehicle) end

    if not INDIRECT[what] then
        -- A service that only resets a number in the database (radiator,
        -- alternator, battery, gearbox, brakes, paint). There is nothing to do on
        -- the vehicle itself; the server does it via Wear.repairCore.
        return true
    end

    -- Only queue. It is carried out at the end of the order, see Repairs.queue.
    --
    -- The check "is anything still broken at all?" is dropped, rightly: it was
    -- needed because a door repair via 'SetVehicleFixed' repaired ALL doors and
    -- the second step found nothing left. As long as nothing is repaired early,
    -- every step is justified.
    return Repairs.queue(vehicle, what, units)
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    -- The safety net: what is queued and paid for must not be lost with the
    -- restart.
    Repairs.flush()
end)
