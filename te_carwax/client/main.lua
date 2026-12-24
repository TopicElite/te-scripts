-- The FiveM client has no os library.
-- _timeDelta = server unix time - GetGameTimer()/1000, updated with every answer of the server so
-- getUnixTime() stays in step.
local bridge = exports.te_bridge
Config.Locale = TE.setLocale(Config.Locale)
local locale = TE.locale
local _timeDelta = 0

local function getUnixTime()
    return math.floor(GetGameTimer() / 1000 + _timeDelta)
end

local function syncTime(serverTime)
    if serverTime and serverTime > 0 then
        _timeDelta = serverTime - GetGameTimer() / 1000
    end
end

-- The animation runs with the progress bar of te_bridge (its anim field), which starts it with the
-- bar and stops it at the end or on cancel. Emote names of the config mapped to GTA animations.
local AnimMap = {
    clean  = { dict = 'timetable@maid@cleaning_surface@base', clip = 'base', flag = 1 },
    clean2 = { dict = 'timetable@maid@cleaning_surface@base', clip = 'base', flag = 1 },
}
local AnimFallback = { dict = 'timetable@maid@cleaning_surface@base', clip = 'base', flag = 1 }

local function animFor(emote)
    local a = AnimMap[emote] or AnimFallback
    -- An unknown dictionary would break the progress bar: fall back.
    if not a.dict or not DoesAnimDictExist(a.dict) then
        return AnimFallback
    end
    return a
end

local function getSealantCfg(tier)
    for _, s in ipairs(Config.Services) do
        if s.type == 'sealant' and s.tier == tier then return s end
    end
end

local protectionLoopVeh = false

local function startProtectionLoop(vehicle, waxOverride)
    if protectionLoopVeh == vehicle then return end
    protectionLoopVeh = vehicle

    CreateThread(function()
        local firstWax = waxOverride
        while TE.cache.vehicle == vehicle do
            local now    = getUnixTime()
            local waxExp = firstWax or Entity(vehicle).state.te_wax
            firstWax     = nil

            local sealTier = Entity(vehicle).state.te_seal_tier
            local sealExp  = Entity(vehicle).state.te_seal_exp
            if waxExp and waxExp > now then
                SetVehicleDirtLevel(vehicle, Config.DirtLevel)
                WashDecalsFromVehicle(vehicle, 1.0)
            elseif sealTier and sealExp and sealExp > now then
                local sealCfg = getSealantCfg(sealTier)
                if sealCfg then
                    if GetVehicleDirtLevel(vehicle) > sealCfg.dirtCap then
                        SetVehicleDirtLevel(vehicle, sealCfg.dirtCap)
                    end
                    WashDecalsFromVehicle(vehicle, sealCfg.washStrength)
                else
                    break
                end
            else
                break
            end

            Wait(Config.DirtCheckInterval)
        end

        if protectionLoopVeh == vehicle then protectionLoopVeh = false end
    end)
end

local function checkProtectionOnEnter(vehicle)
    local waxBag  = Entity(vehicle).state.te_wax
    local sealBag = Entity(vehicle).state.te_seal_tier

    if waxBag == nil and sealBag == nil then
        local netId = NetworkGetNetworkIdFromEntity(vehicle)
        TE.callback.trigger('te_carwax:server:getProtection', function(data)
            data = data or {}
            if TE.cache.vehicle ~= vehicle then return end
            syncTime(data.serverTime)
            if data.wax_active or data.seal_active then
                startProtectionLoop(vehicle, data.wax_active and data.wax or nil)
            end
        end, netId)
    else
        local now    = getUnixTime()
        local waxOk  = waxBag  and waxBag  > now
        local sealOk = sealBag and Entity(vehicle).state.te_seal_exp
                                 and Entity(vehicle).state.te_seal_exp > now
        if waxOk or sealOk then
            startProtectionLoop(vehicle)
        end
    end
end

TE.onCache('vehicle', function(vehicle)
    if vehicle then checkProtectionOnEnter(vehicle) end
end)

-- When wax or sealant is applied while the driver already sits in the vehicle, onCache does not fire
-- again; the state bag handler starts the loop on the update instead.
local function vehicleFromBagName(bagName)
    local netId = tonumber(bagName:match('entity:(%d+)'))
    if not netId then return 0 end
    return NetworkGetEntityFromNetworkId(netId)
end

AddStateBagChangeHandler('te_wax', nil, function(bagName, key, value)
    local vehicle = vehicleFromBagName(bagName)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    if TE.cache.vehicle ~= vehicle then return end
    if protectionLoopVeh == vehicle then return end
    local now = getUnixTime()
    if value and type(value) == 'number' and value > now then
        startProtectionLoop(vehicle, value)
    end
end)

AddStateBagChangeHandler('te_seal_tier', nil, function(bagName, key, value)
    local vehicle = vehicleFromBagName(bagName)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    if TE.cache.vehicle ~= vehicle then return end
    if protectionLoopVeh == vehicle then return end
    if value and value ~= false then
        startProtectionLoop(vehicle)
    end
end)

-- Some garage scripts restore the dirt level saved at parking over several frames after taking a
-- vehicle out. That would overwrite the protection while nobody sits inside (the loop above only runs
-- while TE.cache.vehicle == vehicle); a garage script triggers this event after spawning.
RegisterNetEvent('te_carwax:client:onTakeOut', function(vehicle)
    if not DoesEntityExist(vehicle) then return end
    CreateThread(function()
        for _ = 1, 12 do
            Wait(500)
            if not DoesEntityExist(vehicle) then return end
            local now      = getUnixTime()
            local waxExp   = Entity(vehicle).state.te_wax
            local sealTier = Entity(vehicle).state.te_seal_tier
            local sealExp  = Entity(vehicle).state.te_seal_exp

            if waxExp and waxExp > now then
                SetVehicleDirtLevel(vehicle, Config.DirtLevel)
                WashDecalsFromVehicle(vehicle, 1.0)
            elseif sealTier and sealExp and sealExp > now then
                local sealCfg = getSealantCfg(sealTier)
                if sealCfg then
                    if GetVehicleDirtLevel(vehicle) > sealCfg.dirtCap then
                        SetVehicleDirtLevel(vehicle, sealCfg.dirtCap)
                    end
                    WashDecalsFromVehicle(vehicle, sealCfg.washStrength)
                end
            end
        end
    end)
end)

local function isJobForVehicle(vehicle)
    if not vehicle or vehicle == 0 then return false end
    local allowed = Config.JobsByClass[GetVehicleClass(vehicle)]
    if not allowed then return false end
    local job = TE.getJob()
    if not job then return false end
    local n = job.name
    for _, j in ipairs(allowed) do
        if j == n then return true end
    end
    return false
end

local function checkVehicleStatus(vehicle)
    local plate = GetVehicleNumberPlateText(vehicle):match('^%s*(.-)%s*$')
    local netId = NetworkGetNetworkIdFromEntity(vehicle)

    TE.callback.trigger('te_carwax:server:getProtection', function(data)
        data = data or {}
        syncTime(data.serverTime)
        local options = {}

        if data.wax_active then
            table.insert(options, {
                title       = locale('status_wax_active'),
                description = locale('status_wax_active_desc'):format(TE.date(data.wax)),
                icon        = 'spray-can-sparkles',
            })
        else
            table.insert(options, {
                title     = locale('status_wax_inactive'),
                icon      = 'spray-can-sparkles',
            })
        end

        if data.seal_active then
            local sealCfg = getSealantCfg(data.seal_tier)
            table.insert(options, {
                title       = locale('status_seal_active'):format(data.seal_tier, sealCfg and sealCfg.label or '?'),
                description = locale('status_seal_active_desc'):format(TE.date(data.seal_exp), sealCfg and sealCfg.dirtCap or 0),
                icon        = 'shield',
            })
        else
            table.insert(options, {
                title     = locale('status_seal_inactive'),
                icon      = 'shield',
            })
        end

        bridge:showMenu({
            id      = 'te_carwax_status',
            title   = locale('menu_status_title'):format(plate),
            options = options,
        })
    end, netId)
end

local function resolveWaxPoints(vehicle)
    local min, max = GetModelDimensions(GetEntityModel(vehicle))
    local pad    = Config.WaxPointPadding or 0.6
    local vClass = GetVehicleClass(vehicle)
    -- Class 15 = helicopters, 16 = planes: rotors and wings in the bounding box would put the points
    -- far away from the body.
    local maxOff = (vClass == 15 or vClass == 16)
                   and (Config.WaxPointMaxOffsetAir or 2.5)
                   or  (Config.WaxPointMaxOffset    or 3.5)

    local function clamp(v, lo, hi) return math.max(lo, math.min(hi, v)) end

    local function offsetFor(side)
        if     side == 'front' then return 0.0,                              clamp(max.y + pad,  0.5,    maxOff), 0.0
        elseif side == 'back'  then return 0.0,                              clamp(min.y - pad, -maxOff, -0.5),   0.0
        elseif side == 'left'  then return clamp(min.x - pad, -maxOff, -0.3), 0.0,                               0.0
        elseif side == 'right' then return clamp(max.x + pad,  0.3,  maxOff), 0.0,                               0.0
        end
        return 0.0, 0.0, 0.0
    end

    local points = {}
    for _, p in ipairs(Config.WaxPoints) do
        local ox, oy, oz = offsetFor(p.side)
        points[#points + 1] = {
            id        = p.id,
            emote     = p.emote,
            getCoords = function() return GetOffsetFromEntityInWorldCoords(vehicle, ox, oy, oz) end,
        }
    end
    return points
end

-- The progress bar of te_bridge can be cancelled from outside (cancelProgress), so moving the
-- vehicle, getting in or walking away stops the running step.
local WORK_PROMPT = { priority = 20 }

local function runWaxMiniGame(vehicle, svc)
    local ped         = PlayerPedId()
    local startCoords = GetEntityCoords(vehicle)
    local points      = resolveWaxPoints(vehicle)
    local activeIdx   = 1
    local active      = true
    local aborted     = false
    local abortReason

    local function abort(reason)
        if aborted then return end
        aborted     = true
        abortReason = reason
        pcall(function() bridge:cancelProgress() end)
        TE.prompt.hide('wax')
        ClearPedTasks(ped)
    end

    local function shouldCancel()
        if aborted then return true end
        if not DoesEntityExist(vehicle) then abort('vehicle'); return true end
        if TE.cache.vehicle == vehicle then abort('entered'); return true end
        if #(GetEntityCoords(vehicle) - startCoords) > Config.WaxVehicleMoveTolerance then
            abort('moved'); return true
        end
        if #(GetEntityCoords(ped) - GetEntityCoords(vehicle))
           > Config.MaxDistance + Config.VehicleDistanceTolerance then
            abort('distance'); return true
        end
        return false
    end

    CreateThread(function()
        while active do
            local p = points[activeIdx]
            if p then
                local c = p.getCoords()
                local found, gz = GetGroundZFor_3dCoord(c.x, c.y, c.z + 1.0, false)
                local mz = found and (gz + 0.02) or (c.z - 1.0)
                DrawMarker(
                    1, c.x, c.y, mz,
                    0.0, 0.0, 0.0,
                    0.0, 0.0, 0.0,
                    0.8, 0.8, 1.0,
                    0, 180, 0, 180,
                    false, true, 2, false, nil, nil, false
                )
                DrawMarker(
                    2, c.x, c.y, mz + 1.6,
                    0.0, 0.0, 0.0,
                    180.0, 0.0, 0.0,
                    0.3, 0.3, 0.3,
                    0, 180, 0, 200,
                    true, true, 2, false, nil, nil, false
                )
            end
            if IsControlJustReleased(0, Config.WaxCancelKey) then abort('manual') end
            Wait(0)
        end
    end)

    CreateThread(function()
        while active do
            if shouldCancel() then break end
            Wait(200)
        end
    end)

    TE.notify(locale('notify_start'), 'info')

    local success = true
    for i, p in ipairs(points) do
        activeIdx = i

        local pointLabel = locale('point_label_' .. p.id)
        local promptText = locale('press_to_wax', pointLabel)
        if promptText == 'press_to_wax' then            -- text missing: fall back
            promptText = ('[E] %s'):format(pointLabel)
        end

        -- E only counts while standing ON the drawn point. Leaving it hides the hint and E is ignored
        -- (no "step in, step out, then E").
        local confirmed = false
        local prompting = false
        local lastDbg   = 0
        while not aborted do
            -- Measure only horizontally (xy): p.getCoords() is at the height of the vehicle origin, which
            -- can be far above or below the ped (addon vehicles, trucks). The marker is drawn on the
            -- ground, so a 3D distance would fail while standing in the circle.
            local pedCoords = GetEntityCoords(ped)
            local pc        = p.getCoords()
            local distXY    = #(pedCoords.xy - pc.xy)
            local inRange   = distXY <= Config.WaxPointReachDistance

            if Config.Debug and GetGameTimer() - lastDbg > 1000 then
                lastDbg = GetGameTimer()
                print(('[te_carwax] point=%s distXY=%.2f dz=%.2f reach=%.2f inRange=%s')
                    :format(p.id, distXY, math.abs(pedCoords.z - pc.z),
                            Config.WaxPointReachDistance, tostring(inRange)))
            end
            if inRange then
                prompting = true
                -- before everything the vehicle itself offers: the work on it has begun
                if TE.prompt.show('wax', promptText, WORK_PROMPT) and IsControlJustReleased(0, Config.WaxConfirmKey) then
                    confirmed = true
                    break
                end
            elseif prompting then
                TE.prompt.hide('wax')
                prompting = false
            end
            Wait(0)
        end
        if prompting then TE.prompt.hide('wax') end
        if aborted or not confirmed then
            success = false
            if not abortReason then abortReason = 'manual' end
            break
        end

        -- Turn to the vehicle only after E.
        TaskTurnPedToFaceEntity(ped, vehicle, 1000)
        Wait(800)
        if aborted then success = false; break end

        local label = locale('progress_step'):format(i, #points, locale('point_label_' .. p.id))
        local finished = bridge:progress({
            duration     = svc.pointDuration,
            label        = label,
            canCancel    = true,
            disable      = { car = true, combat = true },
            anim         = animFor(p.emote),
        })

        if not finished or aborted then
            success = false
            if not abortReason then abortReason = 'manual' end
            break
        end
    end

    active = false
    return success, abortReason
end

local function isPlayerJobAllowedForService(svcCfg)
    if not svcCfg.jobs then return true end
    local job = TE.getJob()
    if not job then return false end
    local n = job.name
    for _, j in ipairs(svcCfg.jobs) do
        if j == n then return true end
    end
    return false
end

local function openServiceMenu(vehicle)
    local netId    = NetworkGetNetworkIdFromEntity(vehicle)
    local waxOpts  = {}
    local sealOpts = {}

    local function notifyFail(reason)
        local key = 'notify_' .. (reason or 'error')
        local msg = locale(key)
        if not msg or msg == key then msg = locale('notify_error') end
        TE.notify(msg, 'error')
    end

    for _, s in ipairs(Config.Services) do
        local svc = s
        if isPlayerJobAllowedForService(svc) then
            local desc = svc.type == 'sealant'
                and locale('service_desc_sealant'):format(svc.dirtCap)
                or  locale('service_desc_wax'):format(math.floor(svc.duration / 86400))

            local opt = {
                title       = svc.label,
                description = desc,
                onSelect = function()
                    local vClass = GetVehicleClass(vehicle)
                    TE.callback.trigger('te_carwax:server:canApply', function(ok, reason)
                        if not ok then
                            notifyFail(reason)
                            return
                        end

                        local miniOk, abortReason = runWaxMiniGame(vehicle, svc)
                        if not miniOk then
                            local key = 'notify_cancel_' .. (abortReason or 'manual')
                            local msg = locale(key)
                            if not msg or msg == key then msg = locale('notify_cancel_manual') end
                            TE.notify(msg, 'error')
                            return
                        end

                        TE.callback.trigger('te_carwax:server:applyService', function(result)
                            if result and result.success then
                                TE.notify(locale('notify_success'):format(svc.label, TE.date(result.expiresAt, false)), 'success')
                            else
                                notifyFail(result and result.reason)
                            end
                        end, netId, svc.id, vClass)
                    end, netId, svc.id, vClass)
                end,
            }

            if svc.type == 'wax' then
                table.insert(waxOpts, opt)
            else
                table.insert(sealOpts, opt)
            end
        end
    end

    if #waxOpts == 0 and #sealOpts == 0 then
        TE.notify(locale('notify_noJob'), 'error')
        return
    end

    local mainOpts = {}
    if #waxOpts > 0 then
        mainOpts[#mainOpts + 1] = {
            title       = locale('menu_wax_label'),
            description = locale('menu_wax_desc'),
            icon        = 'spray-can-sparkles',
            onSelect    = function()
                bridge:showMenu({ id = 'te_carwax_wax', title = locale('menu_wax_title'), options = waxOpts })
            end,
        }
    end
    if #sealOpts > 0 then
        mainOpts[#mainOpts + 1] = {
            title       = locale('menu_seal_label'),
            description = locale('menu_seal_desc'),
            icon        = 'shield',
            onSelect    = function()
                bridge:showMenu({ id = 'te_carwax_seal', title = locale('menu_seal_title'), options = sealOpts })
            end,
        }
    end

    bridge:showMenu({ id = 'te_carwax_main', title = locale('menu_main_title'), options = mainOpts })
end

CreateThread(function()
    -- After `restart te_bridge` this client may start te_carwax before te_bridge (addTargetVehicles).
    TE.waitForBridge()
    bridge:addTargetVehicles('care', {
        {
            label    = locale('target_apply_label'),
            icon     = 'fas fa-spray-can-sparkles',
            distance = Config.MaxDistance,
            canInteract = function(entity) return isJobForVehicle(entity) end,
            onSelect = function(entity) openServiceMenu(entity) end,
        },
        {
            label    = locale('target_status_label'),
            icon     = 'fas fa-magnifying-glass',
            distance = Config.MaxDistance,
            canInteract = function(entity) return isJobForVehicle(entity) end,
            onSelect = function(entity) checkVehicleStatus(entity) end,
        },
    })
end)
