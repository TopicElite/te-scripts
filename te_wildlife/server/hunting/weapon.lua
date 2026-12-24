-- The hunting weapon hits no players when Config.Hunting.weaponHarmsPlayers is off, and
-- never damages vehicles.
--
-- Actually data/weapon_musket.meta handles that (vehicle and player damage 0). Hits
-- that still run over the server as weaponDamageEvent are dropped here, in case
-- a client did not load the file.

-- weaponType comes unsigned, joaat returns signed: bring both to 32 bits.
local HUNTING = joaat(Config.Hunting.weapon) & 0xFFFFFFFF

local function blocked(netId)
    if not netId or netId == 0 then return false end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if entity == 0 or not DoesEntityExist(entity) then return false end

    local entityType = GetEntityType(entity)
    if entityType == 2 then return true end
    return entityType == 1 and IsPedAPlayer(entity) and not Config.Hunting.weaponHarmsPlayers
end

AddEventHandler('weaponDamageEvent', function(_, data)
    if (tonumber(data.weaponType) or 0) & 0xFFFFFFFF ~= HUNTING then return end

    if blocked(data.hitGlobalId) then return CancelEvent() end

    for _, netId in ipairs(data.hitGlobalIds or {}) do
        if blocked(netId) then return CancelEvent() end
    end
end)
