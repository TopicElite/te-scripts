-- The broker: a ped at the place the server chose for this restart, and the order book in the own UI.

local ped

local function remove()
    if ped and DoesEntityExist(ped) then
        exports.te_bridge:removeTargetEntity(ped)
        DeleteEntity(ped)
    end
    ped = nil
end

local function open()
    local answer = TE.callback.await('te_carsteal:broker:open')
    if not answer or not answer.ok then return NotifyReason(answer) end

    Nui.Open('broker', answer)
end

local function place()
    remove()

    local spot = Config.Broker.places[GlobalState.teCarstealBroker or 1]
    if not spot then return end

    local model = LoadModel(Config.Broker.model)
    if not model then return end

    ped = CreatePed(4, model, spot.x, spot.y, spot.z - 1.0, spot.w, false, true)
    SetModelAsNoLongerNeeded(model)

    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    if Config.Broker.scenario ~= '' then TaskStartScenarioInPlace(ped, Config.Broker.scenario, 0, true) end

    exports.te_bridge:addTargetEntity(ped, {
        {
            name     = 'te_carsteal:broker',
            label    = L('target_broker'),
            icon     = 'fa-solid fa-clipboard-list',
            distance = 2.5,
            onSelect = open,
        },
    })
end

-- The broker only stands while somebody is near: a ped at the other end of the map costs nothing, but
-- it would not be placed cleanly while streaming.
CreateThread(function()
    TE.waitForBridge() -- place() adds a te_bridge target
    while true do
        local spot = Config.Broker.places[GlobalState.teCarstealBroker or 1]
        local near = spot and #(GetEntityCoords(PlayerPedId()) - vec3(spot.x, spot.y, spot.z)) < 80.0

        if near and not ped then place()
        elseif not near and ped then remove() end

        Wait(near and 2000 or 4000)
    end
end)

--- The area of every parking spot in the order of the settings (server/orders.lua picks the one of the order).
local function spotZones()
    local zones = {}
    for i, spot in ipairs(Config.Spots.list) do zones[i] = GetNameOfZone(spot.x, spot.y, spot.z) or '' end
    return zones
end

Nui.Handle('broker:take', function(data)
    local answer = TE.callback.await('te_carsteal:broker:take', data.offer, spotZones())
    if answer and answer.ok then Nui.Close() end
    return answer
end)

Nui.Handle('broker:cancel', function()
    return TE.callback.await('te_carsteal:broker:cancel')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then remove() end
end)
