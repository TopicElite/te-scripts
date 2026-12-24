--- Server id, job and accounts. Event driven, no tick: the job comes from te_bridge, the money from the
--- server side of te_hud (server/player.lua sends it when it changes).

local floor = math.floor

Hud.set('id', 0)
Hud.set('job', { label = '', grade = '' })
Hud.set('cash', 0)
Hud.set('bank', 0)
Hud.set('black', 0)

local function setJob(job)
    if type(job) ~= 'table' then return end
    Hud.set('job', {
        label = job.label or job.name or '',
        grade = job.gradeLabel or '',
    })
end

local function setMoney(money)
    if type(money) ~= 'table' then return end
    for _, key in ipairs({ 'cash', 'bank', 'black' }) do
        if money[key] ~= nil then Hud.set(key, floor(tonumber(money[key]) or 0)) end
    end
end

Hud.module({
    id   = 'account',
    keys = { 'id', 'job', 'cash', 'bank', 'black' },

    start = function()
        Hud.set('id', GetPlayerServerId(PlayerId()))
        setJob(TE.getJob() or Hud.playerJob)
        TriggerServerEvent('te_hud:server:money')
    end,
})

-- The events keep the values current while the display is hidden as well: they cost nothing, and the value
-- is right when it shows again.
AddEventHandler('te_bridge:jobChanged', setJob)
Hud.onServer('te_hud:money', setMoney)
