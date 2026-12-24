-- Running orders. An order only lives in memory: from taking it at the broker through the search
-- ('hunt') and hot-wiring ('taken') to the delivery or until it fails.
--
-- The exact position of the vehicle never leaves the server. For every hint the client gets a shifted
-- point it only reads the name of the area or street from, and for the last stage a circle the vehicle
-- stands in somewhere.

ActiveOrders = {}          -- src -> order
local parked = {}          -- identifier -> order while the connection is lost
local byNet = {}           -- netId -> order
local placed = {}          -- identifier -> number of orders since server start

local serial = 0

local function vehicleOf(order)
    local entity = order.netId and NetworkGetEntityFromNetworkId(order.netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    return entity
end
Orders.VehicleOf = vehicleOf

--- A point in a random direction between min and max metres next to coords.
local function shifted(coords, min, max)
    local angle = math.random() * math.pi * 2
    local distance = min + math.random() * (max - min)
    return { x = coords.x + math.cos(angle) * distance, y = coords.y + math.sin(angle) * distance, z = coords.z }
end

local function plate()
    local out = {}

    for c in Config.PlatePattern:gmatch('.') do
        if c == '1' then out[#out + 1] = tostring(math.random(0, 9))
        elseif c == 'A' then out[#out + 1] = string.char(math.random(65, 90))
        else out[#out + 1] = c end
    end

    return table.concat(out)
end

local function freeSpot()
    local list = Config.Spots.list
    local players = {}

    for _, src in ipairs(FW.GetPlayers()) do
        local ped = GetPlayerPed(src)
        if ped ~= 0 then players[#players + 1] = GetEntityCoords(ped) end
    end

    local taken = {}
    for _, order in pairs(byNet) do taken[order.spot] = true end

    -- Start at random and go round: a free spot is always found if there is one, and none is preferred.
    local first = math.random(#list)
    for step = 0, #list - 1 do
        local index = (first + step - 1) % #list + 1
        local spot = list[index]
        local clear = not taken[index]

        for _, pos in ipairs(players) do
            if clear and #(pos - spot.xyz) < Config.Spots.clear then clear = false end
        end

        if clear then return index, spot end
    end
end

local function yardFor(spot)
    local far = {}

    for i, yard in ipairs(Config.Yards) do
        if #(yard.coords - spot.xyz) >= Config.YardMinDistance then far[#far + 1] = i end
    end

    if #far == 0 then return math.random(#Config.Yards) end
    return far[math.random(#far)]
end

--- What the client knows about its order.
local function view(order)
    local yard = Config.Yards[order.yard]

    return {
        id      = order.id,
        netId   = order.netId,
        label   = order.label,
        colour  = order.colour,
        plate   = order.hint >= 3 and order.plate or Orders.MaskPlate(order.plate),
        stage   = order.stage,
        hint    = order.hint,
        hints   = order.hints,
        left    = math.max(0, order.endsAt - os.time()),
        tracker = order.stage == 'taken' and order.tracker and not order.trackerOut or false,
        yard    = order.stage == 'taken' and { label = yard.label, x = yard.coords.x, y = yard.coords.y, z = yard.coords.z } or nil,
    }
end

local function push(order)
    if order.src then TriggerClientEvent('te_carsteal:order', order.src, view(order)) end
end
Orders.Push = push

--- New hint. point is the shifted point the client reads the name from; zone = the area, when it is known.
local function hint(order, level, point, radius, zone)
    order.hint = level
    order.hints[level] = { x = point.x, y = point.y, z = point.z, radius = radius, zone = zone }
    push(order)
end

local function finish(order)
    if order.src and ActiveOrders[order.src] == order then ActiveOrders[order.src] = nil end
    if parked[order.identifier] == order then parked[order.identifier] = nil end
    order.over = true
    Tracker.Stop(order)
end

--- Vehicle gone once no player is near any more.
local function despawnLater(order)
    CreateThread(function()
        while true do
            Wait(10000)

            local entity = vehicleOf(order)
            if not entity then break end

            local near = false
            local pos = GetEntityCoords(entity)
            for _, src in ipairs(FW.GetPlayers()) do
                local ped = GetPlayerPed(src)
                if ped ~= 0 and #(GetEntityCoords(ped) - pos) < Config.DespawnDistance then near = true break end
            end

            if not near then DeleteEntity(entity) break end
        end

        if order.netId then byNet[order.netId] = nil end
    end)
end

--- The order fails. reason: 'expired' | 'wrecked' | 'cancelled'
function Orders.Fail(order, reason)
    if order.over then return end

    finish(order)
    Reputation.Failed(order.identifier)

    if order.src then
        TriggerClientEvent('te_carsteal:order', order.src, nil)
        Notify(order.src, L('order_' .. reason), reason == 'cancelled' and 'info' or 'warn')
    end

    Report.Log('OrderFailed', order.src or order.identifier,
        'vehicle', order.label, 'plate', order.plate, 'reason', reason)

    -- Whoever had hot-wired the vehicle does not just drive on with a failed order: keys gone, doors shut.
    local entity = vehicleOf(order)
    if entity and order.stage == 'taken' then
        exports.te_bridge:removeKeys(order.netId, order.identifier)
        Entity(entity).state:set('locked', true, true)
        SetVehicleDoorsLocked(entity, 2)
    end

    if reason == 'cancelled' and order.stage == 'hunt' then
        if entity then DeleteEntity(entity) end
        if order.netId then byNet[order.netId] = nil end
    else
        despawnLater(order)
    end
end

--- Delivered: vehicle gone, order closed.
function Orders.Complete(order)
    finish(order)

    local entity = vehicleOf(order)
    if entity then DeleteEntity(entity) end
    if order.netId then byNet[order.netId] = nil end

    if order.src then TriggerClientEvent('te_carsteal:order', order.src, nil) end
end

local function spawn(order, spot)
    local entity = CreateVehicleServerSetter(joaat(order.model), 'automobile', spot.x, spot.y, spot.z, spot.w)

    local waited = 0
    while (not entity or entity == 0 or not DoesEntityExist(entity)) and waited < 3000 do
        Wait(50)
        waited = waited + 50
    end
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    -- Stays even when the client that simulates it drives away or leaves.
    SetEntityOrphanMode(entity, 2)
    SetVehicleNumberPlateText(entity, order.plate)
    SetVehicleColours(entity, order.paint, order.paint)
    SetVehicleDoorsLocked(entity, 2)

    local netId = NetworkGetNetworkIdFromEntity(entity)

    -- With a key script that can secure vehicles (te_bridge area keys, e.g. te_garage): under its key
    -- management without an owner, so getting in only works by its lock picking (door) and hot-wiring
    -- (driver seat). Without one the vehicle is only locked.
    order.secured = exports.te_bridge:secureVehicle(netId) == true
    Entity(entity).state:set('locked', true, true)
    Entity(entity).state:set('te_carsteal', { order = order.id, paint = order.paint }, true)

    return entity, netId
end

local taking = {}   -- identifier -> true while the vehicle of a new order is being created

--- Takes an offer. Returns true, or false and the reason (key in locales/).
function Orders.Take(src, offerId, zones)
    local identifier = FW.GetIdentifier(src)
    if not identifier then return false, 'failed' end
    if ActiveOrders[src] or parked[identifier] or taking[identifier] then return false, 'order_active' end

    if not Config.Police.canSteal and Orders.IsPoliceJob(FW.GetJobName(src)) then
        return false, 'order_police_job'
    end

    if Config.MaxOrdersPerRestart > 0 and (placed[identifier] or 0) >= Config.MaxOrdersPerRestart then
        return false, 'order_limit'
    end

    local offer = nil
    for _, o in ipairs(Offers.For(identifier).list) do
        if o.id == offerId then offer = o end
    end
    if not offer then return false, 'offer_gone' end

    if offer.tier > Orders.Tier(Reputation.Get(identifier).points) then return false, 'order_tier' end
    if #FW.GetPolice() < (Config.Police.minimum[offer.tier] or 0) then return false, 'order_police_few' end

    local spotIndex, spot = freeSpot()
    if not spot then return false, 'order_no_spot' end

    Offers.Take(identifier, offerId)

    serial = serial + 1
    local order = {
        id         = ('%x-%x'):format(serial, math.random(0x1000, 0xFFFF)),
        src        = src,
        identifier = identifier,
        model      = offer.model,
        label      = offer.label,
        tier       = offer.tier,
        pay        = offer.pay,
        paint      = offer.paint,
        colour     = offer.colour,
        tracker    = offer.tracker,
        plate      = plate(),
        spot       = spotIndex,
        yard       = yardFor(spot),
        stage      = 'hunt',
        hint       = 0,
        hints      = {},
        startedAt  = os.time(),
        endsAt     = os.time() + Config.OrderTime,
    }

    -- Creating the vehicle waits; a second request meanwhile would leave an order nobody holds.
    taking[identifier] = true
    local done, entity, netId = pcall(spawn, order, spot)
    taking[identifier] = nil
    if not done or not entity then return false, 'order_no_spot' end
    if FW.GetIdentifier(src) ~= identifier then   -- left or changed the character meanwhile
        DeleteEntity(entity)
        return false, 'failed'
    end

    order.netId = netId
    ActiveOrders[src] = order
    byNet[netId] = order
    placed[identifier] = (placed[identifier] or 0) + 1

    -- First hint: the area. A shifted point often lies in the next one, and only a client can read the name of a place,
    -- so it sends the areas of all spots and the server picks. A wrong list only misleads the player who sent it.
    local zone = type(zones) == 'table' and zones[spotIndex] or nil
    if type(zone) ~= 'string' or #zone > 12 or not zone:match('^[%w_]+$') then zone = nil end
    hint(order, 1, shifted(spot, 80.0, 250.0), nil, zone)
    Notify(src, L('order_taken', order.label), 'success')

    Report.Log('OrderTaken', src, 'vehicle', order.label, 'tier', order.tier,
        'plate', order.plate, 'tracker', order.tracker,
        'dropoff', Config.Yards[order.yard].label)

    return true
end

function Orders.Cancel(src)
    local order = ActiveOrders[src]
    if not order then return false end

    Orders.Fail(order, 'cancelled')
    return true
end

--- The vehicle counts as stolen: next stage, hint to the yard, tracker starts.
local function taken(order)
    if order.over or order.stage ~= 'hunt' then return end

    order.stage = 'taken'
    order.takenAt = os.time()
    push(order)

    if order.src then
        Notify(order.src, L('hint_taken', Config.Yards[order.yard].label), 'info')
    end

    Report.Log('VehicleTaken', order.src or order.identifier, 'vehicle', order.label,
        'plate', order.plate, 'tracker', order.tracker)

    Tracker.OnTaken(order)
end

local function thiefAtWheel(order, entity)
    local ped = order.src and GetPlayerPed(order.src) or 0
    return entity ~= nil and ped ~= 0 and GetPedInVehicleSeat(entity, -1) == ped
end

-- Hot-wired: te_garage writes the thief's own key into the state bag 'keys'. Only then the vehicle
-- counts as stolen. Without a key script that secured the vehicle the loop below counts the thief at the
-- wheel instead. The bag is only the nudge: the network owner can write it too, so the key script
-- confirms through te_bridge `hasKey`. A key script that cannot tell: the thief must sit at the wheel,
-- which is where hot-wiring happens.
AddStateBagChangeHandler('keys', nil, function(bagName, _, value)
    local netId = tonumber(bagName:match('^entity:(%d+)$'))
    local order = netId and byNet[netId]
    if not order or type(value) ~= 'table' then return end
    if not value['char:' .. order.identifier] then return end

    local ok, confirmed = pcall(function() return exports.te_bridge:hasKey(netId, order.identifier) end)
    if not ok or confirmed == nil then confirmed = thiefAtWheel(order, vehicleOf(order)) end
    if confirmed ~= true then return end
    taken(order)
end)

-- Hints, time running out, total loss. One loop for all orders.
CreateThread(function()
    while true do
        Wait(Config.Hints.check)

        local now = os.time()
        for _, order in pairs(byNet) do
            if not order.over then
                local entity = vehicleOf(order)

                -- A vehicle no client simulates yet only returns zeros on the server. A total loss therefore only counts
                -- once it has an owner and the engine really is at -4000.
                local engine = entity and NetworkGetEntityOwner(entity) ~= -1 and GetVehicleEngineHealth(entity) or 0

                if not entity then
                    Orders.Fail(order, 'wrecked')
                elseif engine ~= 0 and engine <= -3999 then
                    Orders.Fail(order, 'wrecked')
                elseif now >= order.endsAt then
                    Orders.Fail(order, 'expired')
                elseif order.stage == 'hunt' and not order.secured and thiefAtWheel(order, entity) then
                    taken(order)
                elseif order.stage == 'hunt' and order.src then
                    local ped = GetPlayerPed(order.src)
                    local pos = GetEntityCoords(entity)
                    local distance = ped ~= 0 and #(GetEntityCoords(ped) - pos) or math.huge

                    if order.hint < 2 and distance <= Config.Hints.street then
                        hint(order, 2, shifted(pos, 10.0, 35.0))
                    elseif order.hint < 3 and distance <= Config.Hints.close then
                        local radius = Config.Hints.circle
                        hint(order, 3, shifted(pos, 0.0, radius * 0.6), radius)
                    end
                end
            end
        end
    end
end)

--- Put an order aside for a later return: connection gone or a change of character. It fails after
--- Config.ReconnectGrace.
local function park(src)
    local order = ActiveOrders[src]
    if not order then return end

    ActiveOrders[src] = nil
    order.src = nil
    parked[order.identifier] = order
    Tracker.Pause(order)

    local stamp = os.time()
    order.droppedAt = stamp

    SetTimeout(Config.ReconnectGrace * 1000, function()
        if parked[order.identifier] == order and order.droppedAt == stamp then
            Orders.Fail(order, order.stage == 'hunt' and 'cancelled' or 'expired')
        end
    end)
end

AddEventHandler('playerDropped', function() park(source) end)

-- Several characters: logging out without disconnecting sends no playerDropped.
AddEventHandler('te_bridge:characterUnloaded', function(src) park(tonumber(src)) end)

-- te_bridge triggers it locally on the server, a client cannot send it.
AddEventHandler('te_bridge:characterLoaded', function(src)
    src = tonumber(src)
    local identifier = src and FW.GetIdentifier(src)

    -- Another character on the same connection: its order does not belong here.
    local held = src and ActiveOrders[src]
    if held and held.identifier ~= identifier then park(src) end

    local order = identifier and parked[identifier]
    if not order then return end

    parked[identifier] = nil
    order.src = src
    order.droppedAt = nil
    ActiveOrders[src] = order

    push(order)
    Notify(src, L('order_restored'), 'info')
    Tracker.Resume(order)
end)

--- For the admin command.
function Orders.All()
    local out = {}

    for _, order in pairs(byNet) do
        if not order.over then out[#out + 1] = order end
    end

    return out
end

function Orders.ByNet(netId)
    return byNet[netId]
end

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    for _, order in pairs(byNet) do
        local entity = vehicleOf(order)
        if entity then DeleteEntity(entity) end
    end
end)
