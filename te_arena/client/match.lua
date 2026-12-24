local WEAPON = joaat(Config.Weapon)
local match = nil
local projectiles = {}
local splats = {}
local outgoing = {}
local spectate = nil
local BLOCKED_CONTROLS = { 12, 13, 14, 15, 16, 17, 37, 99, 100, 115, 116, 157, 158, 159, 160, 161, 162, 163, 164, 165 }

local BONES = {
    [0] = 11816, [1] = 58271, [2] = 63931, [3] = 14201, [4] = 51826, [5] = 36864, [6] = 52301,
    [7] = 23553, [8] = 24816, [9] = 24817, [10] = 24818, [11] = 64729, [12] = 45509, [13] = 61163,
    [14] = 18905, [15] = 10706, [16] = 40269, [17] = 28252, [18] = 57005, [19] = 39317, [20] = 31086,
}

local function teamRgb(team)
    local t = Config.Teams[team]
    return t and t.rgb or { 255, 255, 255 }
end

-- Invincible during a match. Cancelling weaponDamageEvent on the server alone did not hold: players died
-- from the marker. Full health also keeps the shooter's willKill false, so kill-based anti-cheat and log
-- scripts do not count hits on a downed ped as kills. te_bridge joaat('invincible') tells a medical script with
-- its own injuries, so it does not undo the invincibility.
local godmode = false

local function setGodmode(state)
    local ped = PlayerPedId()
    if state then
        godmode = true
        exports.te_bridge:setInvincible(true)
        SetEntityInvincible(ped, true)
        if not IsEntityDead(ped) then SetEntityHealth(ped, GetEntityMaxHealth(ped)) end
    elseif godmode then
        godmode = false
        exports.te_bridge:setInvincible(false)
        if not IsEntityDead(ped) then SetEntityInvincible(ped, false) end
    end
end

local emoteLocked = false

local function setInventoryLock(state)
    if state then
        exports.te_bridge:setInventoryBusy(true)
        if not emoteLocked and LocalPlayer.state.canEmote ~= false then
            emoteLocked = true
            LocalPlayer.state:set('canEmote', false, true)
        end
        ClearPedTasks(PlayerPedId())
    else
        exports.te_bridge:setInventoryBusy(false)
        if emoteLocked then
            emoteLocked = false
            LocalPlayer.state:set('canEmote', true, true)
        end
    end
end

local armRequested = 0

local function giveMarker(ammo, keepOthers)
    local now = GetGameTimer()
    if now - armRequested < 1500 then return end
    armRequested = now
    TriggerServerEvent('te_arena:arm', ammo, keepOthers)
end

local function takeMarker()
    local ped = PlayerPedId()
    SetCurrentPedWeapon(ped, joaat('WEAPON_UNARMED'), true)
end

local clearWorldSplats

local function clearSplats()
    if clearWorldSplats then clearWorldSplats() end
    for i = #splats, 1, -1 do
        if DoesEntityExist(splats[i].obj) then DeleteEntity(splats[i].obj) end
        splats[i] = nil
    end
end

local function stopSpectate()
    if not spectate then return end
    RenderScriptCams(false, true, 400, true, false)
    if DoesCamExist(spectate.cam) then DestroyCam(spectate.cam, false) end
    spectate = nil
    Arena.sendNui('hudSpectate', { active = false })
end

local function spectateTargets()
    local list = {}
    local lobby = Arena.lobby
    if not lobby or not match then return list end
    for _, p in ipairs(lobby.players) do
        if p.alive and not p.dummy and p.team == match.team then list[#list + 1] = p end
    end
    if #list == 0 then
        for _, p in ipairs(lobby.players) do
            if p.alive and not p.dummy then list[#list + 1] = p end
        end
    end
    return list
end

local function startSpectate()
    stopSpectate()
    local cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    local s = Config.Arena.spectator
    SetCamCoord(cam, s.x, s.y, s.z)
    PointCamAtCoord(cam, Config.Arena.origin.x, Config.Arena.origin.y + 3.0, Config.Arena.origin.z)
    SetCamFov(cam, 60.0)
    RenderScriptCams(true, true, 600, true, false)
    spectate = { cam = cam, index = 0 }
    Arena.sendNui('hudSpectate', { active = true, name = nil })
    CreateThread(function()
        while spectate and spectate.cam == cam do
            Wait(0)
            if not spectate or spectate.cam ~= cam then break end
            DisableAllControlActions(0)
            EnableControlAction(0, 245, true)
            EnableControlAction(0, 249, true)
            if IsDisabledControlJustPressed(0, 194) then
                stopSpectate()
                TE.callback.await('te_arena:leave')
                break
            end
            if IsDisabledControlJustPressed(0, 175) or IsDisabledControlJustPressed(0, 174) then
                local targets = spectateTargets()
                if #targets > 0 then
                    local step = IsDisabledControlJustPressed(0, 175) and 1 or -1
                    spectate.index = ((spectate.index - 1 + step) % (#targets + 1))
                    local t = targets[spectate.index]
                    spectate.target = t and t.id or nil
                    Arena.sendNui('hudSpectate', { active = true, name = t and t.name or nil })
                end
            end
            if spectate and spectate.target then
                local player = GetPlayerFromServerId(spectate.target)
                local ped = player ~= -1 and GetPlayerPed(player) or 0
                if ped ~= 0 and DoesEntityExist(ped) then
                    local pos = GetOffsetFromEntityInWorldCoords(ped, 0.0, -3.2, 1.4)
                    SetCamCoord(cam, pos.x, pos.y, pos.z)
                    PointCamAtEntity(cam, ped, 0.0, 0.0, 0.6, true)
                else
                    spectate.target = nil
                end
            elseif spectate then
                SetCamCoord(cam, s.x, s.y, s.z)
                PointCamAtCoord(cam, Config.Arena.origin.x, Config.Arena.origin.y + 3.0, Config.Arena.origin.z)
            end
        end
    end)
end

function Arena.matchCleanup(full)
    stopSpectate()
    if match then
        match = nil
        Arena.inMatch = false
        takeMarker()
        setInventoryLock(false)
        setGodmode(false)
        FreezeEntityPosition(PlayerPedId(), false)
    end
    if full then
        clearSplats()
        projectiles = {}
        Arena.sendNui('hudHide', {})
    end
end

-- Team radio: the server puts the player on the team frequency, here it becomes the channel to talk in
-- (te_bridge area voice; nothing happens without a voice script that has a radio).
RegisterNetEvent('te_arena:radio', function(channel)
    exports.te_bridge:setActiveRadioChannel(channel or false)
end)

RegisterNetEvent('te_arena:roundStart', function(data)
    stopSpectate()
    clearSplats()
    if Arena.nuiOpen then Arena.closeMenu() end
    Arena.inMatch = true
    match = { team = data.team, ammo = data.ammo, ammoLeft = data.ammo > 0 and data.ammo or 500, alive = true,
        liveAt = GetGameTimer() + data.countdown * 1000, endsAt = GetGameTimer() + (data.countdown + data.duration) * 1000,
        outReported = false, armed = false }
    setInventoryLock(true)
    setGodmode(true)
    local current = match
    Arena.teleport(data.spawn, function()
        local ped = PlayerPedId()
        SetEntityHealth(ped, GetEntityMaxHealth(ped))
        if match then setGodmode(true) end
        if match ~= current or not current.alive then return end
        if HasPedGotWeapon(ped, WEAPON, false) then
            TriggerServerEvent('te_arena:reload')
            SetCurrentPedWeapon(ped, WEAPON, true)
        else
            giveMarker(current.ammoLeft)
        end
        current.armed = true
        FreezeEntityPosition(ped, true)
        SetTimeout(math.max(0, match and (match.liveAt - GetGameTimer()) or 0), function()
            FreezeEntityPosition(PlayerPedId(), false)
        end)
    end)
    Arena.sendNui('hudStart', {
        team = data.team, round = data.round, rounds = data.rounds, score = data.score, duration = data.duration,
        countdown = data.countdown, hitsMax = data.hits, hitsLeft = data.hits, ammo = data.ammo,
    })
end)

RegisterNetEvent('te_arena:wasHit', function(data)
    if not match then return end
    AnimpostfxPlay('FocusOut', 400, false)
    PlaySoundFrontend(-1, 'Bed', 'WastedSounds', true)
    Arena.sendNui('hudHits', { left = data.left, by = data.by })
end)

RegisterNetEvent('te_arena:hitConfirm', function(data)
    if data.out then
        PlaySoundFrontend(-1, 'CHECKPOINT_PERFECT', 'HUD_MINI_GAME_SOUNDSET', true)
    else
        PlaySoundFrontend(-1, 'NAV_UP_DOWN', 'HUD_FRONTEND_DEFAULT_SOUNDSET', true)
    end
    Arena.sendNui('hudHitmarker', data)
end)

RegisterNetEvent('te_arena:eliminated', function()
    if not match then return end
    match.alive = false
    takeMarker()
    Arena.sendNui('hudOut', {})
    Arena.teleport(Config.Arena.lobbySpawn, function()
        if match then startSpectate() end
    end)
end)

RegisterNetEvent('te_arena:lobby', function(state)
    if not state or not state.test then return end
    for _, p in ipairs(state.players or {}) do
        if p.dummy and p.net and NetworkDoesNetworkIdExist(p.net) then
            local ped = NetToPed(p.net)
            if ped ~= 0 and DoesEntityExist(ped) then
                SetEntityInvincible(ped, true)
                SetEntityProofs(ped, true, true, true, true, true, true, true, true)
                SetPedCanRagdoll(ped, false)
                SetBlockingOfNonTemporaryEvents(ped, true)
            end
        end
    end
end)

RegisterNetEvent('te_arena:feed', function(data)
    Arena.sendNui('hudFeed', data)
end)

RegisterNetEvent('te_arena:roundEnd', function(data)
    if match then
        match.alive = false
        takeMarker()
    end
    Arena.sendNui('hudRoundEnd', data)
end)

RegisterNetEvent('te_arena:matchEnd', function(result)
    Arena.matchCleanup(true)
    Arena.teleport(Config.Arena.lobbySpawn)
    Arena.openNui('results', { result = result, me = GetPlayerServerId(PlayerId()) })
end)

local function addProjectile(from, to, team)
    local dist = #(to - from)
    projectiles[#projectiles + 1] = {
        from = from, to = to, start = GetGameTimer(), dur = math.max(40, dist / 75.0 * 1000.0), rgb = teamRgb(team),
    }
end

local worldSplats = {}

local function paintSplat(from, to, team, ignore)
    local dir = to - from
    local len = #dir
    if len < 0.05 then return end
    dir = dir / len
    local a, b = to - dir * 0.4, to + dir * 0.4
    local probe = StartExpensiveSynchronousShapeTestLosProbe(a.x, a.y, a.z, b.x, b.y, b.z, 1 + 16, ignore or 0, 7)
    local _, hit, pos, normal, ent = GetShapeTestResult(probe)
    if hit ~= 1 or (ent ~= 0 and IsEntityAPed(ent)) then return end
    local model = joaat(Config.Assets.splat:format(team))
    if not IsModelInCdimage(model) then return end
    if not TE.requestModel(model, 3000) then return end
    local p = pos + normal * 0.004
    local obj = CreateObject(model, p.x, p.y, p.z, false, false, false)
    SetEntityCollision(obj, false, false)
    FreezeEntityPosition(obj, true)
    local nz = math.max(-1.0, math.min(1.0, normal.z))
    SetEntityRotation(obj, math.deg(math.asin(nz)) - 90.0, 0.0, math.deg(math.atan(-normal.x, normal.y)), 2, false)
    worldSplats[#worldSplats + 1] = obj
    if #worldSplats > 150 then
        if DoesEntityExist(worldSplats[1]) then DeleteEntity(worldSplats[1]) end
        table.remove(worldSplats, 1)
    end
end

clearWorldSplats = function()
    for i = #worldSplats, 1, -1 do
        if DoesEntityExist(worldSplats[i]) then DeleteEntity(worldSplats[i]) end
        worldSplats[i] = nil
    end
end

RegisterNetEvent('te_arena:shots', function(team, list)
    for i = 1, math.min(#list, 40) do
        local s = list[i]
        local from, to = vector3(s[1], s[2], s[3]), vector3(s[4], s[5], s[6])
        addProjectile(from, to, team)
        if s[7] == 1 then
            SetTimeout(math.floor(#(to - from) / 75.0 * 1000.0), function() paintSplat(from, to, team) end)
        end
    end
end)

RegisterNetEvent('te_arena:splat', function(data)
    local ped = 0
    if data.net then
        if NetworkDoesNetworkIdExist(data.net) then ped = NetworkGetEntityFromNetworkId(data.net) end
    else
        local player = GetPlayerFromServerId(data.victim)
        if player == -1 then return end
        ped = GetPlayerPed(player)
    end
    if ped == 0 or not DoesEntityExist(ped) then return end
    local model = joaat(Config.Assets.splat:format(data.team))
    if not IsModelInCdimage(model) then return end
    if not TE.requestModel(model, 3000) then return end
    local boneId = BONES[data.component or 10] or 24818
    local boneIndex = GetPedBoneIndex(ped, boneId)
    local start = GetEntityCoords(ped)
    local obj = CreateObject(model, start.x, start.y, start.z, false, false, false)
    SetEntityCollision(obj, false, false)
    AttachEntityToEntity(obj, ped, boneIndex, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, false, false, 2, true)
    Wait(0)
    if not DoesEntityExist(obj) or not DoesEntityExist(ped) then
        if DoesEntityExist(obj) then DeleteEntity(obj) end
        return
    end
    local target = GetPedBoneCoords(ped, boneId, 0.0, 0.0, 0.0)
    local shooter = data.by and GetPlayerFromServerId(data.by) or -1
    local shooterPed = shooter ~= -1 and GetPlayerPed(shooter) or 0
    local origin = shooterPed ~= 0 and GetPedBoneCoords(shooterPed, 31086, 0.0, 0.0, 0.0) or (target + GetEntityForwardVector(ped) * 2.0)
    local dir = target - origin
    if #dir < 0.01 then dir = GetEntityForwardVector(ped) * -1.0 end
    dir = dir / #dir
    local a, b = target - dir * 0.7, target + dir * 0.4
    local probe = StartExpensiveSynchronousShapeTestLosProbe(a.x, a.y, a.z, b.x, b.y, b.z, 4 + 8, shooterPed, 7)
    local _, hit, pos, normal, ent = GetShapeTestResult(probe)
    if hit ~= 1 or ent ~= ped or #normal < 0.5 then
        pos, normal = target - dir * 0.1, -dir
    end
    local surface = pos + normal * 0.012
    local lp = GetOffsetFromEntityGivenWorldCoords(obj, surface.x, surface.y, surface.z)
    local tip = surface + normal
    local ln = GetOffsetFromEntityGivenWorldCoords(obj, tip.x, tip.y, tip.z) - lp
    local nz = math.max(-1.0, math.min(1.0, ln.z))
    DetachEntity(obj, false, false)
    AttachEntityToEntity(obj, ped, boneIndex, lp.x, lp.y, lp.z, math.deg(math.asin(nz)) - 90.0, 0.0, math.deg(math.atan(-ln.x, ln.y)),
        false, false, false, false, 2, true)
    SetModelAsNoLongerNeeded(model)
    splats[#splats + 1] = { obj = obj, ped = ped }
    if #splats > 120 then
        if DoesEntityExist(splats[1].obj) then DeleteEntity(splats[1].obj) end
        table.remove(splats, 1)
    end
end)

local function muzzlePos(ped)
    local weaponEnt = GetCurrentPedWeaponEntityIndex(ped)
    if weaponEnt and weaponEnt ~= 0 then
        local bone = GetEntityBoneIndexByName(weaponEnt, 'Gun_Muzzle')
        if bone ~= -1 then return GetWorldPositionOfEntityBone(weaponEnt, bone) end
    end
    return GetPedBoneCoords(ped, 57005, 0.0, 0.0, 0.0)
end

local function aimPoint(ped)
    local cam = GetFinalRenderedCamCoord()
    local rot = GetFinalRenderedCamRot(2)
    local rx, rz = math.rad(rot.x), math.rad(rot.z)
    local dir = vector3(-math.sin(rz) * math.abs(math.cos(rx)), math.cos(rz) * math.abs(math.cos(rx)), math.sin(rx))
    local rel = GetEntityCoords(ped) - cam
    local ahead = math.max(0.0, rel.x * dir.x + rel.y * dir.y + rel.z * dir.z)
    local a = cam + dir * ahead
    local b = cam + dir * (ahead + Config.MaxHitDistance - 20.0)
    local probe = StartExpensiveSynchronousShapeTestLosProbe(a.x, a.y, a.z, b.x, b.y, b.z, 1 + 4 + 8 + 16, ped, 7)
    local _, hit, pos, _, ent = GetShapeTestResult(probe)
    if hit == 1 then return pos, not (ent ~= 0 and IsEntityAPed(ent)) end
    return b, false
end

CreateThread(function()
    local lastFlush = 0
    local lastAmmo = -1
    local lastRefill = 0
    local lastGodmode = 0
    while true do
        Wait(match and 0 or 300)
        local m = match
        if m then
            local ped = PlayerPedId()
            local now = GetGameTimer()
            -- other scripts (staff godmode off, a revive) may take the invincibility back
            if godmode and now - lastGodmode > 1000 then
                lastGodmode = now
                SetEntityInvincible(ped, true)
            end
            HudWeaponWheelIgnoreSelection()
            HideHudComponentThisFrame(2)   -- the game's own ammo counter; the match HUD shows the ammo
            for i = 1, #BLOCKED_CONTROLS do DisableControlAction(0, BLOCKED_CONTROLS[i], true) end
            if now < m.liveAt or not m.alive then
                DisablePlayerFiring(PlayerId(), true)
                DisableControlAction(0, 24, true)
                DisableControlAction(0, 25, true)
            end
            if not m.alive and GetSelectedPedWeapon(ped) == WEAPON then
                SetCurrentPedWeapon(ped, joaat('WEAPON_UNARMED'), true)
            end
            if m.alive and m.armed then
                if not HasPedGotWeapon(ped, WEAPON, false) then
                    if m.ammo == 0 or m.ammoLeft > 0 then giveMarker(m.ammo == 0 and 500 or m.ammoLeft, true) end
                elseif GetSelectedPedWeapon(ped) ~= WEAPON then
                    SetCurrentPedWeapon(ped, WEAPON, true)
                end
                if IsPedShooting(ped) then
                    local from = muzzlePos(ped)
                    local to, solid = aimPoint(ped)
                    addProjectile(from, to, m.team)
                    local myTeam = m.team
                    if solid then
                        SetTimeout(math.floor(#(to - from) / 75.0 * 1000.0), function()
                            paintSplat(from, to, myTeam, ped)
                        end)
                    end
                    if Arena.lobby and Arena.lobby.test then
                        local d = (to - from) / math.max(0.01, #(to - from))
                        local e = to + d * 0.5
                        local probe = StartExpensiveSynchronousShapeTestLosProbe(from.x, from.y, from.z, e.x, e.y, e.z, 4 + 8, ped, 7)
                        local _, hitPed, _, _, ent = GetShapeTestResult(probe)
                        if hitPed == 1 and ent ~= 0 and IsEntityAPed(ent) and not IsPedAPlayer(ent) and NetworkGetEntityIsNetworked(ent) then
                            TriggerServerEvent('te_arena:dummyHit', PedToNet(ent))
                        end
                    end
                    outgoing[#outgoing + 1] = { from.x, from.y, from.z, to.x, to.y, to.z, solid and 1 or 0 }
                end
                if m.ammo == 0 then
                    if GetAmmoInPedWeapon(ped, WEAPON) < 200 and now - lastRefill > 1500 then
                        lastRefill = now
                        TriggerServerEvent('te_arena:refill')
                    end
                elseif HasPedGotWeapon(ped, WEAPON, false) then
                    local ammo = GetAmmoInPedWeapon(ped, WEAPON)
                    m.ammoLeft = ammo
                    if ammo ~= lastAmmo then
                        lastAmmo = ammo
                        Arena.sendNui('hudAmmo', { ammo = ammo })
                    end
                end
                local o = Config.Arena.origin
                local pos = GetEntityCoords(ped)
                local h = Config.Arena.halfExtents
                if now > m.liveAt and not m.outReported and (math.abs(pos.y - o.y) > Config.Arena.field.y + Config.OutOfBoundsMargin
                    or math.abs(pos.x - o.x) > h.x or pos.z < o.z - 3.0 or pos.z > o.z + h.z) then
                    m.outReported = true
                    TriggerServerEvent('te_arena:outOfBounds')
                end
            end
            if #outgoing > 0 and now - lastFlush > 150 then
                lastFlush = now
                TriggerServerEvent('te_arena:shots', outgoing)
                outgoing = {}
            end
        end
    end
end)

CreateThread(function()
    while true do
        if #projectiles == 0 and not (match and Arena.lobby) then
            Wait(200)
        else
            Wait(0)
            local now = GetGameTimer()
            for i = #projectiles, 1, -1 do
                local p = projectiles[i]
                local t = (now - p.start) / p.dur
                if t >= 1.0 then
                    table.remove(projectiles, i)
                else
                    local pos = p.from + (p.to - p.from) * t
                    DrawMarker(28, pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.045, 0.045, 0.045,
                        p.rgb[1], p.rgb[2], p.rgb[3], 255, false, false, 2, false, nil, nil, false)
                end
            end
            if match and Arena.lobby then
                local rgb = teamRgb(match.team)
                local me = GetPlayerServerId(PlayerId())
                for _, pl in ipairs(Arena.lobby.players) do
                    if pl.alive and not pl.dummy and pl.team == match.team and pl.id ~= me then
                        local player = GetPlayerFromServerId(pl.id)
                        local ped = player ~= -1 and GetPlayerPed(player) or 0
                        if ped ~= 0 then
                            local hp = GetPedBoneCoords(ped, 31086, 0.0, 0.0, 0.0)
                            DrawMarker(2, hp.x, hp.y, hp.z + 0.55, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.18, 0.18, 0.18,
                                rgb[1], rgb[2], rgb[3], 200, false, true, 2, false, nil, nil, false)
                        end
                    end
                end
            end
        end
    end
end)
