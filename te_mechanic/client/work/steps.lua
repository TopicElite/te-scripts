Work = {}

--- The vehicle an order belongs to, found by its plate. Public because the
--- invoice needs the same car to read its class and value off.
function Work.vehicleForPlate(plate)
    for _, vehicle in pairs(GetGamePool('CVehicle')) do
        if Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate) then
            return vehicle
        end
    end
    return nil
end

local vehicleForOrder = Work.vehicleForPlate

-- ── Orders that went away during the work ───────────────────────────────
--
-- A work step runs for seconds to minutes: lift up, fetch tool, progress bar.
-- If the order is cancelled or rejected during that time, a client that only
-- asks the server AFTERWARDS fits the part, gets 'order.closed' - and the
-- service stays on the car while the order sits cancelled in the database and
-- nobody has paid.
--
-- So the server says so explicitly ('te_mechanic:orderClosed', see
-- 'Lifecycle.cancel'). Only the order number is remembered: it is never
-- reused, so the table stays small and needs no cleanup.
local closedOrders = {}

--- Has this order gone away since this client received it?
function Work.isClosed(orderId)
    return closedOrders[orderId] == true
end

RegisterNetEvent('te_mechanic:orderClosed', function(orderId, state, plate, payment)
    if type(orderId) ~= 'number' then return end

    closedOrders[orderId] = true

    Log.debug('Order #%d (%s) was closed: %s',
        orderId, tostring(plate), tostring(state))

    -- And on to the UI: otherwise the order board and the job card at the
    -- vehicle keep showing the old state - a cancelled order still listed as
    -- "accepted", and a second click on "cancel" ran into
    -- 'general.internal_error' because there is no way out of 'cancelled'
    -- (shared/order.lua).
    Nui.send({ action = 'orderClosed', id = orderId, state = state, payment = payment })

    -- For te_tablet's workshop app, which lists the customer's orders.
    TriggerEvent('te_mechanic:orderChanged', orderId, state, payment)
end)

-- The step being worked on right now: { order, index, stopped }.
local activeWork

--- Whether the running step was taken away: reset or skipped in the tablet, or its order is gone. Every loop of a step
--- asks this next to the cancel key.
function Work.stopped()
    return activeWork ~= nil and (activeWork.stopped == true or closedOrders[activeWork.order] == true)
end

RegisterNetEvent('te_mechanic:stepStopped', function(orderId, index)
    if activeWork and activeWork.order == orderId and activeWork.index == index then activeWork.stopped = true end
end)

-- How long a step waits for a missing precondition before it gives up.
local WAIT_TIMEOUT = 180000

-- Something missing is not a reason to throw the step away. The car is not on
-- the lift yet, the tool cart is still across the hall - both are half a minute
-- of work, and cancelling meant booking the step, fetching the part and walking
-- back for nothing. So the mechanic is told what is missing and the step waits.
--
-- 'locate' and 'message' are both asked again on every pass, because what is
-- missing can change while waiting: another mechanic may be pushing the cart
-- across the workshop, or the man waiting is holding it himself and needs to be
-- told to put it down rather than to go and fetch it.
local function waitFor(check, message, locate)
    if check() then return true end

    local function text()
        return type(message) == 'function' and message() or message
    end

    local deadline = GetGameTimer() + WAIT_TIMEOUT
    local nextCheck = 0

    Hud.prompt(text(), locate and locate() or nil)

    -- Polled every frame for the cancel key, but the condition itself only four
    -- times a second: a key press lives for one frame and would be swallowed by
    -- a slower loop, while a car being parked is in no such hurry.
    while true do
        if IsControlJustPressed(0, 202) or Work.stopped() then break end
        if GetGameTimer() > deadline then break end

        if GetGameTimer() >= nextCheck then
            if check() then break end

            nextCheck = GetGameTimer() + 250
            Hud.prompt(text(), locate and locate() or nil)
        end

        Wait(0)
    end

    Hud.clearPrompt()
    return not Work.stopped() and check()
end

--- Is the mechanic standing under the vehicle right now?
---
--- Measured against the model's bounding box, in vehicle coordinates - a point
--- beside it is harmless, one underneath is not.
local function underVehicle(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return false end

    local min, max = GetModelDimensions(GetEntityModel(vehicle))
    if max.y - min.y < 0.5 then return false end

    local here = GetEntityCoords(PlayerPedId())
    local spot = GetOffsetFromEntityGivenWorldCoords(vehicle, here.x, here.y, here.z)

    return spot.x > min.x - 0.3 and spot.x < max.x + 0.3
        and spot.y > min.y - 0.3 and spot.y < max.y + 0.3
end

-- Work on the lift really happens on the lift: the vehicle has to be on it and
-- the platform up before anything is unbolted. The height comes from the step,
-- so a wheel change stops at working height and an exhaust goes all the way up.
local function prepareLift(order, step, vehicle)
    local key = Lift.carrying(vehicle)

    if not key then
        local coords = Station.coords(order.workshop, Const.Station.LIFT, vehicle)

        local placed = waitFor(
            function() return Lift.carrying(vehicle) ~= nil end,
            L('lift.waiting_vehicle'),
            coords and function() return coords end or nil)

        if not placed then return false, 'lift.needs_lift' end
        key = Lift.carrying(vehicle)
    end

    local index = Lift.indexOf(key, order.workshop)
    if not index then return false, 'lift.needs_lift' end

    -- The working height applies in BOTH directions. "High enough is good
    -- enough" is wrong: if the lift stayed above the target height, an engine
    -- swap on a lift that has just carried the exhaust would happen at 1.6 m -
    -- the engine bay above head height.
    local height = Lift.heightFor(step.service)
    local current = Lift.heightAt(order.workshop, index)

    if math.abs(current - height) <= 0.02 then return true end

    -- Make him step away first, then lower.
    --
    -- With automatic steps the next step follows immediately: whoever was
    -- still standing under the raised car got it on the head because the lift
    -- came down without asking. Raising is no problem - the vehicle moves
    -- away from him.
    if height < current and underVehicle(vehicle) then
        if not waitFor(function() return not underVehicle(vehicle) end,
            L('lift.step_clear'))
        then
            return false, 'lift.step_clear'
        end
    end

    Notify.info(height > current and 'lift.raising' or 'lift.lowering')

    local ok, reason = Lift.setHeight(order.workshop, index, height)
    if not ok then return false, reason end

    if not Lift.waitForHeight(order.workshop, index, height) then
        return false, 'general.internal_error'
    end

    return true
end

local function runPaint(vehicle, step)
    local service = Pricing.findService(step.service)

    -- Fall back to ALL FOUR sides, not just front and rear.
    --
    -- With 'front, rear' as default, every service that did not set the field
    -- painted a whole car at two points - chameleon, custom colour and
    -- pearlescent alike. That does not stand out: the step runs through, the
    -- car is repainted at the end, it just goes far too fast.
    --
    -- Whoever needs less says so (interior and dashboard are set to
    -- { 'left' }). Whoever says nothing gets the whole car.
    local sections = service and service.spraySections
        or { 'front', 'left', 'right', 'rear' }

    -- The customer's pick travels along so the mist comes out roughly in the
    -- colour that is going on the car.
    return PaintBooth.run(vehicle, sections, step.duration or 30000, step.value,
        service and service.wash == true)
end

-- Services that happen at ALL FOUR wheels instead of at one spot.
--
-- Brakes belong here: otherwise they are fitted at a single point - the front
-- left wheel, because 'zoneOfModType[12]' points there. But brake pads are
-- changed at every wheel, and for that every wheel has to come off:
-- 'Wheels.replace' removes it, works and puts it back on. Exactly the flow a
-- brake needs.
--
-- The total duration is set on the service and divided by four
-- ('runWheels'), so it stays at the 35 seconds from config/services.
local WHEEL_SERVICES = {
    wheels = true, rearwheels = true, tires = true, tire = true,
    brakes = true, brakes1 = true, brakes2 = true, brakes3 = true,
    brakesystem = true,
}

-- Of these, the TYRE jobs. They fetch their parts themselves, four times
-- individually inside 'Wheels.replace' - you do not carry four rims around the
-- car at once.
--
-- The brakes are deliberately NOT here: a set of pads is fetched from the
-- shelf once, and with it the mechanic walks the four wheels.
--
-- The list lives in shared/const.lua.
--
-- NOT 'Const.TyreServices': that is the smaller list saying which service may
-- SAVE the tyre state - it only holds the two where a tyre is also paid for.
-- Whoever takes a wheel off fetches the part himself in any case, even for
-- pure rim work. The two lists may look alike but mean different things.
local OWN_CARRY = Const.WheelCarry

local BRAKE_SERVICES = {
    brakes = true, brakes1 = true, brakes2 = true, brakes3 = true,
    brakesystem = true,
}

-- The tool check is handed down and only used at the first wheel: the mechanic
-- walks to it before he unbolts anything, and asking for the cart before that
-- walk would ask for it in the wrong place.
-- Once around the vehicle instead of crosswise: front left, rear left, rear
-- right, front right. The indices are those from 'WHEEL_ZONES'
-- (client/work/wheels.lua): 0 front left, 1 front right, 2 rear left,
-- 3 rear right.
local WHEEL_ORDER = { 0, 2, 3, 1 }

local function runWheels(vehicle, step, tools, fetch)
    local brake = BRAKE_SERVICES[step.service] == true
    local each = math.floor((step.duration or 25000) / 4)

    -- Remember who is standing in front of us: the restoration below has to
    -- know whether it is still the same car at the end (GTA reuses entity
    -- handles).
    local marks = Wheels.identityOf(vehicle)

    for position, index in ipairs(WHEEL_ORDER) do
        local first = position == 1 and tools or nil

        local ok, reason
        if brake then
            ok, reason = Wheels.brake(vehicle, index, each, first)
        else
            ok, reason = Wheels.replace(vehicle, index, each, first, fetch)
        end

        if not ok then return false, reason end
    end

    -- Restore ONLY NOW, once all four are done.
    --
    -- If every finished wheel were restored immediately, whoever cancelled at
    -- the fourth wheel would drive off with three fresh tyres without paying
    -- a cent - and could repeat that at will.
    Wheels.repairAll(vehicle, WHEEL_ORDER, marks)

    -- Finally the wheels that are missing entirely. They belong to the wheel
    -- change and to no brake work - and the flow above does not bring them back.
    if not brake then Repairs.restoreMissingWheels(vehicle) end

    return true
end

--- Opens the panel/door being worked on and returns how to close it again.
---
--- Which one is said by the zone (Config.Work, 'openDoors'). On a bumper
--- or a wheel there is nothing to open - then nothing happens, and the
--- returned function is still callable.
---
--- If it was already open, it stays open: the customer may have opened the
--- boot themselves, and a work step has no right to slam it shut. For the
--- same reason a torn-off or missing door is left alone.
--- Take control of the vehicle.
---
--- Without it 'SetVehicleDoorOpen' and 'SetVehicleDoorShut' do NOTHING, with
--- no error and no hint. A customer vehicle belongs to whoever drove it here,
--- not to the mechanic working on it - that is exactly why the bonnet stayed
--- shut. 'client/stations/lift.lua' takes control for the lift the same way.
local function takeControl(vehicle)
    return VehicleControl.acquire(vehicle, 1000)
end

--- Open or close a door.
---
--- Two attempts: first the animated one, then the same without animation.
--- The latter gets through when physics is not cooperating.
---
--- If the door still stays shut, it is the MODEL and not the workshop. Not
--- every vehicle has opening doors: some add-on models keep all doors,
--- including the driver's, at angle 0 and ignore every door command. That is
--- therefore a note and not a warning - the step continues normally, just
--- without the bonnet.
local function setDoor(vehicle, door, open)
    local function reached()
        return (GetVehicleDoorAngleRatio(vehicle, door) > 0.0) == open
    end

    local function push(instantly)
        if open then
            SetVehicleDoorOpen(vehicle, door, false, instantly)
        else
            SetVehicleDoorShut(vehicle, door, instantly)
        end
    end

    push(false)
    Wait(150)
    if reached() then return true end

    push(true)
    Wait(50)
    if reached() then return true end

    Log.debug('Door %d does not respond (model %s) - step continues without it',
        door, tostring(GetEntityModel(vehicle)))

    return false
end

local function openPanel(vehicle, service, serviceId)
    local nothing = function() end

    local doors = Config.Work and Config.Work.openDoors
    if not doors then return nothing end

    local zone = WorkSpot.zoneFor(type(service) == 'table' and service or nil,
        serviceId, vehicle)
    local door = zone and doors[zone]

    -- Every reason the door stays shut goes into the log. Otherwise these are
    -- silent exits that all look the same from outside: the bonnet simply
    -- did not open.
    if not door then
        Log.debug('No door for %s (zone %s)',
            tostring(serviceId), tostring(zone or 'none'))
        return nothing
    end

    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nothing end

    if IsVehicleDoorDamaged(vehicle, door) then
        Log.debug('Door %d stays shut: damaged', door)
        return nothing
    end

    if GetVehicleDoorAngleRatio(vehicle, door) > 0.0 then
        Log.debug('Door %d is already open', door)
        return nothing
    end

    if not takeControl(vehicle) then
        Log.debug('No control over the vehicle - door %d stays shut', door)
        return nothing
    end

    -- A LOCKED vehicle keeps its doors shut.
    --
    -- Customer vehicles are locked: te_garage sets
    -- 'SetVehicleDoorsLocked(veh, 2)' on every client through a statebag
    -- handler (client/keys.lua). GTA keeps the doors of a car locked like this
    -- shut, and no 'SetVehicleDoorOpen' gets past that - neither the animated
    -- nor the instant one nor one on a thawed vehicle.
    --
    -- So unlock for the duration of the work and restore exactly the old state
    -- at the end. The way back also runs on a cancel, because 'abort' calls
    -- the same closer.
    local lock = GetVehicleDoorLockStatus(vehicle)
    local locked = lock ~= 0 and lock ~= 1

    if locked then
        SetVehicleDoorsLocked(vehicle, 1)
        Log.debug('Vehicle was locked (%d) - unlocked for the work', lock)
    end

    setDoor(vehicle, door, true)

    return function()
        if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return end
        if IsVehicleDoorDamaged(vehicle, door) then return end

        -- For closing too. Control may have passed to another player in the
        -- meantime, and then the bonnet would stay open.
        if not takeControl(vehicle) then return end

        setDoor(vehicle, door, false)

        -- Lock again last - only once the door is shut, otherwise the lock
        -- holds it halfway.
        if locked then SetVehicleDoorsLocked(vehicle, lock) end
    end
end

local function runGeneric(step, vehicle, service)
    local anim = Carry.workAnim(vehicle, service, step.service)
    local release = Carry.holdStill()

    local done = Progress.run({
        duration = step.duration or 15000,
        label = step.label,
        disable = { move = true, car = true, combat = true },
        anim = { dict = anim.dict, clip = anim.clip },

        -- Turn towards the part, not the vehicle centre. If the spot is
        -- unknown, the vehicle will do - still better than screwing in
        -- whatever direction he happened to be facing.
        face = WorkSpot.partFor(vehicle, service, step.service) or vehicle,
    })

    release()
    return done
end

--- The dyno measurement. It installs nothing, it measures - and so it
--- replaces the progress bar, not the installation afterwards.
---
--- Without this entry a dyno service ran through 'runGeneric': marker, bar,
--- done - no measurement and no result. Because the locale key
--- 'station.dyno' exists, it looked like a working station.
local function runDyno(vehicle, step)
    Hud.hint(L('dyno.measuring'))

    local result = Dyno.run(vehicle, step.duration)
    if not result then return false, 'general.internal_error' end

    return true
end

local RUNNERS = {
    paintbooth = runPaint,
    dyno = runDyno,
}

-- The walk-around with wax or sealant depends on the SERVICE, not on the
-- station: polishing happens wherever the vehicle stands.
local function runnerFor(step, service)
    if service and service.protection then return Polish.run end

    return RUNNERS[step.station]
end

--- Which steps are still open, in the order of the job.
---
--- Via the highest number and not via '#': this order has been through the UI
--- and back, and a JSON object does not necessarily come back to Lua as a
--- sequence '#' answers reliably. A single gap and '#' reports 0 - then the
--- chain would be "done" after the first step without anything being done.
local function openSteps(order)
    local steps = type(order.steps) == 'table' and order.steps or {}
    local highest = 0

    for key in pairs(steps) do
        local index = tonumber(key)
        if index and index > highest then highest = index end
    end

    local open = {}

    for index = 1, highest do
        local step = steps[index] or steps[tostring(index)]

        if type(step) == 'table'
            and step.state ~= Const.StepState.DONE
            and step.state ~= Const.StepState.SKIPPED
        then
            open[#open + 1] = index
        end
    end

    return open
end

--- Get the step from the order - whether the table has numbers or strings as
--- keys.
---
--- Same approach as in 'openSteps' and 'Work.chain': this order comes from the
--- UI and has been through JSON once. If it comes back as an object, step 1
--- sits under '1' and not under 1 - with numeric access only, the chain ended
--- with 'step does not exist' before it had started the first step.
local function stepAt(order, index)
    local steps = type(order) == 'table' and type(order.steps) == 'table'
        and order.steps or {}

    local step = steps[index] or steps[tostring(index)]
    return type(step) == 'table' and step or nil
end

--- Process one step.
---
--- @return boolean done
--- @return string|nil reason if not. The mechanic has already been told -
---         'Work.chain' needs it for the log: otherwise it would only say
---         'chain stopped after 0 steps' and nowhere why.
function Work.perform(order, index)
    local step = stepAt(order, index)
    if not step then
        Log.debug('Step %s does not exist in order #%s',
            tostring(index), tostring(order and order.id))
        return false, 'general.internal_error'
    end

    Log.debug('Step %d (%s) of order #%s started',
        index, tostring(step.service), tostring(order.id))

    local vehicle = vehicleForOrder(order.plate)
    if not vehicle then
        Notify.error('general.vehicle_not_found')
        return false, 'general.vehicle_not_found'
    end

    local station = Station.forStep(step, vehicle, order.workshop)

    -- If the workshop does not have this station at all, waiting does not
    -- help - 'waitFor' would poll for three minutes for something that can
    -- never come.
    if station and not Station.exists(order.workshop, station) then
        Notify.error('steps.needs_station', L('station.' .. station))
        return false, 'steps.needs_station'
    end

    -- At a parking station the VEHICLE has to stand, not the mechanic - that
    -- cannot be solved by walking there. A marker shows where it belongs, and
    -- the step waits until it is there. For a pure work place it would be the
    -- other way round, see Config.Stations.
    if not Station.reached(order.workshop, station, vehicle) then
        local coords = Station.coords(order.workshop, station, vehicle)
        local label = L('station.' .. station)

        local arrived = waitFor(
            function() return Station.reached(order.workshop, station, vehicle) end,
            L('step.waiting_station', label),
            coords and function() return coords end or nil)

        if not arrived then
            Notify.error('step.needs_station', label)
            return false, 'step.needs_station'
        end
    end

    if station == Const.Station.LIFT then
        local ready, reason = prepareLift(order, step, vehicle)
        if not ready then
            Notify.error(reason)
            return false, reason
        end
    end

    -- Booked first, fetched second: if the shelf is empty the mechanic learns it
    -- before he walks across the workshop, and a cancelled walk hands the parts
    -- straight back.
    local started = TE.callback.await('te_mechanic:stepAction', 'start', order.id, index)
    if not started or not started.ok then
        -- Pass 'extra' ALONG. The server has always sent WHAT is missing;
        -- without it the locale's '%s' would end up literally on screen.
        --
        -- Only if it is a string: most reasons carry no placeholder, and
        -- string.format with one argument too many is harmless - with a table
        -- it is not.
        local reason = started and started.reason or 'general.internal_error'

        -- Into the log WITH the reason. The server only records its refusal
        -- with debug enabled, and for the mechanic it shows for a second in a
        -- notification - after the test both are gone.
        Log.debug('Step %d (%s) of order #%s not started: %s',
            index, tostring(step.service), tostring(order.id), tostring(reason))

        if started and type(started.extra) == 'string' then
            Notify.error(reason, started.extra)
        else
            Notify.error(reason)
        end

        return false, reason
    end

    activeWork = { order = order.id, index = index }
    Notify.info('step.started', step.label)
    Hud.start(step, order)

    local service = Pricing.findService(step.service)

    -- Safety net: a step that dies anywhere must not leave the customer's car
    -- standing on three wheels.
    -- Declared ahead: 'abort' must be able to close the door, but it is only
    -- opened further down.
    local closePanel = function() end

    local function abort(reason, level)
        -- Every failure path of this step goes through here. So the log says
        -- WHY an order is stuck, not just that it is stuck.
        Log.debug('Step %d (%s) of order #%s aborted: %s',
            index, tostring(step.service), tostring(order.id), tostring(reason))

        -- Taken away: the server has already put it back, and it may be started again by now.
        local stopped = Work.stopped()
        local closed = Work.isClosed(order.id)
        activeWork = nil
        if stopped then
            reason, level = closed and 'order.closed' or 'step.was_reset', 'warn'
        else
            TE.callback.await('te_mechanic:stepAction', 'reset', order.id, index)
        end
        Carry.drop()
        Carry.dropTool()
        Carry.dropOffhand()
        Decor.hideOilTub()
        closePanel()
        Wheels.restoreAll()
        Hud.finish()
        -- An order that went away is announced by the server ('Lifecycle.tellMechanic').
        if not closed then Notify[level or 'warn'](reason) end
        return false, reason
    end

    -- Wheels bring their own choreography: four of them, each fetched and
    -- carried inside Wheels.replace. Fetching once up front would be wrong.
    if service and not OWN_CARRY[step.service] then
        local fetched, reason = Carry.run(order.workshop, service, vehicle)
        if not fetched then return abort(reason or 'step.cancelled') end
    end

    -- The part goes down and the tool comes out: from here on he is working on
    -- the car, not carrying something to it.
    Carry.drop()

    -- Asked at the moment the first tool is needed, not a step earlier. Fetching
    -- from the shelf is done bare-handed, so a cart parked elsewhere must not
    -- stop a mechanic from walking over there and picking a part up.
    -- Where on this vehicle the work happens.
    --
    -- First the spot where the part really sits (client/work/workspot.lua
    -- determines it from the vehicle bones). Only if there is none for this
    -- service does the old way apply: the vehicle as a whole, or for a pure
    -- work place the place itself.
    local function workspot()
        local spot = WorkSpot.forService(vehicle, service, step.service)
        return spot or Station.workspot(order.workshop, station, vehicle)
    end

    --- Is the mechanic standing where he has to?
    ---
    --- With a known spot horizontally and tight (Config.Work.reach), without
    --- a known spot as before in 3D and wide (Config.VehicleDistance).
    --- Separate, because wide is right for a parking station like the paint
    --- booth and not for an engine.
    do
        local spot, zone = WorkSpot.forService(vehicle, service, step.service)

        Log.debug('Work spot for %s: zone %s, station %s, point %s',
            tostring(step.service), tostring(zone or 'none'),
            tostring(station or 'none'),
            spot and ('%.2f %.2f %.2f'):format(spot.x, spot.y, spot.z) or 'vehicle')
    end

    local function atWorkspot()
        local spot = WorkSpot.forService(vehicle, service, step.service)
        if spot then return WorkSpot.reached(spot) end

        return #(GetEntityCoords(PlayerPedId())
            - Station.workspot(order.workshop, station, vehicle)) <= Config.VehicleDistance
    end

    --- What the mechanic is told if he is not there yet.
    --- With the name of the zone, so he does not have to guess where.
    local function walkHint()
        local _, zone = WorkSpot.forService(vehicle, service, step.service)
        if not zone then return L('work.go_to_vehicle') end

        return L('work.go_to_zone', L('work.zone_' .. zone))
    end

    local function tools()
        -- FIRST the tool cart, THEN the work spot.
        --
        -- The other way round is wrong: the mechanic was sent to the vehicle
        -- front, was told THERE that the cart was missing, fetched it - and
        -- since nothing was checked afterwards, he fitted the headlight at the
        -- tool cart instead of at the headlight. Fetching the cart necessarily
        -- pulls him away from the spot, so the spot must be the LAST
        -- condition, not the first.
        --
        -- The cart is still measured against the work place and not against
        -- the mechanic: it is required to stand where the work happens. While
        -- being pulled it hangs behind the ped - then the ped's distance
        -- counts, and that is exactly why it must be parked.
        -- Wax and sealant need no tool cart.
        --
        -- They are applied by hand - no tool from the cart is involved. That
        -- depends on the WORK and not on the place: deciding by
        -- 'Config.Decor.toolCart.skipStations' alone, i.e. by the station,
        -- meant polishing demanded a cart wherever it could take place.
        --
        -- The same question also decides whether reaching into the cart is
        -- played below. Both belong together: no cart, no reaching in.
        local needsCart = not (service and service.protection)

        if needsCart then
            local ready = waitFor(
                -- The ACTUAL station and not that of the service: at the
                -- place for helicopters and planes there is no cart, even if
                -- the service otherwise belongs on the lift.
                function() return (Decor.cartInReach(workspot(), station or step.station)) end,
                function()
                    return Decor.isDragging() and L('tools.park_cart_first')
                        or L('tools.waiting_cart')
                end,
                function() return Decor.cartCoords(workspot()) end)

            if not ready then return false, 'tools.no_cart' end
        end

        -- Finally to the spot where the part sits. From here it is not left
        -- any more: the progress bar locks movement.
        --
        -- Being near the VEHICLE CENTRE is not enough: the engine could then
        -- be overhauled from the boot and the exhaust from the passenger door.
        local reached = waitFor(atWorkspot, walkHint, workspot)

        if not reached then return false, 'step.cancelled' end

        Carry.holdTool(Carry.toolFor(service), not needsCart)
        return true
    end

    Decor.showOilTub(vehicle, step.service)
    closePanel = openPanel(vehicle, service, step.service)

    local runner = runnerFor(step, service)
    local success, failure

    if WHEEL_SERVICES[step.service] then
        -- The tyre jobs fetch per wheel individually; the brakes already
        -- fetched their set of pads above and so get no fetch walk.
        local fetch = OWN_CARRY[step.service] and service and function()
            return Carry.run(order.workshop, service, vehicle)
        end or nil

        success, failure = runWheels(vehicle, step, tools, fetch)
    else
        local ready, reason = tools()
        if not ready then return abort(reason) end

        if runner then
            success, failure = runner(vehicle, step, service)
        else
            Hud.hint(L('work.fitting', step.label))
            Hud.target(workspot())
            success = runGeneric(step, vehicle, service)
            Hud.clearTarget()
        end
    end

    Carry.dropTool()
    Carry.dropOffhand()
    Decor.hideOilTub()
    closePanel()

    if not success then return abort(failure or 'step.cancelled') end

    if Work.stopped() then return abort('step.was_reset') end

    -- If the order is gone by now, nothing is installed at all.
    --
    -- The installation below is applied to the vehicle before the server has
    -- allowed it (see the snapshot right below). If this client already knows
    -- the order was cancelled or rejected, there is no reason to fit the part
    -- at all - the next server call rejects it anyway. The cancel is reported
    -- via 'te_mechanic:orderClosed' (server/order/lifecycle.lua).
    if Work.isClosed(order.id) then
        return abort('order.closed', 'error')
    end

    -- The server resolves the CURRENT network owner for this vehicle and
    -- sends only its own service/value to that client. Work does not depend
    -- on the customer leaving streaming range or on custody taking ownership.
    local report = (service and service.inspects) and Diagnosis.report(vehicle) or {}

    -- The distance this client has not reported for the car yet. Without it
    -- the service book often said '0 km': the entry takes the value from the
    -- database, which only gets the mileage every five minutes or on exiting.
    -- The server only trusts the number up to a limit
    -- (Steps.logToServiceBook).
    report.unsavedMeters = Mileage.pendingMeters(order.plate)

    local finished
    if service then
        finished = Install.finishStep(vehicle, order, index, report)
    else
        finished = TE.callback.await('te_mechanic:stepAction', 'finish', order.id, index, report)
    end

    if not finished or not finished.ok then
        -- Installation rollback is performed on the authoritative client by
        -- the server; the mechanic must not overwrite a stale local clone.
        return abort(finished and finished.reason or 'general.internal_error', 'error')
    end

    activeWork = nil
    if finished.propsSaved == false then Notify.warn('step.save_failed') end

    if service and service.protection then
        ProtectionFx.refresh(vehicle)
    end

    Bridge.applyService(order.plate, step)

    -- Straight into the database, so the customer can drive off without parking
    -- first.
    if not finished.authoritative then Persistence.saveNow(order.plate) end

    Hud.finish()
    Notify.success('step.done', step.label)

    Paperwork.notifyEffect(finished.effect)
    Paperwork.afterStep(service, order, vehicle)

    step.state = Const.StepState.DONE

    -- Legacy/local integrations may still use the repair queue. Normal order
    -- steps now flush the server's queue on the owner before persistence.
    if not finished.authoritative and #openSteps(order) == 0 and Repairs.flush() then
        Persistence.saveNow(order.plate)
    end

    return true
end

RegisterNetEvent('te_mechanic:performStep', function(order, index)
    if type(order) ~= 'table' or type(index) ~= 'number' then return end
    Work.perform(order, index)
end)

-- ── Steps in one go ─────────────────────────────────────────────────────
--
-- An order with twelve items means twelve times: tablet open, find step,
-- start, tablet closed. The work in between is the same - it is the way
-- through the menu that is annoying.
--
-- The chain stops at the FIRST problem and reports it. That is intended: if a
-- part is missing or something is cancelled, the step after next should not
-- silently start while the mechanic is still figuring out what just happened.

--- Process the steps of an order in one go.
---
--- WITHOUT asking the server between steps. Re-fetching the order every time
--- meant that if the request returned nothing, the chain silently ended after
--- the first step.
---
--- It is not needed either: what changes between two steps is the state of
--- the one just finished, and this loop knows that itself. Whether the next
--- one may run at all is decided by the server anew on every
--- 'stepAction start' - if that fails, 'Work.perform' reports it and the
--- chain ends.
function Work.chain(order, index)
    if type(order) ~= 'table' or type(index) ~= 'number' then return false end

    local done = 0

    -- Snap to an OPEN step.
    --
    -- The number comes from the UI and is the first open step of its copy of
    -- the order. If the copy is a tick old - a colleague was faster, a step
    -- was done by hand - it points to a finished step. The server then rejects
    -- it with 'general.internal_error', and the chain would end after zero
    -- steps although plenty of work was open.
    local open = openSteps(order)

    if #open == 0 then
        Log.debug('Chain not started: order #%s has no open step',
            tostring(order.id))
        Notify.info('step.chain_nothing_open')
        return false
    end

    if not stepAt(order, index)
        or stepAt(order, index).state == Const.StepState.DONE
        or stepAt(order, index).state == Const.StepState.SKIPPED
    then
        Log.debug('Chain: step %s is not open, continuing at %d (order #%s)',
            tostring(index), open[1], tostring(order.id))
        index = open[1]
    end

    Log.debug('Chain started at step %d of order #%s (%d open)',
        index, tostring(order.id), #open)

    while true do
        local ok, reason = Work.perform(order, index)

        if not ok then
            -- WITH reason and WITH the step number. Otherwise the only trace a
            -- failed chain left was 'chain stopped after 0 steps', and that
            -- did not show what it failed on.
            Log.debug('Chain stopped after %d steps (order #%s, step %d: %s)',
                done, tostring(order.id), index, tostring(reason or 'no reason'))
            -- Why, the step has already said itself. This only says that the
            -- chain stops because of it - otherwise the mechanic waits for a
            -- next step that will not come.
            if done > 0 then Notify.warn('step.chain_stopped', done) end
            return false
        end

        done = done + 1

        -- Add it to our own copy. Without that 'openSteps' finds the same step
        -- again right away and the chain runs in circles.
        local steps = order.steps or {}
        local step = steps[index] or steps[tostring(index)]
        if type(step) == 'table' then step.state = Const.StepState.DONE end

        local remaining = openSteps(order)

        if #remaining == 0 then
            Notify.success('step.chain_done', done)
            return true
        end

        index = remaining[1]

        -- A short breather, so the message of the finished step can still be
        -- read before the next one puts its own on top.
        Wait(1200)
    end
end
