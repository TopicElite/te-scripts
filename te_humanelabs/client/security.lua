-- Power box of the cameras and the security team.
--
-- The client the server picks for it (the one closest to the lab) simulates the team.
-- The peds are networked, everybody else sees them through OneSync.

local busy = false

local function useCameras()
    if busy then return Notify(TE.locale('busy'), 'error') end
    busy = true

    local answer = TE.callback.await('te_humanelabs:cameras:begin')
    if answer and answer.ok then
        local result = Games.Play(answer.round, {
            title  = 'Kamerafrequenz',
            anchor = Config.Cameras.spot,
            leash  = 4.0,
            anim   = { dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1 },
        })

        if result.why == 'silent' and not Games.Available() then
            Notify(TE.locale('no_hud'), 'error')
        else
            local done = TE.callback.await('te_humanelabs:cameras:finish', answer.round.id, result)
            if done and done.ok then Notify(done.message, 'success') else NotifyReason(done) end
        end
    else
        NotifyReason(answer)
    end

    busy = false
end

CreateThread(function()
    TE.waitForBridge()
    exports.te_bridge:addTargetPoint('te_humanelabs:cameras', Config.Cameras.spot, { {
            name = 'te_humanelabs:cameras', label = TE.locale('target_cameras'), icon = 'fa-solid fa-video-slash',
            distance = 2.0,
            canInteract = function()
                local st = Lab.State()
                return (st.phase == 'contract' or st.phase == 'breached') and st.cameras ~= false
            end,
            onSelect = useCameras,
        } })
end)

-- ---------------------------------------------------------------- Security team

local GROUP = 'TE_HUMANELABS_SECURITY'
local guards = {}

local function group()
    local hash = joaat(GROUP)
    AddRelationshipGroup(GROUP)
    SetRelationshipBetweenGroups(5, hash, joaat('PLAYER'))
    SetRelationshipBetweenGroups(5, joaat('PLAYER'), hash)
    return hash
end

local function arm(ped, hash)
    local g = Config.Guards
    GiveWeaponToPed(ped, joaat(g.weapons[math.random(#g.weapons)]), 300, false, true)
    SetPedRelationshipGroupHash(ped, hash)
    SetPedMaxHealth(ped, g.health)
    SetEntityHealth(ped, g.health)
    SetPedArmour(ped, g.armour)
    SetPedAccuracy(ped, g.accuracy)
    SetPedCombatAbility(ped, 2)
    SetPedCombatRange(ped, 1)
    SetPedCombatMovement(ped, 2)
    SetPedCombatAttributes(ped, 0, true)    -- use cover
    SetPedCombatAttributes(ped, 5, true)    -- fights to the end
    SetPedCombatAttributes(ped, 46, true)
    SetPedFleeAttributes(ped, 0, false)
    SetPedDropsWeaponsWhenDead(ped, false)
    SetPedKeepTask(ped, true)
    TaskCombatHatedTargetsAroundPed(ped, 120.0, 0)
end

-- Relationships only count on the client that sets them. So every client creates them
-- itself, so a guard keeps fighting after a change of owner.
CreateThread(group)

RegisterNetEvent('te_humanelabs:guards', function(count)
    local spawns = Config.Guards.spawns
    local hash = group()

    for i = 1, count do
        local spot = spawns[(i - 1) % #spawns + 1]
        local model = TE.requestModel(Config.Guards.models[math.random(#Config.Guards.models)])

        if model then
            local jitter = vec3((math.random() - 0.5) * 2.5, (math.random() - 0.5) * 2.5, 0.0)
            local ped = CreatePed(4, model, spot.x + jitter.x, spot.y + jitter.y, spot.z - 1.0, spot.w, true, true)
            SetModelAsNoLongerNeeded(model)

            if ped and ped ~= 0 then
                arm(ped, hash)
                guards[#guards + 1] = ped
            end
        end

        if i % 2 == 0 then Wait(0) end
    end
end)

-- A networked ped loses its task after a change of owner. Whoever simulates it right now
-- gives it a new one.
CreateThread(function()
    while true do
        Wait(3000)

        for i = #guards, 1, -1 do
            local ped = guards[i]
            if not DoesEntityExist(ped) or IsEntityDead(ped) then
                table.remove(guards, i)
            elseif NetworkHasControlOfEntity(ped) and not IsPedInCombat(ped, 0) then
                TaskCombatHatedTargetsAroundPed(ped, 120.0, 0)
            end
        end
    end
end)

local function clearGuards()
    for _, ped in ipairs(guards) do
        if DoesEntityExist(ped) then DeleteEntity(ped) end
    end
    guards = {}

    -- Whatever another client spawned and now lies with us as well.
    local hash = joaat(GROUP)
    for _, ped in ipairs(GetGamePool('CPed')) do
        if not IsPedAPlayer(ped) and GetPedRelationshipGroupHash(ped) == hash
            and #(GetEntityCoords(ped) - Config.Lab.center) < Config.Lab.radius + 100.0
            and NetworkHasControlOfEntity(ped) then
            DeleteEntity(ped)
        end
    end
end

RegisterNetEvent('te_humanelabs:ended', clearGuards)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    clearGuards()
end)
