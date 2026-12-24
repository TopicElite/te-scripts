-- Doorbell. Whoever stands outside rings; every resident with access gets the
-- card in the NUI and can let the guest in.

-- How long an accepted ring is valid. Nobody needs longer at the door.
local INVITE_SECONDS = 60

RegisterNetEvent('te_housing:bell:ring', function(houseId)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:bell', 5000, src) then return end

    if not Housing.Exists(houseId) then return end

    if not Housing.NearHouse(src, houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    local house = Houses[houseId]
    if not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    local job = FW.GetJob(src)
    local card = {
        house_id = houseId,
        playerid = src,
        rpname   = FW.GetName(src) or Lang.common.unknown,
        job      = job and job.name or Lang.common.unknown,
        at       = os.time(),
    }

    local notified, seen = 0, {}

    local function ring(identifier)
        if not identifier or seen[identifier] then return end
        seen[identifier] = true

        local target = FW.GetSource(identifier)
        if not target then return end

        TriggerClientEvent('te_housing:bell:incoming', target, card)
        Notify({ target = target, description = Lang.bell.ringing:format(houseId), type = 'info' })
        notified = notified + 1
    end

    ring(house.owner)
    for _, key in ipairs(house.keys) do
        ring(type(key) == 'table' and key.identifier or key)
    end

    if notified == 0 then
        Notify({ target = src, description = Lang.bell.nobody_home, type = 'error' })
    end

    Audit.Log('BellRung', src, houseId,
        'Owner', Audit.Code(house.owner),
        'Reached', notified == 1 and '1 person' or (notified .. ' people'))
end)

RegisterNetEvent('te_housing:bell:accept', function(targetId, houseId)
    local src = source
    if type(houseId) ~= 'string' then return end

    targetId = tonumber(targetId)
    if not targetId or not FW.GetIdentifier(targetId) then
        return Notify({ target = src, description = Lang.bell.invalid_guest, type = 'error' })
    end

    if targetId == src then
        return Notify({ target = src, description = Lang.bell.not_yourself, type = 'error' })
    end

    if not Housing.Exists(houseId) then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if not Housing.HasAccess(houseId, FW.GetIdentifier(src)) then
        return Notify({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    -- The guest only gets the permission, they have to walk in themselves - otherwise
    -- it would be a teleport triggered by someone else.
    Housing.Invite(targetId, houseId, INVITE_SECONDS)
    TriggerClientEvent('te_housing:bell:letIn', targetId, houseId)

    Audit.Log('BellAccepted', src, houseId,
        'Guest', FW.GetName(targetId),
        'Guest identifier', Audit.Code(FW.GetIdentifier(targetId)))
end)
