Nui = {}

local isOpen = false
local openTimeoutMs = 8000

-- Which workshop is currently open. Needed for everything the tablet does
-- besides displaying - opening a storage area, for example.
local current = nil

-- Is the order board currently running in te_tablet's workshop app instead
-- of our own window? Then focus and window belong to the tablet, and what
-- would otherwise go through Page.send goes there as an event.
local embedded = false
local watchRun = 0

-- The loop that keeps sending the snapshot while the tablet is open. Defined
-- further down, but already needed by opening.
local watchTablet

function Nui.workshop()
    return isOpen and current or nil
end

--- Where this workshop's shelves are, alphabetically by area.
---
--- The tablet shows them as signposts, not as a choice: there is ONE storage,
--- and every shelf opens the same one. Going to "storage" in the tablet opens
--- the inventory's stash view directly.
local function storageAreas(workshopId)
    local workshop = Config.Workshops[workshopId]
    local areas = {}

    for area in pairs(workshop and workshop.storage or {}) do
        areas[#areas + 1] = area
    end

    table.sort(areas)
    return areas
end

--- Is the mechanic standing at a shelf of his workshop right now?
---
--- The tablet opens anywhere (the mechanic carries it), the STORAGE does not:
--- whoever can reach into his shelves from the car does not need shelves. The
--- reach is in 'Config.Storage.reach' (Config.Parts) and deliberately
--- larger than the target eye's at the shelf - here one stands, not aims.
---
--- Applies to ALL shelf points of the workshop: there is one storage, and
--- every shelf opens the same one (see Const.StashId).
local function atStorage(workshopId)
    local workshop = Config.Workshops[workshopId]
    if not workshop then return false end

    local reach = (Config.Storage and Config.Storage.reach) or Config.InteractionDistance
    local here = GetEntityCoords(PlayerPedId())

    for area in pairs(workshop.storage or {}) do
        for _, point in ipairs(Const.StoragePoints(workshop, area)) do
            if #(here - vector3(point.x, point.y, point.z)) <= reach then return true end
        end
    end

    return false
end

--- What the workshop part of the snapshot contains. One place, so opening
--- and refreshing do not drift apart.
local function workshopPayload(workshopId, withAreas)
    local workshop = Config.Workshops[workshopId]

    return {
        id        = workshopId,
        label     = workshop.label,
        kind      = workshop.kind,
        areas     = withAreas and storageAreas(workshopId) or nil,
        atStorage = atStorage(workshopId),
    }
end

-- A refusal carries its text: most reasons of the server exist only in the Lua texts, not in the UI's JSON.
-- Texts with a placeholder stay out, the caller has the values and reports them itself.
local function withMessage(answer)
    if type(answer) ~= 'table' or answer.ok ~= false or type(answer.reason) ~= 'string' then return answer end

    local text = L(answer.reason)
    if text ~= answer.reason and not text:find('%%') then answer.message = text end
    return answer
end

-- A callback that throws never answers, and the panel hangs forever waiting.
local function register(name, handler)
    RegisterNUICallback(name, function(data, cb)
        local ok, result = pcall(handler, data or {})

        if not ok then
            Log.error('NUI callback %s: %s', name, tostring(result))
            return cb({ ok = false, reason = 'general.internal_error' })
        end
        cb(withMessage(result) or { ok = true })
    end)
end

local function callback(name, ...)
    return TE.callback.await('te_mechanic:' .. name, ...)
end

-- The UI asks once at load which language to show (Config.Locale; texts in locales/<lang>.json).
register('locale', function()
    return { language = Config.Locale or 'en' }
end)

-- Look of the UI from te_bridge (panel > its Config.ui). Without a theme the page keeps the TE UI defaults.
register('theme', function()
    return TE.uiTheme and TE.uiTheme() or {}
end)
if TE.onUiTheme then TE.onUiTheme(function() TE.sendUiTheme() end) end

-- ── The tablet in hand ──────────────────────────────────────────────────
--
-- Purely visual, so no call fails if any of it does not work: a model that
-- does not load must not hold up the order board.

local tabletProp = nil
local tabletHeld = false

local function tabletConfig()
    return Config.Tablet or {}
end

local function dropTablet()
    tabletHeld = false

    if tabletProp then
        DeleteEntity(tabletProp)
        tabletProp = nil
    end

    local anim = tabletConfig().anim
    if anim then StopAnimTask(PlayerPedId(), anim.dict, anim.clip, 3.0) end
end

local function holdTablet()
    local config = tabletConfig()
    if config.enabled == false or tabletHeld then return end

    tabletHeld = true

    CreateThread(function()
        local ped = PlayerPedId()
        local model = joaat(config.model)

        if TE.requestModel(model, 3000) then
            tabletProp = CreateObject(model, GetEntityCoords(ped), true, true, false)

            AttachEntityToEntity(tabletProp, ped, GetPedBoneIndex(ped, config.bone or 28422),
                config.pos.x, config.pos.y, config.pos.z,
                config.rot.x, config.rot.y, config.rot.z,
                true, true, false, true, 1, true)

            SetModelAsNoLongerNeeded(model)
        end

        local anim = config.anim

        -- Kept alive like during work (client/work/progress.lua): while the
        -- tablet is open the pose should hold - even if an emote or a jolt
        -- clears it.
        if anim and TE.requestAnimDict(anim.dict, 3000) then
            while tabletHeld do
                ped = PlayerPedId()

                if not IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then
                    TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, -3.0, -1, 49, 0.0,
                        false, false, false)
                end

                Wait(400)
            end
        end
    end)
end

function Nui.close()
    if not isOpen then return end

    isOpen = false
    current = nil
    dropTablet()

    -- The estimate flag closes too.
    --
    -- If the tablet closes while an estimate was open, 'offerOpen' would
    -- otherwise stay true - and 'diagnosisClose' would refuse every focus
    -- release from then on, forcing players to reconnect.
    Diagnosis.closeOffer()

    if embedded then
        embedded = false
        TriggerEvent('te_mechanic:boardClosed')
        return
    end

    Page.release()
    Page.send({ action = 'close' })
end

--- Shows the order board in te_tablet's workshop app if the mechanic carries
--- his tablet. 'message' is a window that also opens there (diagnosis, job
--- card). False means: use our own window.
function Nui.inTablet(message)
    if isOpen then return false end
    if GetResourceState('te_tablet') ~= 'started' then return false end

    local ok, shown = pcall(function()
        return exports.te_tablet:OpenWorkshop(message)
    end)

    return ok and shown == true
end

function Nui.open(workshopId)
    if isOpen then return end
    if Nui.inTablet() then return end
    isOpen = true

    local resolved = false

    CreateThread(function()
        Wait(openTimeoutMs)
        if resolved then return end

        resolved = true
        isOpen = false
        Notify.error('general.internal_error')
    end)

    local response = callback('listOrders')
    if resolved then return end
    resolved = true

    if not response or not response.ok then
        isOpen = false
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}
    current = workshopId

    holdTablet()
    Page.focus()
    Page.send({
        action     = 'open',
        identifier = playerData.identifier,
        workshop   = workshopPayload(workshopId, true),
        tows       = Tow.open(),
        carrying   = Tow.carrying(),
    })

    watchTablet()

    -- Fetch the open tow orders from the server afterwards. NOT before
    -- opening: that would be a second server call the tablet waits for, and a
    -- tablet needing two answers fails to open twice as often. What this
    -- client already knows is in the message above; what the server adds
    -- comes later through 'Nui.refresh'.
    CreateThread(function()
        if Tow.sync() then Nui.refresh() end
    end)
end

--- Refresh without closing the tablet.
---
--- The same approach as the vehicle menu (client/vehicle/carmenu.lua,
--- CarMenu.refresh): a second message with the same snapshot, which the UI
--- lays over its current state. Called from the loop below and from towing
--- whenever something changes there.
function Nui.refresh()
    if not isOpen or not current then return end

    local message = {
        action   = 'update',
        workshop = workshopPayload(current, false),
        tows     = Tow.open(),
        carrying = Tow.carrying(),
    }

    if embedded then return TriggerEvent('te_mechanic:board', message) end
    Page.send(message)
end

--- The loop while the tablet is open.
---
--- Not permanent: it starts on opening and ends on closing, like the delivery
--- watcher when towing. It only sends when something changed - and every few
--- seconds anyway, so the distances to tow orders update while the mechanic
--- drives.
watchTablet = function()
    watchRun = watchRun + 1
    local run = watchRun

    CreateThread(function()
        local was = nil
        local ticks = 0

        while isOpen and run == watchRun do
            Wait(1000)
            if not isOpen or run ~= watchRun then break end

            ticks = ticks + 1

            -- The fingerprint is the state that toggles a button: at storage
            -- yes/no, what is being towed, which orders are open.
            local plates = {}
            for _, tow in ipairs(Tow.open()) do plates[#plates + 1] = tow.plate end

            local now = ('%s|%s|%s'):format(
                tostring(atStorage(current)),
                tostring(Tow.carrying()),
                table.concat(plates, ','))

            if now ~= was or ticks % 5 == 0 then
                was = now
                Nui.refresh()
            end
        end
    end)
end

--- The job card at the vehicle: one order, its state, who has it, and the
--- handles to work it. Deliberately not the whole board - the mechanic is
--- standing at a car, not at the counter.
function Nui.openOrder(workshopId, plate)
    if isOpen then return end

    local response = callback('orderForPlate', plate)

    if not response or not response.ok then
        return Notify.warn(response and response.reason or 'order.none_for_vehicle', plate)
    end

    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}

    local message = {
        action     = 'vehicleOrder',
        identifier = playerData.identifier,
        order      = response.order,
        -- Comes from the server answer, not from 'playerData.job' - we do not
        -- look up the grade here ourselves (server/order/api.lua).
        isBoss     = response.isBoss == true,
        discountRange = { min = response.minDiscount or 1, max = response.maxDiscount or 0 },
        workshop   = {
            id    = workshopId,
            label = Config.Workshops[workshopId].label,
            kind  = Config.Workshops[workshopId].kind,
        },
    }

    if Nui.inTablet(message) then return end

    isOpen = true
    current = workshopId

    holdTablet()
    Page.focus()
    Page.send(message)
end

-- The counterpart for te_tablet: the tablet fetches here the snapshot that
-- 'Nui.open' otherwise sends to our own window, and signs off when the
-- mechanic leaves the area. Permissions are still checked by every single
-- call on the server - this only decides where the board is shown.
exports('BoardOpen', function()
    local job = ({ job = PlayerJob(), identifier = TE.getCharacterId() } or {}).job
    local workshopId = job and job.name

    if not workshopId or not Config.Workshops[workshopId] then return nil end
    if isOpen and not embedded then return nil end

    local playerData = { job = PlayerJob(), identifier = TE.getCharacterId() } or {}

    isOpen = true
    embedded = true
    current = workshopId

    watchTablet()

    CreateThread(function()
        if Tow.sync() then Nui.refresh() end
    end)

    return {
        action     = 'open',
        identifier = playerData.identifier,
        workshop   = workshopPayload(workshopId, true),
        tows       = Tow.open(),
        carrying   = Tow.carrying(),
    }
end)

function Nui.send(message)
    if embedded then return TriggerEvent('te_mechanic:board', message) end
    Page.send(message)
end

-- Sent by the server after every change of an order of the own workshop. With
-- nothing open there is nothing to refresh: opening reads anew.
RegisterNetEvent('te_mechanic:orderUpdated', function(orderId)
    if isOpen and current then Nui.send({ action = 'orderUpdated', id = orderId }) end
end)

RegisterNetEvent('te_invoices:refreshData', function()
    if isOpen and current then Nui.send({ action = 'ordersChanged' }) end
end)

exports('BoardClose', function()
    if not embedded then return end

    embedded = false
    isOpen = false
    current = nil
    Diagnosis.closeOffer()
end)

register('close', function()
    Nui.close()
    return { ok = true }
end)

register('orderForPlate', function(data)
    if type(data.plate) ~= 'string' then
        return { ok = false, reason = 'general.internal_error' }
    end

    return callback('orderForPlate', Const.Plate(data.plate))
end)

register('listOrders', function()
    return callback('listOrders')
end)

register('myOrders', function()
    return callback('myOrders')
end)

register('acceptOrder', function(data)
    return callback('acceptOrder', tonumber(data.orderId))
end)

register('releaseOrder', function(data)
    return callback('releaseOrder', tonumber(data.orderId))
end)

-- The quote. The customer gets a dialog with total and deposit, see
-- client/ui/billing.lua.
--
-- The plate comes along from the job card: the server needs the vehicle's
-- netId to resolve its value, and this client finds that only through the
-- plate.
register('sendQuote', function(data)
    local plate = type(data.plate) == 'string' and Const.Plate(data.plate) or nil
    return Billing.sendQuote(tonumber(data.orderId), plate)
end)

-- Finishing an order and billing it are one action for the mechanic: he presses
-- "done" and the customer gets his invoice. They stayed separate in the code,
-- and since nothing ever triggered the second half, orders sat in 'done'
-- forever - blocking their own vehicle from being booked in again.
--
-- Billing happens INSIDE the call, not in a separate thread. Otherwise the
-- answer came back before the invoice, the panel reloaded the order - and no
-- longer found it when nothing was open (employee price, service without
-- parts): the server bills such orders at once, and billed ones are no longer
-- returned by 'orderForPlate'. The card stayed on "in progress" and the second
-- click failed. So the answer itself says how it ended ('billed').
--
-- An order that is already DONE but not billed (the invoice failed the first
-- time) is billed again here - otherwise there is no button for it, and the
-- order blocks its vehicle.
register('completeOrder', function(data)
    local orderId = tonumber(data.orderId)
    local response = callback('completeOrder', orderId)

    if not response then return { ok = false, reason = 'general.internal_error' } end

    local extra = type(response.extra) == 'table' and response.extra or {}
    local done = not response.ok and response.reason == 'order.already_done'

    -- Already billed: done, not an error.
    if done and extra.state == 'billed' then
        return { ok = true, billed = true, alreadyDone = true, state = 'billed' }
    end

    local order = response.ok and response.order
        or (done and extra.state == 'done' and { id = extra.id, plate = extra.plate })

    if not order then return response end

    local billed, payment = Billing.forOrder(order)
    billed = billed == true

    if billed then
        Log.debug('Order #%s completed and billed', tostring(order.id))
    else
        -- WARN and not INFO: an order that is done and has no invoice blocks
        -- its vehicle for every further order. Not a side note - it is the
        -- state a mechanic reports as 'nothing works any more'.
        Log.debug('Order #%s is done, billing failed - ' ..
            'it stays DONE and can be billed again or cancelled without an ' ..
            'invoice', tostring(order.id))
    end

    return {
        ok     = true,
        order  = response.order,
        billed = billed,
        state  = billed and 'billed' or 'done',
        payment = billed and payment or nil,
    }
end)

register('cancelOrder', function(data)
    return callback('cancelOrder', tonumber(data.orderId))
end)

-- Agreed discounts: contracts with factions and individual customers.
register('discounts', function()
    return callback('discounts')
end)

register('jobList', function()
    return callback('jobList')
end)

register('setAgreedDiscount', function(data)
    local response = callback('setAgreedDiscount', {
        kind         = data.kind,
        target       = data.target,
        targetSource = tonumber(data.targetSource),
        scope        = data.scope,
        percent      = tonumber(data.percent) or 0,
        note         = data.note,
    })

    if not response or not response.ok then
        local extra = response and response.extra

        if type(extra) == 'table' then
            Notify.error(response.reason, extra[1], extra[2])
        else
            Notify.error(response and response.reason or 'general.internal_error')
        end
    else
        Notify.success('discount.saved')
    end

    return response
end)

register('removeAgreedDiscount', function(data)
    local response = callback('removeAgreedDiscount', tonumber(data.id))

    if not response or not response.ok then
        Notify.error(response and response.reason or 'general.internal_error')
    else
        Notify.success('discount.removed')
    end

    return response
end)

-- The discount the workshop gives itself. The server checks the limits, here
-- we only report what it says.
register('setDiscount', function(data)
    local percent = math.floor(tonumber(data.percent) or 0)
    local response = callback('setDiscount', tonumber(data.orderId), percent)

    if not response or not response.ok then
        local extra = response and response.extra

        if type(extra) == 'table' then
            Notify.error(response.reason, extra[1], extra[2])
        else
            Notify.error(response and response.reason or 'general.internal_error')
        end
    elseif percent > 0 then
        Notify.success('discount.set', percent)
    else
        Notify.success('discount.cleared')
    end

    return response
end)

-- How the finished order ends: the car stays in the workshop garage for
-- pickup, or it goes straight back to the customer.
--
-- Notified here and not in the UI: the panel silently drops a failed action
-- and only reloads, so the mechanic would see a button that does nothing. The
-- reasons ('bill first', 'not in the garage') are exactly what he needs to
-- know.
register('releasePickup', function(data)
    local cancel = data.cancel == true
    local response = callback('releasePickup', tonumber(data.orderId), cancel)

    if not response or not response.ok then
        Notify.error(response and response.reason or 'general.internal_error')
    else
        Notify.success(cancel and 'pickup.revoked' or 'pickup.released')
    end

    return response
end)

register('handOverVehicle', function(data)
    local response = callback('handOverVehicle', tonumber(data.orderId))

    if not response or not response.ok then
        Notify.error(response and response.reason or 'general.internal_error')
    elseif response.parked then
        Notify.success('pickup.handed_garage', response.garage or '?')
    else
        Notify.success('pickup.handed')
    end

    return response
end)

register('handOverOrder', function(data)
    return callback('handOverOrder', tonumber(data.orderId), tonumber(data.targetSource))
end)

register('missingParts', function(data)
    return callback('missingParts', tonumber(data.orderId))
end)

-- Starting a step is not a tablet action: the work happens at the vehicle. The
-- panel closes and Work.perform takes over, which books the parts, walks the
-- mechanic to the shelf and fits the part. Everything else (reset, skip,
-- finish) is a bookkeeping call and goes straight to the server.
register('stepAction', function(data)
    local index = tonumber(data.index)

    -- 'start' works ONE step, 'startAuto' chains the rest. Both leave the
    -- tablet: work happens at the vehicle.
    if (data.action == 'start' or data.action == 'startAuto')
        and type(data.order) == 'table'
    then
        local auto = data.action == 'startAuto'
        Nui.close()

        CreateThread(function()
            if auto then
                Work.chain(data.order, index)
            else
                Work.perform(data.order, index)
            end
        end)

        return { ok = true, deferred = true }
    end

    return callback('stepAction', data.action, tonumber(data.orderId), index)
end)

register('colleagues', function()
    return callback('colleagues')
end)

-- ── Tow orders ──────────────────────────────────────────────────────────
--
-- Accepted and returned in the tablet, through the functions in
-- client/work/towing.lua.
--
-- Every answer brings the list along: after the click the UI should not have
-- to ask again to know what applies now.
local function towState(ok, reason)
    return {
        ok       = ok ~= false,
        reason   = reason,
        tows     = Tow.open(),
        carrying = Tow.carrying(),
    }
end

-- There is deliberately no 'towList' callback: the list travels with the
-- tablet snapshot ('open') and is refreshed through 'update' - a separate
-- fetch path would be a third copy of the same data.

-- The workshop choice on the CUSTOMER's side (client/work/towing.lua). It is
-- not part of the tablet - it is a window of its own with its own close path,
-- like the quote and the inspection sticker.
register('towSubmit', function(data)
    return { ok = Tow.submit(data.workshop) == true }
end)

register('towCallClose', function()
    Tow.closeCall()
    return { ok = true }
end)

register('towAccept', function(data)
    local plate = type(data.plate) == 'string' and Const.Plate(data.plate) or nil
    if not plate or plate == '' then return towState(false, 'general.internal_error') end

    -- Notified in 'Tow.accept' - with the reason the server gives.
    return towState(Tow.accept(plate) == true)
end)

register('towReject', function(data)
    local plate = type(data.plate) == 'string' and Const.Plate(data.plate) or nil
    if not plate or plate == '' then return towState(false, 'general.internal_error') end

    -- Notified in 'Tow.reject' - with the reason the server gives.
    return towState(Tow.reject(plate) == true)
end)

register('towAbort', function(data)
    -- Without a plate the vehicle currently towed applies (Tow.abort).
    local plate = type(data.plate) == 'string' and Const.Plate(data.plate) or nil

    return towState(Tow.abort(plate) == true)
end)

register('towRelease', function()
    return towState(Tow.release() == true)
end)

register('serviceBook', function(data)
    if type(data.plate) ~= 'string' or data.plate == '' then
        return { ok = false, reason = 'general.vehicle_not_found' }
    end

    return callback('serviceBook', Const.Plate(data.plate))
end)

-- The mechanic stands at the counter with the car in front of him. Typing the
-- plate off the bumper is busywork, so the panel offers to read it.
register('nearestPlate', function()
    local coords = GetEntityCoords(PlayerPedId())
    local vehicle = ClosestVehicle(coords)

    if not vehicle or vehicle == 0 or not DoesEntityExist(vehicle) then
        return { ok = false, reason = 'general.vehicle_not_found' }
    end

    -- WITHOUT a plate this is a rejection, not an answer with a gap.
    --
    -- 'Const.Plate' returns nil for a vehicle without plate text - a bicycle
    -- is enough, and 'GetClosestVehicle' takes the nearest of any kind. On
    -- serialisation the key disappears, the UI gets '{ ok = true }' and calls
    -- a string method on 'undefined' (PlateBar.jsx). On a render error React
    -- unmounts the WHOLE tree - and the focus stays on this page. Result: a
    -- black screen with a mouse cursor, no way out except reconnecting.
    local plate = Const.Plate(GetVehicleNumberPlateText(vehicle))
    if not plate then return { ok = false, reason = 'general.vehicle_not_found' } end

    return { ok = true, plate = plate }
end)

-- The storage is an inventory stash, so it shows the inventory's own view:
-- tablet closed, inventory open. Maintaining a second UI for crates would be
-- work without value - and it was always a tick out of date.
register('openStash', function()
    local workshopId = Nui.workshop()
    if not workshopId then return { ok = false, reason = 'general.no_permission' } end

    -- The tablet opens anywhere, the storage does not.
    --
    -- Notified here and not in the UI - the same reason as for
    -- 'releasePickup': the panel silently drops a failed action, the mechanic
    -- would see a button that does nothing. The UI may also disable the
    -- button, it gets 'workshop.atStorage' for that - but the decision is
    -- made here.
    if not atStorage(workshopId) then
        Notify.error('storage.too_far')
        return { ok = false, reason = 'storage.too_far' }
    end

    -- No storage area in the call: there is ONE storage per workshop. The
    -- shelves in the workshop remain walk targets, but they all point to the
    -- same inventory.
    --
    -- Close first, then open. The other way round the tablet's NUI focus lies
    -- over the inventory, and the mechanic clicks into nothing.
    Nui.close()
    Inventory.openStash(workshopId)

    return { ok = true }
end)

register('catalogPreview', function(data)
    Catalog.preview(data.selection)
    return { ok = true }
end)

register('catalogQuote', function(data)
    return Catalog.quote(type(data.services) == 'table' and data.services or {}, data.rush == true)
end)

register('catalogCompare', function(data)
    Catalog.compare(data.showDraft, data.selection)
    return { ok = true }
end)

register('catalogSubmit', function(data)
    return Catalog.submit(data.services or {}, data.values or {}, data.rush == true, data.deposit)
end)

-- /admintuning: the same button, a different path. No order, no money,
-- installed at once - the server checks the permission, not this panel.
register('catalogAdminSubmit', function(data)
    return Catalog.submitAdmin(data.services or {}, data.values or {})
end)

register('catalogClose', function()
    Catalog.close()
    return { ok = true }
end)

-- The customer's custody spot (client/work/custody.lua).
register('custodyClose', function()
    Page.release()
    return { ok = true }
end)

register('custodyReclaim', function(data)
    local orderId = tonumber(data.orderId)
    local plate = type(data.plate) == 'string' and data.plate or nil

    -- Without an order id it is a car standing in the yard without an order -
    -- its id is then 'parked:<plate>' and not a number.
    if not orderId and not plate then
        return { ok = false, reason = 'general.internal_error' }
    end

    -- Release the focus first: reclaiming waits for the server, and a window
    -- that stays open meanwhile looks like one that hangs.
    Page.release()

    if not orderId then
        return { ok = CustodyDesk.reclaimParked(plate) == true }
    end

    return { ok = CustodyDesk.reclaim(orderId, plate) == true }
end)

-- The inspection sticker at a police check (client/police/inspection.lua).
--
-- It is not part of the tablet: its own window, its own close path. The focus
-- is released there and not here, so exactly one place releases it.
register('inspectionClose', function()
    Inspect.close()
    return { ok = true }
end)

-- The estimate (client/work/diagnosis.lua).
register('estimateRecipients', function()
    local response = TE.callback.await('te_mechanic:nearbyPlayers')
    return { ok = true, players = response and response.players or {} }
end)

register('estimateSend', function(data)
    -- Release the focus first: the call waits for the server, and a window
    -- that stays open meanwhile looks like one that hangs.
    Page.release()
    return { ok = Diagnosis.sendEstimate(data) == true }
end)

register('estimateAnswer', function(data)
    Diagnosis.closeOffer()
    Page.release()

    return { ok = Diagnosis.answerEstimate(tonumber(data.id), data.accepted == true) == true }
end)

register('estimateClose', function()
    Diagnosis.closeOffer()
    Page.release()

    return { ok = true }
end)

register('diagnosisClose', function()
    -- Not while an estimate is open: the mechanic can send it to himself, and
    -- then this window closes at the same moment the other one opens.
    if not Diagnosis.offerOpen() then Page.release() end

    return { ok = true }
end)

register('createRepairOrder', function(data)
    if type(data.plate) ~= 'string' or type(data.services) ~= 'table' then
        return { ok = false, reason = 'general.internal_error' }
    end

    local response = Diagnosis.createOrder(data.plate, data.services)
    if response and response.ok then Page.release() end

    return response or { ok = false, reason = 'general.internal_error' }
end)

register('orbitTurn', function(data)
    Orbit.turn(tonumber(data.x) or 0.0, tonumber(data.y) or 0.0)
    return { ok = true }
end)

register('orbitZoom', function(data)
    Orbit.zoom(tonumber(data.steps) or 0.0)
    return { ok = true }
end)

register('orbitFocus', function(data)
    Orbit.focus(data.view)
    return { ok = true, interior = Orbit.isInterior() }
end)

register('orbitInterior', function(data)
    Orbit.setInterior(data.on == true)
    return { ok = true, interior = Orbit.isInterior() }
end)

register('vehicleHorn', function(data)
    -- 'on = false' comes when the button is released.
    return { ok = Catalog.horn(not (data and data.on == false)) }
end)

register('vehicleDoor', function(data)
    local open = Catalog.toggleDoor(tonumber(data.index))
    if open == nil then return { ok = false, reason = 'general.vehicle_not_found' } end

    return { ok = true, open = open }
end)

-- ── Vehicle menu ────────────────────────────────────────────────────────
--
-- What concerns the vehicle itself the client does; what must be saved goes
-- through the server. The split matters: a door is shut again after getting
-- out, a neon colour should stay.

register('vehicleMenuClose', function()
    CarMenu.close()
    return { ok = true }
end)

register('carDoor', function(data)
    return { ok = CarMenu.door(tonumber(data.index)) }
end)

register('carWindow', function(data)
    return { ok = CarMenu.window(tonumber(data.index)) }
end)

register('carEngine', function()
    return { ok = CarMenu.engine() }
end)

-- There is no 'carLights': see the note on the light switch in
-- client/vehicle/carmenu.lua. The driver uses H for the lights.

register('carIndicator', function(data)
    return { ok = CarMenu.indicator(data.side) }
end)

register('carSeat', function(data)
    return { ok = CarMenu.seat(tonumber(data.index)) }
end)

register('carTuning', function(data)
    return { ok = CarMenu.store(data.fields) }
end)

-- Neon patterns. They run only on this machine and are not saved - so they
-- do NOT go through carTuning: only what the server must know lands there. A
-- running pattern is a gimmick at the wheel, not a state of the vehicle.
--
-- Only at the wheel, like everything else about the lights: the server also
-- accepts neon changes only from the driver, and a passenger starting a
-- pattern would be the only one to see it.
local function neonResult(ok, reason)
    CarMenu.refresh()

    if not ok and reason == 'neon_off' then
        return { ok = false, reason = 'vehicle.neon_off_hint' }
    end

    return { ok = ok ~= false, running = TuningFx.currentNeonAnimation() }
end

register('carNeonAnimation', function(data)
    local vehicle = CarMenu.vehicle()
    if not vehicle then return { ok = false, reason = 'general.vehicle_not_found' } end
    if GetPedInVehicleSeat(vehicle, -1) ~= PlayerPedId() then
        return { ok = false, reason = 'vehicle.driver_only' }
    end

    -- 'blink' from the config or 'custom:5' for a custom pattern.
    local id = type(data.id) == 'string' and #data.id <= 32 and data.id or nil
    local running = TuningFx.currentNeonAnimation()

    -- The same pattern again means: switch off.
    if not id or id == running then
        TuningFx.stopNeonAnimation()
        return neonResult(true)
    end

    return neonResult(TuningFx.startNeonAnimation(vehicle, id))
end)

-- Play a pattern from the editor before it is saved. Checked as when saving
-- (Tuning.neonPattern), so the preview shows nothing the server cuts off
-- afterwards.
register('carNeonPreview', function(data)
    local vehicle = CarMenu.vehicle()
    if not vehicle then return { ok = false, reason = 'general.vehicle_not_found' } end
    if GetPedInVehicleSeat(vehicle, -1) ~= PlayerPedId() then
        return { ok = false, reason = 'vehicle.driver_only' }
    end

    local pattern = Tuning.neonPattern(data.pattern, data.slot)
    if not pattern then
        TuningFx.stopNeonAnimation()
        return neonResult(false)
    end

    return neonResult(TuningFx.startNeonAnimation(vehicle, nil, pattern))
end)

-- ── Editors ─────────────────────────────────────────────────────────────

register('tuneEditorOpen', function(data)
    local vehicle = CarMenu.vehicle()
    if not vehicle then return { ok = false, reason = 'general.vehicle_not_found' } end

    return { ok = TuneEditor.open(data.mode, vehicle) }
end)

register('tuneEditorClose', function()
    TuneEditor.close()
    CarMenu.refresh()
    return { ok = true }
end)

register('tuneEditorField', function(data)
    return { ok = TuneEditor.setField(data.field, tonumber(data.value)) }
end)

register('tuneEditorSelect', function(data)
    return { ok = TuneEditor.selectPoint(tonumber(data.index)) }
end)

register('tuneEditorAdd', function()
    return { ok = TuneEditor.addPoint() }
end)

register('tuneEditorCopy', function()
    return { ok = TuneEditor.copyPoint() }
end)

register('tuneEditorRemove', function()
    return { ok = TuneEditor.removePoint() }
end)

register('tuneEditorMirror', function()
    return { ok = TuneEditor.mirrorPoint() }
end)

-- Relative, in steps. The UI's sliders use 'tuneEditorSetPoint'; this path
-- stays for anything that still works in steps.
register('tuneEditorMove', function(data)
    return { ok = TuneEditor.movePoint(data.axis, tonumber(data.delta)) }
end)

-- Set a point to an absolute value - as the slider shows it. No push back:
-- the UI holds the value, a round trip per slider step would make the slider
-- jump under the mouse.
register('tuneEditorSetPoint', function(data)
    return { ok = TuneEditor.setPoint(tonumber(data.index), data.axis, tonumber(data.value)) }
end)

-- 'burst' only comes with the backfire editor: the values as currently set
-- in the sliders. "Test" shows exactly those, not the saved state.
register('tuneEditorPreview', function(data)
    if type(data.burst) == 'table' then TuneEditor.setBurst(data.burst) end

    return { ok = TuneEditor.preview() }
end)

register('tuneEditorSave', function(data)
    if type(data.burst) == 'table' then TuneEditor.setBurst(data.burst) end

    local fields = TuneEditor.result()
    if not fields then return { ok = false } end

    local saved = CarMenu.store(fields)

    if saved then
        TuneEditor.commit()
        TuneEditor.close()
    else
        Log.debug('Editor %s: save rejected', tostring(TuneEditor.mode()))
    end

    return { ok = saved, reason = not saved and 'editor.save_failed' or nil }
end)

register('drafts', function()
    return callback('drafts')
end)

register('saveDraft', function(data)
    return callback('saveDraft', data.label, data.services, data.values)
end)

register('loadDraftCode', function(data)
    return callback('loadDraftCode', data.code)
end)

register('renameDraft', function(data)
    return callback('renameDraft', tonumber(data.id), data.label)
end)

--- The emergency exit if the mouse cursor ever gets stuck.
---
--- The known causes are fixed, but a window that holds the focus without the
--- player being able to close it is the most expensive kind of bug in this
--- resource: it costs a reconnect, and until then the character stands
--- frozen in the world. Knowing the known paths there does not mean there are
--- no others.
---
--- The command takes the focus, closes every window and resets the flags. It
--- cannot break anything: whoever has nothing open loses nothing - an
--- unfinished order lives on the server, not in this window.
function Nui.closeAll()
    -- The REAL close paths, not just the message to the UI.
    --
    -- A bare 'closeCatalog' would leave the camera running: 'Catalog.close'
    -- carries 'Orbit.stop' and 'Preview.stop', 'CarMenu.close' and
    -- 'TuneEditor.close' the same. Removing only the window leaves the player
    -- in an orbit camera without a window - and the preview parts would stay
    -- on the vehicle unpaid.
    --
    -- 'pcall', because this command is called in a broken state: if one of
    -- these functions trips, the rest should still clean up. An emergency exit
    -- that can abort itself is none.
    pcall(function() if Catalog and Catalog.close then Catalog.close() end end)
    pcall(function() if CarMenu and CarMenu.close then CarMenu.close() end end)
    pcall(function() if TuneEditor and TuneEditor.close then TuneEditor.close() end end)
    pcall(function() if Inspect and Inspect.close then Inspect.close() end end)
    pcall(function() if Tow and Tow.closeCall then Tow.closeCall() end end)
    pcall(function() Dialog.cancel() end)
    pcall(function() Nui.close() end)
    pcall(function() Diagnosis.closeOffer() end)

    -- AND the windows that have no close path of their own in Lua.
    --
    -- 'close' in App.jsx only removes the tablet. Estimate, diagnosis,
    -- custody, tow choice and confirmation lie ON TOP and would stay -
    -- visible, without focus, impossible to close. Exactly the state this
    -- command is built against. Hence 'resetAll', which clears every panel
    -- state over there.
    Page.send({ action = 'resetAll' })

    Page.release()
end

Command('uifix', function()
    Nui.closeAll()
    Notify.info('general.ui_released')
end)

-- Otherwise the prop survives a resource stop as an object in the world.
AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    dropTablet()
end)

--- Is the mechanic holding the tablet right now? For the watchdog (client/work/watchdog.lua).
function Nui.isTabletHeld()
    return tabletHeld
end
