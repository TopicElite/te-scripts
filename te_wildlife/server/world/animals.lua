-- Register of every animal te_wildlife created, alive or killed.
--
-- The clients recognise an animal by the state bag 'teWildlife' of the ped:
--   { s = species, z = area, h = { x, y, z } }                lives, h = spawn point
--   { s = species, z = area, dead = true, kind = ..., gutted = }  killed
-- kind: 'hunted' (killed with the hunting weapon, may be gutted), 'roadkill'
-- (run over), 'ruined' (other weapon, explosion, unclear).

Animals = {}

local TAG = 'te_wildlife:animals'

-- entity -> entry
local registry = {}

-- area -> species -> list of os.time() until which a spot is locked
local cooldowns = {}

function Animals.Register(entity, speciesId, zoneId, home)
    local record = {
        entity    = entity,
        netId     = NetworkGetNetworkIdFromEntity(entity),
        species   = speciesId,
        zone      = zoneId,
        home      = home,
        alive     = true,
        spawnedAt = os.time(),
    }

    registry[entity] = record
    Animals.Publish(record)

    return record
end

function Animals.Get(entity)
    return registry[entity]
end

function Animals.ByNetId(netId)
    netId = tonumber(netId)
    if not netId then return nil end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 then return nil end

    return registry[entity]
end

function Animals.All()
    return registry
end

function Animals.Publish(record)
    if not DoesEntityExist(record.entity) then return end

    if record.alive then
        Entity(record.entity).state:set('teWildlife', { s = record.species, z = record.zone, h = record.home }, true)
    else
        Entity(record.entity).state:set('teWildlife', {
            s      = record.species,
            z      = record.zone,
            dead   = true,
            kind   = record.kind,
            gutted = record.gutted == true,
        }, true)
    end
end

--- Lock a spot of a species in an area for the respawn time of the area.
function Animals.Block(zoneId, speciesId)
    local zone = ZoneById[zoneId]
    if not zone then return end

    cooldowns[zoneId] = cooldowns[zoneId] or {}
    local list = cooldowns[zoneId][speciesId] or {}
    list[#list + 1] = os.time() + zone.respawn
    cooldowns[zoneId][speciesId] = list
end

--- How many spots of a species in an area are still locked.
function Animals.Blocked(zoneId, speciesId)
    local list = cooldowns[zoneId] and cooldowns[zoneId][speciesId]
    if not list then return 0 end

    local now, kept = os.time(), {}
    for _, untilTime in ipairs(list) do
        if untilTime > now then kept[#kept + 1] = untilTime end
    end

    cooldowns[zoneId][speciesId] = kept
    return #kept
end

function Animals.CountAlive(zoneId, speciesId)
    local count = 0

    for _, record in pairs(registry) do
        if record.alive and record.zone == zoneId and (not speciesId or record.species == speciesId) then
            count = count + 1
        end
    end

    return count
end

--- Take an animal out of the world. block = true locks its spot for the respawn time.
function Animals.Remove(record, reason, block)
    registry[record.entity] = nil

    if DoesEntityExist(record.entity) then DeleteEntity(record.entity) end
    if block then Animals.Block(record.zone, record.species) end

    Log.Debug(TAG, 'removed %s in %s (%s)', record.species, record.zone, reason or '-')
end

--- Forget an entry without deleting: the entity is already gone.
function Animals.Forget(entity)
    local record = registry[entity]
    if not record then return end

    registry[entity] = nil
    if record.alive then Animals.Block(record.zone, record.species) end
end

AddEventHandler('entityRemoved', function(entity)
    if registry[entity] then Animals.Forget(entity) end
end)

-- Clear everything away on stop. The animals are set to KeepEntity and would otherwise
-- stay ownerless in the world.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for entity in pairs(registry) do
        if DoesEntityExist(entity) then DeleteEntity(entity) end
    end
end)

-- Leftovers of a crash: peds with our state bag no entry knows.
CreateThread(function()
    Wait(1000)

    local removed = 0
    for _, ped in ipairs(GetAllPeds()) do
        if not registry[ped] and Entity(ped).state.teWildlife then
            DeleteEntity(ped)
            removed = removed + 1
        end
    end

    if removed > 0 then Log.Debug(TAG, 'removed %d leftover animal(s) from an earlier run', removed) end
end)
