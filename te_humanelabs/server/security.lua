-- Cameras and security team.

local S = Heist.State

-- ---------------------------------------------------------------- Cameras

local function cameraSetup()
    local g = Config.Cameras.game
    return { rounds = g.rounds, knobs = g.knobs, need = g.need, hold = g.hold, drift = g.drift, seconds = g.seconds }
end

TE.callback.register('te_humanelabs:cameras:begin', function(src)
    if not Security.Cooldown('cameras', 2000, src) then return { ok = false, reason = 'busy' } end
    if not Heist.Open() then return { ok = false, reason = 'not_ready' } end
    if S.camerasUsed then return { ok = false, reason = 'cameras_done' } end
    if not Security.DistanceCheck(src, Config.Cameras.spot, 3.0) then return { ok = false, reason = 'too_far' } end

    local round = Games.Deal(src, {
        game = 'signal', purpose = 'cameras', setup = cameraSetup(),
        spot = Config.Cameras.spot, reach = 5.0, tries = { n = 3, perMs = 600000 },
    })
    if not round then return { ok = false, reason = 'busy' } end

    return { ok = true, round = round }
end)

TE.callback.register('te_humanelabs:cameras:finish', function(src, id, result)
    if not Heist.Open() or S.camerasUsed then Games.Void(src) return { ok = false, reason = 'cameras_done' } end
    if not Games.Settle(src, 'cameras', id, result) then return { ok = false, reason = 'cameras_failed' } end

    S.camerasUsed = true
    S.camerasUntil = os.time() + Config.Cameras.offFor
    Heist.Sync()

    Audit.Log('CamerasOff', src, 'seconds', Config.Cameras.offFor)
    return { ok = true, message = TE.locale('cameras_off', math.floor(Config.Cameras.offFor / 60)) }
end)

-- ---------------------------------------------------------------- Security team

Guards = {}

local waveRun = 0

--- The team needs a client that simulates it: the player closest to the
--- lab. If there is none, it is tried again later.
local function owner()
    local best, bestDistance
    for _, src in ipairs(Heist.PlayersInLab()) do
        local d = #(GetEntityCoords(GetPlayerPed(src)) - Config.Lab.center)
        if not bestDistance or d < bestDistance then best, bestDistance = src, d end
    end
    return best
end

function Guards.Send(count, tries)
    if not Heist.Breached() then return end

    local src = owner()
    if src then
        TriggerClientEvent('te_humanelabs:guards', src, count)
        return
    end

    if (tries or 0) < 12 then
        SetTimeout(5000, function() Guards.Send(count, (tries or 0) + 1) end)
    end
end

function Guards.Waves()
    waveRun = waveRun + 1
    local run = waveRun

    for i = 1, Config.Guards.waves do
        SetTimeout(i * Config.Guards.every * 1000, function()
            if run == waveRun and Heist.Breached() then Guards.Send(Config.Guards.wave) end
        end)
    end
end

--- Pending waves lapse (end of the heist).
function Guards.Stop()
    waveRun = waveRun + 1
end
