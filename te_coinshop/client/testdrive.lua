-- Test drive on the client: fade, spawn the vehicle at the start, keys and fuel through te_bridge, watch time,
-- seat and distance.

TestDrive = { active = false }

local vehicle

local function fade(out)
    if out then
        DoScreenFadeOut(400)
        while not IsScreenFadedOut() do Wait(0) end
    else
        DoScreenFadeIn(400)
    end
end

local function loadModel(hash)
    if not IsModelInCdimage(hash) then return false end
    RequestModel(hash)
    local t = GetGameTimer() + 10000
    while not HasModelLoaded(hash) do
        if GetGameTimer() > t then return false end
        Wait(0)
    end
    return true
end

local function stop(reason)
    if not TestDrive.active then return end
    TestDrive.active = false
    Shop.nui.send({ type = 'testdrive', active = false })
    TriggerServerEvent('te_coinshop:testdriveStop', reason)
end

function TestDrive.Begin(info)
    TestDrive.active = true
    local ped = PlayerPedId()
    local hash = joaat(info.model)
    fade(true)
    if not loadModel(hash) then
        fade(false)
        return stop('model')
    end
    local c = info.coords
    SetEntityCoords(ped, c.x, c.y, c.z, false, false, false, false)
    Wait(300)
    vehicle = CreateVehicle(hash, c.x, c.y, c.z, c.w, true, false)
    SetModelAsNoLongerNeeded(hash)
    local t = GetGameTimer() + 5000
    while not DoesEntityExist(vehicle) and GetGameTimer() < t do Wait(0) end
    if not DoesEntityExist(vehicle) then
        fade(false)
        return stop('spawn')
    end
    SetVehicleOnGroundProperly(vehicle)
    SetVehicleNumberPlateText(vehicle, info.plate or 'TESTDRV')
    pcall(function() exports.te_bridge:setVehicleProperties(vehicle, info.paint) end)
    pcall(function() exports.te_bridge:setFuel(vehicle, 100) end)
    SetVehicleEngineOn(vehicle, true, true, false)
    for _ = 1, 10 do
        TaskWarpPedIntoVehicle(ped, vehicle, -1)
        Wait(100)
        if IsPedInVehicle(ped, vehicle, false) then break end
    end
    pcall(function() exports.te_bridge:giveKeys(vehicle) end)
    fade(false)

    local ends = GetGameTimer() + info.seconds * 1000
    local origin = vector3(c.x, c.y, c.z)
    Shop.nui.send({ type = 'testdrive', active = true, label = info.label, ends = info.seconds })
    CreateThread(function()
        local grace = GetGameTimer() + 3000
        while TestDrive.active do
            Wait(250)
            local p = PlayerPedId()
            if GetGameTimer() >= ends then return stop('time') end
            if GetGameTimer() > grace then
                if not DoesEntityExist(vehicle) or not IsPedInVehicle(p, vehicle, false) then return stop('left') end
                if #(GetEntityCoords(p) - origin) > info.radius then return stop('radius') end
            end
        end
    end)
end

RegisterNetEvent('te_coinshop:testdriveEnd', function(back, reason)
    TestDrive.active = false
    Shop.nui.send({ type = 'testdrive', active = false })
    fade(true)
    if vehicle and DoesEntityExist(vehicle) then
        SetEntityAsMissionEntity(vehicle, true, true)
        DeleteEntity(vehicle)
    end
    vehicle = nil
    local ped = PlayerPedId()
    if back then
        SetEntityCoords(ped, back.x, back.y, back.z, false, false, false, false)
        SetEntityHeading(ped, back.h or 0.0)
    end
    Wait(400)
    fade(false)
    Shop.Show('testdrive:' .. tostring(reason))
end)
