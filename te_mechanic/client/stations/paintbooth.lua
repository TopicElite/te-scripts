PaintBooth = {}

-- The mechanic walks around the vehicle and sprays one section after another.
-- Same principle te_carwax already uses, so the movement feels familiar.

local SECTION_OFFSETS = {
    front = vector3(0.0, 2.6, 0.0),
    rear  = vector3(0.0, -2.6, 0.0),
    left  = vector3(-1.6, 0.0, 0.0),
    right = vector3(1.6, 0.0, 0.0),
}

local active = nil

-- From the vehicle hull (WorkSpot.side), not from fixed distances: 2.6 m and
-- 1.6 m from the centre lie inside a helicopter or truck, where the marker
-- cannot be seen. The fixed values remain as a fallback in case the
-- model provides no dimensions.
local function sectionCoords(vehicle, section)
    local spot = WorkSpot.reachableSide(vehicle, section)
    if spot then return spot end

    local offset = SECTION_OFFSETS[section] or vector3(0.0, 0.0, 0.0)
    return GetOffsetFromEntityInWorldCoords(vehicle, offset.x, offset.y, offset.z)
end

function PaintBooth.loadEffect()
    local effect = Config.PaintBooth.sprayEffect

    if HasNamedPtfxAssetLoaded(effect.dict) then return true end

    RequestNamedPtfxAsset(effect.dict)

    local timeout = GetGameTimer() + 3000

    while not HasNamedPtfxAssetLoaded(effect.dict) do
        if GetGameTimer() > timeout then return false end
        Wait(50)
    end

    return true
end


--- Roughly the colour going on the car. Free colours know their own RGB; a
--- factory paint index only knows its family, which is close enough for mist.
local function mistRgb(value)
    if type(value) ~= 'table' then return nil end
    if value.rgb then return value.rgb end
    if type(value.color) ~= 'number' then return nil end

    for _, family in ipairs(Config.PaintColors or {}) do
        for _, colour in ipairs(family.colors or {}) do
            if colour.index == value.color then
                return Config.PaintGroupRgb and Config.PaintGroupRgb[family.group] or nil
            end
        end
    end

    return nil
end

--- Lights the mist at the gun. 'nozzle' is where it leaves the model, 'nozzleRot'
--- which way it points - both read in the prop's own axes, so they hold however
--- the gun is turned in the hand.
local function startMist(rgb)
    local effect = Config.PaintBooth.sprayEffect
    local nozzle = effect.nozzle or vector3(0.0, 0.0, 0.0)
    local aim = effect.nozzleRot or vector3(0.0, 0.0, 0.0)
    local tool = Carry.toolEntity()
    local handle

    UseParticleFxAssetNextCall(effect.dict)

    if tool then
        handle = StartNetworkedParticleFxLoopedOnEntity(effect.name, tool,
            nozzle.x, nozzle.y, nozzle.z, aim.x, aim.y, aim.z, effect.scale,
            false, false, false)
    else
        -- No gun in hand: hang it off the right hand so there is still mist.
        local ped = PlayerPedId()
        local bone = Config.Carry.presets.spray and Config.Carry.presets.spray.bone or 28422

        handle = StartNetworkedParticleFxLoopedOnEntityBone(effect.name, ped,
            nozzle.x, nozzle.y, nozzle.z, aim.x, aim.y, aim.z,
            GetPedBoneIndex(ped, bone), effect.scale, false, false, false)
    end

    if not handle or handle == 0 then return nil end

    if rgb and effect.tinted ~= false then
        SetParticleFxLoopedColour(handle, rgb.r / 255.0, rgb.g / 255.0, rgb.b / 255.0, false)
    end

    return handle
end

--- Gone, not fading. StopParticleFxLooped lets the mist drift on for a second,
--- which reads as still spraying after the work is done.
local function killMist(handle)
    if not handle or handle == 0 then return end
    RemoveParticleFx(handle, false)
end

-- Two problems, one loop. These particles are one-shots by nature: as a looped
-- effect they quietly stop emitting after their own lifetime while the handle
-- stays valid, so nothing can notice it and the mist died mid-bar. And letting
-- one fade out at the end left it hissing after he had finished.
--
-- So the effect is relit on a beat and the old one removed outright - and the
-- last one goes the instant the work stops.
function PaintBooth.mist(rgb)
    local misting = true
    local handle = startMist(rgb)

    CreateThread(function()
        local interval = Config.PaintBooth.sprayInterval or 1000

        while misting do
            Wait(interval)
            if not misting then break end

            -- Fresh one first, then drop the old: overlapping by a frame keeps
            -- the mist continuous instead of blinking on every renewal.
            local fresh = startMist(rgb)

            killMist(handle)
            handle = fresh
        end
    end)

    return function()
        misting = false
        killMist(handle)
    end
end

--- Which movement is played at this section.
---
--- Washing uses one per section, painting the same one everywhere.
local function sectionAnim(section, wash)
    if not wash then return Config.PaintBooth.sprayAnim end

    local anims = Config.PaintBooth.washAnim or {}
    return anims[section] or anims.default
end

local function spraySection(vehicle, section, duration, rgb, wash)
    local ped = PlayerPedId()
    local label = L('paint.section_' .. section)

    -- Washing is not painting. The screen still said 'Painting: front'
    -- because both use the same flow - the text now depends on the order, not
    -- on the flow.
    local goText      = wash and 'wash.go_to'    or 'paint.go_to'
    local confirmText = wash and 'wash.confirm'  or 'paint.confirm'
    local workText    = wash and 'wash.working'  or 'paint.spraying'

    Hud.hint(L(goText, label), true)

    -- With a deadline and an existence check. Without both this would be a
    -- Wait(0) loop running until a resource restart once the vehicle
    -- disappears: 'sectionCoords' returns coordinates near 0,0,0 for a dead
    -- handle, the distance is never reached, and the cancel key only helps
    -- someone still standing there. 'active' would stay set - the paint booth
    -- blocked for this client for the rest of the session.
    local walkTime = Config.PaintBooth.walkTimeout or 180000
    local deadline = GetGameTimer() + walkTime
    local prompting = false
    local coords, nextSpot = nil, 0

    while true do
        if not DoesEntityExist(vehicle) then
            TE.prompt.hide('paint')
            Hud.clearTarget()
            return false
        end

        if GetGameTimer() > deadline then
            TE.prompt.hide('paint')
            Hud.clearTarget()
            return false
        end

        -- Every half second, not every frame: for the ends,
        -- 'WorkSpot.reachableSide' casts a ray to check whether a wall is in the way.
        if not coords or GetGameTimer() >= nextSpot then
            coords = sectionCoords(vehicle, section)
            nextSpot = GetGameTimer() + 500
        end

        -- Measured horizontally: the point is on the ground, the mechanic
        -- stands a metre above it.
        local here = GetEntityCoords(ped)
        local distance = #(vector2(here.x, here.y) - vector2(coords.x, coords.y))

        -- The section moves with the vehicle, so the marker is refreshed here
        -- rather than set once.
        Hud.target(coords)

        -- Cancelling has to work here too, otherwise a booth the mechanic
        -- cannot reach holds the whole order.
        if IsControlJustPressed(0, 202) or Work.stopped() then
            Hud.clearPrompt()
            TE.prompt.hide('paint')
            Hud.clearTarget()
            return false
        end

        -- START ON KEY PRESS, not on approach.
        --
        -- Starting on approach made the gun spray as soon as the mechanic was
        -- close enough - walking past a side half-painted it by accident. Now
        -- he stands in front of it, sees the hint and starts himself.
        --
        -- 'prompting' remembers what is already on screen: 'Hud.prompt' sends
        -- an NUI message, and this loop runs with Wait(0). Without remembering
        -- it that would be sixty messages per second for a text that does not
        -- change.
        if distance <= Config.PaintBooth.sectionDistance then
            -- the time limit is for a spot he cannot reach, not for one he is standing at
            deadline = GetGameTimer() + walkTime

            if not prompting then
                prompting = true
                -- E starts the section; the vehicle beside it offers nothing meanwhile
                TE.prompt.show('paint', nil, { priority = 50 })
                Hud.prompt(L(confirmText, label), coords)
            end

            if not IsControlJustPressed(0, 38) then
                Wait(0)
                goto continue
            end

            Hud.clearPrompt()
            Hud.clearTarget()
            Hud.hint(L(workText, label))

            -- Facing the car before the first hiss: he walks up to the section
            -- from wherever he came and would otherwise spray past it.
            local turn = Config.PaintBooth.turnTime or 700

            TaskTurnPedToFaceEntity(ped, vehicle, turn)
            Wait(turn)

            local anim = sectionAnim(section, wash)

            -- No mist when washing: a sponge does not spray anything, and a
            -- white cloud from the hand looked like a spray gun without the gun.
            local stop = not wash and PaintBooth.loadEffect() and PaintBooth.mist(rgb) or nil
            local release = Carry.holdStill()

            local done = Progress.run({
                duration = duration,
                label = L(workText, label),
                disable = { move = true, car = true, combat = true },
                anim = anim and { dict = anim.dict, clip = anim.clip, flag = anim.flag } or nil,
            })

            if stop then stop() end
            release()
            TE.prompt.hide('paint')

            return done
        elseif prompting then
            -- Walked away again: back to where to go; the guide marker comes back by
            -- itself in the next round.
            prompting = false
            Hud.hint(L(goText, label), true)
            TE.prompt.hide('paint')
        end

        ::continue::
        Wait(0)
    end
end

function PaintBooth.run(vehicle, sections, totalDuration, value, wash)
    if active then return false end
    active = true

    local perSection = math.floor(totalDuration / math.max(1, #sections))
    local rgb = mistRgb(value)

    for _, section in ipairs(sections) do
        if not spraySection(vehicle, section, perSection, rgb, wash) then
            active = false
            return false
        end
    end

    -- Washed cars do not dry for eight seconds. Otherwise 'paint drying' showed
    -- at the end of a wash - for a car that got no paint.
    if not wash and Config.PaintBooth.dryingTime > 0 then
        Hud.hint(L('paint.drying'))

        Progress.run({
            duration = Config.PaintBooth.dryingTime,
            label = L('paint.drying'),
            disable = { move = false, car = true, combat = true },
        })
    end

    active = false
    return true
end

function PaintBooth.isBusy()
    return active == true
end
