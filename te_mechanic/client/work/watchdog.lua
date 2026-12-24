-- Watchdog against stuck poses.
--
-- A leftover upper-body animation blocks the right mouse button: no aiming, no
-- punching, no shooting. GTA does not let you aim while such an animation runs.
-- te_mechanic sets several of these poses and keeps them alive in loops (tablet,
-- carrying, tool cart, work, painting); if one stays after the end, this is the result.
--
-- So: once a te_mechanic activity ends, none of its poses may keep running. If
-- one still does, it is stopped and logged.
--
-- We only intervene in the first seconds after the end. Some poses can be the
-- same animations as emotes from ina_te_emote (e.g. the box pose at the tool
-- cart); later on it could be the player's own emote, which nobody should have
-- cancelled. After that we only log.
--
-- No "right mouse button blocked" message: the block also happens outside any
-- workshop, caused by other resources, so it would only be noise.

local INTERVAL = 1000

-- How long after an activity ends a pose is still stopped.
local GRACE_MS = 10000

-- At most how often the same message goes to the log.
local REPORT_EVERY_MS = 60000

local anims = nil

--- All animations from the config: every table with 'dict' and 'clip'.
local function knownAnims()
    if anims then return anims end

    anims = {}
    local seen, listed = {}, {}

    local function collect(node)
        if type(node) ~= 'table' or seen[node] then return end
        seen[node] = true

        if type(node.dict) == 'string' and type(node.clip) == 'string' then
            local key = node.dict .. '/' .. node.clip
            if not listed[key] then
                listed[key] = true
                anims[#anims + 1] = { dict = node.dict, clip = node.clip }
            end
        end

        for _, child in pairs(node) do collect(child) end
    end

    for _, section in ipairs({ Config.Carry, Config.PaintBooth, Config.Decor,
                               Config.Tablet, Config.Wheels, Config.Protection,
                               Config.Work }) do
        collect(section)
    end

    return anims
end

--- Is the mechanic currently doing something with te_mechanic?
local function busy()
    return Progress.isRunning()
        or Hud.isActive()
        or Nui.isTabletHeld()
        or Carry.isCarrying()
        or Carry.toolEntity() ~= nil
        or Decor.isDragging()
end

local reported = {}

local function report(key, fmt, ...)
    local now = GetGameTimer()
    if reported[key] and now - reported[key] < REPORT_EVERY_MS then return end

    reported[key] = now
    Log.debug(fmt, ...)
end

CreateThread(function()
    local idleSince = nil

    while true do
        Wait(INTERVAL)

        if busy() then
            idleSince = nil
        else
            local now = GetGameTimer()
            idleSince = idleSince or now

            local ped = PlayerPedId()
            local fresh = now - idleSince <= GRACE_MS

            for _, anim in ipairs(knownAnims()) do
                if IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then
                    if fresh then
                        StopAnimTask(ped, anim.dict, anim.clip, 3.0)
                        Log.debug('Pose %s/%s kept running after the end - stopped',
                            anim.dict, anim.clip)
                    else
                        report('anim:' .. anim.dict .. anim.clip,
                            'Pose %s/%s running without activity (maybe an emote) - left alone',
                            anim.dict, anim.clip)
                    end
                end
            end

        end
    end
end)
