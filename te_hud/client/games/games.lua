--- Skill games for other scripts. Other scripts reach them through te_bridge (area minigame, export
--- playMinigame); te_hud is its provider.
---
---   local result = exports.te_hud:PlayGame(round, {
---       title  = 'Front door',
---       anchor = vec3(...), leash = 10.0,       -- whoever walks further away gives up
---       anim   = { dict = '...', clip = '...', flag = 49 },
---   })
---
---   round   what the caller's server dealt: { id, game, setup }
---   result  { won = true|false, score = number, why = reason when lost }
---
--- Reasons: 'lost' lost in the game, 'quit' gave up, 'time' time ran out, 'dead' died, 'left' walked away,
--- 'stopped' ended from outside, 'busy' a game ran already, 'silent' the UI did not answer.
---
--- The call waits until the game is over, so it belongs in a thread. The caller deals and checks (minimum
--- duration, place, highest score) - only it knows purpose and reward.
---
--- Further exports: StopGame(why), IsGameRunning(). The games: web/src/games/ (list in catalogue.js).

-- How long to wait for the UI after the playing time ran out.
local PATIENCE = 12000
local WATCH_EVERY = 300

local current = nil
local runs = 0

local function conclude(run, result)
    if not current or current.run ~= run then return end

    local session = current
    current = nil

    Hud.focus('game', false)
    session.answer:resolve(result)
end

--- Ends the running game from outside. It counts as lost.
local function stop(why)
    if not current then return end

    local run = current.run

    Hud.send({ action = 'game', open = false, run = run })
    conclude(run, { won = false, score = 0, why = type(why) == 'string' and why or 'stopped' })
end

local function startAnim(anim)
    if type(anim) ~= 'table' or type(anim.dict) ~= 'string' or anim.dict == '' then return false end

    RequestAnimDict(anim.dict)

    local waited = 0
    while not HasAnimDictLoaded(anim.dict) and waited < 2000 do
        Wait(50)
        waited = waited + 50
    end

    if not HasAnimDictLoaded(anim.dict) then return false end

    TaskPlayAnim(PlayerPedId(), anim.dict, anim.clip, 8.0, -8.0, -1, anim.flag or 1, 0, false, false, false)
    RemoveAnimDict(anim.dict)

    return true
end

local function watch(session, opts, seconds)
    local giveUpAt = GetGameTimer() + seconds * 1000 + PATIENCE

    CreateThread(function()
        while current == session do
            Wait(WATCH_EVERY)
            if current ~= session then return end

            local ped = PlayerPedId()

            if IsEntityDead(ped) then
                stop('dead')
            elseif opts.anchor and #(GetEntityCoords(ped) - opts.anchor) > (opts.leash or 10.0) then
                stop('left')
            elseif GetGameTimer() > giveUpAt then
                stop('silent')
            end
        end
    end)
end

local function play(round, opts)
    opts = type(opts) == 'table' and opts or {}

    if current then return { won = false, score = 0, why = 'busy' } end
    if type(round) ~= 'table' or type(round.game) ~= 'string' or not Hud.ready then
        return { won = false, score = 0, why = 'silent' }
    end

    -- Across export boundaries a vector3 arrives as a table if the caller built it himself.
    if type(opts.anchor) == 'table' and opts.anchor.x then
        opts.anchor = vector3(opts.anchor.x + 0.0, opts.anchor.y + 0.0, opts.anchor.z + 0.0)
    end

    runs = runs + 1

    local session = { run = runs, answer = promise.new(), owner = GetInvokingResource() }
    current = session

    local setup = type(round.setup) == 'table' and round.setup or {}
    local animated = startAnim(opts.anim)

    Hud.focus('game', true, true, false)
    SendNUIMessage({
        action = 'game',
        open = true,
        data = { run = session.run, game = round.game, setup = setup, title = opts.title },
    })

    watch(session, opts, tonumber(setup.seconds) or 30)

    local result = Citizen.Await(session.answer)

    if animated then ClearPedTasks(PlayerPedId()) end

    return result
end

RegisterNUICallback('game/done', function(data, cb)
    cb({ ok = true })
    if type(data) ~= 'table' then return end

    local won = data.won == true

    conclude(tonumber(data.run), {
        won   = won,
        score = tonumber(data.score) or 0,
        why   = (not won) and (type(data.why) == 'string' and data.why or 'lost') or nil,
    })
end)

AddEventHandler('onClientResourceStop', function(resource)
    if not current then return end

    if resource == GetCurrentResourceName() then
        Hud.focus('game', false)
        conclude(current.run, { won = false, score = 0, why = 'stopped' })
    elseif resource == current.owner then
        -- The caller is gone: nobody waits for the result any more.
        stop('stopped')
    end
end)

exports('PlayGame', play)
exports('StopGame', stop)
exports('IsGameRunning', function() return current ~= nil end)
