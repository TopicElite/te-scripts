-- Alarm level 0 to 100. What drives it: the time in the lab, grabs into the goods, noise at the
-- shaft, shots. What it triggers: the thresholds in Config.Alarm.
--
-- Before the break-in it already counts (e.g. the keycard), but it only triggers
-- once somebody is inside.

Alarm = {}

local S = Heist.State
local UNARMED = joaat('WEAPON_UNARMED')

-- Police call over te_bridge (area dispatch: a dispatch script, else a message to the jobs in
-- Config.Dispatch.jobs).
local function dispatch(cfg, text)
    local c = Config.Lab.center
    exports.te_bridge:dispatch({
        title    = cfg.title,
        text     = text,
        code     = cfg.code,
        kind     = 'robbery',
        priority = cfg.priority,
        coords   = { x = c.x, y = c.y, z = c.z },
        location = TE.locale('location'),
        jobs     = Config.Dispatch.jobs,
    })
end

local function stage(level)
    if level <= S.stage then return end

    for next = S.stage + 1, level do
        S.stage = next

        if next == 1 then
            dispatch(Config.Dispatch.sensor, TE.locale('dispatch_sensor'))
            for _, src in ipairs(Heist.PlayersInLab()) do Notify(src, TE.locale('stage_sensor'), 'warn') end
        elseif next == 2 then
            Guards.Send(Config.Guards.first)
            for _, src in ipairs(Heist.PlayersInLab()) do Notify(src, TE.locale('stage_team'), 'warn') end
        elseif next == 3 then
            Heist.OpenDoors()
            dispatch(Config.Dispatch.full, TE.locale('dispatch_full'))
            for _, src in ipairs(FW.GetPolice()) do
                TriggerClientEvent('te_humanelabs:policeBlip', src, Config.Dispatch.blipMinutes)
            end
            for _, src in ipairs(Heist.PlayersInLab()) do Notify(src, TE.locale('stage_full'), 'error') end
            TriggerClientEvent('te_humanelabs:siren', -1, true)
            Guards.Waves()
        end

        Audit.Log('AlarmStage', nil, 'stage', ({ 'sensor', 'team', 'full' })[next], 'alarm', math.floor(S.alarm))
    end

    Heist.Sync()
end

--- Checks the thresholds against the current level. Only during a heist.
function Alarm.Recheck()
    if not Heist.Breached() then return end

    local cfg = Config.Alarm
    local level = S.alarm >= cfg.full and 3 or S.alarm >= cfg.team and 2 or S.alarm >= cfg.sensor and 1 or 0
    stage(level)
end

--- Raise the alarm. scaled: with the cameras off it counts less.
function Alarm.Add(points, scaled)
    if not Heist.Open() then return end

    if scaled and S.camerasUntil > os.time() then points = points * Config.Alarm.darkFactor end

    local before = math.floor(S.alarm)
    S.alarm = math.min(100, S.alarm + points)

    if math.floor(S.alarm) ~= before then Heist.Sync() end
    Alarm.Recheck()
end

function Alarm.Full()
    Alarm.Add(100)
end

-- The time in the lab: point by point, faster with cameras.
CreateThread(function()
    local carry = 0

    while true do
        Wait(1000)

        if Heist.Breached() and S.alarm < 100 then
            local every = S.camerasUntil > os.time() and Config.Alarm.tickDark or Config.Alarm.tickCameras
            carry = carry + 1 / every
            if carry >= 1 then
                Alarm.Add(math.floor(carry))
                carry = carry - math.floor(carry)
            end
        else
            carry = 0
        end
    end
end)

-- Shots on the site. The client reports, the server checks place and rate.
RegisterNetEvent('te_humanelabs:shot', function()
    local src = source
    if not Heist.Open() then return end
    if not Security.Cooldown('shot', Config.Alarm.shotCooldown * 1000, src) then return end
    if not Heist.InLab(src) or GetSelectedPedWeapon(GetPlayerPed(src)) == UNARMED then return end

    Alarm.Add(Config.Alarm.shot)
end)
