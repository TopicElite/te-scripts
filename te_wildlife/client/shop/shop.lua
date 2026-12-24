-- Game dealer: ped at the ranger station, only stands while somebody is near.
-- With Config.Shop.access = 'ranger' talking and blip only for ranger jobs, otherwise for everybody.
-- The server decides.

local cfg = Config.Shop
local ped

local function visible()
    return cfg.access ~= 'ranger' or FW.IsRanger()
end

local function open()
    local data = TE.callback.await('te_wildlife:shop:open')
    if not data or not data.ok then return NotifyReason(data) end

    Nui.Open('shop', data)
end

local function spawnPed()
    if ped and DoesEntityExist(ped) then return end

    local model = joaat(cfg.ped.model)
    if not TE.requestModel(model, 10000) then return end

    local c = cfg.ped.coords
    ped = CreatePed(4, model, c.x, c.y, c.z - 1.0, c.w, false, true)
    SetModelAsNoLongerNeeded(model)

    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    if cfg.ped.scenario then TaskStartScenarioInPlace(ped, cfg.ped.scenario, 0, true) end

    exports.te_bridge:addTargetEntity(ped, {
        {
            name        = 'te_wildlife_shop',
            icon        = 'fas fa-store',
            label       = TE.locale('target_shop'),
            distance    = 2.5,
            canInteract = visible,
            onSelect    = open,
        },
    })
end

local function removePed()
    if ped and DoesEntityExist(ped) then
        exports.te_bridge:removeTargetEntity(ped)
        DeleteEntity(ped)
    end
    ped = nil
end

NearPoint(cfg.ped.coords.xyz, 60.0, spawnPed, removePed)

-- The blip depends on the job: follows te_bridge's job events, with a rare recheck against a missed one.
local blip

local function updateBlip()
    local want = cfg.blip.enabled and visible()

    if want and not blip then
        local c = cfg.ped.coords
        blip = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(blip, cfg.blip.sprite)
        SetBlipColour(blip, cfg.blip.colour)
        SetBlipScale(blip, cfg.blip.scale)
        SetBlipAsShortRange(blip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentSubstringPlayerName(cfg.blip.label)
        EndTextCommandSetBlipName(blip)
    elseif not want and blip then
        RemoveBlip(blip)
        blip = nil
    end
end

-- After the cache of TE handled the event (imports/lib.lua registers its handler first; next tick to be sure).
local function updateBlipSoon() SetTimeout(0, updateBlip) end
AddEventHandler('te_bridge:jobChanged', updateBlipSoon)
AddEventHandler('te_bridge:playerLoaded', updateBlipSoon)
AddEventHandler('te_bridge:playerUnloaded', updateBlipSoon)

CreateThread(function()
    TE.waitForBridge()
    while true do
        updateBlip()
        Wait(60000)
    end
end)

Nui.Handle('shop:buy', function(data)
    return TE.callback.await('te_wildlife:shop:buy', data.cart or {}, data.account)
end)

Nui.Handle('shop:sell', function(data)
    return TE.callback.await('te_wildlife:shop:sell', data.items or {})
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then removePed() end
end)
