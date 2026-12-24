Catalog = {}

local isOpen = false
local currentVehicle = nil

-- The catalog runs in two modes. They share everything except two questions:
-- where the list comes from, and what happens on ordering.
--
--   nil       The regular path. Workshop in reach, prices, order.
--   true      /admintuning. No business, all categories, no price, and the
--             installation happens immediately instead of through an order.
local adminMode = false

-- Which doors the preview opened. Only those are closed again when the catalog
-- closes; a door that was already open was not ours.
local opened = {}
local honking = false

--- The catalog point the player stands at: the one passed by the target, or
--- for /tuning the nearest one within reach of the player.
local function catalogPointAt(coords, workshopId, index)
    if workshopId then
        local workshop = Config.Workshops[workshopId]
        local point = Const.CatalogPoints(workshop)[index]
        if point then return workshop, point end
    end

    local best, bestWorkshop, bestDistance = nil, nil, Config.InteractionDistance

    for _, workshop in pairs(Config.Workshops) do
        for _, point in ipairs(Const.CatalogPoints(workshop)) do
            local distance = #(coords - vector3(point.x, point.y, point.z))
            if distance <= bestDistance then
                best, bestWorkshop, bestDistance = point, workshop, distance
            end
        end
    end

    return bestWorkshop, best
end

local function nearestVehicle(workshopId, index)
    local coords = GetEntityCoords(PlayerPedId())

    -- In front of a lift the customer stands further from the car than
    -- VehicleDistance; the point's station is searched instead, so the car on
    -- the neighbouring lift is never taken.
    local workshop, point = catalogPointAt(coords, workshopId, index)
    local station = point and Const.CatalogStation(workshop, point)
    local origin = coords

    if station then
        local c = station.coords
        origin = vector3(c.x, c.y, c.z)
    end

    local vehicle = ClosestVehicle(origin)

    if not vehicle or vehicle == 0 or vehicle == -1 then return nil end

    -- Helicopters and planes around the heliport (Config.Aircraft): at the
    -- catalog point there you do not stand next to the aircraft but somewhere
    -- on the pad, and with rotor and wings its centre is far away anyway.
    local reach = Config.VehicleDistance
    local aircraft = Config.Aircraft and Config.Aircraft.classes

    if aircraft and aircraft[GetVehicleClass(vehicle)] then
        reach = math.max(reach, station and station.radius or Config.Aircraft.radius or reach)
    end

    -- Flat distance from a station: the measured floor and the car's centre
    -- differ by the lift height.
    local at = GetEntityCoords(vehicle)
    local distance = station
        and math.sqrt((at.x - origin.x) ^ 2 + (at.y - origin.y) ^ 2)
        or #(origin - at)

    if distance > reach then return nil end

    return vehicle
end

--- A rough value, ONLY for the display in the fallback dialog.
---
--- The prices themselves are calculated by the server
--- (server/vehicle/valuation.lua). Using this value in any price that gets
--- charged would make the invoice amount a client claim again.
function Catalog.vehicleValue(vehicle)
    local class = GetVehicleClass(vehicle)
    local byClass = { [7] = 250000, [6] = 120000, [5] = 90000, [4] = 70000, [8] = 45000 }
    return byClass[class] or 50000
end

function Catalog.isOpen()
    return isOpen
end

--- Services with a fixed 'modIndex' (engine, brake, armour tiers and armour
--- removal) have no variants and are therefore missing from Variants.collect
--- and Variants.fitted. Some questions remain, and only the vehicle can answer
--- them:
---
---   exists    Does this index exist on the model? Not every vehicle has armour
---             80/100 %; GTA silently does not set a missing index, so the
---             customer would have paid and got nothing.
---   fitted    Is exactly this tier already installed?
---   occupied  Is anything in the slot at all (for removal with index -1)?
---   removes   Is the service itself a removal (index -1)?
---
--- Keyed by service, not by slot: a table with gaps in its numeric keys does
--- not arrive reliably as JSON.
---
--- The toggle slots 17-22 (turbo, xenon, ...) are left out: for them
--- GetNumVehicleMods counts nothing and GetVehicleMod always returns -1; the
--- turbo would otherwise be hidden on every vehicle.
local TOGGLE_SLOTS = { [17] = true, [18] = true, [19] = true, [20] = true, [21] = true, [22] = true }

--- The tyre lettering, in the same shape as a fixed tier.
---
--- It is not a slot of its own but a toggle ON THE WHEEL MOD (see
--- Install.apply). That leads to questions only the vehicle can answer, and
--- without them the catalog offered nonsense:
---
---   exists    Only with custom wheels. Stock wheels have no lettering,
---             'SetVehicleMod' with index -1 does nothing, and the order only
---             failed at installation ("removing tyre lettering does not work").
---   occupied  Whether lettering is ON; only then is there something to remove.
---   fitted    The same for installing: what is on is not sold again.
---
--- CAUTION WITH 'GetVehicleModVariation': the answer is NOT a boolean.
---
--- It returns the NUMBER 1 in one case and 'false' in another. Checked with
--- '== true', the lettering is never installed. So 'truthy and not 0' instead of
--- a comparison with true; otherwise the removal tile vanishes on every vehicle.
local function lettersOn(vehicle, slot)
    local variation = GetVehicleModVariation(vehicle, slot)
    return variation ~= nil and variation ~= false and variation ~= 0
end

local LETTERLESS_WHEEL_TYPES = { [8] = true, [9] = true, [10] = true, [11] = true, [12] = true }

local function tyreLetterMods(vehicle, result)
    local front = GetVehicleMod(vehicle, 23)
    local rear  = GetVehicleMod(vehicle, 24)
    local wheelType = GetVehicleWheelType(vehicle)

    local custom = front >= 0 or rear >= 0
    local printable = custom and not LETTERLESS_WHEEL_TYPES[wheelType]
    local on = (front >= 0 and lettersOn(vehicle, 23))
        or (rear >= 0 and lettersOn(vehicle, 24))

    Log.debug('Tyre lettering in catalog: wheel %d/%d, type %d, variation %s/%s, fitted %s',
        front, rear, wheelType,
        tostring(GetVehicleModVariation(vehicle, 23)),
        tostring(GetVehicleModVariation(vehicle, 24)),
        tostring(on))

    for _, services in pairs(Config.Services) do
        for serviceId, service in pairs(services) do
            if service.tyreLetters ~= nil then
                local removes = service.tyreLetters == false

                result[serviceId] = {
                    exists   = (removes and custom) or (not removes and printable),
                    fitted   = not removes and on,
                    occupied = on,
                    removes  = removes,
                }
            end
        end
    end
end

local function fixedMods(vehicle)
    SetVehicleModKit(vehicle, 0)

    local result = {}

    tyreLetterMods(vehicle, result)

    for _, services in pairs(Config.Services) do
        for serviceId, service in pairs(services) do
            -- A TOGGLE mod without its own tuning state. Without this branch it
            -- was never shown as installed: the index check below cannot answer
            -- it, because 'GetVehicleMod' always returns -1 on slots 17-22. The
            -- right question is 'IsToggleModOn'.
            --
            -- Today this is exactly the turbo. Xenon and underglow are left out
            -- deliberately: their state lives in the tuning state and is answered
            -- via 'Availability.isInstalled'; two sources for the same tile would
            -- contradict each other as long as the client has not applied the
            -- state yet.
            if service.toggle and TOGGLE_SLOTS[service.modType] and not service.tuning then
                -- Do NOT compare with '== true'.
                --
                -- 'IsToggleModOn' returns the NUMBER 1 in this runtime when the
                -- toggle is on, and the boolean false when it is off. In Lua
                -- '1 == true' is FALSE, so the comparison was always untrue and
                -- the tile showed the turbo as not installed even when it was on
                -- the vehicle. Stored vehicle properties confirm it: 'modTurbo'
                -- holds the number 1 or false, never a boolean 'true'.
                local raw = IsToggleModOn(vehicle, service.modType)
                local on  = raw ~= nil and raw ~= false and raw ~= 0

                result[serviceId] = {
                    exists   = true,
                    fitted   = on,
                    occupied = on,
                    removes  = false,
                }

            elseif type(service.modType) == 'number' and type(service.modIndex) == 'number'
                and not TOGGLE_SLOTS[service.modType]
            then
                local count = GetNumVehicleMods(vehicle, service.modType)
                local current = GetVehicleMod(vehicle, service.modType)

                result[serviceId] = {
                    exists   = service.modIndex < 0 or service.modIndex < count,
                    fitted   = service.modIndex >= 0 and current == service.modIndex,
                    occupied = current >= 0,
                    -- Index -1 removes: the tile only belongs on a vehicle that
                    -- has something in the slot.
                    removes  = service.modIndex < 0,
                }
            end
        end
    end

    return result
end

--- Opens the catalog. 'admin' means: without workshop, all categories, no
--- price, immediate installation.
local function openWith(admin, workshopId, index)
    if isOpen then return end

    local vehicle = nearestVehicle(workshopId, index)
    if not vehicle then return Notify.error('general.vehicle_not_found') end

    local class = GetVehicleClass(vehicle)

    -- The net id, not the value. What the car is worth is said by the server;
    -- otherwise the client decides the prices it is shown AND the ones that
    -- are finally charged.
    local netId = NetworkGetNetworkIdFromEntity(vehicle)

    local response = admin
        and TE.callback.await('te_mechanic:adminCatalog', class)
        or TE.callback.await('te_mechanic:catalog', netId, class)

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    isOpen = true
    adminMode = admin == true
    currentVehicle = vehicle

    -- Read before the preview starts: collecting the rim categories switches
    -- the wheel type back and forth, which must happen on the untouched car.
    local variants = Variants.collect(vehicle)
    local fitted = Variants.fitted(vehicle)
    local fixed = fixedMods(vehicle)

    -- An installed fixed tier counts as 'fitted' so the group marks it as
    -- "installed" like any other service.
    -- Only services with a real index. The tyre lettering is also in 'fixed'
    -- but has no 'modIndex'; it would have become an empty variant that the
    -- tile shows as a selection.
    for serviceId, state in pairs(fixed) do
        local service = Pricing.findService(serviceId)

        if state.fitted and fitted[serviceId] == nil
            and service and type(service.modIndex) == 'number'
        then
            fitted[serviceId] = { index = service.modIndex }
        end
    end

    Preview.start(vehicle)
    Orbit.start(vehicle)

    Page.focus()
    Page.send({
        action    = 'catalog',
        admin     = adminMode,
        workshop  = response.workshop,
        catalog   = response.catalog,
        groups    = response.groups,
        pricing   = response.pricing,
        -- How many items ONE order may hold. The limit
        -- (Config.Catalog.maxServices) is enforced on the server; sending it
        -- here lets the customer see it while assembling, not only on submit.
        maxServices = response.maxServices,
        variants  = variants,
        fitted    = fitted,
        fixedMods = fixed,
        plate    = Const.Plate(GetVehicleNumberPlateText(vehicle)),
        -- The tuning state comes FROM THE SERVER when it sends one.
        --
        -- 'TuningFx.stateOf' reads the state bag on the vehicle, and that is
        -- not always there yet: a car that was just streamed in does not have
        -- it. Without a state the UI considered EVERY tuning removal pointless
        -- and hid it; in a purely illegal workshop, where almost everything
        -- removable depends on the tuning state, the whole "Removal" tab
        -- disappeared.
        --
        -- The server state is also the one the order is checked against
        -- (Availability.validateSelection), so tile and rejection cannot drift
        -- apart.
        tuning   = response.tuning or TuningFx.stateOf(vehicle),
        vehicleClass = class,
    })
end

--- The price the server will charge for this selection (te_mechanic:catalogQuote). Not in admin mode.
function Catalog.quote(services, rush)
    if not isOpen or adminMode or not currentVehicle or not DoesEntityExist(currentVehicle) then
        return { ok = false }
    end
    return TE.callback.await('te_mechanic:catalogQuote', NetworkGetNetworkIdFromEntity(currentVehicle),
        GetVehicleClass(currentVehicle), services, rush == true) or { ok = false }
end

--- 'workshopId' and 'index' name the catalog point the target was used at.
function Catalog.open(workshopId, index)
    openWith(false, workshopId, index)
end

--- /admintuning. The command lives on the server and checks the ACE there;
--- only those allowed arrive here.
RegisterNetEvent('te_mechanic:openAdminTuning', function()
    if isOpen then return Catalog.close() end

    openWith(true)
    if isOpen then Notify.info('admin.tuning_opened') end
end)

--- Vehicle controls in the showroom. They change nothing about the order:
--- horn, doors, bonnet and boot are there for looking, so the customer sees
--- what he orders.
local DOOR_COUNT = 6

--- Demonstrates the customer vehicle's horn.
---
--- 'StartVehicleHorn' requires network ownership: the customer car almost never
--- belongs to the mechanic's client, and then the call fizzles out without an
--- error. So control is requested first, and without it
--- 'SoundVehicleHornThisFrame' is set every frame: that works without ownership
--- and is the variant the game itself uses for other vehicles.
--- 'on' = false stops the horn, anything else starts it.
---
--- The horn holds as long as the button is held. The UI sends one message on
--- press and one on release (StageControls.jsx).
local hornHold = false

function Catalog.horn(on)
    if not currentVehicle or not DoesEntityExist(currentVehicle) then return false end

    if on == false then
        hornHold = false
        return true
    end

    hornHold = true
    if honking then return true end

    local vehicle = currentVehicle
    honking = true

    CreateThread(function()
        if not NetworkHasControlOfEntity(vehicle) then
            NetworkRequestControlOfEntity(vehicle)

            -- A short wait is enough: if it fails, the vehicle still honks,
            -- just locally.
            local waited = 0
            while not NetworkHasControlOfEntity(vehicle) and waited < 250 do
                Wait(25)
                waited = waited + 25
            end
        end

        -- The upper limit is a safety net, not a play duration.
        --
        -- If the release never comes (panel closed, window lost, NUI hangs),
        -- the vehicle would otherwise honk forever. Ten seconds is longer than
        -- anyone holds the button and short enough not to annoy anyone.
        -- 'SoundVehicleHornThisFrame' presses the horn anew in EVERY frame.
        -- For an ordinary horn that sounds continuous, but a MUSIC horn
        -- restarts the same note sixty times per second and sounds like
        -- spamming the horn key.
        --
        -- 'StartVehicleHorn' instead plays one continuous sound over a
        -- duration. But there is NO counterpart to stop it, and how the native
        -- behaves on early release is not documented.
        --
        -- 'NORMAL', not 'HELDDOWN'.
        --
        -- 'HELDDOWN' forces a HELD continuous tone. The stock horn can do that,
        -- a melody horn cannot: it plays a sequence of notes and stays
        -- completely silent in this mode.
        --
        -- 'NORMAL' lets every horn play what it has to play.
        local HORN_MODE = GetHashKey('NORMAL')
        local ends = GetGameTimer() + 10000

        -- Trigger ONCE instead of re-triggering.
        --
        -- Each 'StartVehicleHorn' restarts the sound, so re-triggering every
        -- 300 ms sounds like short choppy honking. The button itself holds
        -- cleanly; the UI was never the cause.
        local started = false

        while hornHold and GetGameTimer() < ends and DoesEntityExist(vehicle) do
            -- Ownership can change while honking, so ask fresh each time.
            -- Without it only the per-frame path remains; it sounds worse,
            -- but is better than silence.
            if NetworkHasControlOfEntity(vehicle) then
                if not started then
                    -- Prime the horn control briefly.
                    --
                    -- From the Cfx forum ("Playing horn for a vehicle that has
                    -- a player inside", thread 210332): without this priming
                    -- MELODY horns stay silent, while the stock horn plays
                    -- anyway. Measured here too: index -1 sounded, index 5 did
                    -- not.
                    --
                    -- 86 is INPUT_VEH_HORN. That the mechanic is not sitting in
                    -- the vehicle does not matter: the call sets the control
                    -- value, it does not require a driver seat.
                    --
                    -- The original uses 100 iterations. Ten are enough and keep
                    -- the delay under two tenths of a second; longer would make
                    -- the button feel sluggish.
                    for _ = 1, 10 do
                        SetControlNormal(0, 86, 1.0)
                        Wait(0)
                    end

                    -- 'forever' set to true.
                    --
                    -- With false a melody horn did not play, even with the mode
                    -- already on 'NORMAL'. The fourth parameter is called
                    -- 'forever' according to the native; the assumption is that
                    -- the note sequence does not finish otherwise.
                    StartVehicleHorn(vehicle, 10000, HORN_MODE, true)
                    started = true
                end
                Wait(50)
            else
                -- This path restarts the horn in EVERY frame. With a melody
                -- you only hear its first moment, sixty times per second,
                -- which sounds like a short chirp.
                SoundVehicleHornThisFrame(vehicle)
                Wait(0)
            end
        end

        -- Cut off on release.
        --
        -- There is no counterpart to stop it. But a new trigger REPLACES the
        -- running sound, so that ends it.
        --
        -- A duration of 1 ms was audible (a short honk on release); a
        -- millisecond is not nothing. With 0 the replacement sound should not
        -- start at all and the running one should still end.
        --
        -- Should the game read 0 as "not specified" and honk anyway, the next
        -- step is to drop the cut-off entirely: the sound then runs on for its
        -- remaining duration after release, and the upper limit above would
        -- have to go down from ten seconds to about one, with the drawback that
        -- longer holding has to be re-triggered again.
        if started and DoesEntityExist(vehicle)
            and NetworkHasControlOfEntity(vehicle)
        then
            StartVehicleHorn(vehicle, 0, HORN_MODE, false)
        end

        hornHold = false
        honking = false
    end)

    return true
end

function Catalog.toggleDoor(index)
    if not currentVehicle or not DoesEntityExist(currentVehicle) then return nil end
    if type(index) ~= 'number' or index < 0 or index >= DOOR_COUNT then return nil end

    if opened[index] then
        SetVehicleDoorShut(currentVehicle, index, false)
        opened[index] = nil
    else
        SetVehicleDoorOpen(currentVehicle, index, false, false)
        opened[index] = true
    end

    return opened[index] == true
end

local function shutDoors()
    if currentVehicle and DoesEntityExist(currentVehicle) then
        for index in pairs(opened) do
            SetVehicleDoorShut(currentVehicle, index, false)
        end
    end

    opened = {}
end

function Catalog.close()
    if not isOpen then return end

    isOpen = false
    adminMode = false
    shutDoors()
    Orbit.stop()
    Preview.stop()
    currentVehicle = nil

    Page.release()
    Page.send({ action = 'closeCatalog' })
end

function Catalog.preview(selection)
    Preview.apply(selection or {})
end

function Catalog.compare(showDraft, selection)
    if showDraft then
        Preview.apply(selection or {})
    else
        Preview.reset()
    end
end

--- 'deposit' is what the page showed; the server refuses the order when more would be due.
function Catalog.submit(services, values, rush, deposit)
    if not currentVehicle then return { ok = false, reason = 'general.vehicle_not_found' } end

    local plate = Const.Plate(GetVehicleNumberPlateText(currentVehicle))

    local response = TE.callback.await('te_mechanic:submitOrder', {
        plate        = plate,
        services     = services,
        values       = values,
        rush         = rush == true,
        deposit      = tonumber(deposit) or 0,
        vehicleClass = GetVehicleClass(currentVehicle),
        netId        = NetworkGetNetworkIdFromEntity(currentVehicle),
        type         = 'tuning',
    })

    if response and response.ok then
        -- The draft is undone on the vehicle: the customer should not drive
        -- around with the finished look while the order is still open.
        Preview.reset()
        Catalog.close()
        return response
    end

    -- A rejected order must not fail silently. The reason is a locale key, so
    -- it can be shown as it is.
    --
    -- 'service' is the NAME of the service that caused it. A bare "this
    -- business does not offer that" for a selection of twenty items is not
    -- information but a search task.
    local reason = response and response.reason or 'general.internal_error'
    local service = response and response.service or nil

    if service then
        -- 'detail' fills the reason's placeholder where it has one (missing
        -- station). Without it a raw %s would stand there.
        local detail = response and response.detail or nil
        local text = detail and L(reason, L('station.' .. detail)) or L(reason)

        Notify.error('catalog.rejected_for', service, text)
    else
        Notify.error(reason)
    end

    return { ok = false, reason = reason, service = service }
end

function Catalog.focus(view)
    Orbit.focus(view)
end

--- The admin installation. No order, no money, no waiting time.
---
--- The order is the same as at the end of a real work step, for the same
--- reason: first the server says yes and records what ONLY it knows (tuning
--- table, paint protection, wear), then the client sets what is visible on the
--- vehicle, and only then is it saved. The other way round, half the work would
--- already be on the car on a no.
function Catalog.submitAdmin(services, values)
    if not adminMode then return { ok = false, reason = 'general.no_permission' } end
    if not currentVehicle or not DoesEntityExist(currentVehicle) then
        return { ok = false, reason = 'general.vehicle_not_found' }
    end

    local vehicle = currentVehicle
    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))

    local response = TE.callback.await('te_mechanic:adminApply', {
        plate        = plate,
        services     = services,
        values       = values,
        vehicleClass = GetVehicleClass(vehicle),
    })

    if not response or not response.ok then
        local reason = response and response.reason or 'admin.tuning_failed'
        Notify.error(reason)
        return { ok = false, reason = reason }
    end

    -- The preview is already on the vehicle. Leaving it is not enough,
    -- though: it remembers what it would have to undo, and Preview.stop() on
    -- close would do exactly that. So forget the preview first, then install
    -- for real.
    Preview.forget()

    local count = 0

    for _, serviceId in ipairs(services) do
        local service = Pricing.findService(serviceId)

        if service and Install.apply(vehicle, service, values and values[serviceId]) then
            count = count + 1
        end
    end

    -- Straight into the database, without parking; otherwise the installation
    -- is gone after the next despawn.
    --
    -- Set the mod kit explicitly, do not rely on 'Install.apply': there it
    -- happens as a side effect, and if no service applies above, reading here
    -- would happen without the kit. Why that matters is explained at
    -- Persistence.saveNow in client/vehicle/persistence.lua.
    SetVehicleModKit(vehicle, 0)

    TE.callback.await('te_mechanic:adminSaveProps', plate,
        exports.te_bridge:getVehicleProperties(vehicle))

    Catalog.close()
    Notify.success('admin.tuning_done', count)

    return { ok = true }
end
