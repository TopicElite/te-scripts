Tow = {}

-- Towing.
--
-- The flow has four stations, and each belongs to a different side:
--
--   Customer   target eye on the vehicle - reports the broken-down vehicle
--   Mechanic   gets it on the map, accepts it in the tablet (/werkstatt)
--   Mechanic   drives there, loads it, brings it to the workshop
--   Workshop   the delivery becomes a repair order
--
-- There are deliberately no chat commands for this: a command is a back door
-- only known to whoever read the documentation, next to a target eye the
-- player uses anyway. The customer calls at the vehicle
-- (client/stations/targets.lua), the mechanic accepts in the tablet
-- (client/ui/nui.lua, 'towAccept').
--
-- The server side lives in server/modules/towing.lua: 'requestTow',
-- 'acceptTow', 'deliverTow' and the impound fallback.
--
-- Nothing is attached yet: a vehicle on top of a vehicle syncs badly, so this
-- is explicitly not the first module. Until then the mechanic drives the car
-- to the workshop himself - he has the key through the order.

-- What is currently open, for the mechanic: plate -> { request, blip }
local requests = {}

-- Which order THIS mechanic has accepted. Only one: a tow truck pulls one
-- vehicle.
local carrying = nil

-- What THIS player has open as a customer: plate -> 'open' | 'accepted'.
--
-- Needed for the target eye on the vehicle: 'canInteract' runs constantly
-- while aiming and must not make a server call (see client/bridge/inventory.lua).
-- The state therefore comes through events - set when calling, updated when
-- the order is accepted, withdrawn or expired.
--
-- The flag does not survive a reconnect. That is acceptable: the server
-- rejects a second call for the same plate anyway ('tow.accepted'), the player
-- just sees the option once too often.
local mine = {}

local function config()
    return Config.Towing or {}
end

-- ── Customer ────────────────────────────────────────────────────────────

--- The vehicle in question: the one the player sits in, otherwise the
--- nearest. Whoever stands next to their broken-down car should not have to
--- get in first.
local function subjectVehicle()
    local ped = PlayerPedId()

    local vehicle = GetVehiclePedIsIn(ped, false)
    if vehicle and vehicle ~= 0 and DoesEntityExist(vehicle) then return vehicle end

    vehicle = ClosestVehicle(GetEntityCoords(ped))
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end

    -- The server checks the distance too (25 m). It is checked here already
    -- so the dialog does not open for a car the server then rejects.
    if #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) > (config().callDistance or 10.0) then
        return nil
    end

    return vehicle
end

--- The vehicle in question at this point.
---
--- The target eye passes the entity; without it, a search is done as before.
--- Both stay, because 'Tow.call' should also be callable without the eye.
local function targetVehicle(entity)
    if entity and entity ~= 0 and DoesEntityExist(entity) then return entity end
    return subjectVehicle()
end

--- The plate as it is used everywhere in this module.
local function plateOf(vehicle)
    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then return nil end
    return Const.Plate(GetVehicleNumberPlateText(vehicle))
end

--- Whether the "call workshop" option is offered on the target eye at all.
---
--- Only hides, does not decide: the hard checks stay where they were - the
--- server checks distance (25 m) and the duplicate order itself
--- (server/modules/towing.lua, Towing.request).
function Tow.canCall(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return false end

    -- NO key check.
    --
    -- Anyone standing at a broken-down car should be able to call for help -
    -- the driver need not be the owner, and often the owner is not around.
    -- The emergency repair (client/vehicle/selfrepair.lua, SelfRepair.canOffer)
    -- deliberately stays tied to the key: only someone allowed to drive the
    -- vehicle may do that. Calling is different from working on it yourself.
    --
    -- This opens nothing that was not open anyway: the server never checked
    -- ownership ('Towing.request' in server/modules/towing.lua). It requires
    -- being within 25 m and rejects a second order for the same plate - that
    -- stays. This function only shows or hides the option on the eye.
    --
    -- The invoice still follows the estimate: the towing fee is carried into
    -- the order ('Lifecycle.continuableTow') and goes to its customer, i.e. the
    -- recipient of the estimate ('payerFor' in server/workshop/estimate.lua).
    local plate = plateOf(entity)
    if not plate then return false end

    -- Something is already running for this plate: the own call, someone
    -- else's order this client sees as a mechanic, or the car it is towing
    -- itself.
    if mine[plate] then return false end
    if requests[plate] or plate == carrying then return false end

    return true
end

--- Whether the customer can still withdraw their own order.
---
--- Only while nobody has accepted it: from then on a tow truck is on its way,
--- and you do not recall that with one click.
---
--- No key check here, matching 'Tow.canCall'. 'mine[plate]' already says THIS
--- client placed the order, and a key check would be harmful: whoever may call
--- without a key must also be able to cancel, otherwise they are stuck in
--- their own order until someone accepts it.
function Tow.canCancel(entity)
    local plate = plateOf(entity)
    if not plate then return false end

    return mine[plate] == 'open'
end

-- For which vehicle the selection is currently open. The client remembers
-- plate and location here and not in the UI: what goes to the server it
-- should have read itself, not received back from the panel.
local calling = nil

--- Open the workshop selection.
---
--- The selection IS the confirmation. A yes/no dialog would have had nothing
--- to decide - the player had already made up their mind when clicking the
--- option. Now they pick the workshop, see who is working there and read what
--- the workshop learns about them.
--- 'mode' is 'call' (the first call) or 'move' (redirect, because nobody is
--- left at the chosen workshop). Both are the same selection - anything else
--- would be a second view for the same decision.
function Tow.call(entity, mode)
    local vehicle = targetVehicle(entity)
    if not vehicle then return Notify.error('general.vehicle_not_found') end

    -- Without a plate there is nothing to call for, and further down there
    -- would be 'mine[nil] = ...' - a runtime error.
    local plate = plateOf(vehicle)
    if not plate then return Notify.error('general.vehicle_not_found') end

    local coords = GetEntityCoords(vehicle)

    local response = TE.callback.await('te_mechanic:towWorkshops')

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    calling = {
        mode = mode == 'move' and 'move' or 'call',
        plate = plate,
        -- As three numbers and not as vector3: what goes over the network
        -- becomes a table on the other side, and the server reads it that way
        -- (Towing.request).
        coords = { x = coords.x, y = coords.y, z = coords.z },
        fee = response.fee,
    }

    Page.focus()
    Page.send({
        action = 'towCall',
        tow = {
            mode      = calling.mode,
            plate     = plate,
            fee       = response.fee,
            workshops = response.workshops or {},
            share     = response.share or {},
        },
    })
end

--- The selection closed without anything happening.
function Tow.closeCall()
    calling = nil
    Page.release()
end

--- The call itself - triggered from the panel (client/ui/nui.lua, 'towSubmit').
function Tow.submit(workshopId)
    local request = calling
    calling = nil
    Page.release()

    if not request then return false end
    if type(workshopId) ~= 'string' or not Config.Workshops[workshopId] then
        Notify.error('general.wrong_workshop')
        return false
    end

    local label = Config.Workshops[workshopId].label

    if request.mode == 'move' then
        local moved = TE.callback.await('te_mechanic:reassignTow',
            request.plate, workshopId)

        if not moved or not moved.ok then
            Notify.error(moved and moved.reason or 'general.internal_error')
            return false
        end

        Notify.success('tow.moved', label)
        return true
    end

    local response = TE.callback.await('te_mechanic:requestTow',
        request.plate, request.coords, workshopId)

    if not response or not response.ok then
        Notify.error(response and response.reason or 'general.internal_error')
        return false
    end

    mine[request.plate] = 'open'
    Notify.success('tow.requested', label, Money(request.fee or 0))

    return true
end

--- Withdraw the own order.
---
--- Needed since expiry to the impound is off (server/modules/towing.lua,
--- Towing.expire): an order nobody accepts now stays - and as long as it does,
--- the server rejects any new one for the same plate. Without this path the
--- customer would never get out of their own order.
function Tow.cancel(entity)
    local vehicle = targetVehicle(entity)
    local plate = plateOf(vehicle)

    if not plate or not mine[plate] then return Notify.info('tow.nothing_open') end

    local response = TE.callback.await('te_mechanic:cancelTow', plate)

    if not response or not response.ok then
        -- An order the server no longer knows, this client need not know
        -- either - otherwise the option stays forever.
        if response and response.reason == 'order.not_found' then mine[plate] = nil end
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    mine[plate] = nil
    Notify.info('tow.withdrawn', plate)
end

--- The order has been accepted - from here there is nothing to withdraw.
RegisterNetEvent('te_mechanic:towAccepted', function(plate, workshopLabel)
    if type(plate) ~= 'string' then return end

    if mine[plate] then mine[plate] = 'accepted' end
    Notify.info('tow.accepted', workshopLabel or '?')
end)

-- ── Mechanic ────────────────────────────────────────────────────────────

local function coordsOf(request)
    local coords = request and request.coords
    if type(coords) ~= 'table' then return nil end
    if type(coords.x) ~= 'number' or type(coords.y) ~= 'number' then return nil end

    return vector3(coords.x, coords.y, coords.z or 0.0)
end

local function addBlip(request)
    local coords = coordsOf(request)
    if not coords then return nil end

    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)

    SetBlipSprite(blip, config().blipSprite or 380)
    SetBlipColour(blip, config().blipColour or 5)
    SetBlipScale(blip, 0.9)
    SetBlipAsShortRange(blip, false)

    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L('tow.blip', request.plate))
    EndTextCommandSetBlipName(blip)

    return blip
end

local function forget(plate)
    local entry = requests[plate]
    if not entry then return end

    if entry.blip and DoesBlipExist(entry.blip) then RemoveBlip(entry.blip) end
    requests[plate] = nil
end

--- A new order. Only arrives at mechanics on duty - the server decides whom
--- it addresses (Permissions.isOnDuty).
RegisterNetEvent('te_mechanic:towRequest', function(request)
    if type(request) ~= 'table' or type(request.plate) ~= 'string' then return end

    -- A colleague's order he handed back is an open one again, with a marker.
    local known = requests[request.plate]
    if known and not known.request.colleague then return end

    requests[request.plate] = { request = request, blip = addBlip(request) }

    -- With distance: the marker is on the map, but whether it is two streets
    -- or half the island away reads faster as a number. Costs nothing - the
    -- coordinates just arrived.
    local coords = coordsOf(request)
    local away = coords and math.floor(#(GetEntityCoords(PlayerPedId()) - coords)) or nil

    Notify.info('tow.incoming', request.plate, away or '?')

    -- If the tablet is open, the new order should show up in it without the
    -- mechanic closing and reopening it.
    Nui.refresh()
end)

--- Management only: a colleague accepted this order. A row in the tablet, no
--- marker - he drives there, not the management.
RegisterNetEvent('te_mechanic:towColleague', function(request)
    if type(request) ~= 'table' or type(request.plate) ~= 'string' then return end

    forget(request.plate)
    requests[request.plate] = { request = request }
    Nui.refresh()
end)

--- Someone else was faster. The marker must go, otherwise three mechanics
--- drive to a vehicle that was picked up long ago.
RegisterNetEvent('te_mechanic:towTaken', function(plate, workshopLabel)
    if type(plate) ~= 'string' then return end
    if plate == carrying then return end

    if requests[plate] then
        forget(plate)
        Notify.info('tow.taken_by', workshopLabel or '?', plate)
        Nui.refresh()
    end
end)

--- The order is gone - withdrawn (Towing.cancel) or expired (Towing.expire,
--- currently switched off).
RegisterNetEvent('te_mechanic:towExpired', function(plate)
    if type(plate) ~= 'string' then return end

    forget(plate)
    mine[plate] = nil
    if plate == carrying then carrying = nil end

    Nui.refresh()
end)

--- The vehicle has arrived at the workshop (Towing.deliver).
---
--- The customer's flag must go. Without that, the "call tow service" option
--- would stay hidden on this plate for the rest of the session - even after
--- they picked the car up again long ago.
RegisterNetEvent('te_mechanic:towDone', function(plate)
    if type(plate) ~= 'string' then return end

    mine[plate] = nil
end)

--- towReopened: the tow truck handed the order back - it is open again. For
--- the customer that means: cancelling works again.
---
--- towRejected: the requested workshop declined.
---
--- 'mine[plate]' EXPLICITLY stays 'open'. Both of the customer's ways out via
--- ox_target on the vehicle ('Tow.canCancel') depend on it: redirect to another
--- workshop or cancel entirely. The request still exists on the server - it is
--- only invisible to the declining workshop. With 'mine[plate] = nil' here the
--- customer would lose both options and their plate would stay blocked,
--- because expiry is switched off.
---
--- towAborted: the workshop ended the order for good.
---
--- Unlike rejection, 'mine[plate]' is CLEARED here: the order no longer exists
--- on the server. If the flag stayed, the customer would still have the
--- options on the vehicle, but both would run into 'order.not_found' - and no
--- new order could be placed either ('Tow.canCall' checks exactly this flag).
RegisterNetEvent('te_mechanic:towAborted', function(plate, workshopLabel)
    if type(plate) ~= 'string' then return end

    mine[plate] = nil
    Notify.warn('tow.aborted', workshopLabel or '?')
end)

RegisterNetEvent('te_mechanic:towRejected', function(plate, workshopLabel)
    if type(plate) ~= 'string' then return end

    Notify.warn('tow.rejected', workshopLabel or '?')
end)

RegisterNetEvent('te_mechanic:towReopened', function(plate)
    if type(plate) ~= 'string' then return end

    if mine[plate] then mine[plate] = 'open' end
    Notify.warn('tow.released_customer')
end)

--- The customer withdrew. Its own event because the mechanic should learn of
--- it: a marker that disappears without a word looks like a bug.
RegisterNetEvent('te_mechanic:towWithdrawn', function(plate)
    if type(plate) ~= 'string' then return end

    -- Release the towed car FIRST, before checking 'requests[plate]'.
    --
    -- If the workshop management aborts an accepted order ('Towing.abort'),
    -- this message also goes to the mechanic towing it. 'forget' only clears
    -- marker and tablet row, so 'carrying' would stay set: he would hang on an
    -- order the server no longer knows - delivery impossible, handing back
    -- impossible, and no new one could be accepted ('tow.already_carrying').
    -- For the other ways here (reject, redirect, cancel) 'carrying' cannot
    -- match - they all require an order not yet accepted.
    local war = carrying == plate
    if war then carrying = nil end

    if not requests[plate] and not war then return end

    local aborted = war or requests[plate].request.colleague ~= nil
    forget(plate)
    Notify.info(aborted and 'tow.aborted_other' or 'tow.withdrawn_other', plate)
    Nui.refresh()
end)

--- Where this mechanic can deliver: anywhere on the grounds of his workshop.
---
--- A single point is not enough. The menu point of the workshop garage
--- ('Const.CustodyPoints(workshop)') with 25 m around it
--- ('Config.Towing.deliverDistance') can lie 40+ m from the counter, at the
--- other end of the lot. Whoever drives the towed car into the HALL, as
--- everyone does, was outside, delivery never triggered, and no order was
--- created.
---
--- So the GROUNDS count, not one point on them: counter, custody point, the
--- retrieval spots and the work places (lifts, paint booth). These are exactly
--- the places where vehicles stand in this workshop anyway, they are all less
--- than 25 m apart, and so the chain covers the whole yard without gaps.
---
--- @return table list of vector3, @return string|nil name of the workshop
local function deliveryPoints()
    local job = PlayerJob()
    local workshop = job and job.name and Config.Workshops[job.name]
    if not workshop then return {}, nil end

    return Const.DeliveryPoints(workshop), workshop.label
end

--- How far the vehicle still is from the nearest delivery point.
--- 'nil' if there is none or the vehicle was not found.
local function deliveryDistance(coords, points)
    local nearest = nil

    for _, point in ipairs(points) do
        local distance = #(coords - point)
        if not nearest or distance < nearest then nearest = distance end
    end

    return nearest
end

--- Only runs while this mechanic is towing a vehicle.
---
--- Not a permanent loop: the thread starts on accept and ends on delivery or
--- giving up. Without an accepted order, towing costs nothing.
local function watchDelivery()
    CreateThread(function()
        local interval = config().deliverCheckMs or 2000

        -- So a failure does not send the same message every two seconds: it
        -- is reported once, retried continuously.
        local told = nil

        -- The "you are almost there" hint likewise only once. Without it,
        -- whoever stands in front of the workshop with the car and nothing
        -- happens could not tell whether they are too far away or something
        -- is broken.
        local hinted = false

        while carrying do
            Wait(interval)

            local plate = carrying
            if not plate then break end

            local points, label = deliveryPoints()
            local vehicle = Work.vehicleForPlate(plate)
            local reach = config().deliverDistance or 25.0

            local away = vehicle and vehicle ~= 0 and DoesEntityExist(vehicle)
                and #points > 0
                and deliveryDistance(GetEntityCoords(vehicle), points)
                or nil

            -- Say once when the car is near the workshop but not close enough
            -- yet. The limit is deliberately wide: whoever is 150 m away is at
            -- the workshop looking for the spot - whoever drives across town
            -- should not be bothered with it.
            if away and away > reach then
                if not hinted and away <= 150.0 then
                    hinted = true
                    Log.debug('Delivery %s: %.0f m left to the nearest delivery point ' ..
                        'of %s (reach %.0f m, %d points)', plate, away,
                        tostring(label), reach, #points)
                    Notify.info('tow.deliver_closer', math.floor(away), label or '?')
                end
            end

            if away and away <= reach then
                local response = TE.callback.await('te_mechanic:deliverTow', plate)

                -- During the callback the order may have been handed back or
                -- expired. Then what has happened since counts, not what this
                -- pass intended.
                if carrying ~= plate then break end

                if response and response.ok then
                    carrying = nil
                    forget(plate)
                    Notify.success('tow.delivered', plate)
                    break
                end

                -- Not accepted does not mean given up: the car is there, the
                -- order still stands, it keeps trying.
                local reason = response and response.reason or 'general.internal_error'

                if told ~= reason then
                    told = reason
                    Notify.warn(reason)
                end
            end
        end
    end)
end

--- What this mechanic is towing right now - or nothing.
function Tow.carrying()
    return carrying
end

--- The open tow orders as the tablet shows them.
---
--- Plate, location, distance, time and - if the server sent it - the
--- customer. Sorted by distance: the order around the corner is on top.
function Tow.open()
    local here = GetEntityCoords(PlayerPedId())
    local list = {}

    -- NOT 'os.time()': the 'os' library only exists on the server; on the
    -- client it is nil and the whole call dies with a script error.
    -- 'GetCloudTimeAsInt' returns the same unit - Unix seconds - in which the
    -- server writes 'requestedAt' (server/modules/towing.lua).
    local now = GetCloudTimeAsInt()

    for plate, entry in pairs(requests) do
        local coords = coordsOf(entry.request)
        local at = tonumber(entry.request.requestedAt)

        list[#list + 1] = {
            plate       = plate,
            coords      = coords and { x = coords.x, y = coords.y, z = coords.z } or nil,
            distance    = coords and math.floor(#(here - coords)) or nil,
            requestedAt = at,

            -- How long it has been waiting, in minutes.
            --
            -- Computed here and not in the UI: the UI gets a number, not a
            -- timestamp it would have to compare against another clock. That
            -- server and client clock can differ by a few seconds does not
            -- matter for "3 minutes ago".
            waited      = at and math.max(0, math.floor((now - at) / 60)) or nil,

            customer    = entry.request.customer,
            phone       = entry.request.phone,
            mine        = plate == carrying,
            colleague   = entry.request.colleague,
        }
    end

    -- Without coordinates to the very end: what cannot be found helps nobody
    -- at the top of the list.
    table.sort(list, function(a, b)
        return (a.distance or math.huge) < (b.distance or math.huge)
    end)

    return list
end

--- Fetch the state from the server.
---
--- Needed because 'te_mechanic:towRequest' is only sent at the moment of the
--- call: whoever goes on duty afterwards or restarts the resource would have
--- an empty map although orders are open. Runs when the tablet opens, i.e.
--- exactly when the mechanic looks.
function Tow.sync()
    local response = TE.callback.await('te_mechanic:listTows')
    if not response or not response.ok then return false end

    local seen = {}

    for _, request in ipairs(response.requests or {}) do
        if type(request.plate) == 'string' then
            seen[request.plate] = true

            local entry = requests[request.plate]
            local colleagues = request.colleague ~= nil

            if entry and (entry.request.colleague ~= nil) == colleagues then
                entry.request = request
            else
                forget(request.plate)
                requests[request.plate] = { request = request, blip = not colleagues and addBlip(request) or nil }
            end
        end
    end

    -- What the server no longer tracks does not belong on the map either.
    for plate in pairs(requests) do
        if not seen[plate] then forget(plate) end
    end

    -- The server knows better than this client what this mechanic is towing:
    -- a resource restart clears 'carrying', the order remains.
    if type(response.carrying) == 'string' then
        if carrying ~= response.carrying then
            carrying = response.carrying
            watchDelivery()
        end
    else
        carrying = nil
    end

    return true
end

--- Accept an open order. The plate comes from the tablet
--- (client/ui/nui.lua, 'towAccept') - the selection is a list in the UI.
function Tow.accept(plate)
    if carrying then return Notify.warn('tow.already_carrying', carrying) end
    if type(plate) ~= 'string' or plate == '' then return Notify.info('tow.no_requests') end

    local response = TE.callback.await('te_mechanic:acceptTow', plate)

    if not response or not response.ok then
        -- An order the server no longer knows does not belong on the map
        -- either.
        if response and response.reason == 'order.not_found' then forget(plate) end
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    carrying = plate

    local coords = coordsOf(response.request) or coordsOf(requests[plate] and requests[plate].request)
    if coords then SetNewWaypoint(coords.x, coords.y) end

    Notify.success('tow.accepted_by_me', plate)
    watchDelivery()
    Nui.refresh()

    return true
end

--- Decline a request without accepting it.
---
--- Counterpart of 'Tow.accept'. The order only disappears for this workshop;
--- the customer keeps it and can redirect it (server: 'Towing.reject').
function Tow.reject(plate)
    if type(plate) ~= 'string' or plate == '' then return Notify.info('tow.no_requests') end

    local response = TE.callback.await('te_mechanic:rejectTow', plate)

    if not response or not response.ok then
        -- What the server no longer knows does not belong on the map - same
        -- reasoning as in 'Tow.accept'.
        if response and response.reason == 'order.not_found' then forget(plate) end
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    -- Clear marker and tablet row here. The server sends 'towWithdrawn' to
    -- everyone NOTIFIED, and that includes this session - but waiting for our
    -- own message would mean the button does nothing for a moment.
    forget(plate)

    Notify.info('tow.rejected_done', plate)
    Nui.refresh()

    return true
end

--- End the order for good - the customer is gone.
---
--- Without a plate, the one currently towed applies. That is the in-game case:
--- the mechanic stands in front of the empty spot and wants to get rid of the
--- order, not hand it back (server: 'Towing.abort').
function Tow.abort(plate)
    plate = (type(plate) == 'string' and plate ~= '' and plate) or carrying
    if not plate then return Notify.info('tow.nothing_open') end

    local response = TE.callback.await('te_mechanic:abortTow', plate)

    if not response or not response.ok then
        if response and response.reason == 'order.not_found' then
            if carrying == plate then carrying = nil end
            forget(plate)
        end
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    -- Release here instead of waiting for our own 'towWithdrawn', otherwise
    -- the button does nothing for a moment. The watcher ('watchDelivery') runs
    -- on 'while carrying' and so ends by itself.
    if carrying == plate then carrying = nil end
    forget(plate)

    Notify.info('tow.aborted_done', plate)
    Nui.refresh()

    return true
end

--- Hand back the accepted order. Happens in game more often than it seems:
--- the car is in a tunnel, in the water, under a bridge.
function Tow.release()
    if not carrying then return Notify.info('tow.nothing_carried') end

    local plate = carrying

    -- Release on the server too.
    --
    -- Otherwise the server would keep the order as accepted, nobody else could
    -- accept it and the car would stay forever - with the impound fallback
    -- (Towing.expire) switched off, nothing else clears it.
    local response = TE.callback.await('te_mechanic:releaseTow', plate)

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    carrying = nil
    forget(plate)

    Notify.info('tow.released', plate)

    -- It is an open order again, for him as well: row and marker come back
    -- from the server, which tells only the others about it.
    Tow.sync()
    Nui.refresh()

    return true
end

-- Markers are client state and do not survive a resource restart - but the
-- blip does, if nobody removes it.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for plate in pairs(requests) do forget(plate) end
end)
