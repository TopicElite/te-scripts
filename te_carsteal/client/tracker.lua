-- Tracker: the thief looks for it under the bonnet, the police sees its trackings.

local busy = false

local function isMine(entity)
    return MyOrder and MyOrder.stage == 'taken' and NetworkGetEntityIsNetworked(entity)
        and NetworkGetNetworkIdFromEntity(entity) == MyOrder.netId
end

local function search(entity)
    if busy then return Notify(L('busy'), 'error') end
    busy = true

    local netId = NetworkGetNetworkIdFromEntity(entity)
    local spot = GetEntityCoords(entity)

    TaskTurnPedToFaceEntity(PlayerPedId(), entity, 800)
    Wait(800)
    SetVehicleDoorOpen(entity, 4, false, false)

    local answer = TE.callback.await('te_carsteal:tracker:begin', netId)

    if answer and answer.ok then
        Notify(L('tracker_found'), 'warn')

        local result = Games.Play(answer.round, {
            title  = L('tracker_title'),
            anchor = spot,
            leash  = 6.0,
            anim   = { dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1 },
        })

        if result.why == 'silent' and GetResourceState('te_hud') ~= 'started' then
            Notify(L('tracker_no_hud'), 'error')
        end

        local settled = TE.callback.await('te_carsteal:tracker:finish', netId, answer.round.id, result)
        if settled and settled.ok then Notify(settled.message, 'success') else NotifyReason(settled) end
    else
        NotifyReason(answer)
    end

    SetVehicleDoorShut(entity, 4, false)
    busy = false
end

CreateThread(function()
    -- After `restart te_bridge` this client may start te_carsteal before te_bridge (addTargetVehicles).
    TE.waitForBridge()
    exports.te_bridge:addTargetVehicles('tracker', {
        {
            name     = 'te_carsteal:tracker',
            label    = L('target_tracker'),
            icon     = 'fa-solid fa-satellite-dish',
            distance = 2.0,
            bones    = { 'bonnet', 'engine' },
            canInteract = function(entity)
                return not busy and isMine(entity) and GetVehiclePedIsIn(PlayerPedId(), false) == 0
            end,
            onSelect = function(entity) search(entity) end,
        },
    })
end)

-- ---------------------------------------------------------------- police

-- order.id -> { area, point, lost }
local pings = {}

local function drop(id)
    local p = pings[id]
    if not p then return end

    for _, blip in ipairs({ p.area, p.point }) do
        if blip and DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    pings[id] = nil
end

RegisterNetEvent('te_carsteal:ping', function(d)
    if type(d) ~= 'table' or not FW.IsPolice() then return end

    local p = pings[d.id]
    if not p then
        p = {}
        p.area = AddBlipForRadius(d.x, d.y, d.z, (d.radius or 90.0) + 0.0)
        SetBlipColour(p.area, 1)
        SetBlipAlpha(p.area, 90)

        p.point = AddBlipForCoord(d.x, d.y, d.z)
        SetBlipSprite(p.point, 326)
        SetBlipColour(p.point, 1)
        SetBlipScale(p.point, 0.9)
        SetBlipAsShortRange(p.point, false)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(L('tracker_blip', d.label, d.plate))
        EndTextCommandSetBlipName(p.point)

        pings[d.id] = p
        PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', false)
    else
        SetBlipCoords(p.area, d.x, d.y, d.z)
        SetBlipCoords(p.point, d.x, d.y, d.z)
    end

    -- Blink briefly per tracking, so it stands out among the other markers.
    SetBlipFlashes(p.point, true)
    SetTimeout(1500, function()
        if pings[d.id] == p and DoesBlipExist(p.point) then SetBlipFlashes(p.point, false) end
    end)
end)

-- Signal gone: the last position stays grey for a minute.
RegisterNetEvent('te_carsteal:pingEnd', function(id, last)
    local p = pings[id]
    if not p then return end

    if last then
        SetBlipCoords(p.point, last.x, last.y, last.z)
        SetBlipCoords(p.area, last.x, last.y, last.z)
    end
    SetBlipColour(p.point, 40)
    SetBlipColour(p.area, 40)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(L('tracker_lost'))
    EndTextCommandSetBlipName(p.point)

    Notify(L('tracker_lost'), 'info', Config.Police.title)

    SetTimeout(60000, function()
        if pings[id] == p then drop(id) end
    end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for id in pairs(pings) do drop(id) end
    exports.te_bridge:removeTargetVehicles('tracker')
end)
