-- The picture of the surveillance cameras: from inside at the exit or in the house menu.
--
-- For the duration the server puts the viewer into the normal world (server/furniture/camera.lua),
-- otherwise they would see nobody in front of the door. Their body stays standing in the house and
-- is invisible, frozen and invulnerable meanwhile. The mouse pans, the mouse wheel zooms, A and D
-- switch the camera.

local cfg = Config.Camera

-- { houseId, cameras, index, cam, yaw, pitch, fov }
local view = nil

local function hud(data)
    SendToNui(data and 'camera:show' or 'camera:hide', data)
end

--- Points the view at one of the cameras.
local function aim(index)
    local row = view.cameras[index]
    local x, y, z, rz = row[2], row[3], row[4], row[7]

    -- On the model the lens sits slightly in front of and below the mounting point.
    local heading = math.rad(rz)
    local lens = cfg.lens
    local lx = x + lens.x * math.cos(heading) - lens.y * math.sin(heading)
    local ly = y + lens.x * math.sin(heading) + lens.y * math.cos(heading)
    local lz = z + lens.z

    view.index = index
    view.base = (rz + cfg.viewYaw) % 360.0
    view.yaw, view.pitch, view.fov = 0.0, -15.0, cfg.fov

    SetFocusPosAndVel(lx, ly, lz, 0.0, 0.0, 0.0)
    SetCamCoord(view.cam, lx, ly, lz)

    hud({
        title = Lang.camera.hud_title:format(index, #view.cameras),
        house = Lang.camera.hud_house:format(view.houseId),
        many  = #view.cameras > 1,
    })
end

local function shut()
    local run = view
    if not run then return end

    view = nil

    ClearTimecycleModifier()
    RenderScriptCams(false, false, 0, true, false)
    DestroyCam(run.cam, false)
    ClearFocus()

    local ped = PlayerPedId()

    SetEntityVisible(ped, true, false)
    SetEntityInvincible(ped, false)
    FreezeEntityPosition(ped, false)
    SetEntityCollision(ped, true, true)

    hud(nil)
    IsMenuOpen = false

    TriggerServerEvent('te_housing:camera:stop')
end

--- Opens the picture of this house's cameras.
function OpenHouseCameras(houseId)
    if view or not InsideHouse or not CurrHouse or CurrHouse.house_id ~= houseId then return end

    -- From the house menu that menu itself is still open: close it first, then ask whether
    -- anything else is in the way. The UI releases the focus a moment later.
    if IsUIOpen then
        SetDisplayMenu(false)
        IsMenuOpen = false

        local giveUp = GetGameTimer() + 500
        while IsNuiFocused() and GetGameTimer() < giveUp do Wait(0) end
    end

    local ok, reason = CanInteract()
    if not ok then return Notify({ description = reason, type = 'error' }) end

    local cameras = TE.callback.await('camera:start', houseId)
    -- false = the server refused and has already said why; nil = no answer in time
    if cameras == nil then return Notify({ description = Lang.common.db_error, type = 'error' }) end
    if type(cameras) ~= 'table' or #cameras == 0 then return end

    -- The answer took a while: if the player is no longer in the house, stop right away.
    if view or not InsideHouse or not CurrHouse or CurrHouse.house_id ~= houseId then
        return TriggerServerEvent('te_housing:camera:stop')
    end

    local ped = PlayerPedId()

    -- In the normal world the body now stands in the middle of the interior. Nobody should see,
    -- bump into or hurt it there.
    SetEntityVisible(ped, false, false)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetEntityCollision(ped, false, false)

    IsMenuOpen = true

    view = {
        houseId = houseId,
        cameras = cameras,
        cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true),
    }

    aim(1)
    RenderScriptCams(true, false, 0, true, false)
    SetTimecycleModifier(cfg.filter)
    SetTimecycleModifierStrength(1.0)

    local run = view

    CreateThread(function()
        while view == run do
            DisableAllControlActions(0)
            EnableControlAction(0, 249, true)   -- radio and voice stay

            if IsEntityDead(PlayerPedId()) or not InsideHouse then
                shut()
                break
            end

            -- Esc, Backspace or the right mouse button end it.
            if IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 177)
                or IsDisabledControlJustPressed(0, 25) then
                shut()
                break
            end

            if #run.cameras > 1 then
                if IsDisabledControlJustPressed(0, 35) then aim(run.index % #run.cameras + 1) end
                if IsDisabledControlJustPressed(0, 34) then aim((run.index - 2) % #run.cameras + 1) end
            end

            -- The further zoomed in, the finer the panning.
            local turn = 4.0 * run.fov / cfg.fov

            run.yaw = math.max(-cfg.swing, math.min(cfg.swing, run.yaw - GetDisabledControlNormal(0, 1) * turn))
            run.pitch = math.max(cfg.pitchMin, math.min(cfg.pitchMax, run.pitch - GetDisabledControlNormal(0, 2) * turn))

            if IsDisabledControlJustPressed(0, 241) then run.fov = math.max(cfg.fovMin, run.fov - 5.0) end
            if IsDisabledControlJustPressed(0, 242) then run.fov = math.min(cfg.fovMax, run.fov + 5.0) end

            SetCamRot(run.cam, run.pitch, 0.0, (run.base + run.yaw) % 360.0, 2)
            SetCamFov(run.cam, run.fov)

            -- The pause map must not open behind the picture.
            SetPauseMenuActive(false)

            Wait(0)
        end
    end)
end

-- Whether the house has a camera only the server knows: they hang outside, whose furniture is not loaded in here.
local CAMERA_CHECK_MS = 10000
local known = { houseId = nil, at = 0, has = false }

--- Asked while the player stands at the exit, answered from memory; the server is asked every CAMERA_CHECK_MS, so a
--- camera somebody hangs up meanwhile appears by itself.
local function houseHasCamera(houseId)
    local now = GetGameTimer()

    if known.houseId ~= houseId then known = { houseId = houseId, at = -CAMERA_CHECK_MS, has = false } end

    if now - known.at >= CAMERA_CHECK_MS then
        known.at = now
        local entry = known
        CreateThread(function() entry.has = TE.callback.await('camera:has', houseId) == true end)
    end

    return known.has
end

--- The line for the picture at the exit (client/house/house.lua), only for residents of a house with a camera.
function CameraOption(houseId)
    return {
        label       = Lang.camera.marker,
        icon        = 'fa-solid fa-video',
        canInteract = function() return HasHouseKey(GetHouseOwner(houseId)) and houseHasCamera(houseId) end,
        onSelect    = function() OpenHouseCameras(houseId) end,
    }
end

function CloseHouseCameras()
    shut()
end

RegisterNUICallback('housing/openCameras', function(data, cb)
    cb(true)

    if not data or type(data.house_id) ~= 'string' then return end

    CreateThread(function() OpenHouseCameras(data.house_id) end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    shut()
end)
