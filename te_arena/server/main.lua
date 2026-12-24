local Lobbies = {}
local PlayerLobby = {}
local lastHit = {}
local codeTry = {}   -- [src] = time of the last code entered
local nextLobbyId = 1
local WEAPON = joaat(Config.Weapon) & 0xFFFFFFFF

local function log(...)
    if Config.Debug then print(('[te_arena] %s'):format(table.concat({ ... }, ' '))) end
end

local function contains(list, value)
    for i = 1, #list do
        if list[i] == value then return true end
    end
    return false
end

local function playerName(src)
    return exports.te_bridge:getCharacterName(src) or GetPlayerName(src) or ('#' .. src)
end

local function members(lobby)
    local list = {}
    for src in pairs(lobby.players) do list[#list + 1] = src end
    return list
end

local function teamCount(lobby, team)
    local n = 0
    for _, p in pairs(lobby.players) do
        if p.team == team then n = n + 1 end
    end
    return n
end

--- Alive and within `reach` metres of the entrance, by the position the server knows. A lobby is an instance of its
--- own: joining from anywhere would be a way out of every chase.
local function atEntrance(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or GetEntityHealth(ped) <= 0 then return false end
    local c = Config.Entrance.coords
    return #(GetEntityCoords(ped) - vector3(c.x, c.y, c.z)) <= Config.EntranceReach
end

--- Down in any phase: on QBCore the ped of a dead player is alive, the medical script knows (te_bridge area revive).
local function isDown(src)
    return exports.te_bridge:getDownState(src) ~= nil
end

--- Inside the arena or its lobby, with some air around the walls.
local function inArena(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    local pos, o, h, air = GetEntityCoords(ped), Config.Arena.origin, Config.Arena.halfExtents, Config.ArenaAir
    return math.abs(pos.x - o.x) <= h.x + air and math.abs(pos.y - o.y) <= h.y + air and math.abs(pos.z - o.z) <= h.z + air
end

local function freeBucket()
    local used = {}
    for _, l in pairs(Lobbies) do used[l.bucket] = true end
    for b = Config.Buckets.from, Config.Buckets.to do
        if not used[b] then return b end
    end
end

local function lobbyCount()
    local n = 0
    for _ in pairs(Lobbies) do n = n + 1 end
    return n
end

local function publicState(lobby)
    local players = {}
    for src, p in pairs(lobby.players) do
        players[#players + 1] = {
            id = src, name = p.name, team = p.team, ready = p.ready, host = src == lobby.host,
            alive = lobby.alive[src] == true, hits = lobby.stats[src] and lobby.stats[src].hits or 0,
            outs = lobby.stats[src] and lobby.stats[src].outs or 0,
        }
    end
    for i, d in ipairs(lobby.dummies or {}) do
        players[#players + 1] = {
            id = -i, name = TE.locale('dummy', i), team = 'blue', ready = true, host = false,
            alive = d.alive, hits = 0, outs = d.alive and 0 or 1, dummy = true, net = d.net,
        }
    end
    table.sort(players, function(a, b) return a.id < b.id end)
    return {
        id = lobby.id, name = lobby.name, host = lobby.host, private = lobby.code ~= nil,
        settings = lobby.settings, state = lobby.state, round = lobby.round, score = lobby.score,
        players = players, test = lobby.test == true,
    }
end

local function summary(lobby)
    return {
        id = lobby.id, name = lobby.name, hostName = lobby.players[lobby.host] and lobby.players[lobby.host].name or '',
        private = lobby.code ~= nil, state = lobby.state, settings = lobby.settings,
        red = teamCount(lobby, 'red'), blue = teamCount(lobby, 'blue'),
    }
end

local function broadcast(lobby, event, payload)
    for src in pairs(lobby.players) do
        TriggerClientEvent(event, src, payload)
    end
end

local function pushState(lobby)
    broadcast(lobby, 'te_arena:lobby', publicState(lobby))
end

local function radioFrequency(lobby, team)
    return ('%d.%d'):format(Config.TeamRadio.base + lobby.id, team == 'red' and 1 or 2)
end

-- Team radio over te_bridge (area voice): a secured frequency per lobby and team.
local function radioJoin(lobby, src)
    if not Config.TeamRadio.enabled then return end
    local p = lobby.players[src]
    if not p then return end
    local freq = radioFrequency(lobby, p.team)
    if not exports.te_bridge:setRadioFrequency(src, Config.TeamRadio.channel, freq) then
        TE.notify(src, TE.locale('radio_unavailable'), 'info', TE.locale('title'))
        return
    end
    p.radio = freq
    TriggerClientEvent('te_arena:radio', src, Config.TeamRadio.channel)
end

local function radioLeave(lobby, src)
    local p = lobby and lobby.players[src]
    if not p or not p.radio then return end
    p.radio = nil
    exports.te_bridge:setRadioFrequency(src, Config.TeamRadio.channel, false)
    TriggerClientEvent('te_arena:radio', src, false)
end

local function saveStats(lobby, winner)
    local rows = {}
    for src, p in pairs(lobby.players) do
        local identifier = exports.te_bridge:getCharacterId(src)
        local st = lobby.stats[src] or { hits = 0, outs = 0 }
        if identifier then
            MySQL.insert(
                'INSERT INTO te_arena_stats (identifier, name, matches, wins, hits, outs) VALUES (?, ?, 1, ?, ?, ?) ' ..
                'ON DUPLICATE KEY UPDATE name = VALUES(name), matches = matches + 1, wins = wins + VALUES(wins), ' ..
                'hits = hits + VALUES(hits), outs = outs + VALUES(outs)',
                { identifier, p.name, p.team == winner and 1 or 0, st.hits, st.outs })
        end
        rows[#rows + 1] = { name = p.name, team = p.team, hits = st.hits, outs = st.outs }
    end
    MySQL.insert('INSERT INTO te_arena_matches (lobby_name, winner, score_red, score_blue, players) VALUES (?, ?, ?, ?, ?)',
        { lobby.name, winner or 'draw', lobby.score.red, lobby.score.blue, json.encode(rows) })
end

local endRound

local function alivePerTeam(lobby)
    local red, blue = 0, 0
    for src, p in pairs(lobby.players) do
        if lobby.alive[src] then
            if p.team == 'red' then red = red + 1 else blue = blue + 1 end
        end
    end
    for _, d in ipairs(lobby.dummies or {}) do
        if d.alive then blue = blue + 1 end
    end
    return red, blue
end

local function clearDummies(lobby)
    for _, d in ipairs(lobby.dummies or {}) do
        if d.ped and DoesEntityExist(d.ped) then DeleteEntity(d.ped) end
    end
    lobby.dummies = {}
end

local function spawnDummies(lobby)
    clearDummies(lobby)
    local model = joaat(Config.Test.model)
    for i = 1, Config.Test.dummies do
        local s = Config.Spawns.blue[((i - 1) % #Config.Spawns.blue) + 1]
        local ped = CreatePed(4, model, s.x, s.y, s.z, s.w, true, true)
        local tries = 0
        while not DoesEntityExist(ped) and tries < 40 do
            Wait(50)
            tries = tries + 1
        end
        if DoesEntityExist(ped) then
            SetEntityRoutingBucket(ped, lobby.bucket)
            FreezeEntityPosition(ped, true)
            lobby.dummies[#lobby.dummies + 1] = { ped = ped, net = NetworkGetNetworkIdFromEntity(ped), alive = true }
        end
    end
end

local function checkRoundEnd(lobby)
    if lobby.state ~= 'running' or not lobby.roundLive then return end
    local red, blue = alivePerTeam(lobby)
    if red == 0 or blue == 0 then
        endRound(lobby, red > 0 and 'red' or (blue > 0 and 'blue' or nil))
    end
end

local armedAt = {}
local hasMarker = {}

-- The server gives and takes the marker itself; an anti-cheat looks away for a moment (te_bridge anticheat).
local function anticheatGrace(src)
    if (Config.AnticheatGrace or 0) <= 0 then return end
    exports.te_bridge:anticheatGrace(src, Config.AnticheatGrace)
end

local function roundAmmo(lobby)
    return lobby.settings.ammo > 0 and lobby.settings.ammo or 500
end

local function disarm(src)
    armedAt[src] = nil
    if not hasMarker[src] then return end
    hasMarker[src] = nil
    local ped = GetPlayerPed(src)
    if ped and ped ~= 0 then
        anticheatGrace(src)
        RemoveWeaponFromPed(ped, WEAPON)
    end
end

local function disarmAll(lobby)
    for src in pairs(lobby.players) do disarm(src) end
end

local function eliminate(lobby, victim, shooter)
    if not lobby.alive[victim] then return end
    lobby.alive[victim] = false
    lobby.stats[victim].outs = lobby.stats[victim].outs + 1
    broadcast(lobby, 'te_arena:feed', {
        shooter = shooter and lobby.players[shooter] and lobby.players[shooter].name or nil,
        shooterTeam = shooter and lobby.players[shooter] and lobby.players[shooter].team or nil,
        victim = lobby.players[victim].name, victimTeam = lobby.players[victim].team,
    })
    TriggerClientEvent('te_arena:eliminated', victim)
    pushState(lobby)
    checkRoundEnd(lobby)
end

local function startRound(lobby)
    lobby.round = lobby.round + 1
    lobby.roundLive = false
    lobby.alive, lobby.hitsTaken, lobby.protectUntil = {}, {}, {}
    local idx = { red = 0, blue = 0 }
    local duration = lobby.settings.roundTime * 60
    local liveAt = os.time() + Config.Countdown
    lobby.roundEndsAt = liveAt + duration
    for _, src in ipairs(members(lobby)) do
        local p = lobby.players[src]
        idx[p.team] = idx[p.team] + 1
        local list = Config.Spawns[p.team]
        local spawn = list[((idx[p.team] - 1) % #list) + 1]
        lobby.alive[src] = true
        lobby.hitsTaken[src] = 0
        lobby.protectUntil[src] = GetGameTimer() + (Config.Countdown * 1000) + Config.SpawnProtectionMs
        TriggerClientEvent('te_arena:roundStart', src, {
            spawn = { x = spawn.x, y = spawn.y, z = spawn.z, w = spawn.w },
            team = p.team, round = lobby.round, rounds = lobby.settings.rounds, countdown = Config.Countdown,
            duration = duration, ammo = lobby.settings.ammo, hits = lobby.settings.hits, score = lobby.score,
        })
    end
    if lobby.test then spawnDummies(lobby) end
    pushState(lobby)
    local token = {}
    lobby.roundToken = token
    SetTimeout(Config.Countdown * 1000, function()
        if lobby.roundToken ~= token or Lobbies[lobby.id] ~= lobby then return end
        lobby.roundLive = true
        checkRoundEnd(lobby)
    end)
    CreateThread(function()
        while lobby.roundToken == token and Lobbies[lobby.id] == lobby and lobby.state == 'running' do
            Wait(1000)
            if lobby.roundToken == token and lobby.roundLive and os.time() >= lobby.roundEndsAt then
                local red, blue = alivePerTeam(lobby)
                endRound(lobby, red > blue and 'red' or (blue > red and 'blue' or nil))
            end
        end
    end)
end

local function endMatch(lobby)
    local winner = lobby.score.red > lobby.score.blue and 'red' or (lobby.score.blue > lobby.score.red and 'blue' or nil)
    local mvp, best = nil, -1
    for src, st in pairs(lobby.stats) do
        if lobby.players[src] and st.hits > best then mvp, best = src, st.hits end
    end
    if not lobby.test then saveStats(lobby, winner) end
    clearDummies(lobby)
    lobby.state = 'waiting'
    lobby.roundToken = nil
    for src, p in pairs(lobby.players) do
        p.ready = false
        radioLeave(lobby, src)
    end
    local result = publicState(lobby)
    result.winner = winner
    result.mvp = mvp and lobby.players[mvp] and lobby.players[mvp].name or nil
    disarmAll(lobby)
    broadcast(lobby, 'te_arena:matchEnd', result)
    lobby.alive = {}
    pushState(lobby)
end

endRound = function(lobby, winner)
    if not lobby.roundLive then return end
    lobby.roundLive = false
    lobby.roundToken = nil
    if winner then lobby.score[winner] = lobby.score[winner] + 1 end
    broadcast(lobby, 'te_arena:roundEnd', { winner = winner, score = lobby.score, round = lobby.round })
    pushState(lobby)
    local need = math.floor(lobby.settings.rounds / 2) + 1
    local done = lobby.round >= lobby.settings.rounds or lobby.score.red >= need or lobby.score.blue >= need
    SetTimeout(Config.RoundBreak * 1000, function()
        if Lobbies[lobby.id] ~= lobby or lobby.state ~= 'running' then return end
        if done then endMatch(lobby) else startRound(lobby) end
    end)
end

local function startMatch(lobby)
    lobby.state = 'running'
    lobby.round = 0
    lobby.score = { red = 0, blue = 0 }
    lobby.stats = {}
    if lobby.test then
        for _, p in pairs(lobby.players) do p.team = 'red' end
    end
    for src in pairs(lobby.players) do
        lobby.stats[src] = { hits = 0, outs = 0 }
        radioJoin(lobby, src)
    end
    startRound(lobby)
end

local function deleteLobby(lobby)
    clearDummies(lobby)
    Lobbies[lobby.id] = nil
    log('lobby closed', lobby.id)
end

--- dropped: the player is gone. stay: he is no longer in the arena, so he is not put back at the entrance.
local function leaveLobby(src, dropped, stay)
    local id = PlayerLobby[src]
    if not id then return end
    local lobby = Lobbies[id]
    PlayerLobby[src] = nil
    lastHit[src] = nil
    if not dropped then disarm(src) end
    armedAt[src] = nil
    hasMarker[src] = nil
    if not lobby then return end
    radioLeave(lobby, src)
    local bucket = lobby.players[src] and lobby.players[src].bucket or 0
    lobby.players[src] = nil
    if lobby.stats then lobby.stats[src] = nil end
    if lobby.alive then lobby.alive[src] = nil end
    if not dropped then
        SetPlayerRoutingBucket(src, bucket)
        TriggerClientEvent('te_arena:exit', src, stay == true)
    end
    if not next(lobby.players) then
        deleteLobby(lobby)
        return
    end
    if lobby.host == src then
        lobby.host = next(lobby.players)
    end
    if lobby.state == 'running' then
        local redN, blueN = teamCount(lobby, 'red'), teamCount(lobby, 'blue')
        if not lobby.test and (redN == 0 or blueN == 0) then
            local winner = redN > 0 and 'red' or (blueN > 0 and 'blue' or nil)
            if winner then lobby.score[winner] = math.max(lobby.score[winner], math.floor(lobby.settings.rounds / 2) + 1) end
            lobby.roundToken = nil
            lobby.roundLive = false
            endMatch(lobby)
            return
        else
            checkRoundEnd(lobby)
        end
    end
    pushState(lobby)
end

-- Whoever is in a lobby but not in the arena (did not arrive, was moved by another script, woke up in a hospital) leaves
-- it: outside he would walk around in an instance where nobody sees him.
local watching = false
local function watchLobbies()
    if watching then return end
    watching = true
    CreateThread(function()
        local missing = {}
        while next(PlayerLobby) do
            Wait(2000)
            for src in pairs(PlayerLobby) do
                missing[src] = not inArena(src) and (missing[src] or 0) + 2 or nil
                if missing[src] and missing[src] >= Config.OutsideSeconds then
                    missing[src] = nil
                    TE.notify(src, TE.locale('left_arena'), 'info', TE.locale('title'))
                    leaveLobby(src, false, true)
                end
            end
        end
        watching = false
    end)
end

local function joinLobby(src, lobby)
    local p = { name = playerName(src), ready = false, bucket = GetPlayerRoutingBucket(src) }
    p.team = teamCount(lobby, 'red') <= teamCount(lobby, 'blue') and 'red' or 'blue'
    if teamCount(lobby, p.team) >= lobby.settings.teamSize then
        p.team = p.team == 'red' and 'blue' or 'red'
    end
    lobby.players[src] = p
    PlayerLobby[src] = lobby.id
    SetPlayerRoutingBucket(src, lobby.bucket)
    local s = Config.Arena.lobbySpawn
    TriggerClientEvent('te_arena:enter', src, { x = s.x, y = s.y, z = s.z, w = s.w })
    pushState(lobby)
    watchLobbies()
end

local function sanitizeSettings(input)
    input = type(input) == 'table' and input or {}
    local out = {}
    for key, default in pairs(Config.Defaults) do
        local v = tonumber(input[key])
        out[key] = (v and contains(Config.Options[key], v)) and v or default
    end
    return out
end

local function sanitizeName(name, fallback)
    name = type(name) == 'string' and name:gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '') or ''
    if #name == 0 then return fallback end
    return name:sub(1, Config.NameMaxLength)
end

TE.callback.register('te_arena:list', function(src)
    local list = {}
    for _, lobby in pairs(Lobbies) do list[#list + 1] = summary(lobby) end
    table.sort(list, function(a, b) return a.id < b.id end)
    return { lobbies = list, options = Config.Options, defaults = Config.Defaults, current = PlayerLobby[src] }
end)

TE.callback.register('te_arena:create', function(src, data)
    if PlayerLobby[src] then return { ok = false, error = TE.locale('err_in_lobby') } end
    if isDown(src) then return { ok = false, error = TE.locale('err_down') } end
    if not atEntrance(src) then return { ok = false, error = TE.locale('err_not_at_entrance') } end
    if lobbyCount() >= Config.MaxLobbies then return { ok = false, error = TE.locale('err_all_taken') } end
    local bucket = freeBucket()
    if not bucket then return { ok = false, error = TE.locale('err_no_arena') } end
    data = type(data) == 'table' and data or {}
    local code = data.private and tostring(data.code or ''):gsub('%D', ''):sub(1, 6) or nil
    if code and #code < 3 then return { ok = false, error = TE.locale('err_code_short') } end
    local id = nextLobbyId
    nextLobbyId = nextLobbyId + 1
    local name = playerName(src)
    local lobby = {
        id = id, bucket = bucket, host = src, code = code,
        name = sanitizeName(data.name, TE.locale('lobby_of', name)),
        settings = sanitizeSettings(data.settings), state = 'waiting', round = 0,
        score = { red = 0, blue = 0 }, players = {}, stats = {}, alive = {}, hitsTaken = {}, protectUntil = {},
    }
    SetRoutingBucketPopulationEnabled(bucket, false)
    SetRoutingBucketEntityLockdownMode(bucket, 'relaxed')
    Lobbies[id] = lobby
    joinLobby(src, lobby)
    return { ok = true, lobby = publicState(lobby) }
end)

TE.callback.register('te_arena:join', function(src, data)
    if PlayerLobby[src] then return { ok = false, error = TE.locale('err_in_lobby') } end
    if type(data) ~= 'table' then return { ok = false } end
    if isDown(src) then return { ok = false, error = TE.locale('err_down') } end
    if not atEntrance(src) then return { ok = false, error = TE.locale('err_not_at_entrance') } end
    local lobby = Lobbies[tonumber(data.id) or -1]
    if not lobby then return { ok = false, error = TE.locale('err_lobby_gone') } end
    if lobby.code then
        -- a code has as few as three digits: one try per second and player
        local now = GetGameTimer()
        if codeTry[src] and now - codeTry[src] < 1000 then return { ok = false, error = TE.locale('err_code_wait') } end
        codeTry[src] = now
        if tostring(data.code or '') ~= lobby.code then return { ok = false, error = TE.locale('err_wrong_code') } end
    end
    if lobby.state ~= 'waiting' then return { ok = false, error = TE.locale('err_running') } end
    if teamCount(lobby, 'red') + teamCount(lobby, 'blue') >= lobby.settings.teamSize * 2 then
        return { ok = false, error = TE.locale('err_full') }
    end
    joinLobby(src, lobby)
    return { ok = true, lobby = publicState(lobby) }
end)

TE.callback.register('te_arena:leave', function(src)
    leaveLobby(src, false)
    return { ok = true }
end)

TE.callback.register('te_arena:state', function(src)
    local lobby = Lobbies[PlayerLobby[src] or -1]
    return lobby and publicState(lobby) or nil
end)

TE.callback.register('te_arena:team', function(src, team)
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.state ~= 'waiting' or not Config.Teams[team] then return { ok = false } end
    local p = lobby.players[src]
    if p.team == team then return { ok = true } end
    if teamCount(lobby, team) >= lobby.settings.teamSize then return { ok = false, error = TE.locale('err_team_full') } end
    p.team = team
    p.ready = false
    pushState(lobby)
    return { ok = true }
end)

TE.callback.register('te_arena:ready', function(src, state)
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.state ~= 'waiting' then return { ok = false } end
    lobby.players[src].ready = state == true
    pushState(lobby)
    return { ok = true }
end)

TE.callback.register('te_arena:settings', function(src, data)
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.host ~= src or lobby.state ~= 'waiting' then return { ok = false } end
    local settings = sanitizeSettings(data)
    if teamCount(lobby, 'red') > settings.teamSize or teamCount(lobby, 'blue') > settings.teamSize then
        return { ok = false, error = TE.locale('err_team_too_big') }
    end
    lobby.settings = settings
    for _, p in pairs(lobby.players) do p.ready = false end
    pushState(lobby)
    return { ok = true }
end)

-- Test mode with practice targets: ACE permission te_arena.test (add_ace group.admin te_arena.test allow).
local function canTest(src)
    return TE.aceAllowed(src, 'te_arena.test')
end

TE.callback.register('te_arena:canTest', function(src)
    return canTest(src)
end)

TE.callback.register('te_arena:test', function(src, state)
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.host ~= src or lobby.state ~= 'waiting' then return { ok = false } end
    if not canTest(src) then return { ok = false, error = TE.locale('err_test_admin') } end
    lobby.test = state == true
    pushState(lobby)
    return { ok = true }
end)

TE.callback.register('te_arena:start', function(src)
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.host ~= src or lobby.state ~= 'waiting' then return { ok = false } end
    if isDown(src) then return { ok = false, error = TE.locale('err_down') } end
    if not lobby.test and (teamCount(lobby, 'red') == 0 or teamCount(lobby, 'blue') == 0) then
        return { ok = false, error = TE.locale('err_both_teams') }
    end
    for other, p in pairs(lobby.players) do
        if other ~= src and not p.ready then return { ok = false, error = TE.locale('err_not_ready') } end
    end
    startMatch(lobby)
    return { ok = true }
end)

local function victimOf(lobby, netId)
    if not netId then return nil end
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 then return nil end
    for src in pairs(lobby.players) do
        if GetPlayerPed(src) == entity then return src end
    end
end

local function hitDummy(lobby, sender, i, d, component)
    local now = GetGameTimer()
    if now - (lastHit[sender] or 0) < Config.HitCooldownMs then return end
    lastHit[sender] = now
    d.alive = false
    lobby.stats[sender].hits = lobby.stats[sender].hits + 1
    local shooterP = lobby.players[sender]
    broadcast(lobby, 'te_arena:splat', { net = d.net, component = component or 10, team = shooterP.team, by = sender })
    TriggerClientEvent('te_arena:hitConfirm', sender, { victim = TE.locale('dummy', i), out = true })
    broadcast(lobby, 'te_arena:feed', { shooter = shooterP.name, shooterTeam = shooterP.team, victim = TE.locale('dummy', i), victimTeam = 'blue' })
    local ped = d.ped
    SetTimeout(1500, function() if DoesEntityExist(ped) then DeleteEntity(ped) end end)
    pushState(lobby)
    checkRoundEnd(lobby)
end

RegisterNetEvent('te_arena:dummyHit', function(netId)
    local src = source
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or not lobby.test or lobby.state ~= 'running' or not lobby.roundLive or not lobby.alive[src] then return end
    netId = tonumber(netId)
    for i, d in ipairs(lobby.dummies or {}) do
        if d.net == netId and d.alive and DoesEntityExist(d.ped) then
            if #(GetEntityCoords(GetPlayerPed(src)) - GetEntityCoords(d.ped)) <= Config.MaxHitDistance then
                hitDummy(lobby, src, i, d, 10)
            end
            return
        end
    end
end)

AddEventHandler('weaponDamageEvent', function(sender, data)
    sender = tonumber(sender)
    local lobby = Lobbies[PlayerLobby[sender] or -1]
    local weapon = (tonumber(data.weaponType) or 0) & 0xFFFFFFFF
    if not lobby then
        if weapon == WEAPON then CancelEvent() end
        return
    end
    CancelEvent()
    if lobby.state ~= 'running' or not lobby.roundLive or weapon ~= WEAPON then return end
    local netId = data.hitGlobalId or (data.hitGlobalIds and data.hitGlobalIds[1])
    local victim = victimOf(lobby, netId)
    if not victim and lobby.test then
        for i, d in ipairs(lobby.dummies or {}) do
            if d.net == netId and d.alive and lobby.alive[sender] then
                hitDummy(lobby, sender, i, d, tonumber(data.hitComponent) or 10)
                return
            end
        end
        return
    end
    if not victim or victim == sender then return end
    local shooterP, victimP = lobby.players[sender], lobby.players[victim]
    if not lobby.alive[sender] or not lobby.alive[victim] or shooterP.team == victimP.team then return end
    local now = GetGameTimer()
    if (lobby.protectUntil[victim] or 0) > now then return end
    if now - (lastHit[sender] or 0) < Config.HitCooldownMs then return end
    local a, b = GetEntityCoords(GetPlayerPed(sender)), GetEntityCoords(GetPlayerPed(victim))
    if #(a - b) > Config.MaxHitDistance then return end
    lastHit[sender] = now
    lobby.hitsTaken[victim] = (lobby.hitsTaken[victim] or 0) + 1
    lobby.protectUntil[victim] = now + Config.HitProtectionMs
    lobby.stats[sender].hits = lobby.stats[sender].hits + 1
    local left = lobby.settings.hits - lobby.hitsTaken[victim]
    broadcast(lobby, 'te_arena:splat', { victim = victim, component = tonumber(data.hitComponent) or 10, team = shooterP.team, by = sender })
    TriggerClientEvent('te_arena:hitConfirm', sender, { victim = victimP.name, out = left <= 0 })
    TriggerClientEvent('te_arena:wasHit', victim, { left = math.max(0, left), by = shooterP.name })
    if left <= 0 then eliminate(lobby, victim, sender) end
end)

local lastShots = {}

RegisterNetEvent('te_arena:shots', function(list)
    local src = source
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.state ~= 'running' or not lobby.alive[src] or type(list) ~= 'table' then return end
    local now = GetGameTimer()
    if now - (lastShots[src] or 0) < 100 then return end
    lastShots[src] = now
    local origin = GetEntityCoords(GetPlayerPed(src))
    local clean = {}
    for i = 1, math.min(#list, Config.MaxShotsPerBatch) do
        local s = list[i]
        if type(s) == 'table' and #s >= 7 then
            local from = vector3(tonumber(s[1]) or 0, tonumber(s[2]) or 0, tonumber(s[3]) or 0)
            local to = vector3(tonumber(s[4]) or 0, tonumber(s[5]) or 0, tonumber(s[6]) or 0)
            if #(from - origin) < 4.0 and #(to - from) < Config.MaxHitDistance then
                clean[#clean + 1] = { from.x, from.y, from.z, to.x, to.y, to.z, s[7] == 1 and 1 or 0 }
            end
        end
    end
    if #clean == 0 then return end
    local team = lobby.players[src].team
    for other in pairs(lobby.players) do
        if other ~= src then TriggerClientEvent('te_arena:shots', other, team, clean) end
    end
end)

RegisterNetEvent('te_arena:arm', function(ammo, keepOthers)
    local src = source
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.state ~= 'running' or not lobby.alive[src] then return end
    local now = GetGameTimer()
    if now - (armedAt[src] or 0) < 1000 then return end
    armedAt[src] = now
    local max = roundAmmo(lobby)
    ammo = math.floor(tonumber(ammo) or max)
    if ammo < 1 or ammo > max then ammo = max end
    local ped = GetPlayerPed(src)
    anticheatGrace(src)
    if not keepOthers then RemoveAllPedWeapons(ped, true) end
    GiveWeaponToPed(ped, WEAPON, ammo, false, true)
    SetPedAmmo(ped, WEAPON, ammo)
    SetCurrentPedWeapon(ped, WEAPON, true)
    hasMarker[src] = true
end)

RegisterNetEvent('te_arena:reload', function()
    local src = source
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.state ~= 'running' or not lobby.alive[src] or not hasMarker[src] then return end
    local now = GetGameTimer()
    if now - (armedAt[src] or 0) < 1000 then return end
    armedAt[src] = now
    local ped = GetPlayerPed(src)
    SetPedAmmo(ped, WEAPON, roundAmmo(lobby))
    SetCurrentPedWeapon(ped, WEAPON, true)
end)

RegisterNetEvent('te_arena:refill', function()
    local src = source
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if not lobby or lobby.state ~= 'running' or not lobby.alive[src] or lobby.settings.ammo ~= 0 or not hasMarker[src] then return end
    SetPedAmmo(GetPlayerPed(src), WEAPON, 500)
end)

RegisterNetEvent('te_arena:outOfBounds', function()
    local src = source
    local lobby = Lobbies[PlayerLobby[src] or -1]
    if lobby and lobby.state == 'running' and lobby.roundLive and lobby.alive[src] then
        eliminate(lobby, src, nil)
    end
end)

AddEventHandler('playerDropped', function()
    codeTry[source] = nil
    leaveLobby(source, true)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(PlayerLobby) do
        local lobby = Lobbies[PlayerLobby[src]]
        if lobby then radioLeave(lobby, src) end
        if hasMarker[src] then RemoveWeaponFromPed(GetPlayerPed(src), WEAPON) end
        SetPlayerRoutingBucket(src, lobby and lobby.players[src] and lobby.players[src].bucket or 0)
    end
end)

CreateThread(function()
    TESchema.new():runStatements({ [[CREATE TABLE IF NOT EXISTS te_arena_stats (
        identifier VARCHAR(64) NOT NULL PRIMARY KEY,
        name VARCHAR(64) NOT NULL DEFAULT '',
        matches INT NOT NULL DEFAULT 0,
        wins INT NOT NULL DEFAULT 0,
        hits INT NOT NULL DEFAULT 0,
        outs INT NOT NULL DEFAULT 0,
        updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
    )]] })
    TESchema.new():runStatements({ [[CREATE TABLE IF NOT EXISTS te_arena_matches (
        id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
        lobby_name VARCHAR(64) NOT NULL,
        winner VARCHAR(8) NOT NULL,
        score_red INT NOT NULL DEFAULT 0,
        score_blue INT NOT NULL DEFAULT 0,
        players LONGTEXT NULL,
        created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
    )]] })
end)

local top, topAt = nil, 0

TE.callback.register('te_arena:top', function()
    if not top or GetGameTimer() - topAt > 15000 then
        topAt = GetGameTimer()
        top = MySQL.query.await('SELECT name, matches, wins, hits, outs FROM te_arena_stats ORDER BY wins DESC, hits DESC LIMIT 10') or {}
    end
    return top
end)
