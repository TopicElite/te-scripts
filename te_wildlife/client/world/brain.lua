-- Behaviour of the animals. An animal is always steered by the client that owns it right
-- now (usually the closest player). If the owner changes, the new one takes over.
--
-- Paths only run over the navmesh, climbing, ladders and jumps are off: so the animals walk
-- around fences and houses instead of through or over them.

local TICK = 750
local WANDER_TASK = joaat('SCRIPT_TASK_WANDER_IN_AREA')
local WANDER_RADIUS = 70.0
local FLEE_MS = 10000
local FIGHT_MS = 15000
local SETTLE_MS = 5000

local PREDATOR = joaat('TEW_PREDATOR')

-- unsigned, as the weapon arrives in the damage event
local HUNTING = joaat(Config.Hunting.weapon) & 0xFFFFFFFF

-- ped -> memory of the animal on this client
local brains = {}

-- Trace for predators while /wildlifezones is on (WildlifeDebug, map.lua).
local TRACE_MS = 1000
local COMBAT_TASK = joaat('SCRIPT_TASK_COMBAT')

local function trace(ped, species, brain, now, distance, trigger, player)
    if not WildlifeDebug or now < (brain.nextTrace or 0) then return end
    brain.nextTrace = now + TRACE_MS

    TriggerServerEvent('te_wildlife:debug:trace', ('%s net %d: dist %s trigger %s mode %s combat %s flee %s task %d rel %d hp %d'):format(
        species.id, NetworkGetNetworkIdFromEntity(ped),
        distance and ('%.1f'):format(distance) or '-', trigger and ('%.1f'):format(trigger) or '-',
        tostring(brain.mode), tostring(player and IsPedInCombat(ped, player) or false), tostring(IsPedFleeing(ped)),
        GetScriptTaskStatus(ped, COMBAT_TASK), player and GetRelationshipBetweenPeds(ped, player) or -1,
        GetEntityHealth(ped)))
end

-- Models searched for in the ped pool.
local models = {}
for hash in pairs(SpeciesByModel) do models[hash] = true end

CreateThread(function()
    AddRelationshipGroup('TEW_PREDATOR')
    SetRelationshipBetweenGroups(5, PREDATOR, joaat('PLAYER'))
end)

local function readState(ped)
    local ok, value = pcall(function() return Entity(ped).state.teWildlife end)
    return ok and value or nil
end

--- Closest living player and what they are doing right now.
local function nearestPlayer(coords, range)
    local best, bestDistance

    for _, player in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(player)
        if ped ~= 0 and not IsEntityDead(ped) then
            local distance = #(GetEntityCoords(ped) - coords)
            if distance <= range and (not bestDistance or distance < bestDistance) then
                best, bestDistance = ped, distance
            end
        end
    end

    return best, bestDistance
end

--- From which distance the animal notices this player.
local function noticeRange(species, player)
    local range = species.notice or 30.0

    if IsPedInAnyVehicle(player, false) then return math.min(range, 12.0) end
    if GetPedStealthMovement(player) then range = range * 0.5 end
    if IsPedSprinting(player) or IsPedShooting(player) then range = range * 1.4 end

    return range
end

local function configure(ped, species, brain)
    -- Predators decide themselves: otherwise GTA sends them fleeing at shots and players
    -- nearby before think() lets them attack.
    SetBlockingOfNonTemporaryEvents(ped, species.behavior == 'aggressive')
    SetPedPathCanUseClimbovers(ped, false)
    SetPedPathCanUseLadders(ped, false)
    SetPedPathCanDropFromHeight(ped, false)
    SetPedPathPreferToAvoidWater(ped, true)
    SetPedPathAvoidFire(ped, true)
    SetPedSeeingRange(ped, species.notice or 30.0)
    SetPedHearingRange(ped, (species.notice or 30.0) * 2.0)

    if species.behavior == 'aggressive' then
        SetPedRelationshipGroupHash(ped, PREDATOR)
        SetPedFleeAttributes(ped, 0, false)
        SetPedCombatAttributes(ped, 46, true)   -- fights to the end
        SetPedCombatAttributes(ped, 5, true)    -- also attacks armed players
        SetPedCombatAttributes(ped, 17, false)  -- does not flee from threats
        SetPedCombatAttributes(ped, 58, true)   -- fights instead of fleeing
        SetPedCombatAbility(ped, 2)             -- full combat strength
        SetPedCombatMovement(ped, 3)            -- goes for the target
    elseif species.behavior == 'defensive' then
        SetPedCombatAttributes(ped, 5, true)
    end

    -- Ground hold: if no collision is loaded around the animal yet, it falls through the
    -- map. Hold it until the ground is there, at most SETTLE_MS. A freeze of the
    -- previous owner is released on the way.
    FreezeEntityPosition(ped, false)
    if not HasCollisionLoadedAroundEntity(ped) then
        FreezeEntityPosition(ped, true)
        brain.settleUntil = GetGameTimer() + SETTLE_MS
    end
end

local function home(state, ped)
    if state.h and state.h.x then return vec3(state.h.x, state.h.y, state.h.z) end
    return GetEntityCoords(ped)
end

--- Is a flight or a way back running right now that must not be interrupted?
local function busy(brain, now)
    return (brain.mode == 'flee' or brain.mode == 'return') and now < brain.untilTime
end

local function wander(ped, brain)
    if GetScriptTaskStatus(ped, WANDER_TASK) ~= 7 then return end

    local h = brain.home
    TaskWanderInArea(ped, h.x, h.y, h.z, WANDER_RADIUS, 2.0, 6.0)
end

local function flee(ped, brain, threat, now)
    if brain.mode == 'flee' and now < brain.untilTime then return end

    TaskSmartFleePed(ped, threat, 150.0, -1, false, false)
    brain.mode, brain.untilTime = 'flee', now + FLEE_MS
end

local function fight(ped, brain, target, now)
    if brain.mode == 'fight' and brain.target == target then
        brain.untilTime = now + FIGHT_MS
        return
    end

    ClearPedTasks(ped)
    TaskCombatPed(ped, target, 0, 16)
    SetPedKeepTask(ped, true)
    brain.mode, brain.target, brain.untilTime = 'fight', target, now + FIGHT_MS
end

local function calm(ped, brain)
    brain.mode, brain.target, brain.untilTime = nil, nil, 0
    ClearPedTasks(ped)
    wander(ped, brain)
end

local function reportDeath(ped, brain)
    -- Killed by us with a musket hit: GTA knows neither weapon nor shooter for that.
    local shot = brain and brain.shot
    if shot then
        local killer = GetPlayerServerId(NetworkGetPlayerIndexFromPed(shot))
        TriggerServerEvent('te_wildlife:animal:died', NetworkGetNetworkIdFromEntity(ped), HUNTING, killer, false)
        return
    end

    local cause = GetPedCauseOfDeath(ped)
    local source = GetPedSourceOfDeath(ped)
    local killer, vehicle

    if source ~= 0 and DoesEntityExist(source) then
        local driver = source

        if IsEntityAVehicle(source) then
            vehicle = true
            driver = GetPedInVehicleSeat(source, -1)
        end

        if driver ~= 0 and IsEntityAPed(driver) and IsPedAPlayer(driver) then
            killer = GetPlayerServerId(NetworkGetPlayerIndexFromPed(driver))
        end
    end

    TriggerServerEvent('te_wildlife:animal:died', NetworkGetNetworkIdFromEntity(ped), cause, killer, vehicle == true)
end

local function think(ped, species, brain, now)
    local coords = GetEntityCoords(ped)

    if brain.settleUntil then
        if HasCollisionLoadedAroundEntity(ped) or now > brain.settleUntil then
            FreezeEntityPosition(ped, false)
            brain.settleUntil = nil
        else
            return
        end
    end

    -- Hurt? Whoever is near right now probably did it.
    local health = GetEntityHealth(ped)
    local hurt = brain.health and health < brain.health
    brain.health = health

    -- Whoever hit from afar stands further away: then keep searching.
    local player, distance = nearestPlayer(coords, hurt and 250.0 or 80.0)

    if species.behavior == 'aggressive' then
        local trigger = player and math.max(species.attack or 20.0, noticeRange(species, player))
        trace(ped, species, brain, now, distance, trigger, player)

        if brain.mode == 'fight' then
            local target = brain.target
            local gone = not DoesEntityExist(target) or IsEntityDead(target) or IsPedInAnyVehicle(target, false)
            local tooFar = #(coords - brain.home) > (species.chase or 80.0) + WANDER_RADIUS

            if gone or tooFar or now > brain.untilTime then return calm(ped, brain) end
            if player == target then brain.untilTime = now + FIGHT_MS end

            -- GTA likes to break off the attack of an animal and lets it flee.
            -- Then cancel the flight and attack again.
            if IsPedFleeing(ped) or not IsPedInCombat(ped, target) then
                if IsPedFleeing(ped) then ClearPedTasksImmediately(ped) end
                TaskCombatPed(ped, target, 0, 16)
                SetPedKeepTask(ped, true)
            end
            return
        end

        -- A predator hunts as soon as it notices somebody,
        -- at the latest from attack. It needs no clear view for that, it smells you.
        if player and not IsPedInAnyVehicle(player, false) and (distance <= trigger or hurt) then
            return fight(ped, brain, player, now)
        end

        -- A predator flees from a vehicle with a running engine like the other animals
        -- (otherwise it stood still and attacked when the player got out).
        if player and IsPedInAnyVehicle(player, false) and distance <= noticeRange(species, player)
            and GetIsVehicleEngineRunning(GetVehiclePedIsIn(player, false))
        then
            return flee(ped, brain, player, now)
        end

        if busy(brain, now) then return end
        brain.mode = nil
        return wander(ped, brain)
    end

    if species.behavior == 'defensive' and player and not IsPedInAnyVehicle(player, false) then
        if hurt or distance <= (species.attack or 3.0) then return fight(ped, brain, player, now) end
    end

    if brain.mode == 'fight' then
        if now < brain.untilTime and DoesEntityExist(brain.target) and not IsEntityDead(brain.target) then return end
        return calm(ped, brain)
    end

    if player and (hurt or distance <= noticeRange(species, player)) then
        return flee(ped, brain, player, now)
    end

    if busy(brain, now) then return end
    brain.mode = nil

    wander(ped, brain)
end

-- Take over animals owned by a player far away. Their GTA hardly simulates them any
-- more, they then stand frozen in the area. Whoever is clearly closer
-- requests control; after that their brain steers the animal.
local TAKEOVER_RANGE = 150.0
local TAKEOVER_MARGIN = 60.0
local TAKEOVER_MS = 2000
local nextTakeover = {}

local function takeOver(ped, me, now)
    if now < (nextTakeover[ped] or 0) then return end
    nextTakeover[ped] = now + TAKEOVER_MS

    local coords = GetEntityCoords(ped)
    local mine = #(GetEntityCoords(PlayerPedId()) - coords)
    if mine > TAKEOVER_RANGE then return end

    local owner = NetworkGetEntityOwner(ped)
    local ownerPed = owner ~= -1 and GetPlayerPed(owner) or 0
    local theirs = ownerPed ~= 0 and #(GetEntityCoords(ownerPed) - coords) or math.huge

    if theirs > mine + TAKEOVER_MARGIN then NetworkRequestControlOfEntity(ped) end
end

CreateThread(function()
    while not NetworkIsSessionStarted() do Wait(500) end

    local me = PlayerId()

    while true do
        local now = GetGameTimer()
        local seen = {}

        for _, ped in ipairs(GetGamePool('CPed')) do
            if models[GetEntityModel(ped)] and NetworkGetEntityOwner(ped) ~= me and not IsEntityDead(ped) then
                local state = readState(ped)
                if state and state.s and not state.dead then takeOver(ped, me, now) end
            end

            if models[GetEntityModel(ped)] and NetworkGetEntityOwner(ped) == me then
                local state = readState(ped)

                if state and state.s and not state.dead then
                    local species = Config.Animals[state.s]
                    seen[ped] = true

                    if species then
                        local brain = brains[ped]

                        if IsEntityDead(ped) then
                            if not (brain and brain.reported) then
                                brain = brain or {}
                                brain.reported = true
                                brains[ped] = brain
                                reportDeath(ped, brain)
                            end
                        else
                            if not brain or not brain.configured then
                                brain = { configured = true, home = home(state, ped) }
                                brains[ped] = brain
                                configure(ped, species, brain)
                            end

                            think(ped, species, brain, now)
                        end
                    end
                end
            end
        end

        for ped in pairs(brains) do
            if not seen[ped] then brains[ped] = nil end
        end

        for ped in pairs(nextTakeover) do
            if not DoesEntityExist(ped) then nextTakeover[ped] = nil end
        end

        Wait(TICK)
    end
end)

-- The server brings strays back: to the spawn point, otherwise towards the middle of the area.
RegisterNetEvent('te_wildlife:animal:return', function(netId, x, y)
    if not NetworkDoesNetworkIdExist(netId) then return end

    local ped = NetworkGetEntityFromNetworkId(netId)
    if ped == 0 or not DoesEntityExist(ped) or IsEntityDead(ped) then return end
    if NetworkGetEntityOwner(ped) ~= PlayerId() then return end

    local brain = brains[ped]
    local target = brain and brain.home

    if not target then
        local coords = GetEntityCoords(ped)
        target = vec3(x, y, coords.z)
    end

    if brain then brain.mode, brain.target, brain.untilTime = 'return', nil, GetGameTimer() + 20000 end

    ClearPedTasks(ped)
    TaskFollowNavMeshToCoord(ped, target.x, target.y, target.z, 2.0, -1, 5.0, 0, 0.0)
end)

-- A hit with the hunting weapon kills. Damage sync scripts compute weapon damage per bone and
-- do not know the bones of animals: the musket only did its default damage
-- of 15 there, a deer needed more than ten hits. Only the owner of the animal may
-- kill it; the other clients see the event too.
AddEventHandler('gameEventTriggered', function(name, args)
    if name ~= 'CEventNetworkEntityDamage' then return end

    local victim, attacker, weapon = args[1], args[2], args[7]
    if not victim or victim == 0 or not DoesEntityExist(victim) or IsEntityDead(victim) then return end
    if not models[GetEntityModel(victim)] or NetworkGetEntityOwner(victim) ~= PlayerId() then return end
    if ((tonumber(weapon) or 0) & 0xFFFFFFFF) ~= HUNTING then return end
    if not attacker or attacker == 0 or not IsEntityAPed(attacker) or not IsPedAPlayer(attacker) then return end

    local state = readState(victim)
    if not state or not state.s or state.dead then return end

    local brain = brains[victim] or {}
    brain.shot = attacker
    brains[victim] = brain

    SetEntityHealth(victim, 0)
end)
