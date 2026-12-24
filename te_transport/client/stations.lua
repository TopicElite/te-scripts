-- Loading stations and the trunk: carrying cases, putting them in and taking them out again.

local bridge = exports.te_bridge
local locale = TE.locale

-- Global: the case in the hands of this player, { netId = van, point = its bank, prop }. Only the picture of the
-- server's state (session.case): it goes when the server says so, never by itself.
---@type table?
CarriedCase = nil

-- One handed carrying pose with a case prop on the right hand (bone 28422, PH_R_Hand).
local CARRY_ANIM_DICT = 'move_weapon@jerrycan@generic'
local CARRY_ANIM_NAME = 'idle'
local CARRY_PROP_MODEL = 'prop_security_case_01'
local CARRY_BONE = 28422
local CARRY_PROP_OFFSET = { x = 0.1, y = 0.0, z = 0.0 }
local CARRY_PROP_ROTATION = { x = 90.0, y = -90.0, z = 0.0 }

-- Rummaging in the trunk, the same animation inventories use for an open trunk.
local TRUNK_RUMMAGE_ANIM_DICT = 'anim@heists@prison_heiststation@cop_reactions'
local TRUNK_RUMMAGE_ANIM_NAME = 'cop_b_idle'
local TRUNK_DOOR_DSIDE_R = 2
local TRUNK_DOOR_PSIDE_R = 3

-- Opens both rear doors, rummages for 3 to 5 seconds and shuts them again. Blocks (Wait): target
-- callbacks run in a thread of their own.
local function PlayTrunkRummage(vehicle)
    TE.requestAnimDict(TRUNK_RUMMAGE_ANIM_DICT)

    SetVehicleDoorOpen(vehicle, TRUNK_DOOR_DSIDE_R, false, false)
    SetVehicleDoorOpen(vehicle, TRUNK_DOOR_PSIDE_R, false, false)

    local ped = PlayerPedId()
    TaskPlayAnim(ped, TRUNK_RUMMAGE_ANIM_DICT, TRUNK_RUMMAGE_ANIM_NAME, 3.0, 3.0, -1, 49, 0.0, false, false, false)
    Wait(math.random(3000, 5000))
    ClearPedTasks(ped)

    SetVehicleDoorShut(vehicle, TRUNK_DOOR_DSIDE_R, false)
    SetVehicleDoorShut(vehicle, TRUNK_DOOR_PSIDE_R, false)
end

-- Entering a vehicle, a ragdoll or another animation ends the pose, and a streamed out prop is gone: both come back
-- as long as the case is in the hands.
local function ShowCase(case)
    local ped = PlayerPedId()
    if not IsEntityPlayingAnim(ped, CARRY_ANIM_DICT, CARRY_ANIM_NAME, 3) then
        TE.requestAnimDict(CARRY_ANIM_DICT)
        TaskPlayAnim(ped, CARRY_ANIM_DICT, CARRY_ANIM_NAME, 3.0, 3.0, -1, 49, 0, false, false, false)
    end
    if case.prop and DoesEntityExist(case.prop) and IsEntityAttachedToEntity(case.prop, ped) then return end
    if case.prop and DoesEntityExist(case.prop) then DeleteObject(case.prop) end

    local model = TE.requestModel(CARRY_PROP_MODEL)
    if not model or CarriedCase ~= case then return end
    local coords = GetOffsetFromEntityInWorldCoords(ped, 0.0, 0.0, -5.0)
    local prop = CreateObject(model, coords.x, coords.y, coords.z, true, true, false)
    SetModelAsNoLongerNeeded(model)
    SetEntityCollision(prop, false, false)
    AttachEntityToEntity(
        prop, ped, GetPedBoneIndex(ped, CARRY_BONE),
        CARRY_PROP_OFFSET.x, CARRY_PROP_OFFSET.y, CARRY_PROP_OFFSET.z,
        CARRY_PROP_ROTATION.x, CARRY_PROP_ROTATION.y, CARRY_PROP_ROTATION.z,
        false, false, false, false, 2, true
    )
    case.prop = prop
end

-- Runs only while a case is in the hands. The server watches death and distance itself; reporting death here catches a
-- framework that puts the player back up before the server looks.
local function WatchCase(case)
    CreateThread(function()
        local reported = false
        while CarriedCase == case do
            local ped = PlayerPedId()
            if IsEntityDead(ped) then
                if not reported then TriggerServerEvent('te_transport:server:dropCase') end
                reported = true
            else
                reported = false
                local van = NetworkDoesNetworkIdExist(case.netId) and NetworkGetEntityFromNetworkId(case.netId) or 0
                local inside = GetVehiclePedIsIn(ped, false)
                local entering = GetVehiclePedIsTryingToEnter(ped)
                local step = TransportCases.enter(van, inside, entering)
                if step == 'store' then
                    if not StoreCase(case.netId, 'case_stored_entering') and CarriedCase == case then
                        TaskLeaveVehicle(ped, inside, 0)
                        Wait(1500)
                    end
                elseif step == 'leave' then
                    TaskLeaveVehicle(ped, inside, 16)
                    Notify(locale('no_vehicle_with_case'), 'error')
                    Wait(1000)
                elseif step == 'refuse' then
                    ClearPedTasks(ped)
                    Notify(locale('no_vehicle_with_case'), 'error')
                elseif entering == 0 and not case.hidden and not IsPedRagdoll(ped) then
                    ShowCase(case)
                end
            end
            Wait(250)
        end
    end)
end

---@param netId number
---@param point string id of the bank the case belongs to
---@param hidden boolean? no picture until the caller clears case.hidden
---@return table case
local function AttachCase(netId, point, hidden)
    local case = { netId = netId, point = point, hidden = hidden }
    CarriedCase = case
    WatchCase(case)
    return case
end

-- Global: client/main.lua calls it at the handover to the bank employee.
function DetachCase()
    local case = CarriedCase
    CarriedCase = nil
    if case and case.prop and DoesEntityExist(case.prop) then
        SetEntityAsMissionEntity(case.prop, false, true)
        DeleteObject(case.prop)
    end
    StopAnimTask(PlayerPedId(), CARRY_ANIM_DICT, CARRY_ANIM_NAME, 3.0)
end

local storing = false

--- Puts the carried case into the trunk; the server decides. → true when it is in there
---@param netId number
---@param message string? locale key instead of the usual one
---@return boolean
function StoreCase(netId, message)
    if storing or not CarriedCase then return false end
    storing = true
    local result = TE.callback.await('te_transport:server:tryStoreCase', netId)
    storing = false
    if result and result.ok then
        if CarriedCase then DetachCase() end
        Notify(locale(message or 'case_deposited'), 'success')
        return true
    end
    -- the server knows of no case in these hands (an answer got lost): the picture follows
    if result and result.reason == 'no_case_carried' and CarriedCase then DetachCase() end
    Notify(locale(result and result.reason or 'no_permission'), 'error')
    return false
end

-- The hands had to let go; `reason` is the text that says where the case is now.
RegisterNetEvent('te_transport:client:caseReturned', function(reason)
    if CarriedCase then DetachCase() end
    Notify(locale(reason), 'info')
end)

--- A refused pick-up. When the server still has a case in these hands, it is shown again.
local function PickUpRefused(vehNetId, result)
    if result and result.holding and not CarriedCase then AttachCase(vehNetId, result.point) end
    Notify(locale(result and result.reason or 'no_permission'), 'error')
end

---@param vehNetId number
---@param station TransportStation
function TryLoadStation(vehNetId, station)
    if CarriedCase then
        Notify(locale('already_carrying'), 'error')
        return
    end

    local result = TE.callback.await('te_transport:server:tryLoadStation', vehNetId, station.id)

    if not result or not result.ok then
        PickUpRefused(vehNetId, result)
        return
    end

    if not result.loaded then
        Notify(locale('station_empty'), 'error')
        return
    end

    Notify(locale('station_loaded'), 'success')
    AttachCase(vehNetId, result.point)
end

-- The other way round at the destination: takes one of the earned cases out of the trunk to carry it
-- to the bank employee (DeliverTransport in client/main.lua).
---@param vehNetId number
function TryTakeCase(vehNetId)
    if CarriedCase then
        Notify(locale('already_carrying'), 'error')
        return
    end

    local result = TE.callback.await('te_transport:server:tryTakeCase', vehNetId)
    if not result or not result.ok then
        PickUpRefused(vehNetId, result)
        return
    end

    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    -- In the hands from now on, so a death or a robbery during the animation finds it; only the picture waits.
    local case = AttachCase(vehNetId, result.point, true)
    if DoesEntityExist(vehicle) then
        PlayTrunkRummage(vehicle)
    end
    case.hidden = nil
    if CarriedCase == case then Notify(locale('case_taken'), 'success') end
end

-- Stations are fixed points: created once when the resource starts (once te_bridge runs), not per
-- session. Whether the option shows depends on CurrentSession (every station stays reachable on any
-- route). The start value (level 0) is set by the server when the session starts.
CreateThread(function()
    TE.waitForBridge() -- addTargetPoint, see the delivery peds in client/main.lua
    for _, station in ipairs(Config.Stations) do
        bridge:addTargetPoint(('station_%s'):format(station.id), station.coords, {
            {
                name = ('te_transport_load_%s'):format(station.id),
                icon = 'fa-solid fa-box',
                label = locale('target_load_station'),
                distance = 2.0,
                canInteract = function()
                    return CurrentSession ~= nil and not CurrentSession.testMode
                        and not CurrentSession.visited[station.id] and not CurrentSession.returning
                end,
                onSelect = function()
                    TryLoadStation(CurrentSession.vehNetId, station)
                end,
            },
        })
    end
end)

-- While the rummaging runs (doors open, 3 to 5 s) neither trunk option may fire again.
local trunkBusy = false

AddVehicleOptions(function(vehNetId)
    return {
        {
            name = 'te_transport_deposit_trunk',
            icon = 'fa-solid fa-truck-ramp-box',
            label = locale('target_deposit_trunk'),
            -- Only at the two rear doors (ox_target): measured from the middle of this long truck the
            -- tailgate was often too far. The distance is generous in case the bones are named otherwise.
            bones = { 'door_dside_r', 'door_pside_r' },
            distance = 4.0,
            canInteract = function(entity)
                return not trunkBusy and TransportCases.mayStore(TourOf(entity), CarriedCase, vehNetId)
            end,
            onSelect = function(entity)
                trunkBusy = true
                if StoreCase(vehNetId) and DoesEntityExist(entity) then PlayTrunkRummage(entity) end
                trunkBusy = false
            end,
        },
        {
            -- At the destination: take out one earned case. For the whole crew, not only the driver.
            name = 'te_transport_take_case',
            icon = 'fa-solid fa-briefcase',
            label = locale('target_take_case'),
            bones = { 'door_dside_r', 'door_pside_r' },
            distance = 4.0,
            canInteract = function(entity)
                return not trunkBusy and TransportCases.mayTake(TourOf(entity), CarriedCase, IsSecurityClient())
            end,
            onSelect = function()
                trunkBusy = true
                TryTakeCase(vehNetId)
                trunkBusy = false
            end,
        },
        {
            -- Last step: after the delivery the vehicle goes back to the spawn point (TryReturnVehicle in
            -- client/main.lua). Usable on every side of the vehicle.
            name = 'te_transport_return_vehicle',
            icon = 'fa-solid fa-warehouse',
            label = locale('target_return_vehicle'),
            distance = 3.0,
            canInteract = function(entity)
                return TransportCases.mayReturn(TourOf(entity), GetPlayerServerId(PlayerId()))
            end,
            onSelect = function()
                TryReturnVehicle(vehNetId)
            end,
        },
    }
end)
