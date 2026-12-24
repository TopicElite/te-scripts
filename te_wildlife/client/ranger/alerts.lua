-- Alerts for rangers: a message and a circle on the map.

local active = {}

local function clear(entry)
    for _, blip in ipairs(entry) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
end

RegisterNetEvent('te_wildlife:alert', function(alert)
    if type(alert) ~= 'table' or type(alert.coords) ~= 'table' then return end

    local c = alert.coords
    local blips = {}

    if (alert.radius or 0) > 0 then
        local area = AddBlipForRadius(c.x, c.y, c.z, alert.radius + 0.0)
        SetBlipColour(area, alert.colour or 1)
        SetBlipAlpha(area, 90)
        SetBlipFlashes(area, true)
        blips[#blips + 1] = area
    end

    local point = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(point, 141)
    SetBlipColour(point, alert.colour or 1)
    SetBlipScale(point, 0.9)
    SetBlipAsShortRange(point, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(alert.title)
    EndTextCommandSetBlipName(point)
    blips[#blips + 1] = point

    active[alert.id] = blips

    PlaySoundFrontend(-1, 'Event_Message_Purple', 'GTAO_FM_Events_Soundset', false)
    Notify(('%s · %s'):format(alert.text, alert.area), alert.kind == 'poaching' and 'warn' or 'info', alert.title)

    SetTimeout((alert.blipTime or 180) * 1000, function()
        if active[alert.id] then
            clear(active[alert.id])
            active[alert.id] = nil
        end
    end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, blips in pairs(active) do clear(blips) end
end)
