-- Loot: crate stacks as props, carrying and loading, lockers, cold room.

local busy = false
local carrying = nil   -- { goods, label, prop }

local function guard(fn)
    return function(...)
        if busy then return Notify(TE.locale('busy'), 'error') end
        busy = true
        local ok, err = pcall(fn, ...)
        busy = false
        if not ok then print(('^1[te_humanelabs] %s^7'):format(tostring(err))) end
    end
end

local function breached()
    return Lab.State().phase == 'breached'
end

-- ---------------------------------------------------------------- Carrying

local CARRY_DICT = 'anim@heists@box_carry@'
local CARRY_CLIP = 'idle'

local function stopCarry(silent)
    if not carrying then return end

    local ped = PlayerPedId()
    if carrying.prop and DoesEntityExist(carrying.prop) then DeleteEntity(carrying.prop) end
    StopAnimTask(ped, CARRY_DICT, CARRY_CLIP, 1.0)
    ClearPedSecondaryTask(ped)

    carrying = nil
    if not silent then TriggerServerEvent('te_humanelabs:crate:drop') end
end

local function startCarry(goods, label)
    local ped = PlayerPedId()
    local cfg = Config.Crates.carry

    local model = TE.requestModel(cfg.prop)
    local prop
    if model then
        prop = CreateObject(model, GetEntityCoords(ped), true, true, false)
        SetModelAsNoLongerNeeded(model)
        AttachEntityToEntity(prop, ped, GetPedBoneIndex(ped, cfg.bone),
            cfg.offset.x, cfg.offset.y, cfg.offset.z, cfg.rot.x, cfg.rot.y, cfg.rot.z,
            true, true, false, true, 1, true)
    end

    carrying = { goods = goods, label = label, prop = prop }

    CreateThread(function()
        while carrying do
            local p = PlayerPedId()

            -- Who dies or gets into a vehicle drops the crate.
            if IsEntityDead(p) or IsPedInAnyVehicle(p, true) then
                stopCarry(false)
                break
            end

            if not IsEntityPlayingAnim(p, CARRY_DICT, CARRY_CLIP, 3) then PlayAnim(CARRY_DICT, CARRY_CLIP, 49) end
            DisableControlAction(0, 21, true)   -- sprint
            DisableControlAction(0, 22, true)   -- jump
            DisableControlAction(0, 24, true)   -- shoot
            DisableControlAction(0, 25, true)   -- aim
            Wait(0)
        end
    end)
end

RegisterNetEvent('te_humanelabs:drop', function() stopCarry(true) end)

-- ---------------------------------------------------------------- Crate stacks

local stacks = {}   -- index -> prop

local function clearStacks()
    for index, prop in pairs(stacks) do
        if DoesEntityExist(prop) then
            exports.te_bridge:removeTargetEntity(prop)
            DeleteEntity(prop)
        end
        stacks[index] = nil
    end
end

local takeCrate = guard(function(index)
    if carrying then return Notify(TE.locale('carrying'), 'error') end

    local answer = TE.callback.await('te_humanelabs:crate:begin', index)
    if not answer or not answer.ok then return NotifyReason(answer) end

    if not Progress(answer.ms, TE.locale('crate_progress'), { dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1 }) then return end

    local done = TE.callback.await('te_humanelabs:crate:finish', index)
    if not done or not done.ok then return NotifyReason(done) end

    startCarry(done.goods, done.label)
end)

local function placeStack(index, crate)
    local model = TE.requestModel(Config.Crates.prop)
    if not model then return end

    local c = crate.coords
    local prop = CreateObject(model, c.x, c.y, c.z - 1.0, false, false, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityHeading(prop, c.w)
    PlaceObjectOnGroundProperly(prop)
    FreezeEntityPosition(prop, true)

    exports.te_bridge:addTargetEntity(prop, {
        {
            name        = 'te_humanelabs:crate',
            label       = TE.locale('target_crate') .. ': ' .. Config.Goods[crate.goods].label,
            icon        = 'fa-solid fa-box',
            distance    = 2.2,
            canInteract = function() return breached() and not carrying end,
            onSelect    = function() takeCrate(index) end,
        },
    })

    stacks[index] = prop
end

-- A stack stands while it holds something and you are on the site. If a run is already going
-- (waiting for a model to load), the next call only notes that it has to run once more:
-- otherwise a stack would stand twice.
local refreshing, again = false, false

local function refreshStacks()
    if refreshing then again = true return end
    refreshing = true

    repeat
        again = false
        if not Lab.inside or not breached() then
            clearStacks()
        else
            local loot = Lab.Loot()
            for index, crate in ipairs(Config.Crates.list) do
                local left = loot.crates and loot.crates[index] or 0

                if left > 0 and not stacks[index] then
                    placeStack(index, crate)
                elseif left <= 0 and stacks[index] then
                    exports.te_bridge:removeTargetEntity(stacks[index])
                    DeleteEntity(stacks[index])
                    stacks[index] = nil
                end
            end
        end
    until not again

    refreshing = false
end

AddStateBagChangeHandler('teHumaneLabsLoot', 'global', function()
    SetTimeout(0, function() CreateThread(refreshStacks) end)
end)
AddStateBagChangeHandler('teHumaneLabs', 'global', function()
    SetTimeout(0, function() CreateThread(refreshStacks) end)
end)
AddEventHandler('te_humanelabs:zone', function() CreateThread(refreshStacks) end)

-- ---------------------------------------------------------------- Loading

local loadCrate = guard(function(vehicle)
    if not carrying then return end

    SetVehicleDoorOpen(vehicle, 5, false, false)
    local ok = Progress(Config.Crates.load, TE.locale('load_progress'))
    SetVehicleDoorShut(vehicle, 5, false)
    if not ok then return end

    local answer = TE.callback.await('te_humanelabs:crate:load', NetworkGetNetworkIdFromEntity(vehicle))
    if not answer or not answer.ok then return NotifyReason(answer) end

    stopCarry(true)
    Notify(answer.message, 'success')
end)

-- ---------------------------------------------------------------- Lockers and cold room

local searchLocker = guard(function(index)
    local answer = TE.callback.await('te_humanelabs:locker:begin', index)
    if not answer or not answer.ok then return NotifyReason(answer) end

    if not Progress(answer.ms, TE.locale('locker_progress'), { dict = 'amb@prop_human_bum_bin@base', clip = 'base', flag = 1 }) then return end

    local done = TE.callback.await('te_humanelabs:locker:finish', index)
    if done and done.ok then Notify(done.message, 'success') else NotifyReason(done) end
end)

local openVault = guard(function()
    local answer = TE.callback.await('te_humanelabs:vault:begin')
    if not answer or not answer.ok then return NotifyReason(answer) end

    local result = Games.Play(answer.round, {
        title  = TE.locale('game_vault'),
        anchor = Config.Vault.spot,
        leash  = 4.0,
        anim   = { dict = 'anim@heists@prison_heiststation@cop_reactions', clip = 'cop_b_idle', flag = 1 },
    })
    if result.why == 'silent' and not Games.Available() then return Notify(TE.locale('no_hud'), 'error') end

    local done = TE.callback.await('te_humanelabs:vault:finish', answer.round.id, result)
    if done and done.ok then Notify(done.message, 'success') else NotifyReason(done) end
end)

CreateThread(function()
    TE.waitForBridge()
    for index, locker in ipairs(Config.Lockers.list) do
        exports.te_bridge:addTargetPoint('te_humanelabs:locker' .. index, locker.coords, { {
                name = 'te_humanelabs:locker' .. index, label = TE.locale('target_locker'), icon = 'fa-solid fa-box-archive',
                distance = 2.0,
                canInteract = function()
                    local loot = Lab.Loot()
                    return breached() and not carrying and (loot.lockers and loot.lockers[index] or 0) > 0
                end,
                onSelect = function() searchLocker(index) end,
            } })
    end

    exports.te_bridge:addTargetPoint('te_humanelabs:vault', Config.Vault.spot, { {
            name = 'te_humanelabs:vault', label = TE.locale('target_vault'), icon = 'fa-solid fa-snowflake',
            distance = 2.0,
            canInteract = function() return breached() and not carrying and Lab.Loot().vault == true end,
            onSelect = function() openVault() end,
        } })

    exports.te_bridge:addTargetVehicles('load', {
        {
            name        = 'te_humanelabs:load',
            label       = TE.locale('target_load'),
            icon        = 'fa-solid fa-truck-ramp-box',
            distance    = 2.5,
            bones       = { 'boot', 'door_dside_r', 'door_pside_r' },
            canInteract = function() return carrying ~= nil and not busy end,
            onSelect    = function(vehicle) loadCrate(vehicle) end,
        },
    })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    stopCarry(true)
    clearStacks()
    exports.te_bridge:removeTargetVehicles('load')
end)
