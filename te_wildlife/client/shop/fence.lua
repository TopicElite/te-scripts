-- Fence: ped in the woods, without blip. Only stands while somebody is near.

local cfg = Config.Fence
local ped

local function open()
    local data = TE.callback.await('te_wildlife:fence:open')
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
            name     = 'te_wildlife_fence',
            icon     = 'fas fa-sack-dollar',
            label    = TE.locale('target_fence'),
            distance = 2.5,
            onSelect = open,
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

Nui.Handle('fence:sell', function(data)
    return TE.callback.await('te_wildlife:fence:sell', data.items or {})
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then removePed() end
end)
