-- Live preview of the selected vehicle.
--
-- Replaces vehicle images: instead of maintaining an image for every model,
-- we put the vehicle into the world for real and point a script camera at
-- it. So model, colour, tuning and damage always match automatically.
--
-- Important: the preview vehicle is PURELY LOCAL (CreateVehicle with
-- isNetwork=false). Other players do not see it, it shows up in no tracking
-- and can never be mistaken for a real garage vehicle. Collision is off, so
-- it does not push away anything that really stands there.

local previewVeh  = nil
local previewCam  = nil
local previewSpot = nil          -- vector4 where the preview stands
local running     = false

-- Counts every GaragePreviewSelect request. Every call runs as its own
-- coroutine (NUI callback per click), and loadModel() below can block up to
-- 5s if the model is not cached yet. If the player clicks another vehicle
-- meanwhile, its (faster) call often gets through first — the old, slower
-- call would otherwise overwrite the correct preview with the outdated
-- vehicle. selectSeq turns that into a recognisable "that was not the last
-- selection" case.
local selectSeq = 0

-----------------------------------------------------------------------
-- Determine the position
--
-- Preferably a FREE spawn slot: if a real car stands there already, the
-- preview would visually overlap it. Order:
--   1. garage.preview (configured explicitly)
--   2. first free spawn slot
--   3. first spawn slot at all
-----------------------------------------------------------------------
local function resolveSpot(garage)
    if not garage then return nil end
    if garage.preview then return garage.preview end
    if not garage.spawn or #garage.spawn == 0 then return nil end
    -- GarageFindFreeSlot comes from client/spawn.lua. The guard here is the
    -- same safeguard as in nui.lua: if the function is missing, the preview
    -- should fall back to slot 1 instead of dying from a nil call.
    if type(GarageFindFreeSlot) == 'function' then
        return GarageFindFreeSlot(garage) or garage.spawn[1]
    end
    return garage.spawn[1]
end

-----------------------------------------------------------------------
-- Camera
-----------------------------------------------------------------------
local function pointOnCircle(cx, cy, angleDeg, dist)
    local r = math.rad(angleDeg)
    return cx - math.sin(r) * dist, cy + math.cos(r) * dist
end

--- Points the camera at the vehicle.
---
--- modelHash is optional: without a model we use default dimensions, with a
--- model we align distance and height to the real dimensions.
local function aimCam(spot, modelHash)
    local cfg = Config.Preview

    -- Dimensions of the model. For the distance the largest footprint
    -- counts, so long vehicles fit completely into the oblique view too.
    local sizeXY, sizeZ = 4.5, 1.6
    if modelHash then
        local minDim, maxDim = GetModelDimensions(modelHash)
        if minDim and maxDim then
            sizeXY = math.max(maxDim.x - minDim.x, maxDim.y - minDim.y)
            sizeZ  = maxDim.z - minDim.z
        end
    end

    local dist = math.max(sizeXY * (cfg.distanceFactor or 2.2), cfg.distanceMin or 5.0)
    local camZ = spot.z + math.max(sizeZ * (cfg.heightFactor or 0.9), cfg.heightMin or 1.2)

    local camX, camY = pointOnCircle(spot.x, spot.y, spot.w + (cfg.angle or 55.0), dist)
    SetCamCoord(previewCam, camX, camY, camZ)

    -- The vehicle should stand to the right of the sidebar, not behind it.
    -- So we do not aim at the vehicle, but at a point to its LEFT – then the
    -- vehicle slides to the right in the image.
    --
    -- View direction f = (fx, fy). In GTA heading h points to (-sin h, cos h),
    -- the matching right vector is (cos h, sin h) – expressed through f that
    -- is (fy, -fx). (-fy, fx) would be the LEFT vector and puts the vehicle
    -- behind the list instead of next to it.
    local fx, fy = spot.x - camX, spot.y - camY
    local len = math.sqrt(fx * fx + fy * fy)
    if len > 0 then fx, fy = fx / len, fy / len end
    local rightX, rightY = fy, -fx

    local off = dist * (cfg.sideOffsetFactor or 0.16)
    PointCamAtCoord(previewCam,
        spot.x - rightX * off,
        spot.y - rightY * off,
        spot.z + sizeZ * 0.45)
end

local function setupCam(spot)
    local cfg = Config.Preview
    previewCam = CreateCamWithParams('DEFAULT_SCRIPTED_CAMERA',
        spot.x, spot.y, spot.z, 0.0, 0.0, 0.0, cfg.fov or 40.0, false, 0)
    aimCam(spot, nil)
    SetCamActive(previewCam, true)
    RenderScriptCams(true, false, 0, true, true)
end

local function destroyCam()
    if not previewCam then return end
    RenderScriptCams(false, false, 0, true, true)
    DestroyCam(previewCam, false)
    previewCam = nil
end

-----------------------------------------------------------------------
-- Vehicle
-----------------------------------------------------------------------
local function deletePreviewVehicle()
    if previewVeh and DoesEntityExist(previewVeh) then
        SetEntityAsMissionEntity(previewVeh, true, true)
        DeleteVehicle(previewVeh)
        if DoesEntityExist(previewVeh) then DeleteEntity(previewVeh) end
    end
    previewVeh = nil
end

local function loadModel(hash)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return false end
    RequestModel(hash)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(10) end
    return HasModelLoaded(hash)
end

-----------------------------------------------------------------------
-- Public API (called from client/nui.lua)
-----------------------------------------------------------------------

--- Starts the preview for a garage. Shows nothing at first – only
--- GaragePreviewSelect puts a vehicle in.
function GaragePreviewStart(garage)
    if not Config.Preview or not Config.Preview.enabled then
        GarageDbg('Preview: Config.Preview.enabled is off.')
        return false
    end
    if running then GaragePreviewStop() end

    previewSpot = resolveSpot(garage)
    if not previewSpot then
        GarageDbg('Preview: no position found – garage has no spawn points and no preview field.')
        return false
    end

    running = true
    setupCam(previewSpot)
    return true
end

--- Puts a vehicle into the preview.
--- vehicleJson: the `vehicle` column value from the DB (props as JSON).
function GaragePreviewSelect(vehicleJson)
    if not running or not previewSpot then
        GarageDbg('Preview: selection ignored, preview is not running (start failed?).')
        return
    end

    -- Copy the position into a local: loadModel() below waits for the model,
    -- and in that time GaragePreviewStop() can interfere (panel closed, tab
    -- switched, new garage opened). Then previewSpot would be nil and
    -- CreateVehicle would access it.
    local spot = previewSpot

    -- Take an own sequence number to detect whether a newer selection came
    -- in while waiting below.
    selectSeq = selectSeq + 1
    local mySeq = selectSeq

    local ok, props = pcall(json.decode, vehicleJson or '')
    if not ok or type(props) ~= 'table' then
        GarageDbg('Preview: vehicle props are not valid JSON.')
        return
    end

    local model = props.model
    if type(model) == 'string' then model = joaat(model) end
    if type(model) ~= 'number' or model == 0 then
        GarageDbg('Preview: no usable model in the props.')
        return
    end

    if not loadModel(model) then
        GarageDbg(('Preview: model %s could not be loaded.'):format(tostring(model)))
        return
    end

    -- While waiting for the model the preview may have been stopped,
    -- switched to another garage, or – most common when clicking through
    -- quickly – overtaken by a newer selection. In all three cases this
    -- vehicle no longer belongs on stage.
    if not running or previewSpot ~= spot or selectSeq ~= mySeq then
        SetModelAsNoLongerNeeded(model)
        return
    end

    deletePreviewVehicle()

    local veh = CreateVehicle(model, spot.x, spot.y, spot.z, spot.w, false, false)
    SetModelAsNoLongerNeeded(model)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        GarageDbg('Preview: CreateVehicle returned no vehicle.')
        return
    end

    previewVeh = veh

    -- Align the camera to the real dimensions: a helicopter needs more
    -- distance than a motorcycle, otherwise it sticks out of the image.
    aimCam(spot, model)

    -- Collision off: the preview must not bump into anything really there.
    SetEntityCollision(veh, false, false)
    FreezeEntityPosition(veh, true)
    SetEntityInvincible(veh, true)
    SetVehicleDoorsLocked(veh, 2)
    SetVehicleEngineOn(veh, false, true, true)
    SetVehicleDirtLevel(veh, 0.0)

    -- Apply the appearance. Health fields are removed (see client/spawn.lua),
    -- the visible damage comes separately afterwards – SetVehicleFixed
    -- inside SetVehicleProperties would otherwise clear it again.
    local visual = {}
    for k, v in pairs(props) do visual[k] = v end
    visual.engineHealth = nil
    visual.bodyHealth   = nil
    visual.tankHealth   = nil
    visual.fuelLevel    = nil
    visual.dirtLevel    = nil
    visual.vehicleType  = nil
    visual.damage       = nil

    -- Take the plate off the preview.
    --
    -- The preview is local and invisible to others, but stands in the same
    -- world as the real vehicle. Almost every script identifies vehicles by
    -- plate instead of entity: tuning scripts look up their data by it,
    -- ox_inventory hangs trunk and glovebox on it, and so does the key
    -- system. With the real plate the twin cannot be told from the real car
    -- for them (tuning scripts reported "NetID provided, but not a valid
    -- networked entity" for the local entity ids from 65535 downwards).
    --
    -- Without a plate GTA assigns a random one. That is intended: it belongs
    -- to no record and cannot damage any. plateIndex stays, that is only the
    -- look of the plate.
    visual.plate = nil

    -- Not the framework directly: 'GarageApplyProps' is the same path taking
    -- out uses (client/spawn.lua), including its corrections.
    -- lookPlate: extras and livery the props leave out are rolled once per plate (client/spawn.lua), so the
    -- vehicle taken out after this preview gets the same.
    GarageApplyProps(veh, { props = visual, lookPlate = props.plate })

    GarageApplyDamage(veh, props.damage)
end

function GaragePreviewStop()
    running = false
    deletePreviewVehicle()
    destroyCam()
    previewSpot = nil
end

--- Cleans up in case the resource is stopped in the middle of a preview.
--- Without this the script camera would stay active and the player would
--- look at an empty spawn slot forever.
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    GaragePreviewStop()
end)
