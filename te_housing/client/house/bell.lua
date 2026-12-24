-- Bell. The visitor's card ends up in the UI, and it is accepted there too.

RegisterNetEvent('te_housing:bell:incoming', function(data)
    if type(data) ~= 'table' or not GetHouseOwner(data.house_id) then
        return Notify({ description = Lang.common.no_house, type = 'error' })
    end

    if type(data.playerid) ~= 'number' then
        return Notify({ description = Lang.bell.invalid_guest, type = 'error' })
    end

    data.rpname = (data.rpname ~= '' and data.rpname) or Lang.common.unknown
    data.job = (data.job ~= '' and data.job) or Lang.common.unknown

    if type(data.at) ~= 'number' then return end
    data.date = TE.date(data.at, 'only')

    SendToNui('SetRingBellData', data)
end)

RegisterNUICallback('housing/acceptBell', function(data, cb)
    if not IsUIOpen or type(data) ~= 'table' then return cb(false) end

    if type(data.playerid) ~= 'number' then
        Notify({ description = Lang.bell.invalid_guest, type = 'error' })
        return cb(false)
    end

    TriggerServerEvent('te_housing:bell:accept', data.playerid, data.house_id)
    cb(true)
end)

RegisterNUICallback('housing/declineBell', function(_, cb)
    cb({})
end)
