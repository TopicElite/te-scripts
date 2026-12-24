-- Cash transport: sessions, stations, delivery and payout. Framework, money and logging only through
-- te_bridge (@te_bridge/imports/lib.lua: TE.getPlayer, TE.callback, TE.locale).

local bridge = exports.te_bridge
Config.Locale = TE.setLocale(Config.Locale)
local locale = TE.locale

---@class TransportSession
---@field driver number
---@field vehNetId number
---@field orderedStationIds string[]
---@field deliveryPointId string
---@field visited table<string, boolean>
---@field value number
---@field level number
---@field testMode boolean
---@field robbery table
---@field handover table? running paperwork at the bank { src, readyAt }
---@field case TransportCase? the case in somebody's hands, one at a time per tour (shared/cases.lua)
---@field waiting table<string, boolean>? stations whose case came back
---@field casesDelivered number

-- Global on purpose: server/robbery.lua (same resource, same Lua state) reads and writes
-- session.robbery on the same tables.
---@type table<number, TransportSession>
ActiveSessions = {}

---@type table<number, number> player source -> vehNetId, one session per driver
DriverSessions = {}

-- Money security staff picked up after a robbery (tryCollectLoot in server/robbery.lua). Not stored
-- in the database on purpose: it is gone after a restart. Keyed by character id, not by source, so a
-- reconnect within the same server session keeps it. Global: server/robbery.lua writes it.
---@type table<string, number>
SecuredMoney = {}

--- Changes the secured money of a character and tells his client, which only then offers to hand it in.
---@param source number
---@param identifier string
---@param amount number? nil = none
function SetSecuredMoney(source, identifier, amount)
    SecuredMoney[identifier] = amount
    -- booking may wait: whoever plays another character by now asks for that one's amount himself
    local player = TE.getPlayer(source)
    if not player or player.identifier ~= identifier then return end
    TriggerClientEvent('te_transport:client:securedMoney', source, amount or 0)
end

-- After a character change or a restart of the client the state is asked for once.
TE.callback.register('te_transport:server:getSecuredMoney', function(source)
    local player = TE.getPlayer(source)
    return player and SecuredMoney[player.identifier] or 0
end)

--- The player when the job and rank allow running transports; else nil and the text key of the reason.
---@param source number
---@return table? player
---@return string? reasonLocaleKey
function CheckPermission(source)
    local player = TE.getPlayer(source)
    if not player then return nil, 'no_permission' end
    if player.job.name ~= Config.Job.Name then return nil, 'no_permission' end
    if player.job.grade < Config.Job.MinRank then return nil, 'no_permission_rank' end
    return player, nil
end

--- A line in the log of the server (te_bridge area `log`), if one is set up.
---@param event string
---@param source number?
---@param data table
function TransportLog(event, source, data)
    pcall(function() bridge:log('te_transport.' .. event, 'info', source, data) end)
end

--- Pays the business account of the transport company. → true when it was booked.
---@param amount number
---@param reason string text on the account statement of the company
---@return boolean
function PayCompany(amount, reason)
    if amount <= 0 then return true end
    return bridge:addSocietyMoney(Config.Job.Name, amount, reason) == true
end

-- Global: also used by server/robbery.lua.
---@param vehNetId number
---@return TransportSession?
function GetSession(vehNetId)
    return ActiveSessions[vehNetId]
end

exports('GetTransportSession', GetSession)

-- Global: distance check against exploits, also used by server/robbery.lua (placing and removing
-- thermite or C4, picking up loot). Without it the callbacks would work from anywhere on the map.
---@param source number
---@param coords vector3
---@param maxDist number
---@return boolean
function IsNearCoords(source, coords, maxDist)
    local ped = GetPlayerPed(source)
    if ped == 0 then return false end
    return #(GetEntityCoords(ped) - coords) <= maxDist
end

---@param id string?
---@return TransportDeliveryPoint?
local function GetDeliveryPoint(id)
    for _, point in ipairs(Config.DeliveryPoints) do
        if point.id == id then return point end
    end
end

-- Delivery points are vector4 (w = heading of the ped); the distance checks need a vector3.
---@param point TransportDeliveryPoint
---@return vector3
local function DeliveryCoords(point)
    return vector3(point.coords.x, point.coords.y, point.coords.z)
end

-- Distance to the point chosen for THIS session.
---@param source number
---@param session TransportSession
---@param maxDist number
---@return boolean
local function IsNearSessionDelivery(source, session, maxDist)
    local point = GetDeliveryPoint(session.deliveryPointId)
    if not point then return false end
    return IsNearCoords(source, DeliveryCoords(point), maxDist)
end

--- The van stands at the chosen bank, by the position the server knows.
local function VanAtBank(session)
    local vehicle = NetworkGetEntityFromNetworkId(session.vehNetId)
    local point = GetDeliveryPoint(session.deliveryPointId)
    return point ~= nil and vehicle ~= 0 and DoesEntityExist(vehicle)
        and #(GetEntityCoords(vehicle) - DeliveryCoords(point)) <= Config.DeliveryVehicleRadius
end

-- Tells everybody about the tour: the state bag reaches every client the van streams to, now or later; the driver also
-- gets an event, because far from the van there is no state bag.
---@param session TransportSession
function SyncTour(session)
    local tour = TransportCases.tour(session)
    local vehicle = NetworkGetEntityFromNetworkId(session.vehNetId)
    if vehicle ~= 0 and DoesEntityExist(vehicle) then
        Entity(vehicle).state:set('te_transport_tour', tour, true)
    end
    local visited = {}
    for id in pairs(session.visited) do visited[#visited + 1] = id end
    TriggerClientEvent('te_transport:client:tour', session.driver, session.vehNetId, tour, visited)
end

--- The hands lose the case: it goes back where it came from and the player reads where that is.
---@param session TransportSession
local function ReturnCase(session)
    local holder = session.case and session.case.holder
    local place = TransportCases.giveBack(session, Config.Levels)
    if not place then return end
    if GetPlayerName(holder) then
        TriggerClientEvent('te_transport:client:caseReturned', holder, 'case_back_' .. place)
    end
    SyncTour(session)
end

local watching = false

-- Runs only while somebody carries a case. Death and distance are checked here, on the server: the client that carries
-- the case may be gone or may not say so.
local function WatchCases()
    if watching then return end
    watching = true
    CreateThread(function()
        repeat
            Wait(2000)
            local carried = false
            for _, session in pairs(ActiveSessions) do
                local case = session.case
                if case then
                    local ped = GetPlayerPed(case.holder)
                    local vehicle = NetworkGetEntityFromNetworkId(session.vehNetId)
                    local present = ped ~= 0 and DoesEntityExist(ped)
                    local distance = present and vehicle ~= 0 and DoesEntityExist(vehicle)
                        and #(GetEntityCoords(ped) - GetEntityCoords(vehicle)) or nil
                    if TransportCases.problem(present, present and GetEntityHealth(ped) <= 0, distance, case.range) then
                        ReturnCase(session)
                    else
                        carried = true
                    end
                end
            end
        until not carried
        watching = false
    end)
end

--- After a case went into the hands of `source`.
---@param session TransportSession
---@param source number
local function CaseInHands(session, source)
    -- A station may lie further from the van than the usual range; walking towards it must not count as leaving.
    local vehicle = NetworkGetEntityFromNetworkId(session.vehNetId)
    local start = vehicle ~= 0 and DoesEntityExist(vehicle)
        and #(GetEntityCoords(GetPlayerPed(source)) - GetEntityCoords(vehicle)) or 0
    session.case.range = math.max(Config.CaseRange, start + 50.0)
    WatchCases()
end

--- Why `source` cannot take another case; `holding` = the case is in the own hands (the client shows it again).
---@param session TransportSession
---@param source number
local function HandsBusy(session, source)
    if TransportCases.isHolder(session, source) then
        return { ok = false, reason = 'already_carrying', holding = true, point = session.deliveryPointId }
    end
    return { ok = false, reason = 'case_in_hands' }
end

--- Ends a tour and removes the van. `reason` = text for the driver when it was not the return.
---@param session TransportSession
---@param reason string?
local function EndSession(session, reason)
    -- Clearing ActiveSessions is not enough on its own: timers in server/robbery.lua still hold the old session table;
    -- BreachVehicle therefore checks ActiveSessions[vehNetId] == session. Cleared before the vehicle goes, so
    -- entityRemoved below does not end it a second time.
    ActiveSessions[session.vehNetId] = nil
    DriverSessions[session.driver] = nil

    local case = session.case
    session.case = nil
    if case and case.holder ~= session.driver and GetPlayerName(case.holder) then
        TriggerClientEvent('te_transport:client:caseReturned', case.holder, 'tour_ended_case')
    elseif case and GetPlayerName(session.driver) then
        TriggerClientEvent('te_transport:client:caseReturned', session.driver, 'tour_ended_case')
    end
    if GetPlayerName(session.driver) then
        TriggerClientEvent('te_transport:client:sessionEnded', session.driver, session.vehNetId, reason)
    end

    local vehicle = NetworkGetEntityFromNetworkId(session.vehNetId)
    if vehicle ~= 0 and DoesEntityExist(vehicle) then DeleteEntity(vehicle) end
end

-- English name transport; the name in the language comes from command.transport, the operator's from Config.Commands.
TE.command('transport', function(src)
    if src <= 0 then return end

    if DriverSessions[src] then
        TE.notify(src, locale('session_active'), 'error')
        return
    end

    local _, reason = CheckPermission(src)
    if reason then
        TE.notify(src, locale(reason), 'error')
        return
    end

    TriggerClientEvent('te_transport:client:openRouteBuilder', src, Config.Stations)
end)

local starting = {}   -- [src] = true while the van of a new tour is being created

--- The route the client sent: known stations, each once. nil when it is no list.
local function StationList(ids)
    if type(ids) ~= 'table' then return nil end
    local known, list = {}, {}
    for _, station in ipairs(Config.Stations) do known[station.id] = true end
    for _, id in ipairs(ids) do
        if known[id] then
            known[id] = nil
            list[#list + 1] = id
        end
    end
    return list
end

RegisterNetEvent('te_transport:server:startSession', function(orderedStationIds, deliveryPointId, testMode)
    local src = source

    if DriverSessions[src] then return end

    local _, reason = CheckPermission(src)
    if reason then
        TE.notify(src, locale(reason), 'error')
        return
    end

    orderedStationIds = StationList(orderedStationIds)
    if not orderedStationIds then return end

    -- A test run needs a delivery point too: it only ends at the bank employee (DeliverTransport).
    local deliveryPoint = GetDeliveryPoint(deliveryPointId)
    if not deliveryPoint then
        TE.notify(src, locale('no_delivery_point'), 'error')
        return
    end

    -- A test run may be confirmed without a station (it carries no cargo).
    if testMode ~= true and #orderedStationIds == 0 then return end

    -- Creating the van waits; a second request meanwhile would leave the first van without a driver.
    if starting[src] then return end
    starting[src] = true

    local vehicle = CreateVehicleServerSetter(Config.Vehicle.model, 'automobile',
        Config.SpawnPoint.x, Config.SpawnPoint.y, Config.SpawnPoint.z, Config.SpawnHeading)

    local deadline = GetGameTimer() + 5000
    while not DoesEntityExist(vehicle) and GetGameTimer() < deadline do Wait(0) end
    starting[src] = nil
    if not DoesEntityExist(vehicle) then
        TE.notify(src, locale('van_failed'), 'error')
        return
    end
    if not GetPlayerName(src) then   -- left while the van was created
        DeleteEntity(vehicle)
        return
    end

    local plate = ('%s%04d'):format(Config.Vehicle.platePrefix, math.random(0, 9999))
    SetVehicleNumberPlateText(vehicle, plate)

    -- The key belongs to the company, not to the driver alone, and it must not depend on where he stands: a key script
    -- only hands keys to players next to the vehicle, and /transport works from anywhere. false = the key script has no
    -- such function, then the client asks for the driver's own key at the van (client/main.lua).
    pcall(function() bridge:secureVehicle(NetworkGetNetworkIdFromEntity(vehicle), 'job:' .. Config.Job.Name) end)

    -- Both bags are read by every client the vehicle streams to (client/main.lua): the looks and the
    -- extra robustness, the same for driver, security and attackers.
    Entity(vehicle).state:set('te_transport_robust', true, true)
    Entity(vehicle).state:set('te_transport_props', Config.Vehicle.properties, true)

    local vehNetId = NetworkGetNetworkIdFromEntity(vehicle)

    -- Level 0 is the start value ("when I drive off I am level 0"). A test run carries nothing.
    local startValue = testMode == true and 0 or Config.Levels[0]

    ActiveSessions[vehNetId] = {
        driver = src,
        vehNetId = vehNetId,
        orderedStationIds = orderedStationIds,
        deliveryPointId = deliveryPoint.id,
        visited = {},
        value = startValue,
        level = 0,
        testMode = testMode == true,
        casesDelivered = 0,
        robbery = TransportCharges.new(),
    }
    DriverSessions[src] = vehNetId

    TriggerClientEvent('te_transport:client:sessionStarted', src, vehNetId, orderedStationIds, deliveryPoint.id, testMode == true)
    SyncTour(ActiveSessions[vehNetId])
end)

TE.callback.register('te_transport:server:tryLoadStation', function(source, vehNetId, stationId)
    local session = GetSession(vehNetId)
    if not session then return { ok = false, reason = 'no_permission' } end

    local _, reason = CheckPermission(source)
    if reason then return { ok = false, reason = reason } end

    if session.testMode then return { ok = false, reason = 'no_permission' } end   -- test run: no cargo
    if session.delivered then return { ok = false, reason = 'no_permission' } end  -- only the return is left
    if session.visited[stationId] then return { ok = false, reason = 'station_already_visited' } end
    if session.robbery.doorOpen then return { ok = false, reason = 'tour_robbed' } end
    if session.case then return HandsBusy(session, source) end

    local station
    for _, s in ipairs(Config.Stations) do
        if s.id == stationId then station = s break end
    end
    if not station then return { ok = false, reason = 'no_permission' } end

    if not IsNearCoords(source, vector3(station.coords.x, station.coords.y, station.coords.z), 5.0) then
        return { ok = false, reason = 'no_permission' }
    end

    -- A case that came back to this station is there for certain. Every station that had one raises the level by one,
    -- whichever it was; the value becomes Config.Levels[new level] (shared/cases.lua).
    local loaded = TransportCases.isWaiting(session, stationId) or math.random(1, 100) <= station.chance
    if TransportCases.collect(session, source, stationId, loaded, Config.Levels) then CaseInHands(session, source) end
    SyncTour(session)

    return { ok = true, loaded = loaded, point = session.deliveryPointId }
end)

-- Puts the case into the trunk: at the rear doors or by getting into the van (client/stations.lua). Only the holder,
-- at the van; no job check, a case somebody already carries must always find its way back.
TE.callback.register('te_transport:server:tryStoreCase', function(source, vehNetId)
    local session = GetSession(vehNetId)
    if not session or not TransportCases.isHolder(session, source) then
        return { ok = false, reason = 'no_case_carried' }
    end

    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    if vehicle == 0 or not DoesEntityExist(vehicle) or not IsNearCoords(source, GetEntityCoords(vehicle), 8.0) then
        return { ok = false, reason = 'too_far_from_vehicle' }
    end

    TransportCases.store(session, source)
    SyncTour(session)
    return { ok = true }
end)

-- The client saw its player die with a case. Letting go is always allowed: the case only goes back.
RegisterNetEvent('te_transport:server:dropCase', function()
    for _, session in pairs(ActiveSessions) do
        if TransportCases.isHolder(session, source) then
            ReturnCase(session)
            return
        end
    end
end)

-- The other way round at the destination: takes one of the earned cases (session.level) out of the
-- trunk, to carry it to the bank employee (tryDeliver below).
TE.callback.register('te_transport:server:tryTakeCase', function(source, vehNetId)
    local session = GetSession(vehNetId)
    if not session then return { ok = false, reason = 'no_permission' } end

    local _, reason = CheckPermission(source)
    if reason then return { ok = false, reason = reason } end

    if session.testMode then return { ok = false, reason = 'no_permission' } end
    if session.robbery.doorOpen then return { ok = false, reason = 'tour_robbed' } end
    if session.case then return HandsBusy(session, source) end
    if TransportCases.inTrunk(session) < 1 then return { ok = false, reason = 'no_cases_left' } end

    -- Taken at the trunk, not at the ped: the van rarely parks right at the point. Two checks instead:
    -- the player at the vehicle (against exploits) and the vehicle at the chosen bank.
    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    if vehicle == 0 or not DoesEntityExist(vehicle) then
        return { ok = false, reason = 'no_permission' }
    end

    if not IsNearCoords(source, GetEntityCoords(vehicle), 8.0) then
        return { ok = false, reason = 'too_far_from_vehicle' }
    end

    if not VanAtBank(session) then
        return { ok = false, reason = 'too_far_from_delivery' }
    end

    TransportCases.take(session, source)
    CaseInHands(session, source)
    SyncTour(session)
    return { ok = true, point = session.deliveryPointId }
end)

--- Checks shared by the quote and the handover itself. → session, or nil and the refusal
local function CheckDelivery(source, vehNetId)
    local session = GetSession(vehNetId)
    if not session then return nil, { ok = false, reason = 'no_permission' } end

    local _, reason = CheckPermission(source)
    if reason then return nil, { ok = false, reason = reason } end

    -- Paid once: a tour without cases has nothing else that would stop a second payout.
    if session.delivered then return nil, { ok = false, reason = 'no_permission' } end
    -- Robbed: the cargo is gone, nothing to hand over.
    if session.robbery.doorOpen then return nil, { ok = false, reason = 'tour_robbed' } end
    if not IsNearSessionDelivery(source, session, 5.0) then return nil, { ok = false, reason = 'no_permission' } end
    -- Also without cases and with one carried here straight from a station: the tour is the drive of the van.
    if not VanAtBank(session) then return nil, { ok = false, reason = 'too_far_from_delivery' } end
    if TransportCases.needsCases(session) and not TransportCases.isHolder(session, source) then
        return nil, { ok = false, reason = 'bank_wants_cases' }
    end
    return session
end

-- True when the next handover finishes the tour: the last case, or a tour without any.
local function IsLastHandover(session)
    return not TransportCases.needsCases(session) or session.casesDelivered + 1 >= session.level
end

-- The length of the handover bar, asked BEFORE the client starts it (none for a case in between). The payout happens
-- in tryDeliver afterwards, so cancelling or leaving during the bar pays nothing.
TE.callback.register('te_transport:server:getDeliveryQuote', function(source, vehNetId)
    local session, refusal = CheckDelivery(source, vehNetId)
    if not session then return refusal end

    if not IsLastHandover(session) then return { ok = true } end
    local duration = session.level >= Config.MaxLevel and Config.DeliveryDurationMax or Config.DeliveryDurationSmall
    -- a tenth of air: the bar starts with this answer, so an honest client is never early
    session.handover = { src = source, readyAt = GetGameTimer() + duration * 0.9 }
    return { ok = true, durationMs = duration }
end)

TE.callback.register('te_transport:server:tryDeliver', function(source, vehNetId)
    local session, refusal = CheckDelivery(source, vehNetId)
    if not session then return refusal end

    if IsLastHandover(session) then
        local handover = session.handover
        if not handover or handover.src ~= source or GetGameTimer() < handover.readyAt then
            return { ok = false, reason = 'delivery_too_fast' }
        end
        session.handover = nil
    end

    -- A test run, or a route where every station was empty: nothing to carry, finish right away.
    if TransportCases.needsCases(session) then
        local _, last = TransportCases.deliver(session, source)
        if not last then
            -- Not the last case yet: the session goes on, no payout.
            SyncTour(session)
            return { ok = true, allDelivered = false }
        end
    end

    -- The session stays until the vehicle is back at the spawn point (tryReturnVehicle); otherwise
    -- delivered vans would stay on the map and the driver would already be free.
    session.delivered = true
    SyncTour(session)

    -- session.value already follows the level reached (Config.Levels). Only Config.PayoutPercent of it
    -- goes to the business account; the rest is lost (the driver gets no share).
    -- The start value is for a tour whose stations had nothing. Whoever did not even drive to them gets nothing, but the
    -- tour can still be ended that way.
    local skipped = session.level == 0 and not session.testMode and not TransportCases.allVisited(session)
    local payout = skipped and 0 or math.floor(session.value * Config.PayoutPercent / 100)
    local point = GetDeliveryPoint(session.deliveryPointId)
    local paid = PayCompany(payout, session.level > 0
        and locale('reason_delivery', point.label, session.level) or locale('reason_empty_tour', point.label))
    TransportLog('delivered', source, { value = session.value, payout = payout, paid = paid })

    return { ok = true, allDelivered = true, test = session.testMode, paid = paid, value = payout, skipped = skipped }
end)

-- Hands in secured money (SecuredMoney above, filled in server/robbery.lua) at a bank employee. Not
-- bound to a session: security may hand it in at ANY delivery point. Same payout share as a delivery.
TE.callback.register('te_transport:server:tryTurnInSecuredMoney', function(source)
    local player, reason = CheckPermission(source)
    if reason then return { ok = false, reason = reason } end

    local nearAny = false
    for _, point in ipairs(Config.DeliveryPoints) do
        if IsNearCoords(source, DeliveryCoords(point), 5.0) then
            nearAny = true
            break
        end
    end
    if not nearAny then return { ok = false, reason = 'no_permission' } end

    local amount = SecuredMoney[player.identifier]
    if not amount or amount <= 0 then return { ok = false, reason = 'no_secured_money' } end

    SetSecuredMoney(source, player.identifier, nil)
    local payout = math.floor(amount * Config.PayoutPercent / 100)
    local paid = PayCompany(payout, locale('reason_secured_money'))
    if not paid then
        -- nothing was booked: the player keeps it and can hand it in later
        SetSecuredMoney(source, player.identifier, (SecuredMoney[player.identifier] or 0) + amount)
        return { ok = false, reason = 'delivery_payout_failed' }
    end

    TransportLog('secured_money_turned_in', source, { player = player.getName(), secured = amount, payout = payout, paid = paid })

    return { ok = true, paid = paid, payout = payout }
end)

-- Last step: only when the vehicle is back at the spawn point it goes and the session ends
-- (DriverSessions frees the driver for the next transport here). A robbed van goes back as well, just without a payout.
TE.callback.register('te_transport:server:tryReturnVehicle', function(source, vehNetId)
    local session = GetSession(vehNetId)
    if not session or session.driver ~= source then return { ok = false, reason = 'no_permission' } end
    if not session.delivered and not session.robbery.doorOpen then return { ok = false, reason = 'no_permission' } end

    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    if not IsNearCoords(source, Config.SpawnPoint, 15.0)
        or (vehicle ~= 0 and DoesEntityExist(vehicle) and #(GetEntityCoords(vehicle) - Config.SpawnPoint) > 15.0) then
        return { ok = false, reason = 'return_at_hq' }
    end

    EndSession(session)
    return { ok = true }
end)

AddEventHandler('playerDropped', function()
    local src = source
    for _, session in pairs(ActiveSessions) do
        session.robbery.placing[src] = nil
        if session.driver ~= src and TransportCases.isHolder(session, src) then ReturnCase(session) end
    end

    -- Remove the vehicle of a driver who left instead of leaving it in the world.
    local session = DriverSessions[src] and ActiveSessions[DriverSessions[src]]
    if session then EndSession(session) end
end)

-- The van was deleted by something else (an admin, an impound script): without it the tour cannot end, and the driver
-- would stay busy until a reconnect.
AddEventHandler('entityRemoved', function(entity)
    if not next(ActiveSessions) then return end
    local session = ActiveSessions[NetworkGetNetworkIdFromEntity(entity)]
    if session then EndSession(session, 'vehicle_gone') end
end)

-- CreateVehicleServerSetter does not tie the vehicle to the resource: remove them on a restart.
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    local vans = ActiveSessions
    ActiveSessions = {}
    DriverSessions = {}
    for vehNetId, session in pairs(vans) do
        -- through te_bridge: the client of this resource stops as well and shows nothing any more
        pcall(function()
            bridge:notify(session.driver, { title = locale('notify_title'), text = locale('tour_ended_restart'), kind = 'warning', duration = 8000 })
        end)
        local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
        if DoesEntityExist(vehicle) then DeleteEntity(vehicle) end
    end
end)
