local blips = {}

local function createBlip(workshop)
    local blip = AddBlipForCoord(workshop.counter.x, workshop.counter.y, workshop.counter.z)

    SetBlipSprite(blip, Config.Blip.sprite)
    SetBlipColour(blip, Config.Blip.color)
    SetBlipScale(blip, Config.Blip.scale)
    SetBlipAsShortRange(blip, true)

    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(workshop.label)
    EndTextCommandSetBlipName(blip)

    return blip
end

local function createBlips()
    for id, workshop in pairs(Config.Workshops) do
        if workshop.showBlip and workshop.counter then
            blips[id] = createBlip(workshop)
        end
    end
end

local function removeBlips()
    for id, blip in pairs(blips) do
        RemoveBlip(blip)
        blips[id] = nil
    end
end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    createBlips()
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    removeBlips()
    Target.removeAll()
end)
