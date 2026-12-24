Progress = {}

local HUD = Safe.Optional('te_hud')

-- The workshop's progress bar.
--
-- Call form: duration, label, disable, anim and 'face'. The bar is DRAWN by
-- the central HUD ('exports.te_hud:Progress'). Over there it is display only:
-- te_hud locks nothing, plays nothing and decides nothing. What belongs in
-- the game stays here - the animation, the disabled keys, the facing
-- direction, the cancel key and whether the mechanic saw it through.
--
-- 'face' is the entity or point he turns towards before the animation.
-- Without it the facing direction stays as it is.

local MOVEMENT = {
    21,  -- sprint
    22,  -- jump
    23,  -- enter vehicle
    30, 31, 32, 33, 34, 35,  -- walking, both axes
    36,  -- duck
    44,  -- cover
    75,  -- leave vehicle
}

local COMBAT = {
    24,  -- attack
    25,  -- aim
    47,  -- weapon
    58,  -- weapon special
    140, 141, 142,  -- melee
    257, 263, 264,  -- melee alternates
}

local VEHICLE = {
    71, 72,  -- accelerate, brake
    59, 60,  -- steering
    63, 64,  -- lean
    76,      -- handbrake
}

local running = false

--- Turns the mechanic towards what he is working on.
---
--- Without this he worked in whatever direction he happened to be looking -
--- often past the vehicle or with his back to it. The animation shows a hand
--- movement forwards, so the vehicle has to be in front.
---
--- 'target' is an entity or a point. The turn is instant instead of via
--- 'TaskTurnPedToFaceEntity': the turn takes half a second there, and the
--- animation starts at exactly that moment - for a wheel change that would be
--- five delays per wheel. The cut is not noticeable because the animation
--- starts in the same frame.
local function faceTowards(ped, target)
    if not target then return end

    local coords

    if type(target) == 'number' then
        if target == 0 or not DoesEntityExist(target) then return end
        coords = GetEntityCoords(target)
    elseif type(target) == 'table' or type(target) == 'vector3' then
        coords = target
    else
        return
    end

    local here = GetEntityCoords(ped)
    local dx, dy = coords.x - here.x, coords.y - here.y

    -- If he is practically on top of it - under a raised vehicle - there is
    -- no direction to turn to. Then he stays as he is instead of spinning
    -- round on the spot.
    if (dx * dx + dy * dy) < 0.25 then return end

    SetEntityHeading(ped, GetHeadingFromVector_2d(dx, dy))
end

local function hold(disable)
    if disable.move then
        for index = 1, #MOVEMENT do DisableControlAction(0, MOVEMENT[index], true) end
    end
    if disable.combat then
        for index = 1, #COMBAT do DisableControlAction(0, COMBAT[index], true) end
        DisablePlayerFiring(PlayerId(), true)
    end
    if disable.car then
        for index = 1, #VEHICLE do DisableControlAction(0, VEHICLE[index], true) end
    end
end

-- 'canCancel' only tells te_hud to show the cancel hint. The key itself is
-- polled further down in the loop (control 202).
local function show(label, duration, cancel)
    Safe.ExportVoid(HUD, 'Progress', {
        label = label,
        duration = duration,
        canCancel = cancel == true,
        style = 'bar',
    })
end

local function hide()
    Safe.ExportVoid(HUD, 'StopProgress')
end

--- Runs the duration and returns whether it ran through completely.
--- It is only aborted by something that actually ends the work: the mechanic
--- dies, or gets into a vehicle although he is supposed to stand still for
--- it. Whatever runs without standing still - the drying paint - is not
--- stopped by that.
---
--- 'options.cancel' additionally allows cancelling by hand.
---
--- Must be requested explicitly and is not on everywhere: in a work step the
--- part has already been booked out of storage by then, and a key press in the
--- middle of fitting would have to roll back the whole booking. Reading out a
--- fault memory books nothing and fits nothing - there, twelve seconds without
--- a way out are just annoying.
function Progress.run(options)
    if running then return false end
    running = true

    local duration = options.duration or 0
    local disable = options.disable or {}
    local anim = options.anim
    local ped = PlayerPedId()

    -- Face first, then the animation. The other way round the ped turns in
    -- the middle of the running movement.
    faceTowards(ped, options.face)

    local hasAnim = anim and TE.requestAnimDict(anim.dict, 5000)

    --- Start the animation, with the remaining time as duration.
    ---
    --- A separate function because it is needed more than once: see the
    --- correction in the loop.
    local function playAnim(remaining)
        TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, -3.0, remaining,
            anim.flag or 49, 0.0, false, false, false)
    end

    if hasAnim then playAnim(duration) end

    show(options.label, duration, options.cancel)

    local deadline = GetGameTimer() + duration
    local finished = true
    local nextCheck = 0

    while GetGameTimer() < deadline do
        ped = PlayerPedId()

        if IsEntityDead(ped) or (disable.move and IsPedInAnyVehicle(ped, false)) then
            finished = false
            break
        end

        -- 202 is the same key used for cancelling everywhere else in this
        -- resource (backspace). Two different cancel keys would be one too
        -- many.
        if (options.cancel and IsControlJustPressed(0, 202)) or Work.stopped() then
            finished = false
            break
        end

        -- Keep the animation going.
        --
        -- Flag 49 includes 32 ("player keeps control"), so ANY other task
        -- clears it - an emote from rpemotes, a stumble, a jolt from the
        -- vehicle - and the mechanic would stand idle for the rest of the
        -- time. A longer duration does not change that.
        --
        -- So it is checked whether it still runs, and otherwise restarted -
        -- with the REMAINING time so it ends together with the bar.
        if hasAnim and GetGameTimer() >= nextCheck then
            nextCheck = GetGameTimer() + 250

            if not IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then
                playAnim(deadline - GetGameTimer())
            end
        end

        hold(disable)
        Wait(0)
    end

    if hasAnim then
        StopAnimTask(ped, anim.dict, anim.clip, 3.0)
        RemoveAnimDict(anim.dict)
    end

    hide()
    running = false

    return finished
end

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    -- Only if one is running: the bar over there belongs to all resources,
    -- and a blind 'StopProgress' would also remove someone else's. Guarded,
    -- because te_hud takes this resource down with it when it stops and then
    -- no longer answers.
    if running then pcall(hide) end
end)

--- Is a bar running right now? For the watchdog (client/work/watchdog.lua).
function Progress.isRunning()
    return running
end
