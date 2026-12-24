Orbit = {}

local FREELOOK_KEY = 21
local ZOOM_IN, ZOOM_OUT = 241, 242
local ROTATE_SPEED = 8.0
local PITCH_SPEED = 4.0
local ZOOM_STEP = 0.4

local camera = nil
local target = nil
local angle, pitch, distance = 0.0, 12.0, 6.0
local minDistance, maxDistance = 2.5, 12.0
local minPitch, maxPitch = -20.0, 60.0

-- Interior view. The camera then sits on the driver's seat instead of around
-- the car; it is turned with the same mouse and the same two angles.
local interior = false
local INTERIOR_MIN_PITCH, INTERIOR_MAX_PITCH = -50.0, 40.0

-- At angle a the camera sits at (sin a, cos a) around the vehicle. GTA counts
-- its heading the other way round: looking FORWARD lies at (-sin h, cos h).
-- Mixing the two up put "front" at the side of the car - and everything else
-- off by the same amount.
local function angleFor(heading, offset)
    return -heading + offset
end

local function clampPitch(value)
    local low  = interior and INTERIOR_MIN_PITCH or minPitch
    local high = interior and INTERIOR_MAX_PITCH or maxPitch

    return math.max(low, math.min(high, value))
end

-- The catalog sits on the left half of the screen, so a vehicle centred in the
-- frame is half hidden behind it. The camera therefore looks slightly PAST the
-- car, which pushes it into the free half. Aiming beside the target moves the
-- picture, not the car - the mechanic still walks around the same vehicle.
local function lookAtOffset(center, radians)
    local side = Config.Catalog.cameraSideOffset or 0.0
    if side == 0.0 then return center end

    return vector3(
        center.x + math.cos(radians) * side,
        center.y - math.sin(radians) * side,
        center.z)
end

-- On the driver's seat. The seat bone is the most honest point for that: in
-- the model it sits where the driver sits, so it is right even on a bus.
local function interiorPosition()
    local bone = GetEntityBoneIndexByName(target, 'seat_dside_f')
    local seat = bone ~= -1
        and GetWorldPositionOfEntityBone(target, bone)
        or GetOffsetFromEntityInWorldCoords(target, -0.3, 0.1, 0.55)

    local eye = vector3(seat.x, seat.y, seat.z + 0.62)
    local radians = math.rad(angle)
    local pitchRadians = math.rad(pitch)
    local reach = 8.0
    local horizontal = reach * math.cos(pitchRadians)

    SetCamCoord(camera, eye.x, eye.y, eye.z)

    -- The view direction is opposite to the orbit: when switching you look
    -- where the car just was.
    PointCamAtCoord(camera,
        eye.x - horizontal * math.sin(radians),
        eye.y - horizontal * math.cos(radians),
        eye.z + reach * math.sin(pitchRadians))
end

local function updatePosition()
    if not camera or not target then return end

    if interior then return interiorPosition() end

    local center = GetEntityCoords(target)
    local radians = math.rad(angle)
    local pitchRadians = math.rad(pitch)
    local horizontal = distance * math.cos(pitchRadians)

    SetCamCoord(camera,
        center.x + horizontal * math.sin(radians),
        center.y + horizontal * math.cos(radians),
        center.z + distance * math.sin(pitchRadians) + 0.4)

    local lookAt = lookAtOffset(center, radians)
    PointCamAtCoord(camera, lookAt.x, lookAt.y, lookAt.z + 0.2)
end

function Orbit.isActive()
    return camera ~= nil
end

function Orbit.start(vehicle)
    if camera then Orbit.stop() end

    target = vehicle
    interior = false
    angle = angleFor(GetEntityHeading(vehicle), -45.0)
    pitch, distance = 12.0, 6.0

    camera = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    updatePosition()
    SetCamActive(camera, true)
    RenderScriptCams(true, true, 500, true, true)

    CreateThread(function()
        while camera do
            -- Hold the key to look around freely, drag with the mouse to turn
            -- the vehicle. Both only run while the catalog is open.
            local freelook = IsControlPressed(0, FREELOOK_KEY)
            local mouseX = GetDisabledControlNormal(0, 1)
            local mouseY = GetDisabledControlNormal(0, 2)

            -- Mouse up = look up. A minus sign here made the vertical axis run
            -- opposite to the horizontal one - one direction felt right, the
            -- other inverted.
            if freelook then
                angle = angle + mouseX * ROTATE_SPEED * 2.0
                pitch = clampPitch(pitch + mouseY * PITCH_SPEED * 2.0)
            elseif IsDisabledControlPressed(0, 24) then
                angle = angle + mouseX * ROTATE_SPEED
                pitch = clampPitch(pitch + mouseY * PITCH_SPEED)
            end

            if IsDisabledControlJustPressed(0, ZOOM_IN) then
                distance = math.max(minDistance, distance - ZOOM_STEP)
            elseif IsDisabledControlJustPressed(0, ZOOM_OUT) then
                distance = math.min(maxDistance, distance + ZOOM_STEP)
            end

            DisableControlAction(0, 1, true)
            DisableControlAction(0, 2, true)
            DisableControlAction(0, 24, true)
            DisableControlAction(0, ZOOM_IN, true)
            DisableControlAction(0, ZOOM_OUT, true)

            updatePosition()
            Wait(0)
        end
    end)
end

-- While the catalog is open the NUI owns the mouse, so the game never sees a
-- movement - the freelook thread above stays silent. The panel therefore hands
-- the drag over as deltas and the camera turns from here instead.
function Orbit.turn(deltaX, deltaY)
    if not camera then return end
    if type(deltaX) ~= 'number' or type(deltaY) ~= 'number' then return end

    -- Same sign as in the freelook above: mouse up = look up.
    angle = angle + deltaX * 0.4
    pitch = clampPitch(pitch + deltaY * 0.25)

    updatePosition()
end

function Orbit.isInterior()
    return interior == true
end

--- Switch between orbit and driver's seat. The UI is told because it would
--- otherwise show the button the wrong way round: switching also happens with
--- the mouse wheel, not only through the UI.
function Orbit.setInterior(on)
    if not camera then return end

    local next = on == true
    if next == interior then return end

    interior = next
    pitch = interior and 0.0 or 12.0

    if not interior then
        distance = math.max(minDistance + ZOOM_STEP * 2, distance)
    end

    updatePosition()
    Page.send({ action = 'orbit', interior = interior })
end

-- Fully zoomed in, the next step is the driver's seat, and the first step back
-- brings you out again.
function Orbit.zoom(steps)
    if not camera or type(steps) ~= 'number' then return end

    if interior then
        if steps > 0 then Orbit.setInterior(false) end
        return
    end

    if steps < 0 and distance <= minDistance + 0.01 then
        return Orbit.setInterior(true)
    end

    distance = math.max(minDistance, math.min(maxDistance, distance + steps * ZOOM_STEP))
    updatePosition()
end

function Orbit.stop()
    if not camera then return end

    RenderScriptCams(false, true, 500, true, true)
    DestroyCam(camera, false)
    camera, target, interior = nil, nil, false
end

-- All four views measured against the VEHICLE's orientation, not the world
-- axis: a car standing at an angle in the hall still shows its front for
-- "front".
local VIEW_OFFSET = {
    front = 0.0,
    rear  = 180.0,
    left  = -90.0,
    right = 90.0,
}

function Orbit.focus(view)
    if not target then return end

    if view == 'interior' then return Orbit.setInterior(true) end

    local offset = VIEW_OFFSET[view]
    if not offset then return end

    Orbit.setInterior(false)

    angle = angleFor(GetEntityHeading(target), offset)
    pitch = 12.0
    updatePosition()
end
