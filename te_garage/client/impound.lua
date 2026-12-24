-- Client side impound connection.
--
-- /impound opens the impound modal in the NUI. The officer enters reason +
-- duration, confirms, and the actual impound event is triggered through the
-- NUI (RegisterNUICallback 'impoundConfirm').

local function canImpound()
    local pd = { job = PlayerJob(), identifier = TE.getCharacterId() }
    return Permissions.CanImpound(pd.job)
end

local function getTargetVehicle(maxDist)
    maxDist = maxDist or 4.0
    local ped = PlayerPedId()

    -- Sitting inside is not allowed: you must stand next to the vehicle.
    if IsPedInAnyVehicle(ped, false) then
        return nil
    end

    local pc = GetEntityCoords(ped)
    local closest, closestDist = 0, maxDist + 0.01
    for _, veh in ipairs(GetGamePool('CVehicle')) do
        if DoesEntityExist(veh) then
            local d = #(GetEntityCoords(veh) - pc)
            if d < closestDist then
                closestDist = d
                closest = veh
            end
        end
    end
    return closest ~= 0 and closest or nil
end

-- Pending plate + netId waiting for the modal's confirmation. So nobody can
-- pass a foreign plate through the NUI (anti-cheat). The server needs the
-- netId as delete fallback in case the vehicle is not in its tracking
-- (shop purchase, restart, foreign spawn).
local pendingImpound = nil
local pendingNetId   = nil

--- Impound lots that fit this vehicle type – sorted by distance, the
--- nearest first. The modal preselects it: as a rule you tow to where you
--- are standing.
local function impoundOptions(vehType)
    local pos = GetEntityCoords(PlayerPedId())
    local out = {}

    for id, g in pairs(Config.Garages) do
        if g.kind == 'impound' and g.type == vehType then
            out[#out+1] = {
                id    = id,
                label = g.label or id,
                -- Always a real number: math.huge or nil would either create
                -- invalid JSON when packing or tear a gap into the array –
                -- then the whole list would arrive as an object in the NUI
                -- and the select field would stay empty.
                distance = g.coords and (#(g.coords - pos) + 0.0) or 999999.0,
            }
        end
    end

    table.sort(out, function(a, b) return a.distance < b.distance end)
    return out
end

-- ESC watcher, see below. Declared ahead, because it needs
-- closeImpoundModal, which is only defined after openImpoundModal.
local watchEsc

local function openImpoundModal(plate, netId, defaultFee, options)
    pendingImpound = plate
    watchEsc()
    pendingNetId   = netId
    GarageNui.open({
        action = 'openImpound',
        plate  = plate,
        maxDays           = Config.ImpoundMaxDays or 365,
        reasonMinLen      = Config.ImpoundReasonMinLen or 5,
        defaultFee        = defaultFee,
        impounds          = options,
    }, { onTimeout = function() pendingImpound, pendingNetId = nil, nil end })
end

local function closeImpoundModal()
    pendingImpound = nil
    pendingNetId   = nil
    GarageNui.close({ action = 'closeImpound' })
end

TE.command('impound', { help = L('chat_impound') }, function()
    if not canImpound() then
        return TriggerEvent('te_garage:notify', 'no_permission', 'error')
    end
    if IsPedInAnyVehicle(PlayerPedId(), false) then
        return TriggerEvent('te_garage:notify', 'impound_get_out', 'error')
    end

    local veh = getTargetVehicle(4.0)
    if not veh then
        return TriggerEvent('te_garage:notify', 'no_vehicle', 'error')
    end

    -- Trim both sides. GTA pads plates to eight characters, at the FRONT
    -- too: "D54SD" becomes " D54SD  " on the vehicle. If only the back is
    -- trimmed, " D54SD" goes to the server and `WHERE plate = ?` finds no
    -- row – the officer then gets "vehicle not found or already impounded"
    -- although the vehicle stands in front of him. Affects every plate
    -- shorter than eight characters, so most.
    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then
        return TriggerEvent('te_garage:notify', 'no_vehicle', 'error')
    end

    local feeType     = GarageVehicleFeeType(veh)
    -- No matching lot? Then do not even open the modal – the server would
    -- refuse anyway, so the vehicle does not end up in an impound nobody can
    -- get it out of.
    local options = impoundOptions(feeType)
    if #options == 0 then
        return TriggerEvent('te_garage:notify', 'no_impound_for_type', 'error')
    end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    TE.callback.trigger('te_garage:impoundDefaultFee', function(fee)
        openImpoundModal(plate, netId, fee, options)
    end, feeType)
end)

-----------------------------------------------------------------------
-- NUI callbacks for the modal
-----------------------------------------------------------------------
RegisterNUICallback('impoundConfirm', function(data, cb)
    if not pendingImpound or pendingImpound ~= data.plate then
        -- Only close if really OUR OWN modal is open.
        --
        -- That is the "state out of step" case: pendingImpound is on another
        -- plate, so the modal is open and ours – then it should go away,
        -- otherwise every further click is refused without anything
        -- happening.
        --
        -- If pendingImpound is nil, we have no modal open at all. Then
        -- NOTHING may be closed here: closeImpoundModal unconditionally calls
        -- GarageNui.close and would take the focus from the garage
        -- panel, which would then be visible but unusable.
        if pendingImpound then closeImpoundModal() end
        return cb({ ok = false, reason = 'no_pending' })
    end

    TriggerServerEvent('te_garage:impound', {
        plate     = pendingImpound,
        netId     = pendingNetId,
        garageId  = data.garageId,
        reason    = tostring(data.reason or ''),
        days      = tonumber(data.days)    or 0,
        hours     = tonumber(data.hours)   or 0,
        minutes   = tonumber(data.minutes) or 0,
        permanent = data.permanent == true,
        fee       = data.fee,
    })

    closeImpoundModal()
    cb({ ok = true })
end)

RegisterNUICallback('impoundCancel', function(_, cb)
    closeImpoundModal()
    cb({ ok = true })
end)

-- ESC closes the impound modal (own loop, because its NUI is separate from
-- the garage NUI). Only runs while the window is open, not every 500 ms.
local escWatching = false

watchEsc = function()
    if escWatching then return end
    escWatching = true

    CreateThread(function()
        while pendingImpound do
            if IsControlJustReleased(0, 322) then closeImpoundModal() end
            Wait(0)
        end
        escWatching = false
    end)
end

-----------------------------------------------------------------------
-- Officer release NUI callback (tab "impound management")
-----------------------------------------------------------------------
RegisterNUICallback('impoundReleaseByCop', function(data, cb)
    TriggerServerEvent('te_garage:impoundReleaseByCop', data.plate)
    cb({ ok = true })
end)

-- Take an impounded vehicle out of the lot (check the trunk, move it).
--
-- Close the panel first, like for 'unpark' and 'impoundRelease' in
-- client/nui.lua: right after, RequestImpoundCopUnpark puts the officer
-- into the vehicle. Without closing he sat there with NUI focus and a
-- captured mouse while the vehicle preview and its script camera kept
-- running.
RegisterNUICallback('impoundCopUnpark', function(data, cb)
    cb({ ok = true })
    if type(GarageCloseUI) == 'function' then GarageCloseUI() end
    RequestImpoundCopUnpark(data.garageId, data.plate)
end)

RegisterNUICallback('impoundAdminList', function(data, cb)
    TE.callback.trigger('te_garage:impoundAdminList', function(res)
        res = GarageWithSpawnNames(res)
        -- The management searches by model_name. While paging the client
        -- fills in names still missing in the DB – the searched data heals
        -- itself over time.
        GarageReportVehicleMeta(res)
        cb(res)
    end, data.garageId, { page = data.page, search = data.search })
end)
