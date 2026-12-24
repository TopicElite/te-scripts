-- Robbing a transport: thermite and C4 at the rear doors, defusing by security, loot on the ground.
-- Police alert through the te_bridge area `dispatch`, items and money through te_bridge.

local bridge = exports.te_bridge
local locale = TE.locale

-- The loot stays on the ground when the tour is over (the driver returned the empty van or left), so it has a table of
-- its own next to ActiveSessions.
---@type table<number, TransportSession>
local RobbedSessions = {}

---@param coords vector3
---@param title string
local function TriggerDispatch(coords, title)
    pcall(function()
        bridge:dispatch({
            title = title,
            text = locale('dispatch_text'),
            coords = coords,
            code = Config.DispatchCode,
            priority = 3,
            location = locale('blip_transport'),
            jobs = Config.DispatchJobs,
        })
    end)
end

--- True when the player belongs to the transport company with the minimum rank.
---@param source number
---@return boolean isSecurity
local function IsSecurity(source)
    local player = TE.getPlayer(source)
    if not player then return false end
    return player.job.name == Config.Job.Name and player.job.grade >= Config.Job.MinRank
end

-- Metres to the middle of the van: its rear doors are over 4 m from there and the options reach 2 m from them.
local VEHICLE_REACH = 8.0

---@param source number
---@param vehNetId number
---@param maxDist number
---@return boolean
local function IsNearVehicle(source, vehNetId, maxDist)
    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    if not DoesEntityExist(vehicle) then return false end
    -- Against the position the SERVER knows, never against coordinates the client sends.
    return IsNearCoords(source, GetEntityCoords(vehicle), maxDist)
end

--- Takes one item of `item` from the player. → true when it was there and is gone.
---@param source number
---@param item string
---@return boolean
local function TakeItem(source, item)
    if (tonumber(bridge:getItemCount(source, item)) or 0) < 1 then return false end
    return bridge:removeItem(source, item, 1) == true
end

local KINDS = {
    thermite = { item = Config.Thermite.item, placeMs = Config.Thermite.placeWait, liveMs = Config.Thermite.burnWait,
        defuseMs = Config.Thermite.defuseWindow, bag = 'te_transport_thermite', alert = 'dispatch_thermite' },
    c4 = { item = Config.C4.item, placeMs = Config.C4.placeDuration, liveMs = Config.C4.countdown,
        defuseMs = Config.C4.defuseWindow, bag = 'te_transport_c4', alert = 'dispatch_c4' },
}

--- The van of a session as the server sees it, nil when it is gone.
local function VanOf(vehNetId)
    local vehicle = NetworkGetEntityFromNetworkId(vehNetId)
    return vehicle ~= 0 and DoesEntityExist(vehicle) and vehicle or nil
end

--- Shows a charge to every client the van streams to, now or later; an event would miss whoever arrives while it runs.
--- No coordinates: the client puts the prop on the doors of the van it sees.
local function ShowCharge(vehNetId, kind, charge)
    local vehicle = VanOf(vehNetId)
    if not vehicle then return end
    Entity(vehicle).state:set(KINDS[kind].bag, charge and { active = true, defusable = charge.defusable } or false, true)
end

--- Common checks of the two steps below. → session, kind table, or nil and the refusal
local function CheckCharge(source, vehNetId, kind)
    local spec = type(kind) == 'string' and KINDS[kind]
    local session = spec and GetSession(vehNetId)
    if not session then return nil, { ok = false, reason = 'charge_failed' } end
    if session.testMode then return nil, { ok = false, reason = 'charge_not_here' } end
    local ped = GetPlayerPed(source)
    if ped == 0 or GetEntityHealth(ped) <= 0 then return nil, { ok = false, reason = 'charge_failed' } end
    if not IsNearVehicle(source, vehNetId, VEHICLE_REACH) then
        return nil, { ok = false, reason = 'too_far_from_vehicle' }
    end
    return session, spec
end

--- For the options on the van: which charges the player carries.
TE.callback.register('te_transport:server:charges', function(source)
    local has = {}
    for kind, spec in pairs(KINDS) do has[kind] = (tonumber(bridge:getItemCount(source, spec.item)) or 0) > 0 end
    return has
end)

-- Before the animation: nobody kneels at the door without the item, and the server knows since when somebody does.
TE.callback.register('te_transport:server:startCharge', function(source, vehNetId, kind)
    local session, spec = CheckCharge(source, vehNetId, kind)
    if not session then return spec end
    if (tonumber(bridge:getItemCount(source, spec.item)) or 0) < 1 then return { ok = false, reason = 'missing_item' } end

    local now = GetGameTimer()
    local ok, reason = TransportCharges.start(session.robbery, source, kind, now, spec.placeMs)
    if not ok then return { ok = false, reason = reason } end

    -- Attaching C4 takes long and is seen by passers-by: the alert comes at the start, for thermite once it burns.
    if kind == 'c4' and TransportCharges.alert(session.robbery, kind, now) then
        TriggerDispatch(GetEntityCoords(VanOf(vehNetId)), locale(spec.alert))
    end
    return { ok = true }
end)

---@param session TransportSession
---@param vehNetId number
---@param method 'thermite'|'c4'
local function BreachVehicle(session, vehNetId, method)
    -- The session must still be the active one: a timer can fire long after the driver left, while
    -- `session` (closure) still points at the old table; that would make loot out of nothing.
    if ActiveSessions[vehNetId] ~= session then return end
    if session.robbery.doorOpen then return end
    local vehicle = VanOf(vehNetId)
    if not vehicle then return end
    session.robbery.doorOpen = true
    local coords = GetEntityCoords(vehicle)

    -- Whatever else sticks on the doors goes with them; a client that streams the van in later would otherwise show
    -- it as still running.
    for kind in pairs(KINDS) do
        session.robbery.charges[kind] = nil
        ShowCharge(vehNetId, kind, nil)
    end
    session.robbery.placing = {}

    -- A case in somebody's hands belongs to the loot as well, or it would be worth money twice.
    local holder = session.case and session.case.holder
    session.case = nil
    if holder and GetPlayerName(holder) then
        TriggerClientEvent('te_transport:client:caseReturned', holder, 'case_robbed')
    end

    -- Only what the bank did not take yet: cases handed over are paid for.
    local chunkValue = math.floor(TransportCases.lootValue(session) / Config.LootPropCount)
    local lootProps = {}

    for i = 1, chunkValue > 0 and Config.LootPropCount or 0 do
        local angle = math.random() * 2 * math.pi
        -- 4 to 7 m from the middle: closer, piles of a long truck could end up under the chassis.
        local dist = 4.0 + math.random() * 3.0
        local offset = vector3(math.cos(angle) * dist, math.sin(angle) * dist, 0.0)
        local lootId = ('%s_%d'):format(vehNetId, i)
        lootProps[lootId] = { coords = coords + offset, value = chunkValue, taken = false }
    end

    session.robbery.lootProps = lootProps
    RobbedSessions[vehNetId] = session

    TriggerClientEvent('te_transport:client:vehicleBreached', -1, vehNetId, method, lootProps)

    SyncTour(session)
    TransportLog('breached', nil, { method = method, session = vehNetId, value = session.value })
end

local warned = {}   -- [src] = true: one line per player, an honest client never gets here
AddEventHandler('playerDropped', function() warned[source] = nil end)

local function WarnOnce(source, kind)
    if warned[source] then return end
    warned[source] = true
    pcall(function() bridge:log('te_transport.charge_refused', 'warn', source, { kind = kind }) end)
end

-- The bar is over. The item goes, the charge runs on the server alone; position and effects follow the van.
TE.callback.register('te_transport:server:finishCharge', function(source, vehNetId, kind)
    local session, spec = CheckCharge(source, vehNetId, kind)
    if not session then return spec end

    local now = GetGameTimer()
    local robbery = session.robbery
    local charge, reason = TransportCharges.place(robbery, source, kind, now)
    if not charge then
        if reason == 'charge_failed' then WarnOnce(source, kind) end
        return { ok = false, reason = reason }
    end
    if not TakeItem(source, spec.item) then
        if robbery.charges[kind] == charge then robbery.charges[kind] = nil end
        return { ok = false, reason = 'missing_item' }
    end

    ShowCharge(vehNetId, kind, charge)
    if kind == 'thermite' and TransportCharges.alert(robbery, kind, now) then
        TriggerDispatch(GetEntityCoords(GetPlayerPed(source)), locale(spec.alert))
    end

    -- True while this very charge still runs: not taken off, not another one placed later, the tour still on.
    local function running()
        return ActiveSessions[vehNetId] == session and robbery.charges[kind] == charge
    end

    -- The window to take it off ends BEFORE it goes off: from then on it runs but can no longer be removed.
    SetTimeout(spec.defuseMs, function()
        if not running() then return end
        charge.defusable = false
        ShowCharge(vehNetId, kind, charge)
    end)

    SetTimeout(spec.liveMs, function()
        if not running() then return end
        if kind == 'c4' then TriggerClientEvent('te_transport:client:c4Exploded', -1, vehNetId) end
        BreachVehicle(session, vehNetId, kind)
    end)

    return { ok = true }
end)

local function Defuse(source, vehNetId, kind, message)
    local session = GetSession(vehNetId)
    if not session or not IsSecurity(source) then return end
    if not IsNearVehicle(source, vehNetId, VEHICLE_REACH) then return end

    local ok, reason = TransportCharges.defuse(session.robbery, kind)
    if not ok then
        if reason then TE.notify(source, locale(reason), 'error') end
        return
    end
    ShowCharge(vehNetId, kind, nil)
    -- Only a message: nothing lasting to replicate.
    TriggerClientEvent('te_transport:client:chargeRemoved', -1, vehNetId, message)
end

RegisterNetEvent('te_transport:server:removeThermite', function(vehNetId)
    Defuse(source, vehNetId, 'thermite', 'thermite_removed')
end)

RegisterNetEvent('te_transport:server:defuseC4', function(vehNetId)
    Defuse(source, vehNetId, 'c4', 'c4_defused')
end)

--- Pays loot to a player who is not security: black money where the framework has it, else the item
--- of Config.LootItem, one piece with its worth or one piece per unit of money (Config.LootItemMode). → true when it
--- was paid.
---@param source number
---@param value number
---@return boolean
local function PayLoot(source, value)
    if bridge:addMoney(source, 'black', value) == true then return true end
    if not Config.LootItem then return false end

    local count, metadata = 1, { worth = value }
    if Config.LootItemMode == 'amount' then count, metadata = value, nil end
    -- ox_inventory shows only the description of a piece, not its other metadata
    if metadata and bridge:getInventorySystem() == 'ox_inventory' then metadata.description = TransportMoney(value, TE.getLocale()) end

    if not bridge:canCarryItem(source, Config.LootItem, count, metadata) then return false end
    return bridge:addItem(source, Config.LootItem, count, metadata) == true
end

TE.callback.register('te_transport:server:tryCollectLoot', function(source, vehNetId, lootId)
    local session = RobbedSessions[vehNetId]
    if not session then return { ok = false } end

    local loot = session.robbery.lootProps[lootId]
    if not loot or loot.taken then return { ok = false, reason = 'loot_gone' } end

    if not IsNearCoords(source, loot.coords, 3.0) then return { ok = false, reason = 'no_permission' } end

    -- Anybody may pick the money up once the doors are open, with or without a job. What one gets
    -- differs: security gets no black money (wrong for a guard) but a credit (SecuredMoney in
    -- server/main.lua) to hand in at a bank employee for a share of the value.
    local player = TE.getPlayer(source)
    if not player then return { ok = false, reason = 'no_permission' } end

    local isSecurity = IsSecurity(source)

    -- Taken before anything is paid: paying may wait, and a second call meanwhile must find nothing.
    loot.taken = true
    if isSecurity then
        SetSecuredMoney(source, player.identifier, (SecuredMoney[player.identifier] or 0) + loot.value)
    elseif not PayLoot(source, loot.value) then
        loot.taken = false
        return { ok = false, reason = 'loot_no_room' }
    end

    TriggerClientEvent('te_transport:client:lootTaken', -1, vehNetId, lootId)

    TransportLog('loot_collected', source, {
        player = player.getName(), job = player.job.name, value = loot.value, secured = isSecurity,
    })

    return { ok = true, value = loot.value, secured = isSecurity }
end)
