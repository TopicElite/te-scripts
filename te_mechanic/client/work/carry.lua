Carry = {}

-- Parts do not appear in the mechanic's hands. He walks to the shelf the part
-- belongs to, picks it up, carries it back and fits it. The storage area comes
-- from Config.Parts, so nothing has to be configured twice.

local carried = nil
local WALK_TIMEOUT = 180000

local function preset(service, area)
    local presets = Config.Carry.presets

    if type(service.carry) == 'string' and presets[service.carry] then
        return presets[service.carry]
    end

    return presets[Config.Carry.byArea[area] or 'part'] or presets.part
end

--- The shelf a service fetches from: the area of the first part it consumes.
--- A service without parts has nothing to fetch.
---
--- 'consumes' counts too. Wax and sealing use up an item that is not listed
--- under 'parts' but, with a tier, under 'consumes'. Without this branch the
--- mechanic fetched the wax from nowhere and suddenly had it in his hand.
local function storageArea(service)
    for item in pairs(service.parts or {}) do
        local part = Config.Parts[item]
        if part and part.area then return part.area end
    end

    local consumes = service.consumes

    if type(consumes) == 'table' and type(consumes.item) == 'string' then
        local part = Config.Parts[consumes.item]
        if part and part.area then return part.area end
    end

    return nil
end

local function storagePoints(workshopId, area)
    return Const.StoragePoints(Config.Workshops[workshopId], area)
end

-- The carry pose currently running. Remembered because a preset can bring its
-- own: exactly the one that was started must be stopped, not the one from the
-- config, otherwise the mechanic stays stuck in the spray-can pose.
local walking = nil

--- The pose while carrying: the preset's, otherwise Config.Carry.walkAnim.
---
--- The box pose ('box_carry') suits a bumper, not a paint can: with both arms
--- in front of his chest the mechanic looked like he carried a box with a spray
--- gun floating in it.
local function playWalkAnim(anim)
    anim = anim or Config.Carry.walkAnim

    -- Remembered BEFORE loading. The other way round, a dict that fails to load would
    -- leave the old pose remembered; 'stopWalkAnim' would then stop a foreign
    -- animation and the mechanic keep walking in the old pose.
    walking = anim

    if not TE.requestAnimDict(anim.dict, 3000) then
        Log.debug('Carry pose %s/%s does not load - carrying without it',
            tostring(anim.dict), tostring(anim.clip))
        return
    end

    TaskPlayAnim(PlayerPedId(), anim.dict, anim.clip, 3.0, 3.0, -1, anim.flag or 49, 0, false, false, false)
end

local function stopWalkAnim()
    local anim = walking or Config.Carry.walkAnim
    walking = nil

    StopAnimTask(PlayerPedId(), anim.dict, anim.clip, 3.0)
end

local function attachPart(service, area)
    if carried then Carry.drop() end

    local config = preset(service, area)
    local model = joaat(config.model)

    if not TE.requestModel(model, 5000) then return false end

    local ped = PlayerPedId()
    carried = CreateObject(model, GetEntityCoords(ped), true, true, false)

    AttachEntityToEntity(carried, ped,
        GetPedBoneIndex(ped, config.bone or Config.Carry.defaultBone),
        config.pos.x, config.pos.y, config.pos.z,
        config.rot.x, config.rot.y, config.rot.z,
        true, true, false, true, 1, true)

    SetModelAsNoLongerNeeded(model)
    playWalkAnim(config.walkAnim)

    -- Which preset a part is carried with, including bone and offset.
    --
    -- Without this line a crooked part can only be guessed at: you see the model,
    -- not the Config.Carry.presets entry it comes from, and that entry is exactly
    -- what is needed when calibrating.
    Log.debug('Carrying: %s (shelf %s, bone %s, offset %.3f %.3f %.3f)',
        tostring(config.model), tostring(area or 'none'),
        tostring(config.bone or Config.Carry.defaultBone),
        config.pos.x, config.pos.y, config.pos.z)

    return true
end

function Carry.drop()
    if carried then
        DeleteEntity(carried)
        carried = nil
    end
    stopWalkAnim()
end

-- The tool is a second prop, held separately from the part: the mechanic puts
-- the part down and picks up a wrench to fit it. Sharing one slot would make
-- the part vanish the moment he starts working.
local tool = nil
local offhand = nil

local function toolPreset(name)
    return Config.Carry.presets[name] or Config.Carry.presets.wrench
end

--- Which tool a job is done with. Anything in the paint booth gets the spray
--- gun, everything else the torque wrench.
function Carry.toolFor(service)
    if type(service) ~= 'table' then return 'wrench' end
    if type(service.tool) == 'string' then return service.tool end

    return service.station == Const.Station.PAINTBOOTH and 'spray' or 'wrench'
end

--- Measured from the CAR, not from the mechanic. What the rule is about is the
--- cart standing at the vehicle being worked on - where the man himself is
--- standing at that moment is his business, and during a wheel change he walks
--- right around the car anyway.
--- Puts the tool in his hand.
---
--- 'instant' skips the grab. The second and a half is the moment the mechanic
--- reaches into the TOOL CART; a job that needs none (wax, sealing) reaches into
--- none, and the hint "take tool" would be a lie there.
function Carry.holdTool(name, instant)
    Carry.dropTool()

    local ped = PlayerPedId()
    local config = toolPreset(name)
    local model = joaat(config.model)

    if not TE.requestModel(model, 5000) then return false end

    local pickTime = Config.Decor.toolCart and Config.Decor.toolCart.pickTime or 0
    if instant then pickTime = 0 end

    if pickTime > 0 then
        Hud.hint(L('tools.taking'))

        local release = Carry.holdStill()

        -- The INA workshop cart has a drawer that opens while he reaches in. The old
        -- cart has none, then nothing happens.
        local drawer = Decor.openDrawer(GetEntityCoords(ped))

        Progress.run({
            duration = pickTime,
            label = L('tools.taking'),
            disable = { move = true, car = true, combat = true },
            anim = { dict = Config.Carry.workAnim.dict, clip = Config.Carry.workAnim.clip },
        })

        Decor.closeDrawer(drawer)
        release()
    end

    tool = CreateObject(model, GetEntityCoords(ped), true, true, false)

    AttachEntityToEntity(tool, ped,
        GetPedBoneIndex(ped, config.bone or Config.Carry.defaultBone),
        config.pos.x, config.pos.y, config.pos.z,
        config.rot.x, config.rot.y, config.rot.z,
        true, true, false, true, 1, true)

    SetModelAsNoLongerNeeded(model)
    return true
end

function Carry.dropTool()
    if not tool then return end

    DeleteEntity(tool)
    tool = nil
end

--- Something in the SECOND hand. Not a tool in the cart's sense: it is not
--- fetched anywhere, costs no time and just hangs there while the step runs
--- (the sponge when waxing).
---
--- Its own slot next to 'tool' so both are possible at once: the gun on the
--- right, the sponge on the left.
function Carry.holdOffhand(name)
    Carry.dropOffhand()

    local config = Config.Carry.presets[name]
    if not config or not config.model then return false end

    local ped = PlayerPedId()
    local model = joaat(config.model)

    if not TE.requestModel(model, 5000) then return false end

    offhand = CreateObject(model, GetEntityCoords(ped), true, true, false)

    local pos = config.offhandPos or config.pos
    local rot = config.offhandRot or config.rot

    AttachEntityToEntity(offhand, ped,
        GetPedBoneIndex(ped, config.offhandBone or config.bone
            or Config.Carry.offhandBone or 60309),
        pos.x, pos.y, pos.z, rot.x, rot.y, rot.z,
        true, true, false, true, 1, true)

    SetModelAsNoLongerNeeded(model)
    return true
end

function Carry.dropOffhand()
    if not offhand then return end

    DeleteEntity(offhand)
    offhand = nil
end

--- The tool currently in his hands, for anything that has to start at it rather
--- than at the mechanic - the spray mist leaves the gun, not the man.
function Carry.toolEntity()
    if tool and DoesEntityExist(tool) then return tool end
    return nil
end

-- Somebody in the middle of a handgrip does not walk off. This holds the
-- controls down outside a progress bar as well - it has to happen every frame,
-- a control disabled once is free again on the next one.
--
-- Only movement: the camera stays free, because being unable to look at what
-- you are working on is worse than being able to walk away from it.
local MOVEMENT_CONTROLS = {
    21,  -- sprint
    22,  -- jump
    23,  -- enter vehicle
    30, 31, 32, 33, 34, 35,  -- walking, both axes
    36,  -- duck
    44,  -- cover
    75,  -- leave vehicle
}

function Carry.holdStill()
    local active = true

    CreateThread(function()
        while active do
            for index = 1, #MOVEMENT_CONTROLS do
                DisableControlAction(0, MOVEMENT_CONTROLS[index], true)
            end
            Wait(0)
        end
    end)

    return function() active = false end
end

--- Which posture the work is done in.
---
--- The order, and each stage has its reason:
---
---   1. Vehicle raised on the lift. This beats everything; kneeling under a car
---      above your head looked wrong for every exhaust and every wheel.
---   2. 'posture' on the service. The explicit setting wins; that is the only
---      way 'dent removal' gets the hammer and nothing else does.
---   3. The ZONE the part sits in (Config.Work). At the headlight you
---      stand; at the wheel you crouch.
---   4. Otherwise the default posture.
---
--- Do not decide by the storage shelf the part comes from: headlights and
--- windows both sit on the body shelf but need different postures, and the
--- suspension comes from the engine shelf but is fitted from below. The shelf
--- says WHERE the part comes from, the zone says WHERE it belongs, and only the
--- latter decides the posture.
function Carry.workAnim(vehicle, service, serviceId)
    if vehicle and Lift.isRaised(vehicle, Config.Carry.overheadFrom) then
        return Config.Carry.overheadAnim
    end

    local postures = Config.Carry.postures or {}

    -- A string is a preset name (the wheel change calls with 'wheel'). It may
    -- still bring its own posture, should one ever be needed.
    if type(service) == 'string' then
        local named = Config.Carry.presets[service]
        if named and named.anim then return named.anim end
    end

    if type(service) == 'table' then
        if service.posture and postures[service.posture] then
            return postures[service.posture]
        end

        local chosen = preset(service, storageArea(service))
        if chosen and chosen.anim then return chosen.anim end
    end

    local zone = WorkSpot.zoneFor(
        type(service) == 'table' and service or nil, serviceId, vehicle)

    local posture = zone and (Config.Carry.byZone or {})[zone]
    if posture and postures[posture] then return postures[posture] end

    return Config.Carry.workAnim
end

function Carry.isCarrying()
    return carried ~= nil
end

--- Walks the mechanic to a point and says what to do there. Cancelling has to
--- stay possible: without it a shelf behind a locked door would leave the step
--- stuck forever.
---
--- 'flat' measures HORIZONTALLY instead of in 3D. Used for everything at the
--- vehicle: the mechanic stands on the floor, the part may be above his head,
--- and on a lift at 1.6 m the height alone counted more than the reach. For a
--- shelf on the same floor it makes no difference, so it is an option, not the rule.
---
--- 'coords' may also be a list (several shelves of the same storage). Then ANY
--- of them is enough and the nearest one is always marked: walking to another
--- shelf, you see the marker switch to it on the way.
function Carry.walkTo(coords, distance, label, flat)
    local deadline = GetGameTimer() + WALK_TIMEOUT
    local targets = (type(coords) == 'table' and coords[1] ~= nil) and coords or { coords }
    local marked = nil

    Hud.hint(label, true)

    local function gap(here, point)
        if flat then
            local dx, dy = here.x - point.x, here.y - point.y
            return math.sqrt(dx * dx + dy * dy)
        end

        return #(here - vector3(point.x, point.y, point.z))
    end

    -- Fetch the ped EVERY round: after death and respawn a remembered handle points
    -- to the old ped and the distance is never reached, so the step would run into
    -- the timeout.
    local function reached()
        local here = GetEntityCoords(PlayerPedId())
        local nearest, best = nil, math.huge

        for _, point in ipairs(targets) do
            local d = gap(here, point)
            if d <= distance then return true end
            if d < best then nearest, best = point, d end
        end

        if nearest ~= marked then
            marked = nearest
            Hud.target(vector3(nearest.x, nearest.y, nearest.z))
        end

        return false
    end

    while true do
        if GetGameTimer() > deadline then break end
        if IsControlJustPressed(0, 202) or Work.stopped() then break end

        if reached() then
            Hud.clearTarget()
            return true
        end

        Wait(50)
    end

    Hud.clearTarget()
    return false
end

--- Fetches the part for a service and brings it to the vehicle. Returns true
--- when the mechanic is standing at the vehicle with the part in his hands.
function Carry.run(workshopId, service, vehicle)
    local area = storageArea(service)
    if not area then return true end

    local shelves = storagePoints(workshopId, area)
    if #shelves == 0 then return true end

    -- Each shelf only holds its own parts, so the mechanic has to read which one.
    local areaKey = 'storage.area.' .. area
    local shelf = HasLocale(areaKey) and L(areaKey) or area

    if not Carry.walkTo(shelves, Config.InteractionDistance, L('carry.go_to_storage', shelf)) then
        return false, 'carry.cancelled'
    end

    Hud.hint(L('carry.picking_up'))

    local release = Carry.holdStill()

    local picked = Progress.run({
        duration = Config.Carry.pickupTime,
        label = L('carry.picking_up'),
        disable = { move = true, car = true, combat = true },
        anim = { dict = Config.Carry.workAnim.dict, clip = Config.Carry.workAnim.clip },
    })

    release()

    if not picked then return false, 'carry.cancelled' end

    if not attachPart(service, area) then return false, 'general.internal_error' end

    if not Carry.walkTo(GetEntityCoords(vehicle), Config.VehicleDistance, L("carry.bring_to_vehicle")) then
        Carry.drop()
        return false, 'carry.cancelled'
    end

    return true
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    Carry.drop()
    Carry.dropTool()
    Carry.dropOffhand()
end)
