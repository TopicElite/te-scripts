local on = false
local lit = {}

local function set(state)
    on = state == true
    LocalPlayer.state:set('tePhoneLight', on, true)
    PhoneNui.send({ type = 'light', state = on })
end

RegisterNUICallback('light', function(data, cb)
    set(data.state == true)
    cb(1)
end)

CreateThread(function()
    while true do
        local found = {}
        local here = GetEntityCoords(PlayerPedId())
        for _, player in ipairs(GetActivePlayers()) do
            local ped = GetPlayerPed(player)
            if ped ~= 0 and #(here - GetEntityCoords(ped)) < 45.0 and Player(GetPlayerServerId(player)).state.tePhoneLight then
                found[#found + 1] = ped
            end
        end
        lit = found
        if on and (IsEntityDead(PlayerPedId()) or IsPedCuffed(PlayerPedId())) then set(false) end
        Wait(600)
    end
end)

CreateThread(function()
    while true do
        if #lit == 0 then
            Wait(400)
        else
            for i = 1, #lit do
                local ped = lit[i]
                if DoesEntityExist(ped) then
                    local hand = GetPedBoneCoords(ped, 28422, 0.0, 0.0, 0.0)
                    local dir = GetEntityForwardVector(ped)
                    DrawSpotLight(hand.x, hand.y, hand.z + 0.05, dir.x, dir.y, dir.z - 0.12, 255, 250, 235, 24.0, 5.0, 0.0, 26.0, 14.0)
                end
            end
            Wait(0)
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and on then LocalPlayer.state:set('tePhoneLight', false, true) end
end)

-- streamer mode of te_hud (hides personal data on the screen); without te_hud it is off
local function streamer()
    if GetResourceState('te_hud') ~= 'started' then return false end
    local ok, state = pcall(function() return exports.te_hud:IsStreamerMode() end)
    return ok and state == true
end

AddEventHandler('te_hud:streamerMode', function(state)
    PhoneNui.send({ type = 'streamer', state = state == true })
end)

RegisterNUICallback('streamer', function(data, cb)
    if not data.get and GetResourceState('te_hud') == 'started' then pcall(function() exports.te_hud:SetStreamerMode(data.state == true) end) end
    cb(streamer())
end)
