-- Killed animals in the target: gut (everybody), inspect and remove (rangers).

local GUT_DICT = 'amb@medic@standing@kneel@base'
local GUT_CLIP = 'base'

local busy = false

local function carcass(entity)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    local ok, state = pcall(function() return Entity(entity).state.teWildlife end)
    if not ok or type(state) ~= 'table' or not state.dead then return nil end

    return state
end

local function netIdOf(entity)
    if not NetworkGetEntityIsNetworked(entity) then return nil end
    return NetworkGetNetworkIdFromEntity(entity)
end

local function gut(entity)
    if busy then return end

    local netId = netIdOf(entity)
    if not netId then return Notify(TE.locale('gut_gone'), 'error') end

    busy = true

    local start = TE.callback.await('te_wildlife:gut:start', netId)
    if not start or not start.ok then
        busy = false
        return NotifyReason(start)
    end

    TaskTurnPedToFaceEntity(PlayerPedId(), entity, 800)
    Wait(800)

    local done = exports.te_bridge:progress({
        duration  = start.duration,
        label     = TE.locale('gut_progress', start.label),
        canCancel = true,
        disable   = { move = true, car = true, combat = true },
        anim      = { dict = GUT_DICT, clip = GUT_CLIP, flag = 1 },
    })

    if not done then
        TE.callback.await('te_wildlife:gut:cancel', netId)
        busy = false
        return Notify(TE.locale('gut_cancelled'), 'info')
    end

    local result = TE.callback.await('te_wildlife:gut:finish', netId)
    busy = false

    if not result or not result.ok then return NotifyReason(result) end

    if #(result.loot or {}) == 0 and not result.dropped then
        return Notify(TE.locale('gut_nothing'), 'info')
    end

    for _, entry in ipairs(result.loot or {}) do
        Notify(TE.locale('gut_loot', entry.amount, entry.label), 'success')
    end

    if result.dropped then Notify(TE.locale('gut_dropped'), 'warn') end
end

local function inspect(entity)
    local netId = netIdOf(entity)
    if not netId then return Notify(TE.locale('gut_gone'), 'error') end

    local result = TE.callback.await('te_wildlife:carcass:inspect', netId)
    if not result or not result.ok then return NotifyReason(result) end

    Nui.Open('findings', result)
end

local function remove(entity)
    local netId = netIdOf(entity)
    if not netId then return Notify(TE.locale('gut_gone'), 'error') end

    local result = TE.callback.await('te_wildlife:carcass:remove', netId)
    if not result or not result.ok then return NotifyReason(result) end

    Notify(TE.locale('remove_done'), 'success')
end

local models = {}
for _, species in pairs(Config.Animals) do
    for _, hash in ipairs(species.hashes) do models[#models + 1] = hash end
end

CreateThread(function()
    TE.waitForBridge()
    exports.te_bridge:addTargetModels('carcass', models, {
        {
            name        = 'te_wildlife_gut',
            icon        = 'fas fa-drumstick-bite',
            label       = TE.locale('target_gut'),
            distance    = Config.Hunting.gutDistance,
            canInteract = function(entity)
                local state = carcass(entity)
                return state ~= nil and state.kind == 'hunted' and not state.gutted and not busy
            end,
            onSelect    = gut,
        },
        {
            name        = 'te_wildlife_inspect',
            icon        = 'fas fa-magnifying-glass',
            label       = TE.locale('target_inspect'),
            distance    = 3.0,
            canInteract = function(entity)
                return FW.IsRanger() and carcass(entity) ~= nil
            end,
            onSelect    = inspect,
        },
        {
            name        = 'te_wildlife_remove',
            icon        = 'fas fa-trash-can',
            label       = TE.locale('target_remove'),
            distance    = 3.0,
            canInteract = function(entity)
                return FW.IsRanger() and carcass(entity) ~= nil
            end,
            onSelect    = remove,
        },
    })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    exports.te_bridge:removeTargetModels('carcass')
end)
