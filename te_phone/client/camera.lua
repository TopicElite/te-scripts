local active, selfie, busy, video, land, live = false, false, false, false, false, false
local cam, lastView
local zoom = 1.0
local eye, eyeAt, tilt

local WHEEL_UP, WHEEL_DOWN = { 15, 17, 241, 261, 96 }, { 14, 16, 242, 262, 97 }

local function wheel(list)
    for i = 1, #list do
        local control = list[i]
        if IsDisabledControlJustPressed(0, control) or IsControlJustPressed(0, control) or IsDisabledControlJustPressed(2, control) then return true end
    end
    return false
end

local function fov()
    return math.max(8.0, math.min(100.0, 55.0 / zoom))
end

local walking, walkAt = false, 0
local facing = 0.0

local function halt()
    if not walking then return end
    walking = false
    ClearPedTasks(PlayerPedId())
    PhoneSelfieHold()
end

local function walk(ped)
    local now = GetGameTimer()
    if walking and now - walkAt < 200 then return end
    local fast = IsDisabledControlPressed(0, 21)
    local to = GetOffsetFromEntityInWorldCoords(ped, 0.0, fast and 2.6 or 1.6, 0.0)
    TaskGoStraightToCoord(ped, to.x, to.y, to.z, fast and 2.0 or 1.0, -1, GetEntityHeading(ped), 0.2)
    walking, walkAt = true, now
end

local function dropCam()
    eye, eyeAt, tilt = nil, nil, nil
    if not cam then return end
    RenderScriptCams(false, false, 0, true, false)
    DestroyCam(cam, false)
    cam = nil
end

local function placeSelfie()
    local ped = PlayerPedId()
    local at = Config.anim.selfie.offset
    local pos = GetOffsetFromEntityInWorldCoords(ped, at.x, at.y, at.z)
    if not cam then
        cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        RenderScriptCams(true, false, 0, true, false)
    end
    SetCamFov(cam, fov())
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    PointCamAtPedBone(cam, ped, 31086, 0.0, 0.0, 0.05, true)
end

local function anchor(ped)
    local root = GetEntityCoords(ped)
    local rel = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0) - root
    local now = GetGameTimer()
    if not eye or not eyeAt or now - eyeAt > 500 then
        eye = rel
    else
        local k = 1.0 - math.exp(-(now - eyeAt) / 250.0)
        eye = eye + (rel - eye) * k
    end
    eyeAt = now
    return root + eye
end

local function placeRear()
    local head = anchor(PlayerPedId())
    local rot = GetGameplayCamRot(2)
    tilt = math.max(-70.0, math.min(60.0, (tilt or rot.x) - GetDisabledControlNormal(0, 2) * 6.0))
    local yaw, pitch = math.rad(rot.z), math.rad(tilt)
    local dir = vector3(-math.sin(yaw) * math.cos(pitch), math.cos(yaw) * math.cos(pitch), math.sin(pitch))
    local pos = head + dir * 0.25 + vector3(0.0, 0.0, 0.05)
    if not cam then
        cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        RenderScriptCams(true, false, 0, true, false)
    end
    if not IsCamRendering(cam) then
        SetCamActive(cam, true)
        RenderScriptCams(true, false, 0, true, false)
    end
    SetCamFov(cam, fov())
    SetCamCoord(cam, pos.x, pos.y, pos.z)
    SetCamRot(cam, tilt, rot.y, rot.z, 2)
end

local function stop()
    if not active then return end
    active = false
    halt()
    PhoneSelfiePose(false)
    PhoneCameraOn = false
    dropCam()
    if lastView then
        SetFollowPedCamViewMode(lastView)
        lastView = nil
    end
    SendNUIMessage({ type = 'camera', state = false })
    video, land, live = false, false, false
    if PhoneIsOpen() then
        SetNuiFocus(true, true)
        SetNuiFocusKeepInput(true)
    end
end

local function shoot()
    if busy then return end
    busy = true
    local front = selfie
    local url = TE.callback.await('mediaUrl', 'image')
    local function failed()
        busy = false
        SendNUIMessage({ type = 'cameraShot', ok = false })
    end
    if not url then return failed() end
    -- te_bridge area screenshot (screenshot-basic); false = no screenshot script runs
    local taken = exports.te_bridge:uploadScreenshot(url, 'file', { encoding = 'jpg', quality = 0.9 }, function(body)
        CreateThread(function()
            local ok, data = pcall(json.decode, body or '')
            local link = ok and type(data) == 'table' and type(data.data) == 'table' and data.data.url or nil
            local id = type(link) == 'string' and TE.callback.await('photoSave', link, front) or nil
            busy = false
            SendNUIMessage({ type = 'cameraShot', ok = id ~= nil and id ~= false })
        end)
    end)
    if not taken then failed() end
end

local function tell()
    SendNUIMessage({ type = 'camera', state = true, selfie = selfie, zoom = zoom, video = video, land = land, live = live })
end

local function start(mode)
    active, selfie, zoom, video, land, live = true, false, 1.0, false, false, mode == 'live' and GlobalState.tePhoneLive == true
    PhoneCameraOn = true
    lastView = GetFollowPedCamViewMode()
    if lastView == 4 then SetFollowPedCamViewMode(1) end
    SetNuiFocus(false, false)
    SetNuiFocusKeepInput(false)
    tell()
    CreateThread(function()
        while active do
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 37, true)
            DisableControlAction(0, 140, true)
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)
            DisableControlAction(0, 200, true)
            DisablePlayerFiring(PlayerId(), true)
            HideHudAndRadarThisFrame()
            DisableControlAction(0, 14, true)
            DisableControlAction(0, 15, true)
            DisableControlAction(0, 16, true)
            DisableControlAction(0, 17, true)
            DisableControlAction(0, 44, true)
            DisableControlAction(0, 45, true)
            DisableControlAction(0, 261, true)
            DisableControlAction(0, 262, true)
            DisableControlAction(0, 172, true)
            DisableControlAction(0, 173, true)
            if selfie then
                for _, control in ipairs({ 1, 2, 21, 22, 30, 31, 32, 33, 34, 35, 36 }) do DisableControlAction(0, control, true) end
                local ped = PlayerPedId()
                local onFoot = not IsPedInAnyVehicle(ped, false)
                local turn = GetDisabledControlNormal(0, 1)
                if math.abs(turn) > 0.01 then facing = (facing - turn * 6.0) % 360.0 end
                if onFoot and math.abs(((facing - GetEntityHeading(ped) + 180.0) % 360.0) - 180.0) > 0.5 then SetEntityHeading(ped, facing) end
                if onFoot and IsDisabledControlPressed(0, 32) then walk(ped) else halt() end
                placeSelfie()
            else
                halt()
                local ped = PlayerPedId()
                SetEntityLocallyInvisible(ped)
                local held = PhoneProp()
                if held then SetEntityLocallyInvisible(held) end
                placeRear()
            end
            local step = wheel(WHEEL_UP) and 1.15 or wheel(WHEEL_DOWN) and (1 / 1.15) or nil
            if not step then
                step = IsDisabledControlPressed(0, 172) and 1.02 or IsDisabledControlPressed(0, 173) and (1 / 1.02) or nil
            end
            if step then
                local before = zoom
                zoom = math.max(0.5, math.min(5.0, zoom * step))
                if math.floor(before * 10) ~= math.floor(zoom * 10) or step > 1.1 or step < 0.9 then tell() end
                if cam then SetCamFov(cam, fov()) end
            end
            if IsDisabledControlJustPressed(0, 24) or IsControlJustPressed(0, 191) then
                if video or live then
                    PlaySoundFrontend(-1, 'Menu_Accept', 'Phone_SoundSet_Default', true)
                else
                    PlaySoundFrontend(-1, 'Camera_Shoot', 'Phone_SoundSet_Michael', true)
                    SendNUIMessage({ type = 'cameraFlash' })
                end
                SendNUIMessage({ type = 'cameraTrigger' })
            elseif IsDisabledControlJustPressed(0, 45) then
                if live then
                    live = false
                elseif video then
                    video, live = false, GlobalState.tePhoneLive == true
                else
                    video = true
                end
                tell()
            elseif IsDisabledControlJustPressed(0, 44) then
                land = not land
                tell()
            elseif IsControlJustPressed(0, 47) then
                selfie = not selfie
                halt()
                if selfie then facing = GetGameplayCamRot(2).z % 360.0 end
                PhoneSelfiePose(selfie)
                if not selfie then SetGameplayCamRelativeHeading(0.0) end
                dropCam()
                zoom = 1.0
                tell()
            elseif IsControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) or not PhoneIsOpen() then
                stop()
            end
            Wait(0)
        end
    end)
end

RegisterNUICallback('camera', function(data, cb)
    if data.op == 'open' then
        if PhoneIsOpen() and not active then start(data.mode) end
    elseif data.op == 'shot' then
        if active then CreateThread(shoot) end
    else
        stop()
    end
    cb(1)
end)

RegisterNetEvent('te_phone:client:waiting', function(data)
    PhoneNui.send({ type = 'waiting', data = data })
end)

RegisterNetEvent('te_phone:client:live', function(data)
    PhoneNui.send({ type = 'live', data = data })
end)

RegisterNetEvent('te_phone:client:near', function(data)
    PhoneNui.send({ type = 'near', data = data })
end)

RegisterNUICallback('photoSave', function(data, cb)
    local id = type(data.link) == 'string' and TE.callback.await('photoSave', data.link, data.selfie == true, data.video == true)
    cb(id ~= nil and id ~= false)
end)

RegisterNUICallback('mediaUrl', function(data, cb)
    cb(TE.callback.await('mediaUrl', data.kind) or false)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and active then
        dropCam()
        if lastView then SetFollowPedCamViewMode(lastView) end
    end
end)
