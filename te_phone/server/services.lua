-- Exports for te_apps (Services app): company calls, dispatch desk, firm calls on/off.
CompanyDispatch = CompanyDispatch or {}

exports('CompanyCall', function(src, job, label, logo)
    if GetInvokingResource() ~= 'te_apps' then return { ok = false, why = 'error' } end
    return Calls.Company(src, tostring(job), tostring(label), logo)
end)

exports('SetDispatch', function(src, job, on)
    if GetInvokingResource() ~= 'te_apps' or type(job) ~= 'string' then return false end
    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return false end
    CompanyDispatch[job] = CompanyDispatch[job] or {}
    CompanyDispatch[job][xPlayer.identifier] = on and xPlayer.getName() or nil
    if not next(CompanyDispatch[job]) then CompanyDispatch[job] = nil end
    return true
end)

exports('SetFirmCalls', function(src, on)
    if GetInvokingResource() ~= 'te_apps' then return nil end
    local row = Devices.Of(src)
    if not row then return nil end
    row.settings.noFirm = on ~= true or nil
    MySQL.update('UPDATE te_phone_devices SET settings = ? WHERE id = ?', { json.encode(row.settings), row.id })
    return on == true
end)

exports('GetFirmCalls', function(src)
    local row = Devices.Of(src)
    if not row then return nil end
    return row.settings.noFirm ~= true
end)

exports('GetDispatch', function(job)
    local desk = type(job) == 'string' and CompanyDispatch[job] or nil
    if not desk then return nil end
    local list = {}
    for identifier, name in pairs(desk) do list[#list + 1] = { identifier = identifier, name = name } end
    return list
end)

AddEventHandler('playerDropped', function()
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return end
    for job, desk in pairs(CompanyDispatch) do
        desk[xPlayer.identifier] = nil
        if not next(desk) then CompanyDispatch[job] = nil end
    end
end)

exports('GetSignal', function(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return 0 end
    return SignalBars(GetEntityCoords(ped))
end)
