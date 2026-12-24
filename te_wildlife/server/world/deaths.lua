-- When an animal dies, of what and by whom.
--
-- The server reads the cause of death and the culprit from the ped itself (GetPedCauseOfDeath,
-- GetPedSourceOfDeath). In addition the client that owns the animal reports the death
-- at once; that makes the detection faster and helps when the values have not
-- arrived on the server yet. The client's data only count as a fallback.

Deaths = {}

local TAG = 'te_wildlife:deaths'

-- Times 300 ms the server waits for the health of an animal reported dead.
local REPORT_TRIES = 10
-- How long a report explains a death the server only notices later.
local HINT_MS = 20000

-- Hashes come with or without a sign depending on the source. Compared on 32 bits.
local function hash(value)
    return math.floor(tonumber(value) or 0) & 0xFFFFFFFF
end

local HUNTING = hash(joaat(Config.Hunting.weapon))

local VEHICLE = {
    [hash(joaat('WEAPON_RUN_OVER_BY_CAR'))] = true,
    [hash(joaat('WEAPON_RAMMED_BY_CAR'))]   = true,
}

local BLAST = {}
for _, name in ipairs({
    'WEAPON_EXPLOSION', 'WEAPON_GRENADE', 'WEAPON_STICKYBOMB', 'WEAPON_PROXMINE',
    'WEAPON_PIPEBOMB', 'WEAPON_MOLOTOV', 'WEAPON_FIRE', 'WEAPON_RPG',
    'WEAPON_GRENADELAUNCHER', 'WEAPON_HOMINGLAUNCHER', 'WEAPON_FIREWORK',
    'WEAPON_COMPACTLAUNCHER', 'WEAPON_BZGAS', 'WEAPON_PETROLCAN',
}) do
    BLAST[hash(joaat(name))] = true
end

--- Player behind a culprit entity: ped of a player or driver of a vehicle.
local function playerBehind(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil, nil end

    local entityType = GetEntityType(entity)

    if entityType == 1 then
        if IsPedAPlayer(entity) then return NetworkGetEntityOwner(entity), 'ped' end
        return nil, 'ped'
    end

    if entityType == 2 then
        local driver = GetPedInVehicleSeat(entity, -1)
        if driver ~= 0 and IsPedAPlayer(driver) then return NetworkGetEntityOwner(driver), 'vehicle' end
        return nil, 'vehicle'
    end

    return nil, nil
end

local function closestPlayer(coords)
    local best, bestDistance

    for _, id in ipairs(GetPlayers()) do
        local ped = GetPlayerPed(id)
        if ped and ped ~= 0 then
            local distance = #(GetEntityCoords(ped) - coords)
            if not bestDistance or distance < bestDistance then best, bestDistance = tonumber(id), distance end
        end
    end

    return best
end

local function plausibleShooter(src, coords, range, cause)
    src = tonumber(src)
    if not src then return false end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end
    if #(GetEntityCoords(ped) - coords) > range then return false end

    if hash(cause) == HUNTING and hash(GetSelectedPedWeapon(ped)) == HUNTING then return true end

    return closestPlayer(coords) == src
end

local function isRangerOnDuty(src)
    for _, ranger in ipairs(FW.GetRangers()) do
        if ranger == src then return true end
    end

    return false
end

--- Kind of death from weapon and culprit.
local function classify(cause, killer, via)
    cause = hash(cause)
    if VEHICLE[cause] or via == 'vehicle' then return 'roadkill', 'cause_roadkill' end
    if BLAST[cause] then return 'ruined', 'cause_explosion' end
    if killer and cause == HUNTING then return 'hunted', 'cause_hunted' end
    if killer then return 'ruined', 'cause_ruined' end

    return 'ruined', 'cause_unknown'
end

--- Is the animal dead? Only reads what the server itself knows. A freshly created ped
--- no client took over yet reports health 0 - that does not count.
function Deaths.IsDead(record)
    local entity = record.entity
    if GetPedCauseOfDeath(entity) ~= 0 then return true end
    if os.time() - record.spawnedAt < 10 or NetworkGetEntityOwner(entity) == -1 then return false end

    return GetEntityHealth(entity) <= 0
end

-- entity -> { [src] = GetGameTimer() of the last hit the server saw }
local hits = {}
local HIT_MS = 60000

-- A shot at an animal another client simulates passes the server, with the shooter the server knows.
AddEventHandler('weaponDamageEvent', function(sender, data)
    sender = tonumber(sender)
    if not sender or type(data) ~= 'table' then return end
    local list = data.hitGlobalIds or {}
    for i = 0, #list do
        local record = Animals.ByNetId(i == 0 and data.hitGlobalId or list[i])
        if record and record.alive then
            hits[record.entity] = hits[record.entity] or {}
            hits[record.entity][sender] = GetGameTimer()
        end
    end
end)

AddEventHandler('entityRemoved', function(entity) hits[entity] = nil end)

--- Handle the death. hint = data of the owning client ({ from = its server id, ... }) or nil.
function Deaths.Handle(record, hint)
    if not record.alive then return end
    if not hint and record.hint and GetGameTimer() - record.hint.at <= HINT_MS then hint = record.hint end

    local entity = record.entity
    local species = Config.Animals[record.species]
    local coords = GetEntityCoords(entity)

    local cause = GetPedCauseOfDeath(entity)
    local killer, via = playerBehind(GetPedSourceOfDeath(entity))
    -- Known: the server saw it itself. A name that only the reporting client gave decides how the carcass counts, but
    -- accuses nobody.
    local known = killer ~= nil

    -- Fallback from the client's report, only when the server itself knows nothing. The
    -- named shooter must exist and stand within shooting range.
    if hint then
        local hinted = tonumber(hint.cause) or 0

        if hash(hinted) == HUNTING and not hint.vehicle and plausibleShooter(hint.killer, coords, 250.0, hinted) then
            cause, killer, via = hinted, tonumber(hint.killer), 'ped'
        else
            if cause == 0 then cause = hinted end

            if not killer and hint.killer and plausibleShooter(hint.killer, coords, 200.0, cause) then
                killer = tonumber(hint.killer)
                via = hint.vehicle and 'vehicle' or 'ped'
            end
        end
    end

    if killer and not known then
        local seen = hits[entity] and hits[entity][killer]
        known = killer == hint.from or (seen ~= nil and GetGameTimer() - seen <= HIT_MS)
    end
    hits[entity] = nil

    local kind, causeKey = classify(cause, killer, via)

    record.alive = false
    record.kind = kind
    record.cause = causeKey
    record.killer = killer
    record.diedAt = os.time()
    record.expires = record.diedAt + math.max(300, Config.Carcass.lifetime)

    Animals.Block(record.zone, record.species)
    Animals.Publish(record)

    local zone = ZoneById[record.zone]
    local zoneLabel = zone and zone.label or record.zone

    Log.Debug(TAG, '%s died in %s: %s (killer %s)', record.species, record.zone, kind, tostring(killer))

    if kind == 'roadkill' then
        Alerts.Roadkill(coords, species, record.zone)
        Log.Event('Roadkill', 'info', known and killer or nil, { animal = species.label, species = record.species, zone = zoneLabel, zoneId = record.zone })
        return
    end

    if not killer then return end

    if not known then
        Log.Event('AnimalDied', 'info', nil, { animal = species.label, species = record.species, zone = zoneLabel, zoneId = record.zone, cause = TE.locale(causeKey), causeKey = causeKey })
        -- The rangers still hear of it when the animal alone is reason enough.
        local reason = Protection.IsProtected(record.species) and TE.locale('reason_protected', species.label)
            or kind == 'ruined' and TE.locale('reason_weapon') or nil
        if reason then Alerts.Poaching(coords, species, reason, 'zone:' .. tostring(record.zone)) end
        return
    end

    Log.Event(kind == 'hunted' and 'AnimalHunted' or 'AnimalRuined', 'info', killer,
        { animal = species.label, species = record.species, zone = zoneLabel, zoneId = record.zone, cause = TE.locale(causeKey), causeKey = causeKey })

    if Config.Ranger.exemptOnDuty and isRangerOnDuty(killer) then return end

    local identifier = FW.GetIdentifier(killer)
    local reason

    if Protection.IsProtected(record.species) then
        reason = TE.locale('reason_protected', species.label)
    elseif kind == 'ruined' then
        -- Hunting is only done with the hunting weapon. Whoever shoots with something else poaches,
        -- even with a license.
        reason = TE.locale('reason_weapon')
    elseif not Licenses.MayHunt(killer) then
        reason = TE.locale('reason_license')
    end

    if not reason then return end

    Alerts.Poaching(coords, species, reason, identifier or killer)
    Log.Event('Poaching', 'warn', killer, { animal = species.label, species = record.species, zone = zoneLabel, zoneId = record.zone, reason = reason })
end

-- The client that owns the animal reports the death. Only the owner may do that, and only
-- for animals still alive on the server.
RegisterNetEvent('te_wildlife:animal:died', function(netId, cause, killer, vehicle)
    local src = source
    local record = Animals.ByNetId(netId)
    if not record or not record.alive then return end
    if NetworkGetEntityOwner(record.entity) ~= src then return end
    if not Security.RateLimit('died', 20, 10000, src) then return end

    if record.hint and GetGameTimer() - record.hint.at <= HINT_MS then return end
    local hint = { from = src, cause = cause, killer = tonumber(killer), vehicle = vehicle == true, at = GetGameTimer() }
    record.hint = hint

    -- The health of the animal arrives a moment after the report. Only an animal that is dead on the server as well
    -- counts; a report about a living one changes nothing. The spawner finds a later death on its own and uses the report
    -- as long as it is fresh.
    CreateThread(function()
        for _ = 1, REPORT_TRIES do
            Wait(300)
            if not record.alive or not DoesEntityExist(record.entity) then return end
            if Deaths.IsDead(record) then
                Deaths.Handle(record, hint)
                return
            end
        end
        Log.Debug(TAG, 'player %d reported a living %s as dead', src, record.species)
    end)
end)
