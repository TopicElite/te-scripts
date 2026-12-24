-- Shop window (NUI) and its calls to the server (TE.callback of te_bridge).

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(message) SendNUIMessage(message) SetNuiFocus(true, true) end,
    send = function(message) SendNUIMessage(message) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}

Shop = { open = false, nui = nui }

local function call(name, ...)
    local result = TE.callback.await(name, ...)
    return type(result) == 'table' and result or { ok = false, error = 'error' }
end
Shop.Call = call

function Shop.Show(view)
    if Shop.open or TestDrive.active then return end
    local data = call('open')
    if not data or not data.ok then return end
    Shop.open = true
    data.view = view
    nui.open({ type = 'open', data = data }, { onTimeout = function() Shop.open = false end })
end

if TE.onUiTheme then
    TE.onUiTheme(function()
        if Shop.open or TestDrive.active then TE.sendUiTheme() end
    end)
end

function Shop.Hide()
    if not Shop.open then return end
    Shop.open = false
    nui.close({ type = 'close' })
end

RegisterNetEvent('te_coinshop:open', function()
    Shop.Show()
end)

RegisterNetEvent('te_coinshop:stale', function()
    if not Shop.open then return end
    local data = call('open')
    if not Shop.open then return end
    if not data or not data.ok then return Shop.Hide() end
    nui.send({ type = 'update', data = data })
end)

RegisterNetEvent('te_coinshop:balance', function(balance)
    nui.send({ type = 'balance', balance = balance })
end)

RegisterNUICallback('close', function(_, cb)
    cb({})
    Shop.Hide()
end)

RegisterNUICallback('stats', function(data, cb)
    local model = type(data) == 'table' and data.model
    if type(model) ~= 'string' then return cb({ ok = false }) end
    local hash = joaat(model)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return cb({ ok = false }) end
    cb({
        ok = true,
        speed = math.floor(GetVehicleModelEstimatedMaxSpeed(hash) * 3.6 + 0.5),
        accel = GetVehicleModelAcceleration(hash),
        brake = GetVehicleModelMaxBraking(hash),
        traction = GetVehicleModelMaxTraction(hash),
        seats = GetVehicleModelNumberOfSeats(hash),
        class = GetVehicleClassFromName(hash),
    })
end)

RegisterNUICallback('history', function(_, cb)
    cb(call('history') or { ok = false })
end)

RegisterNUICallback('redeem', function(data, cb)
    cb(call('redeem', type(data) == 'table' and data.code or nil) or { ok = false })
end)

RegisterNUICallback('buy', function(data, cb)
    cb(call('buy', type(data) == 'table' and tonumber(data.id) or nil) or { ok = false })
end)

RegisterNUICallback('testdrive', function(data, cb)
    local res = call('testdrive', type(data) == 'table' and tonumber(data.id) or nil) or { ok = false }
    cb(res)
    if res.ok then
        Shop.Hide()
        TestDrive.Begin(res)
    end
end)

exports('Open', function()
    TriggerServerEvent('te_coinshop:request')
end)

AddEventHandler('onResourceStop', function(res)
    if res == GetCurrentResourceName() and Shop.open then SetNuiFocus(false, false) end
end)
