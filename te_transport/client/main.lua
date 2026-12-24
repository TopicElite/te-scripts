-- Cash transport on the client: session, blips and route, the bank employees, the vehicle.

local bridge = exports.te_bridge
Config.Locale = TE.setLocale(Config.Locale)
local locale = TE.locale

-- Global: client/stations.lua, client/robbery.lua and client/nui.lua (same resource, same Lua state)
-- read it. Only the driver has one; everybody else sees the tour through the state bag of the van (TourOf).
---@type table?
CurrentSession = nil

---@param msg string
---@param kind string?
function Notify(msg, kind)
    TE.notify(msg, kind or 'info', locale('notify_title'))
end

--- True when the own job may run and protect transports (the server checks again).
---@return boolean
function IsSecurityClient()
    local job = TE.getJob()
    return job ~= nil and job.name == Config.Job.Name and (job.grade or 0) >= Config.Job.MinRank
end

---@param id string?
---@return TransportDeliveryPoint?
local function GetDeliveryPoint(id)
    for _, point in ipairs(Config.DeliveryPoints) do
        if point.id == id then return point end
    end
end

---@param coords vector3|vector4
---@param sprite number
---@param colour number
---@param label string
---@return number
local function AddLabelledBlip(coords, sprite, colour, label)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, sprite)
    SetBlipColour(blip, colour)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(blip)
    return blip
end

-- The GPS route goes to the next station of the chosen order that was not visited yet; once none is
-- left (or on a test run) to the delivery bank. Global: client/stations.lua calls it after each station.
function UpdateGpsRoute()
    if not CurrentSession then return end

    if CurrentSession.deliveryBlip then
        SetBlipRoute(CurrentSession.deliveryBlip, false)
    end
    if CurrentSession.stationBlips then
        for _, sblip in pairs(CurrentSession.stationBlips) do
            SetBlipRoute(sblip, false)
        end
    end

    local nextStationId = nil
    for _, sid in ipairs(CurrentSession.orderedStationIds) do
        if not CurrentSession.visited[sid] then
            nextStationId = sid
            break
        end
    end

    local nextBlip = nextStationId and CurrentSession.stationBlips and CurrentSession.stationBlips[nextStationId]
    if nextBlip then
        SetBlipRoute(nextBlip, true)
        SetBlipRouteColour(nextBlip, 5)
    elseif CurrentSession.deliveryBlip then
        SetBlipRoute(CurrentSession.deliveryBlip, true)
        SetBlipRouteColour(CurrentSession.deliveryBlip, 2)
    end
end

--- Look of a station blip: green once visited, numbered while it is on the route.
---@param stationId string
function StyleStationBlip(stationId)
    local blip = CurrentSession and CurrentSession.stationBlips and CurrentSession.stationBlips[stationId]
    if not blip then return end
    local order
    for i, sid in ipairs(CurrentSession.orderedStationIds) do
        if sid == stationId then order = i break end
    end
    local visited = CurrentSession.visited[stationId]
    if order and not visited then ShowNumberOnBlip(blip, order) else HideNumberOnBlip(blip) end
    SetBlipColour(blip, visited and 2 or order and 5 or 0)
    SetBlipScale(blip, order and not visited and 0.9 or 0.7)
end

-- Only the delivery blips (bank and stations) go after the delivery; the vehicle blip stays until the
-- vehicle is back at the spawn point (TryReturnVehicle).
local function CleanupDeliveryBlips(session)
    if not session then return end
    if session.deliveryBlip then
        RemoveBlip(session.deliveryBlip)
        session.deliveryBlip = nil
    end
    if session.stationBlips then
        for _, sblip in pairs(session.stationBlips) do
            RemoveBlip(sblip)
        end
        session.stationBlips = {}
    end
end

-- All blips of a session (vehicle included), after the return or when a session ends early.
local function CleanupSessionBlips(session)
    if not session then return end
    if session.vehicleBlip then RemoveBlip(session.vehicleBlip) end
    if session.returnBlip then
        RemoveBlip(session.returnBlip)
        session.returnBlip = nil
    end
    CleanupDeliveryBlips(session)
end

-- Global: client/vehicle.lua runs it on EVERY client the vehicle streams to, not only for the driver: driver, security
-- and attackers see the same vehicle.
---@param vehicle number
function ApplyVehicleRobustness(vehicle)
    local cfg = Config.Vehicle
    local maxHealth = math.floor(1000 * cfg.bodyHealthMultiplier)

    SetEntityMaxHealth(vehicle, maxHealth)
    SetEntityHealth(vehicle, maxHealth)
    SetVehicleBodyHealth(vehicle, 1000.0)
    SetVehicleEngineHealth(vehicle, 1000.0)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fFragilityMultiplier', cfg.fragilityMultiplier)
    SetVehicleHandlingFloat(vehicle, 'CHandlingData', 'fTireHealth', cfg.tireHealth)
end

--- The looks of Config.Vehicle.properties, without a framework function.
---@param vehicle number
---@param p table
local function ApplyVehicleLooks(vehicle, p)
    SetVehicleModKit(vehicle, 0)
    if p.plateIndex then SetVehicleNumberPlateTextIndex(vehicle, p.plateIndex) end
    if p.dirtLevel then SetVehicleDirtLevel(vehicle, p.dirtLevel + 0.0) end
    if p.paintType1 then SetVehicleModColor_1(vehicle, p.paintType1, 0, 0) end
    if p.paintType2 then SetVehicleModColor_2(vehicle, p.paintType2, 0) end
    if p.color1 and p.color2 then SetVehicleColours(vehicle, p.color1, p.color2) end
    if p.pearlescentColor and p.wheelColor then SetVehicleExtraColours(vehicle, p.pearlescentColor, p.wheelColor) end
    if p.interiorColor then SetVehicleInteriorColor(vehicle, p.interiorColor) end
    if p.dashboardColor then SetVehicleDashboardColor(vehicle, p.dashboardColor) end
    if p.wheels then SetVehicleWheelType(vehicle, p.wheels) end
    if p.windowTint then SetVehicleWindowTint(vehicle, p.windowTint) end
    if p.modXenon ~= nil then ToggleVehicleMod(vehicle, 22, p.modXenon) end
    if p.xenonColor then SetVehicleXenonLightsColor(vehicle, p.xenonColor) end
    if p.modTurbo ~= nil then ToggleVehicleMod(vehicle, 18, p.modTurbo) end
    if p.modSmokeEnabled ~= nil then ToggleVehicleMod(vehicle, 20, p.modSmokeEnabled) end
    if p.modBulletProofTires ~= nil then SetVehicleTyresCanBurst(vehicle, not p.modBulletProofTires) end
    if p.modLivery then
        SetVehicleMod(vehicle, 48, p.modLivery, false)
        SetVehicleLivery(vehicle, p.modLivery)
    end
    if p.liveryRoof and p.liveryRoof >= 0 then SetVehicleRoofLivery(vehicle, p.liveryRoof) end
    for id, enabled in pairs(p.extras or {}) do
        SetVehicleExtra(vehicle, tonumber(id), enabled and 0 or 1)
    end
    for i, enabled in ipairs(p.neonEnabled or {}) do
        SetVehicleNeonLightEnabled(vehicle, i - 1, enabled)
    end
    if p.neonColor then SetVehicleNeonLightsColour(vehicle, p.neonColor[1], p.neonColor[2], p.neonColor[3]) end
    if p.tyreSmokeColor then SetVehicleTyreSmokeColor(vehicle, p.tyreSmokeColor[1], p.tyreSmokeColor[2], p.tyreSmokeColor[3]) end
end

AddStateBagChangeHandler('te_transport_props', '', function(bagName, _, value)
    if type(value) ~= 'table' then return end
    local entity = GetEntityFromStateBagName(bagName)
    if entity == 0 or not DoesEntityExist(entity) then return end
    ApplyVehicleLooks(entity, value)
end)

RegisterNetEvent('te_transport:client:openRouteBuilder', function(stations)
    OpenRouteBuilder(stations)
end)

---@param session table
---@param blip number
local function SetVanBlip(session, blip)
    if session.vehicleBlip then RemoveBlip(session.vehicleBlip) end
    SetBlipSprite(blip, 480)
    SetBlipColour(blip, session.testMode and 3 or 5)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(session.testMode and locale('blip_transport_test') or locale('blip_transport'))
    EndTextCommandSetBlipName(blip)
    session.vehicleBlip = blip
end

local KEY_DISTANCE = 7.0

-- The van of the driver: options, blip and keys hang on the entity, which is another one after every stream-in. Far
-- away there is no entity; then the blip marks the last known place, so the driver finds back.
local function TrackVan(session)
    CreateThread(function()
        while CurrentSession == session do
            local vehicle = NetworkDoesNetworkIdExist(session.vehNetId)
                and NetworkGetEntityFromNetworkId(session.vehNetId) or 0
            if vehicle ~= 0 and DoesEntityExist(vehicle) then
                if session.vehicle ~= vehicle then
                    session.vehicle = vehicle
                    SetupVehicleTargets(vehicle, session.vehNetId)
                    SetVanBlip(session, AddBlipForEntity(vehicle))
                end
                session.vanCoords = GetEntityCoords(vehicle)
                -- Keys through te_bridge (area `keys`); false without a key script, then none are needed. Asked for next
                -- to the van: key scripts refuse a player who is further away (te_garage 10 m, qb-vehiclekeys 7.5 m).
                if not session.keysGiven and #(GetEntityCoords(PlayerPedId()) - session.vanCoords) < KEY_DISTANCE then
                    session.keysGiven = true
                    bridge:giveKeys(vehicle)
                end
            elseif session.vehicle then
                session.vehicle = nil
                local at = session.vanCoords
                SetVanBlip(session, AddBlipForCoord(at.x, at.y, at.z))
            end
            Wait(session.keysGiven and 2000 or 300)
        end
    end)
end

RegisterNetEvent('te_transport:client:sessionStarted', function(vehNetId, orderedStationIds, deliveryPointId, testMode)
    CurrentSession = {
        vehNetId = vehNetId,
        orderedStationIds = orderedStationIds,
        deliveryPointId = deliveryPointId,
        testMode = testMode,
        visited = {},
    }

    -- Only the delivery point chosen in the route menu gets a blip; only its employee takes the cargo.
    local deliveryPoint = GetDeliveryPoint(deliveryPointId)
    if deliveryPoint then
        local deliveryBlip = AddLabelledBlip(deliveryPoint.coords, 108, 2, deliveryPoint.label)
        SetBlipAsShortRange(deliveryBlip, false)
        CurrentSession.deliveryBlip = deliveryBlip
    end

    -- Every station gets a blip (each stays reachable whatever the route), the chosen ones numbered and
    -- highlighted. A test run carries no cargo, so it shows no stations.
    CurrentSession.stationBlips = {}
    if not testMode then
        for _, station in ipairs(Config.Stations) do
            local sblip = AddLabelledBlip(station.coords, 1, 0, station.label)
            SetBlipAsShortRange(sblip, true)
            CurrentSession.stationBlips[station.id] = sblip
            StyleStationBlip(station.id)
        end
    end

    UpdateGpsRoute()
    TrackVan(CurrentSession)

    Notify(testMode and locale('test_run_started') or locale('transport_started'), 'success')
end)

-- Delivered (or robbed): the session lasts until the vehicle is returned (TryReturnVehicle). Only the delivery blips
-- go, the vehicle blip stays for the way back.
local function StartReturn(session)
    session.returning = true
    CleanupDeliveryBlips(session)
    if session.vehicleBlip then SetBlipRoute(session.vehicleBlip, false) end

    local returnBlip = AddLabelledBlip(Config.SpawnPoint, 357, 5, locale('blip_return'))
    SetBlipAsShortRange(returnBlip, false)
    session.returnBlip = returnBlip
    SetBlipRoute(returnBlip, true)
    SetBlipRouteColour(returnBlip, 5)

    Notify(locale('return_vehicle_hint'), 'info')
end

-- The server's state of the own tour, after every change. A colleague may have carried the case, and a station opens
-- again when its case came back, so nothing here is counted on the client.
RegisterNetEvent('te_transport:client:tour', function(vehNetId, tour, visited)
    local session = CurrentSession
    if not session or session.vehNetId ~= vehNetId then return end
    session.delivered = tour.delivered

    local now = {}
    for _, id in ipairs(visited) do now[id] = true end
    local before = session.visited
    session.visited = now
    for id in pairs(session.stationBlips) do
        if now[id] ~= before[id] then StyleStationBlip(id) end
    end

    if (tour.delivered or tour.robbed) and not session.returning then
        StartReturn(session)
    elseif not session.returning then
        UpdateGpsRoute()
    end
end)

-- The tour is over without a return (the vehicle is gone).
RegisterNetEvent('te_transport:client:sessionEnded', function(vehNetId, reason)
    if not CurrentSession or CurrentSession.vehNetId ~= vehNetId then return end
    CleanupSessionBlips(CurrentSession)
    CurrentSession = nil
    if reason then Notify(locale(reason), 'error') end
end)

-- Bank employees, one at EVERY delivery point. Only the one at the chosen point takes the cargo (canInteract;
-- the server checks the distance again). Where te_banking has a teller at the point, the options go onto that ped
-- (te_bridge merges the options of both resources); everywhere else te_transport spawns its own ped. te_banking
-- reports its tellers with the event te_banking:tellers after every build, so no polling.

-- What this character has to hand in, as the server reports it; the server decides again when it is handed in.
local securedMoney = 0
local securedNews = 0   -- counts every change, so an answer that was overtaken by one is dropped

local function setSecuredMoney(amount)
    securedNews = securedNews + 1
    securedMoney = tonumber(amount) or 0
end

RegisterNetEvent('te_transport:client:securedMoney', setSecuredMoney)

local function askSecuredMoney()
    CreateThread(function()
        local before = securedNews
        local amount = TE.callback.await('te_transport:server:getSecuredMoney')
        -- no answer in time (nil) says nothing about the money
        if amount ~= nil and securedNews == before then setSecuredMoney(amount) end
    end)
end
AddEventHandler('te_bridge:playerLoaded', askSecuredMoney)
AddEventHandler('te_bridge:playerUnloaded', function() setSecuredMoney(0) end)
if TE.isLoaded() then askSecuredMoney() end

---@param point TransportDeliveryPoint
---@return table
local function DeliveryOptions(point)
    return {
        {
            name = 'te_transport_deliver',
            icon = 'fa-solid fa-hand-holding-dollar',
            label = locale('target_deliver'),
            distance = 2.0,
            -- Test runs on purpose too: this is the only way to end one (DeliverTransport).
            canInteract = function()
                -- a colleague of the driver has no session of its own, only the case and its bank
                if CarriedCase and CarriedCase.point == point.id then return true end
                return CurrentSession ~= nil and CurrentSession.deliveryPointId == point.id
                    and not CurrentSession.returning
            end,
            onSelect = function()
                DeliverTransport()
            end,
        },
        {
            -- Independent of a session: security can hand in secured money at any bank, any time.
            name = 'te_transport_turn_in_secured',
            icon = 'fa-solid fa-shield-halved',
            label = locale('target_turn_in_secured'),
            distance = 2.0,
            canInteract = function() return securedMoney > 0 and IsSecurityClient() end,
            onSelect = function()
                local result = TE.callback.await('te_transport:server:tryTurnInSecuredMoney')
                if not result or not result.ok then
                    Notify(locale(result and result.reason or 'no_permission'), 'error')
                    return
                end
                Notify(locale('secured_money_turned_in', TransportMoney(result.payout, TE.getLocale())), 'success')
            end,
        },
    }
end

local pedState = { own = {}, shared = {} }   -- [point id] = own ped / te_banking teller carrying our options
local pointsById = {}
for _, point in ipairs(Config.DeliveryPoints) do pointsById[point.id] = point end

---@param point TransportDeliveryPoint
---@return number?
local function SpawnOwnPed(point)
    local model = TE.requestModel(Config.DeliveryPedModel)
    if not model then
        print(('[te_transport] ped model %s does not exist'):format(tostring(Config.DeliveryPedModel)))
        return nil
    end
    -- every point is spawned at start, mostly far away: TE.ground.stand corrects the height once the player is near
    local c = point.coords
    local foot = TE.ground.find(c.x, c.y, c.z)
    local ped = CreatePed(4, model, c.x, c.y, foot, c.w, false, true)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return nil end
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    TE.ground.stand(ped, { x = c.x, y = c.y, z = c.z, h = c.w, foot = foot })
    bridge:addTargetEntity(ped, DeliveryOptions(point))
    return ped
end

---@param tellers table?
local function ApplyTellers(tellers)
    local plan = TransportPeds.plan(Config.DeliveryPoints, tellers)
    for _, step in ipairs(TransportPeds.steps(Config.DeliveryPoints, plan, pedState)) do
        local point = pointsById[step.id]
        if step.kind == 'unshare' then
            pcall(function() bridge:removeTargetEntity(step.entity) end)
            pedState.shared[step.id] = nil
        elseif step.kind == 'deleteOwn' then
            pcall(function() bridge:removeTargetEntity(step.entity) end)
            TE.ground.release(step.entity)
            if DoesEntityExist(step.entity) then DeleteEntity(step.entity) end
            pedState.own[step.id] = nil
        elseif step.kind == 'share' then
            if DoesEntityExist(step.entity) and bridge:addTargetEntity(step.entity, DeliveryOptions(point)) then
                pedState.shared[step.id] = step.entity
            else
                pedState.own[step.id] = SpawnOwnPed(point)   -- the teller went meanwhile
            end
        elseif step.kind == 'spawn' then
            pedState.own[step.id] = SpawnOwnPed(point)
        end
    end
end

-- One worker at a time (spawning waits for the model); a newer list replaces one still waiting.
local pendingTellers, hasPending, applying = nil, false, false
local function ScheduleTellers(tellers)
    pendingTellers, hasPending = tellers, true
    if applying then return end
    applying = true
    CreateThread(function()
        while hasPending do
            local list = pendingTellers
            pendingTellers, hasPending = nil, false
            ApplyTellers(list)
        end
        applying = false
    end)
end

local function BankingTellers()
    if GetResourceState('te_banking') ~= 'started' then return nil end
    local ok, list = pcall(function() return exports.te_banking:Tellers() end)
    return ok and list or nil
end

local bridgeReady = false

CreateThread(function()
    -- After `restart te_bridge` this client may start te_transport before te_bridge (addTargetEntity).
    TE.waitForBridge()
    bridgeReady = true
    ScheduleTellers(BankingTellers())
end)

AddEventHandler('te_banking:tellers', function(list)
    if bridgeReady then ScheduleTellers(list) end
end)

AddEventHandler('onClientResourceStop', function(name)
    -- te_banking deletes its tellers: our own peds come back at those points
    if name == 'te_banking' and bridgeReady then ScheduleTellers(nil) end
end)

AddEventHandler('onResourceStop', function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, ped in pairs(pedState.own) do
        if DoesEntityExist(ped) then DeleteEntity(ped) end
    end
    -- The server removes the van with the resource. te_bridge may be stopping as well, so the game's own feed says it.
    if CurrentSession or CarriedCase then
        BeginTextCommandThefeedPost('STRING')
        AddTextComponentSubstringPlayerName(locale('tour_stopped'))
        EndTextCommandThefeedPostTicker(false, false)
    end
    if CarriedCase then DetachCase() end
end)

-- At the bank employee:
-- - a test run, or a route where every station was empty: nothing to carry, finish right away
--   (progress bar, payout);
-- - otherwise the crew brings every earned case ONE BY ONE from the trunk. Without a case in hand only the hint shows;
--   with one, exactly that case is handed over; the last one finishes the run (long paperwork bar).
function DeliverTransport()
    local vehNetId = CarriedCase and CarriedCase.netId or CurrentSession and CurrentSession.vehNetId
    if not vehNetId then return end

    local quote = TE.callback.await('te_transport:server:getDeliveryQuote', vehNetId)
    if not quote or not quote.ok then
        local reason = quote and quote.reason or 'no_permission'
        Notify(locale(reason), reason == 'bank_wants_cases' and 'info' or 'error')
        return
    end

    if quote.durationMs then
        local finished = bridge:progress({
            duration = quote.durationMs,
            label = locale('progress_handover'),
            canCancel = false,
            disable = { move = true, car = true, combat = true },
        })
        if not finished then return end
    end

    local result = TE.callback.await('te_transport:server:tryDeliver', vehNetId)
    if not result or not result.ok then
        Notify(locale(result and result.reason or 'no_permission'), 'error')
        return
    end

    if CarriedCase then DetachCase() end

    if not result.allDelivered then
        Notify(locale('case_delivered'), 'success')
    elseif result.test then
        Notify(locale('test_run_finished'), 'success')
    elseif result.skipped then
        Notify(locale('transport_finished_skipped'), 'info')
    elseif result.paid then
        Notify(locale('transport_finished', TransportMoney(result.value, TE.getLocale())), 'success')
    else
        Notify(locale('delivery_payout_failed'), 'error')
    end
end

-- Last step: the vehicle goes back to the spawn point; only there it disappears and the session ends.
function TryReturnVehicle(vehNetId)
    local result = TE.callback.await('te_transport:server:tryReturnVehicle', vehNetId)
    if not result or not result.ok then
        Notify(locale(result and result.reason or 'no_permission'), 'error')
        return
    end

    Notify(locale('vehicle_returned'), 'success')
end

local function PlainPoints(list)
    local out = {}
    for i, p in ipairs(list) do
        local c = p.coords
        out[i] = { id = p.id, label = p.label, coords = { x = c.x, y = c.y, z = c.z, w = type(c) == 'vector4' and c.w or nil } }
    end
    return out
end
--- The delivery banks, { { id, label, coords = { x, y, z, w } } } (xyz = the employee, w = heading). Read-only.
exports('DeliveryPoints', function() return PlainPoints(Config.DeliveryPoints) end)
--- The pick-up stations, { { id, label, coords = { x, y, z, w? } } }. Read-only.
exports('Stations', function() return PlainPoints(Config.Stations) end)
