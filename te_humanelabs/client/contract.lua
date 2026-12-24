-- Contact and buyer. Both only stand while somebody is near.

local npcs = {
    {
        cfg    = Config.Contract,
        target = { name = 'te_humanelabs:contract', label = TE.locale('target_contract'), icon = 'fa-solid fa-flask' },
        open   = function()
            local answer = TE.callback.await('te_humanelabs:contract:open')
            if not answer or not answer.ok then return NotifyReason(answer) end
            Nui.Open('contract', answer)
        end,
    },
    {
        cfg    = Config.Buyer,
        target = { name = 'te_humanelabs:buyer', label = TE.locale('target_buyer'), icon = 'fa-solid fa-sack-dollar' },
        open   = function()
            local answer = TE.callback.await('te_humanelabs:buyer:open')
            if not answer or not answer.ok then return NotifyReason(answer) end
            Nui.Open('buyer', answer)
        end,
    },
}

local function remove(npc)
    if npc.ped and DoesEntityExist(npc.ped) then
        exports.te_bridge:removeTargetEntity(npc.ped)
        DeleteEntity(npc.ped)
    end
    npc.ped = nil
end

local function place(npc)
    local p = npc.cfg.place
    local model = TE.requestModel(npc.cfg.ped.model)
    if not model then return end

    local ped = CreatePed(4, model, p.x, p.y, p.z - 1.0, p.w, false, true)
    SetModelAsNoLongerNeeded(model)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    FreezeEntityPosition(ped, true)
    if npc.cfg.ped.scenario then TaskStartScenarioInPlace(ped, npc.cfg.ped.scenario, 0, true) end

    exports.te_bridge:addTargetEntity(ped, {
        {
            name     = npc.target.name,
            label    = npc.target.label,
            icon     = npc.target.icon,
            distance = 2.5,
            onSelect = npc.open,
        },
    })

    npc.ped = ped
end

CreateThread(function()
    TE.waitForBridge()
    while true do
        local pos = GetEntityCoords(PlayerPedId())

        for _, npc in ipairs(npcs) do
            local near = #(pos - npc.cfg.place.xyz) < 80.0
            if near and not npc.ped then place(npc) elseif not near and npc.ped then remove(npc) end
        end

        Wait(3000)
    end
end)

Nui.Handle('contract:buy', function()
    local answer = TE.callback.await('te_humanelabs:contract:buy')
    if answer and answer.ok then
        SetNewWaypoint(Config.Lab.center.x, Config.Lab.center.y)
    end
    return answer
end)

Nui.Handle('buyer:sell', function()
    return TE.callback.await('te_humanelabs:buyer:sell')
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, npc in ipairs(npcs) do remove(npc) end
end)
