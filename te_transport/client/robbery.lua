-- Robbing a transport on the client: thermite and C4 at the rear doors, props and particles, loot.
-- Target options, progress bars and the item check go through te_bridge.

local bridge = exports.te_bridge
local locale = TE.locale

-- What the server says about the charges of each van (state bags te_transport_thermite, te_transport_c4):
-- Charges[kind][vehNetId] = { defusable, prop?, entity? }. After the window the charge runs on but cannot be removed.
local Charges = { thermite = {}, c4 = {} }
local ThermiteFx = {} ---@type table<number, number>
local LootProps = {} ---@type table<number, table<string, number>> vehNetId -> lootId -> entity

local CHARGE_DICT = 'anim@heists@ornate_bank@thermal_charge'

---@param vehNetId number
local function StopThermiteFx(vehNetId)
    local fx = ThermiteFx[vehNetId]
    if fx then
        StopParticleFxLooped(fx, false)
        ThermiteFx[vehNetId] = nil
    end
end

---@param asset string
---@return boolean
local function ensurePtfx(asset)
    if HasNamedPtfxAssetLoaded(asset) then return true end
    RequestNamedPtfxAsset(asset)
    local t = 0
    while not HasNamedPtfxAssetLoaded(asset) and t < 1500 do
        Wait(10); t = t + 10
    end
    return HasNamedPtfxAssetLoaded(asset)
end

---@param model string
---@param coords vector3
---@param snapToGround boolean? default true
---@param freeze boolean? default true; false when the prop is attached to a moving entity afterwards
---                       (a frozen prop does not follow its attach parent reliably)
---@return number
local function SpawnLocalProp(model, coords, snapToGround, freeze)
    local hash = TE.requestModel(model)

    local z = coords.z
    if snapToGround ~= false then
        -- Only for the loot piles scattered around the vehicle: their height comes from the vehicle
        -- pivot. Thermite and C4 sit at the real door bones and must not be pulled to the ground.
        local found, groundZ = GetGroundZFor_3dCoord(coords.x, coords.y, coords.z + 5.0, false)
        z = found and groundZ or coords.z
    end

    local prop = CreateObject(hash, coords.x, coords.y, z, false, false, false)
    -- Keep the collision: target scripts aim with a camera ray that only hits collision shapes.
    SetEntityCollision(prop, true, true)
    FreezeEntityPosition(prop, freeze ~= false)
    return prop
end

---@param entity number
local function DeleteLocalProp(entity)
    if entity and DoesEntityExist(entity) then
        bridge:removeTargetEntity(entity)
        DeleteObject(entity)
    end
end

-- The two rear doors (client/stations.lua uses the same bones).
local DOOR_DSIDE_R = { bone = 'door_dside_r', index = 2 }
local DOOR_PSIDE_R = { bone = 'door_pside_r', index = 3 }

---@param vehicle number
---@param boneName string
---@return vector3?
local function GetDoorBoneCoords(vehicle, boneName)
    local boneIdx = GetEntityBoneIndexByName(vehicle, boneName)
    if boneIdx and boneIdx ~= -1 then
        return GetWorldPositionOfEntityBone(vehicle, boneIdx)
    end
    return nil
end

--- The middle between the two rear doors, where the charge sits.
---@param vehicle number
---@return vector3
local function GetDoorCoords(vehicle)
    local a = GetDoorBoneCoords(vehicle, DOOR_DSIDE_R.bone)
    local b = GetDoorBoneCoords(vehicle, DOOR_PSIDE_R.bone)
    local mid = (a and b) and (a + b) / 2.0 or (a or b)
    if not mid then
        return GetOffsetFromEntityInWorldCoords(vehicle, 0.0, -3.0, 0.2)
    end

    local backOffset = GetOffsetFromEntityInWorldCoords(vehicle, 0.0, 0.0, 0.0) - GetEntityCoords(vehicle)
    return mid + backOffset
end

-- Breaks both rear doors off and gives EACH door a push of its own at its hinge. One weak blast in
-- the middle was too weak at either door; they only fell off once the van drove away.
---@param vehicle number
local function BlowDoorsOff(vehicle)
    SetVehicleDoorBroken(vehicle, DOOR_DSIDE_R.index, false)
    SetVehicleDoorBroken(vehicle, DOOR_PSIDE_R.index, false)

    for _, door in ipairs({ DOOR_DSIDE_R, DOOR_PSIDE_R }) do
        local c = GetDoorBoneCoords(vehicle, door.bone)
        if c then
            AddExplosion(c.x, c.y, c.z, 2 --[[EXPLOSION_GRENADE]], 1.2, false, true, 1.0)
        end
    end
end

--- Asks the server for one step of attaching a charge; tells the player why not. → true when it agreed
---@param step 'startCharge'|'finishCharge'
---@param vehNetId number
---@param kind 'thermite'|'c4'
---@return boolean
local function ChargeStep(step, vehNetId, kind)
    local result = TE.callback.await('te_transport:server:' .. step, vehNetId, kind)
    if result and result.ok then return true end
    Notify(locale(result and result.reason or 'charge_failed'), 'error')
    return false
end

---@param vehNetId number
local function DoThermite(vehNetId)
    if not ChargeStep('startCharge', vehNetId, 'thermite') then return end

    -- Load the particles during the placing animation already, not after the server confirmed.
    CreateThread(function() ensurePtfx('scr_ornate_heist') end)

    local finished = bridge:progress({
        duration = Config.Thermite.placeWait,
        label = locale('target_place_thermite'),
        canCancel = true,
        disable = { move = true, car = true, combat = true },
        anim = { dict = CHARGE_DICT, clip = 'thermal_charge', flag = 0 },
    })
    if not finished then return end

    ChargeStep('finishCharge', vehNetId, 'thermite')
end

---@param vehNetId number
local function DoC4(vehNetId)
    if not ChargeStep('startCharge', vehNetId, 'c4') then return end

    -- Cannot be cancelled and the player is frozen: disable.move only blocks input, the freeze also
    -- protects against being pushed away.
    local ped = PlayerPedId()
    FreezeEntityPosition(ped, true)
    local finished = bridge:progress({
        duration = Config.C4.placeDuration,
        label = locale('target_place_c4'),
        canCancel = false,
        disable = { move = true, car = true, combat = true },
        anim = { dict = CHARGE_DICT, clip = 'thermal_charge', flag = 0 },
    })
    FreezeEntityPosition(ped, false)

    -- Dying or leaving ends the bar with false; the charge must not go live then.
    if not finished then return end

    ChargeStep('finishCharge', vehNetId, 'c4')
end

---@param vehNetId number
---@param lootId string
---@param coords vector3
local function SetupLootTarget(vehNetId, lootId, coords)
    local prop = SpawnLocalProp(Config.LootPropModel, coords)
    LootProps[vehNetId] = LootProps[vehNetId] or {}
    LootProps[vehNetId][lootId] = prop

    bridge:addTargetEntity(prop, {
        {
            name = ('te_transport_loot_%s'):format(lootId),
            icon = 'fa-solid fa-sack-dollar',
            label = locale('target_collect_loot'),
            distance = 1.5,
            onSelect = function()
                local result = TE.callback.await('te_transport:server:tryCollectLoot', vehNetId, lootId)
                if not result or not result.ok then
                    Notify(locale(result and result.reason or 'no_permission'), 'error')
                    return
                end
                Notify(result.secured and locale('loot_secured') or locale('loot_picked_up'), 'success')
            end,
        },
    })
end

-- Asked while the player stands at the van and answered from memory: an item bought meanwhile appears by itself.
local CHARGE_CHECK_MS = 3000
local carried = { at = -CHARGE_CHECK_MS, has = {} }

--- May the option to attach this charge be shown? Not to the company of the van and not without the item; the server
--- checks the item again.
---@param kind 'thermite'|'c4'
---@return boolean
local function MayAttach(kind)
    local job = TE.getJob()
    if job and job.name == Config.Job.Name then return false end

    local now = GetGameTimer()
    if now - carried.at >= CHARGE_CHECK_MS then
        carried.at = now
        CreateThread(function() carried.has = TE.callback.await('te_transport:server:charges') or {} end)
    end
    return carried.has[kind] == true
end

-- The options live on the vehicle itself, for EVERY client that sees it (attackers, security,
-- bystanders). The server checks job and rank again on every action.
AddVehicleOptions(function(vehNetId)
    return {
        {
            name = 'te_transport_place_thermite',
            icon = 'fa-solid fa-fire',
            label = locale('target_place_thermite'),
            distance = 2.0,
            canInteract = function() return not Charges.thermite[vehNetId] and MayAttach('thermite') end,
            onSelect = function() DoThermite(vehNetId) end,
        },
        {
            name = 'te_transport_remove_thermite',
            icon = 'fa-solid fa-fire-extinguisher',
            label = locale('target_remove_thermite'),
            distance = 2.0,
            canInteract = function()
                local charge = Charges.thermite[vehNetId]
                return charge ~= nil and charge.defusable and IsSecurityClient()
            end,
            onSelect = function() TriggerServerEvent('te_transport:server:removeThermite', vehNetId) end,
        },
        {
            name = 'te_transport_place_c4',
            icon = 'fa-solid fa-bomb',
            label = locale('target_place_c4'),
            distance = 2.0,
            canInteract = function() return not Charges.c4[vehNetId] and MayAttach('c4') end,
            onSelect = function() DoC4(vehNetId) end,
        },
        {
            name = 'te_transport_defuse_c4',
            icon = 'fa-solid fa-scissors',
            label = locale('target_defuse_c4'),
            distance = 2.0,
            canInteract = function()
                local charge = Charges.c4[vehNetId]
                return charge ~= nil and charge.defusable and IsSecurityClient()
            end,
            onSelect = function() TriggerServerEvent('te_transport:server:defuseC4', vehNetId) end,
        },
    }
end)

---@param vehNetId number
---@param kind 'thermite'|'c4'
local function RemoveCharge(vehNetId, kind)
    local charge = Charges[kind][vehNetId]
    Charges[kind][vehNetId] = nil
    if charge then DeleteLocalProp(charge.prop) end
    if kind == 'thermite' then StopThermiteFx(vehNetId) end
end

---@param vehNetId number
---@param prop number
---@param charge table
local function StartThermiteFx(vehNetId, prop, charge)
    if not ensurePtfx('scr_ornate_heist') then return end

    -- Keep the retry window small (about 2.5 s at most): the asset was loaded during the placing
    -- animation already, and the prop may go while this still tries.
    Wait(200)
    for _ = 1, 10 do
        if Charges.thermite[vehNetId] ~= charge or not DoesEntityExist(prop) then return end
        UseParticleFxAssetNextCall('scr_ornate_heist')
        local fx = StartParticleFxLoopedOnEntity('scr_heist_ornate_thermal_burn', prop, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, false, false, false)
        -- 0 is truthy in Lua: without the comparison StopThermiteFx would treat handle 0 as running.
        if fx and fx ~= 0 then
            ThermiteFx[vehNetId] = fx
            return
        end
        Wait(300)
    end
end

-- The prop sits on the doors of the van THIS client sees and moves with it; the server sends no position.
---@param vehNetId number
---@param kind 'thermite'|'c4'
---@param entity number
---@param charge table
local function ShowCharge(vehNetId, kind, entity, charge)
    CreateThread(function()
        local coords = GetDoorCoords(entity)
        local prop = SpawnLocalProp('hei_prop_heist_thermite', coords, false, false)
        if Charges[kind][vehNetId] ~= charge or not DoesEntityExist(entity) then return DeleteLocalProp(prop) end
        charge.prop = prop

        local offset = GetOffsetFromEntityGivenWorldCoords(entity, coords.x, coords.y, coords.z)
        -- xRot 90: the long side lies flat on the door; zRot 12: slightly tilted, "stuck on by hand".
        AttachEntityToEntity(prop, entity, -1, offset.x, offset.y, offset.z, 90.0, 0.0, 12.0, false, false, false, false, 2, true)
        if kind == 'thermite' then StartThermiteFx(vehNetId, prop, charge) end
    end)
end

-- State bags instead of events: an event to everybody only reaches clients that listen right now; whoever arrives
-- while a charge runs, or streams the van in later, would neither see it nor could take it off.
for kind in pairs(Charges) do
    AddStateBagChangeHandler('te_transport_' .. kind, '', function(bagName, _, value)
        local entity = GetEntityFromStateBagName(bagName)
        if entity == 0 or not DoesEntityExist(entity) then return end
        local vehNetId = NetworkGetNetworkIdFromEntity(entity)

        if type(value) ~= 'table' or not value.active then return RemoveCharge(vehNetId, kind) end

        -- The server writes the bag again when the window closes; the van may also have streamed out and in, then the
        -- old prop hangs on nothing.
        local charge = Charges[kind][vehNetId]
        if charge and charge.entity == entity then
            charge.defusable = value.defusable ~= false
            return
        end
        RemoveCharge(vehNetId, kind)
        charge = { defusable = value.defusable ~= false, entity = entity }
        Charges[kind][vehNetId] = charge
        ShowCharge(vehNetId, kind, entity, charge)
    end)
end

-- Only a message; the cleanup runs in the state bag handler once the server clears the bag.
RegisterNetEvent('te_transport:client:chargeRemoved', function(_, message)
    Notify(locale(message), 'inform')
end)

-- The blast is where the van is on this client; whoever does not see the van has nothing to see.
RegisterNetEvent('te_transport:client:c4Exploded', function(vehNetId)
    if not NetworkDoesNetworkIdExist(vehNetId) then return end
    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    if vehicle == 0 or not DoesEntityExist(vehicle) then return end
    local coords = GetDoorCoords(vehicle)
    AddExplosion(coords.x, coords.y, coords.z, 2 --[[EXPLOSION_GRENADE]], 0.5, true, false, 1.0)
end)

RegisterNetEvent('te_transport:client:vehicleBreached', function(vehNetId, _, lootProps)
    -- The server clears the bags before this event (BreachVehicle); this only covers both arriving the other way round.
    for kind in pairs(Charges) do RemoveCharge(vehNetId, kind) end

    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    if DoesEntityExist(vehicle) then
        BlowDoorsOff(vehicle)
    end

    Notify(locale('door_open'), 'error')

    for lootId, loot in pairs(lootProps) do
        SetupLootTarget(vehNetId, lootId, loot.coords)
    end
end)

RegisterNetEvent('te_transport:client:lootTaken', function(vehNetId, lootId)
    local props = LootProps[vehNetId]
    if not props or not props[lootId] then return end
    DeleteLocalProp(props[lootId])
    props[lootId] = nil
end)

-- On a restart props and particle loops would stay behind (the state bag handler does not fire again,
-- the value on the server does not change); the particle asset is released as well.
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    for kind, list in pairs(Charges) do
        for vehNetId in pairs(list) do RemoveCharge(vehNetId, kind) end
    end
    for _, lootByVeh in pairs(LootProps) do
        for _, prop in pairs(lootByVeh) do
            DeleteLocalProp(prop)
        end
    end

    RemoveNamedPtfxAsset('scr_ornate_heist')
end)
