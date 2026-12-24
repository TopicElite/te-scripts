-- NUI bridge: opens/closes the React UI and relays callbacks to the server.

local uiOpen = false

-- ESC fallback, see below. Declared ahead, because OpenGarageUI starts it,
-- but it needs closeUI, which is only defined afterwards.
local watchEsc

-- Props of the last listed vehicles, plate -> vehicle JSON.
-- The preview needs the props, and they are in every list response anyway
-- – this saves an extra server round trip per click. Replaced with every
-- new list.
local previewProps = {}

-- The preview is an extra (client/preview.lua). If it is missing – file not
-- shipped, load error, deliberately disabled – that must not cripple the
-- garage: without this guard a nil call tears down the whole list callback
-- and the panel does not open at all.
local warnedNoPreview = false
local function preview(fn, ...)
    local f = _G[fn]
    if type(f) ~= 'function' then
        if not warnedNoPreview then
            warnedNoPreview = true
            print(('[te_garage] %s missing – preview disabled. Is client/preview.lua running?'):format(fn))
        end
        return
    end
    return f(...)
end

--- Remembers the props of the listed vehicles.
---
--- Only while the panel is open: the list callbacks run asynchronously, and
--- an answer arriving after closing would otherwise refill the table
--- closeUI() emptied. The vehicle data would then stay until the next open
--- and be used there as preview props, although they belonged to another
--- garage.
local function cachePreviewProps(res)
    if type(res) ~= 'table' or type(res.vehicles) ~= 'table' then return res end
    if not uiOpen then return res end
    for _, v in ipairs(res.vehicles) do
        if type(v) == 'table' and v.plate then
            previewProps[v.plate] = v.vehicle
        end
    end
    return res
end

-- Timeout for opening: if the server never answers (lag, error in the
-- te_garage:list callback, resource restart in the middle of the request),
-- `uiOpen` must not stay stuck forever – otherwise it blocks every further
-- E press without a panel ever showing.
local OPEN_TIMEOUT_MS = 8000

-- Garage the open panel belongs to. Needed to restart the preview after the
-- impound management (see 'previewPaused').
local currentGarageDef = nil

-- Running number of every open attempt.
--
-- Without it this sequence was possible: the player presses E, the server
-- needs two seconds, meanwhile the player presses ESC. closeUI() runs
-- cleanly – then the late answer comes, opens the panel and sets
-- SetNuiFocus(true, true) while uiOpen has long been false. The ESC
-- fallback thread below is then useless, and the player is stuck with a
-- captured mouse.
--
-- Every open and every close counts up; an answer only applies if its
-- number is the current one.
local openSeq = 0

--- Opens the panel. Returns false if one is already open.
---
--- The return value is not cosmetic: client/api.lua must know whether
--- anything opened here before setting CurrentGarage. Otherwise, if a
--- housing script called OpenGarage('house_42') while the panel of another
--- garage was open, CurrentGarage would point to the house garage – and
--- storing with E would end up in the wrong one.
function OpenGarageUI(garageId, garage)
    if uiOpen then return false end
    uiOpen = true
    watchEsc()
    currentGarageDef = garage

    openSeq = openSeq + 1
    local mySeq = openSeq

    local pd = { job = PlayerJob(), identifier = TE.getCharacterId() }
    -- Controls the "impound management" button. Its own permission, not the
    -- one for impounding – the server checks it again anyway.
    local canImpoundAdmin = Permissions.CanManageImpound(pd.job)
    local resolved = false

    CreateThread(function()
        Wait(OPEN_TIMEOUT_MS)
        if not resolved then
            resolved = true
            uiOpen = false
            TriggerEvent('te_garage:notify', 'ui_timeout', 'error')
        end
    end)

    TE.callback.trigger('te_garage:list', function(res)
        if resolved then return end -- timeout already fired, ignore the late answer

        -- IMPORTANT: set right away, BEFORE the openSeq check below.
        --
        -- `resolved` disarms the timeout thread of this open attempt. If we
        -- bail out before, the thread keeps running and strikes eight
        -- seconds later – possibly against another panel opened long ago: it
        -- sets `uiOpen = false` while panel and NUI focus are up. Then the
        -- ESC fallback never applies again (it checks exactly `if uiOpen`),
        -- and the player is stuck with a captured mouse – exactly the state
        -- openSeq should prevent. Plus an unfounded "ui_timeout" error.
        resolved = true

        -- If it was closed in the meantime (ESC, another open attempt), this
        -- answer no longer belongs on screen. Without the check it would set
        -- SetNuiFocus(true, true) with uiOpen == false.
        if openSeq ~= mySeq then return end
        previewProps = {}
        cachePreviewProps(res)
        res = GarageWithSpawnNames(res)
        -- Fill gaps in the vehicle table (model name, real type). This is
        -- where it pays most: every player opens the normal garage list all
        -- the time, and that is where the framework purchases with
        -- type = 'vehicle' are.
        GarageReportVehicleMeta(res)
        preview('GaragePreviewStart', garage)
        GarageNui.open({
            action          = 'open',
            garageId        = garageId,
            garage          = {
                label = garage.label,
                type  = garage.type,
                kind  = garage.kind,
            },
            canImpoundAdmin = canImpoundAdmin,
            -- The client cannot check the ACE permission itself, it comes
            -- with the list response (server/main.lua).
            canManageFleet  = res and res.canManageFleet or false,
            data            = res,
        }, { onTimeout = GarageCloseUI })
    end, garageId)

    return true
end

local function closeUI()
    uiOpen = false
    -- Counting up disarms every list request still running: its answer
    -- must not pull the panel up again afterwards.
    openSeq = openSeq + 1
    preview('GaragePreviewStop')
    previewProps = {}
    currentGarageDef = nil
    TriggerServerEvent('te_garage:viewClosed')
    GarageNui.close({ action = 'close' })
    CurrentGarage = nil
end

-- Somebody else stored or took out a vehicle: the open tab loads its list again.
RegisterNetEvent('te_garage:stockChanged', function()
    if uiOpen then SendNUIMessage({ action = 'stockChanged' }) end
end)

-- client/impound.lua must be able to close the panel too (the officer takes
-- a vehicle out of the lot there). Otherwise exactly that take-out path
-- left the NUI focus open: the officer sat in the freshly spawned vehicle
-- with a captured mouse while the preview kept running.
function GarageCloseUI()
    closeUI()
end

-----------------------------------------------------------------------
-- ESC fallback (Lua side, independent of the NUI)
--
-- The built React UI has its own ESC listener that only resets the local
-- React state on Escape (the panel disappears visually), but NEVER calls
-- the 'close' NUI callback. If the UI does not react cleanly for any
-- reason (render error, white/empty screen, hanging webview),
-- SetNuiFocus(true,true) and `uiOpen` stay active forever – the player is
-- stuck, controls dead, the only way out a resource restart.
--
-- Fix: the same pattern as in client/impound.lua – an own Lua thread
-- listens for ESC (control 322) independently of the NUI state and forces
-- closeUI() as soon as the garage panel is open. Closing twice (JS + Lua
-- both fire) is harmless/idempotent.
-----------------------------------------------------------------------
--
-- Only runs while the panel is open, instead of waking up every 500 ms
-- with the panel closed.
local escWatching = false

watchEsc = function()
    if escWatching then return end
    escWatching = true

    CreateThread(function()
        while uiOpen do
            if IsControlJustReleased(0, 322) then closeUI() end
            Wait(0)
        end
        escWatching = false
    end)
end

-----------------------------------------------------------------------
-- NUI callbacks
-----------------------------------------------------------------------
-- Language of the UI (Config.Locale). The UI asks once before its first
-- render, so no text switches language later.
RegisterNUICallback('locale', function(_, cb)
    cb({ language = Config.Locale or 'en' })
end)

-- Look of the UI from te_bridge (panel > its Config.ui). TE.uiTheme/onUiTheme are missing before te_bridge 1.2.0;
-- the page then keeps the TE UI defaults.
RegisterNUICallback('theme', function(_, cb)
    cb(TE.uiTheme and TE.uiTheme() or {})
end)
if TE.onUiTheme then TE.onUiTheme(function() TE.sendUiTheme() end) end

RegisterNUICallback('close', function(_, cb)
    closeUI(); cb({})
end)

RegisterNUICallback('unpark', function(body, cb)
    closeUI()
    RequestUnpark(body.garageId, body.plate)
    cb({ ok = true })
end)

-- All private vehicles of the player with location (tab "My vehicles").
-- The client adds the model names, the server only knows the hash.
RegisterNUICallback('myVehicles', function(_, cb)
    TE.callback.trigger('te_garage:myVehicles', function(res)
        -- Cache the props too, so the preview also works for vehicles that
        -- are not in this garage.
        res = GarageWithSpawnNames(cachePreviewProps(res))
        GarageReportVehicleMeta(res)
        cb(res)
    end)
end)

-- Sets a waypoint to a vehicle's location.
-- The UI gives the feedback (toast in the panel) – an ox_lib notify would
-- not show well behind the open NUI anyway.
RegisterNUICallback('setWaypoint', function(body, cb)
    local x, y = tonumber(body.x), tonumber(body.y)
    if not x or not y then return cb({ ok = false }) end

    SetNewWaypoint(x, y)
    cb({ ok = true })
end)

RegisterNUICallback('rename', function(body, cb)
    TE.callback.trigger('te_garage:rename', function(res)
        cb(res)
    end, body.plate, body.nickname)
end)

--- Toggles a favourite. Only applies to the player who sets it.
RegisterNUICallback('favourite', function(body, cb)
    TE.callback.trigger('te_garage:favourite', function(res)
        cb(res)
    end, body.plate, body.value == true)
end)

RegisterNUICallback('list', function(body, cb)
    TE.callback.trigger('te_garage:list', function(res)
        res = GarageWithSpawnNames(cachePreviewProps(res))
        GarageReportVehicleMeta(res)
        cb(res)
    end, body.garageId)
end)

-- The impound management is its own menu across the full width: there is
-- nothing to present there, and putting a vehicle into the world for every
-- row would be pure waste. So pause the preview while it is open and
-- resume afterwards.
RegisterNUICallback('previewPaused', function(body, cb)
    if body.paused then
        preview('GaragePreviewStop')
    elseif currentGarageDef then
        preview('GaragePreviewStart', currentGarageDef)
    end
    cb({ ok = true })
end)

-- Selection in the list: put the clicked vehicle into the preview.
-- plate = nil clears the preview (e.g. on a tab change).
RegisterNUICallback('preview', function(body, cb)
    if body.plate and previewProps[body.plate] then
        preview('GaragePreviewSelect', previewProps[body.plate])
    end
    cb({ ok = true })
end)

-----------------------------------------------------------------------
-- Fleet management (tab "Fleet", only with ACE permission)
--
-- The permission is checked exclusively on the server. The callbacks here
-- are pure forwards – whoever calls them without permission gets
-- 'no_permission' back.
-----------------------------------------------------------------------

RegisterNUICallback('fleetList', function(body, cb)
    TE.callback.trigger('te_garage:fleetList', function(res)
        cb(GarageWithSpawnNames(cachePreviewProps(res)))
    end, body.garageId)
end)

RegisterNUICallback('fleetAdd', function(body, cb)
    -- Resolve the model on the client: here we know whether the model
    -- exists, which native type it has and which garage kind it belongs to.
    local resolved = GarageResolveModel(body.model)
    if not resolved.ok then
        return cb({ ok = false, reason = resolved.reason })
    end

    TE.callback.trigger('te_garage:fleetAdd', function(res) cb(res) end, body.garageId, {
        job         = body.job,
        model       = resolved.model,
        vehicleType = resolved.vehicleType,
        minGrade    = body.minGrade,
        count       = body.count,
        platePrefix = body.platePrefix,
        nickname    = body.nickname,
    })
end)

RegisterNUICallback('fleetUpdate', function(body, cb)
    TE.callback.trigger('te_garage:fleetUpdate', function(res) cb(res) end,
        body.garageId, body.plate, { minGrade = body.minGrade, nickname = body.nickname })
end)

RegisterNUICallback('fleetMove', function(body, cb)
    TE.callback.trigger('te_garage:fleetMove', function(res) cb(res) end,
        body.garageId, body.plate, body.toGarageId)
end)

RegisterNUICallback('fleetRemove', function(body, cb)
    TE.callback.trigger('te_garage:fleetRemove', function(res) cb(res) end,
        body.garageId, body.plate)
end)

-- Live check in the add form: checks the typed model without asking the
-- server.
RegisterNUICallback('fleetResolveModel', function(body, cb)
    cb(GarageResolveModel(body.model))
end)

RegisterNUICallback('impoundRelease', function(body, cb)
    closeUI()
    RequestImpoundRelease(body.garageId, body.plate)
    cb({ ok = true })
end)
