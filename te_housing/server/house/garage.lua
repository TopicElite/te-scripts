-- Connection of the house garages to te_garage.
--
-- Division of work: te_housing knows the houses, their owners and key holders and
-- draws the garage marker itself. te_garage manages the vehicles. Every house garage
-- runs there as "house_<house number>", exactly as it is stored in
-- owned_vehicles.garage_id - that is why the name stays unchanged even though the
-- resource is called differently now.
--
-- Who may use it, te_garage asks back here on every opening. That way a house sale
-- or a revoked key takes effect immediately.

local RES = GetCurrentResourceName()
local GARAGE = 'te_garage'

local function garageId(houseId)
    return ('house_%s'):format(houseId)
end

local function ready()
    return GetResourceState(GARAGE) == 'started'
end

exports('HasGarageAccess', function(src, houseId)
    if not src or not houseId then return false end

    local identifier = FW.GetIdentifier(src)
    if not identifier then return false end

    return Housing.HasAccess(tostring(houseId), identifier) == true
end)

local function register(houseId, data)
    if not ready() then return false end
    if not data or not data.garage then return false end

    -- A house has exactly one parking spot: for te_garage it is location and spawn
    -- point at the same time.
    return exports[GARAGE]:RegisterGarage(garageId(houseId), {
        label  = Lang.garage.title:format(houseId),
        type   = 'car',
        coords = data.garage,
        spawn  = data.garage,
        access = { resource = RES, id = tostring(houseId) },
    })
end

local function registerAll()
    if not ready() then return 0 end

    local added = 0
    for houseId, data in pairs(AllHouses) do
        if data.garage and not exports[GARAGE]:HasGarage(garageId(houseId)) then
            if register(houseId, data) then added = added + 1 end
        end
    end

    return added
end

--- A house was created, removed or got another garage: te_garage hears of it at once.
function Housing.SyncGarage(houseId)
    houseId = tostring(houseId)
    if not ready() then return false end

    local ok, result = pcall(function()
        local data = AllHouses[houseId]
        if data and data.garage then return register(houseId, data) end
        return exports[GARAGE]:UnregisterGarage(garageId(houseId))
    end)
    if not ok then Log.Warn(RES, 'house %s: %s did not take the garage: %s', houseId, GARAGE, tostring(result)) end
    return ok and result == true
end

exports('RegisterHouseGarage', function(houseId)
    houseId = tostring(houseId)
    return register(houseId, AllHouses[houseId])
end)

exports('UnregisterHouseGarage', function(houseId)
    if not ready() then return false end
    return exports[GARAGE]:UnregisterGarage(garageId(tostring(houseId)))
end)

CreateThread(function()
    while not HousingReady do Wait(250) end

    if not ready() then
        Log.Info(RES, '%s is not running, house garages stay off until it starts', GARAGE)
    end
    while not ready() do Wait(1000) end

    Log.Debug(RES, 'registered %d house garage(s) with %s', registerAll(), GARAGE)

    -- The net below Housing.SyncGarage, for what te_garage lost or refused. Costs one table iteration.
    while true do
        Wait(5 * 60 * 1000)
        local added = registerAll()
        if added > 0 then
            Log.Debug(RES, 'registered %d new house garage(s)', added)
        end
    end
end)

-- te_garage loses all registrations on restart, they only live in memory.
AddEventHandler('onResourceStart', function(resource)
    if resource ~= GARAGE then return end

    CreateThread(function()
        Wait(2000)
        while not HousingReady do Wait(250) end
        Log.Debug(RES, '%s restarted, registered %d house garage(s) again', GARAGE, registerAll())
    end)
end)

Garages = {}

local owned = {}
local offers = {}
local LEGACY = { 'garage2', 'garage6', 'eclipse', 'eclipse' }

local function hallSpec(hall)
    for _, row in ipairs(Config.Garage.halls) do
        if row.hall == hall then return row end
    end
    return nil
end

local function hallLabel(hall)
    local spec = hallSpec(hall)
    return spec and spec.label or tostring(hall)
end

function Garages.Load()
    owned = {}
    for _, row in ipairs(DB.Query('SELECT `id`, `house_id`, `identifier`, `level`, `hall`, `floors`, `deco` FROM `te_housing_garages` ORDER BY `id`')) do
        local houseId = tostring(row.house_id)
        local hall, floors = row.hall, tonumber(row.floors) or 1
        if not hall or hall == '' then
            local level = tonumber(row.level) or 1
            hall = LEGACY[level] or LEGACY[1]
            floors = level == 4 and 2 or 1
            DB.Async('UPDATE `te_housing_garages` SET `hall` = @hall, `floors` = @floors WHERE `id` = @id',
                { ['@hall'] = hall, ['@floors'] = floors, ['@id'] = row.id })
        end
        local entry = { id = row.id, identifier = row.identifier, hall = hall, floors = floors, deco = tonumber(row.deco) or 1 }
        local current = owned[houseId]
        local owner = Houses[houseId] and Houses[houseId].owner
        if not current or (row.identifier == owner and current.identifier ~= owner) then
            owned[houseId] = entry
        end
    end
end

function Garages.Get(houseId)
    return owned[houseId]
end

function Garages.ForgetHouse(houseId)
    owned[houseId] = nil
    DB.Async('DELETE FROM `te_housing_garages` WHERE `house_id` = @house', { ['@house'] = houseId })
end

local function isOwner(src, houseId)
    local house = Houses[houseId]
    local identifier = FW.GetIdentifier(src)
    return house ~= nil and identifier ~= nil and house.owner == identifier
end

local function mayUse(src, houseId)
    if not Houses[houseId] then return false, Lang.common.no_house end
    local ok = Housing.Perm(src, houseId, 'garage')
    if not ok then return false, Lang.garage.no_right end
    return true
end

local function atGarage(src, houseId, radius)
    local data = AllHouses[houseId]
    if not data or not data.garage then return false end
    return Security.DistanceCheck(src, vec3(data.garage.x, data.garage.y, data.garage.z), radius or 15.0)
end

local function near(a, b, radius)
    local pa, pb = GetPlayerPed(a), GetPlayerPed(b)
    if pa == 0 or pb == 0 then return false end
    return #(GetEntityCoords(pa) - GetEntityCoords(pb)) <= radius
end

exports('GarageHall', function(src, houseId)
    houseId = tostring(houseId)
    local identifier = FW.GetIdentifier(src)
    if not identifier or not mayUse(src, houseId) then return false, 'no_access' end

    local row = Garages.Get(houseId)
    if not row or not row.hall then return false, 'hall_not_bought' end

    return { hall = row.hall, floors = row.floors, deco = row.deco, home = true, manage = isOwner(src, houseId) }
end)

exports('ReturnFromGarage', function(src, houseId)
    houseId = tostring(houseId)
    local identifier = FW.GetIdentifier(src)
    if not identifier or not Housing.HasAccess(houseId, identifier) then return false end

    Housing.SetInside(src, houseId)
    TriggerClientEvent('te_housing:house:entered', src, houseId)
    return true
end)

local function floorPrice()
    local price = Economy.Price(Economy.GarageFloorKey())
    return price and math.floor(price) or nil
end

TE.callback.register('garage:info', function(src, houseId)
    if type(houseId) ~= 'string' or (not Houses[houseId] and not AllHouses[houseId]) then return nil end
    local identifier = FW.GetIdentifier(src)
    if not identifier then return nil end

    local allowed = Houses[houseId] and mayUse(src, houseId) or false
    local row = Garages.Get(houseId)
    local info = { right = allowed, agent = Housing.IsAgent(src) == true }

    if row and allowed then
        info.hall, info.label, info.floors = row.hall, hallLabel(row.hall), row.floors
        if isOwner(src, houseId) then
            info.floor = { next = row.floors + 1, price = floorPrice() }
        end
    end

    return info
end)

--- seen: the price the owner confirmed; false for te_garage, which asks itself.
local function payFloor(src, houseId, seen)
    if not isOwner(src, houseId) then return nil, 'not_owner' end

    local identifier = FW.GetIdentifier(src)
    local row = Garages.Get(houseId)
    if not row then return nil, 'not_owner' end

    local price = Economy.Price(Economy.GarageFloorKey())
    if not price then return nil, 'price_unavailable' end
    price = math.floor(price)
    if seen ~= false and math.tointeger(tonumber(seen)) ~= price then return nil, 'price_changed' end

    local missing = price - Money.Balance(src)
    if missing > 0 then return nil, 'no_money', missing end

    local floors = row.floors + 1
    local booking = Lang.garage.booking_floor:format(houseId, floors)
    if not Money.Remove(src, price, booking) then return nil, 'no_money', price end

    if DB.Update('UPDATE `te_housing_garages` SET `floors` = @floors WHERE `id` = @id',
        { ['@floors'] = floors, ['@id'] = row.id }) <= 0 then
        Money.Add(src, price, booking)
        return nil, 'db_error'
    end

    row.floors = floors
    Log.Debug(RES, 'house %s: %s bought garage floor %d for %d', houseId, identifier, floors, price)
    return floors
end

--- One floor at a time per house, also when it is bought here and through te_garage in the same moment.
local function buyFloor(src, houseId, seen)
    local result = {}
    if not Security.Exclusive('house:' .. houseId, function() result = table.pack(payFloor(src, houseId, seen)) end) then
        return nil, 'bad_input'
    end
    return table.unpack(result, 1, result.n)
end

RegisterNetEvent('te_housing:garage:buyFloor', function(houseId, seen)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:garage', 1500, src) then return end

    if not isOwner(src, houseId) then
        return Notify({ target = src, description = Lang.garage.owner_only, type = 'error' })
    end
    if not atGarage(src, houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end
    if not Garages.Get(houseId) then
        return Notify({ target = src, description = Lang.garage.not_bought, type = 'error' })
    end

    local floors, why, amount = buyFloor(src, houseId, tonumber(seen) or 0)
    if not floors then
        local text = why == 'no_money' and Lang.garage.no_money:format(Audit.Money(amount))
            or why == 'db_error' and Lang.common.db_error
            or why == 'bad_input' and Lang.common.house_busy
            or why == 'price_changed' and Lang.common.price_changed
            or Lang.common.price_unavailable
        return Notify({ target = src, description = text, type = 'error' })
    end
    Notify({ target = src, type = 'success', description = Lang.garage.done_floor:format(floors) })
end)

exports('GarageFloorPrice', function(src, houseId)
    houseId = tostring(houseId)
    if not isOwner(src, houseId) or not Garages.Get(houseId) then return nil end
    local price = Economy.Price(Economy.GarageFloorKey())
    return price and math.floor(price) or nil
end)

exports('BuyGarageFloor', function(src, houseId)
    src = tonumber(src)
    if not src or not Security.Cooldown('te_housing:garage', 1500, src) then return false, 'bad_input' end
    local floors, why = buyFloor(src, tostring(houseId), false)
    return floors or false, why
end)

local function agentChecks(src, houseId)
    if not Housing.IsAgent(src) then return false, Lang.common.no_access end
    if type(houseId) ~= 'string' or not AllHouses[houseId] then return false, Lang.common.no_house end
    if not atGarage(src, houseId) then return false, Lang.common.too_far end
    return true
end

TE.callback.register('garage:agent', function(src, houseId)
    if not agentChecks(src, houseId) then return nil end

    local halls = {}
    for _, row in ipairs(Config.Garage.halls) do
        halls[#halls + 1] = { hall = row.hall, label = row.label, price = Economy.Price(Economy.GarageKey(row.hall)) }
    end

    local players = {}
    for _, id in ipairs(GetPlayers()) do
        id = tonumber(id)
        if id ~= src and near(src, id, Config.Garage.nearRadius) then
            local row = Garages.Get(houseId)
            local owner = isOwner(id, houseId)
            players[#players + 1] = {
                id = id, name = FW.GetName(id) or ('#' .. id),
                right = owner,
                current = owner and row and hallLabel(row.hall) or nil,
            }
        end
    end

    return { halls = halls, players = players }
end)

RegisterNetEvent('te_housing:garage:show', function(houseId, hall, targetId)
    local src = source
    if not Security.Cooldown('te_housing:garage', 1500, src) then return end
    local ok, reason = agentChecks(src, houseId)
    if not ok then return Notify({ target = src, description = reason, type = 'error' }) end
    if not hallSpec(hall) then return end
    if not ready() then return Notify({ target = src, description = Lang.garage.missing, type = 'error' }) end

    targetId = tonumber(targetId)
    if targetId and not near(src, targetId, Config.Garage.nearRadius) then
        return Notify({ target = src, description = Lang.garage.customer_far, type = 'error' })
    end

    local shown, why = exports[GARAGE]:ShowHall(src, targetId, garageId(houseId), hall)
    if not shown then
        Log.Debug(RES, 'house %s: showroom %s failed (%s)', houseId, hall, tostring(why))
        return Notify({ target = src, description = Lang.garage.show_failed, type = 'error' })
    end

    Log.Debug(RES, 'house %s: %s shows garage %s to %s', houseId, FW.GetIdentifier(src) or '?', hall, tostring(targetId))
end)

RegisterNetEvent('te_housing:garage:offer', function(houseId, hall, targetId)
    local src = source
    if not Security.Cooldown('te_housing:garage', 1500, src) then return end
    local ok, reason = agentChecks(src, houseId)
    if not ok then return Notify({ target = src, description = reason, type = 'error' }) end

    local spec = hallSpec(hall)
    if not spec then return end

    targetId = tonumber(targetId)
    if not targetId or not FW.GetIdentifier(targetId) then
        return Notify({ target = src, description = Lang.common.player_offline, type = 'error' })
    end
    if not near(src, targetId, Config.Garage.nearRadius) then
        return Notify({ target = src, description = Lang.garage.customer_far, type = 'error' })
    end
    if not isOwner(targetId, houseId) then
        return Notify({ target = src, description = Lang.garage.customer_no_right, type = 'error' })
    end

    local row = Garages.Get(houseId)
    if row and row.hall == hall then
        return Notify({ target = src, description = Lang.garage.customer_same, type = 'error' })
    end
    if offers[targetId] and offers[targetId].expires > os.time() then
        return Notify({ target = src, description = Lang.garage.offer_running, type = 'error' })
    end

    local price = Economy.Price(Economy.GarageKey(hall))
    local sharePct = Economy.Price(Economy.GarageShareKey())
    if not price or not sharePct then
        return Notify({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end
    price = math.floor(price)
    local share = math.floor(price * math.min(math.max(sharePct, 0), 100) / 100)

    offers[targetId] = {
        houseId = houseId, hall = hall, price = price, share = share, agent = src,
        agentName = FW.GetName(src) or '?', expires = os.time() + Config.Garage.offerSeconds,
    }

    TriggerClientEvent('te_housing:garage:offered', targetId, {
        houseId = houseId, label = spec.label, price = Audit.Money(price), agentName = offers[targetId].agentName,
        replaces = row and hallLabel(row.hall) or nil,
    })
    Notify({ target = src, description = Lang.garage.offer_sent:format(FW.GetName(targetId) or '?'), type = 'success' })
end)

local function respond(src, offer, accepted)
    local agent = offer.agent
    if offer.expires < os.time() then
        return Notify({ target = src, description = Lang.garage.offer_expired, type = 'error' })
    end
    if accepted ~= true then
        Notify({ target = agent, description = Lang.garage.offer_declined:format(FW.GetName(src) or '?'), type = 'inform' })
        return
    end

    local houseId, hall = offer.houseId, offer.hall
    if not isOwner(src, houseId) then
        return Notify({ target = src, description = Lang.garage.owner_only, type = 'error' })
    end

    local total = offer.price
    local missing = total - Money.Balance(src)
    if missing > 0 then
        Notify({ target = agent, description = Lang.garage.offer_no_money, type = 'error' })
        return Notify({ target = src, description = Lang.garage.no_money:format(Audit.Money(missing)), type = 'error' })
    end

    local booking = Lang.garage.booking:format(houseId, hallLabel(hall))
    if not Money.Remove(src, total, booking) then
        return Notify({ target = src, description = Lang.garage.no_money:format(Audit.Money(total)), type = 'error' })
    end

    local identifier = FW.GetIdentifier(src)
    local row = Garages.Get(houseId)
    local written
    if row then
        written = DB.Update('UPDATE `te_housing_garages` SET `hall` = @hall, `floors` = 1, `identifier` = @identifier WHERE `id` = @id',
            { ['@hall'] = hall, ['@identifier'] = identifier, ['@id'] = row.id }) > 0
    else
        local id = DB.Insert([[
            INSERT INTO `te_housing_garages` (`house_id`, `identifier`, `level`, `hall`, `floors`, `deco`, `created_at`)
            VALUES (@house, @identifier, 1, @hall, 1, 1, @now)
        ]], { ['@house'] = houseId, ['@identifier'] = identifier, ['@hall'] = hall, ['@now'] = os.time() })
        if id then
            owned[houseId] = { id = id, identifier = identifier, hall = hall, floors = 1, deco = 1 }
            written = true
        end
    end

    if not written then
        Money.Add(src, total, booking)
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    if row then
        local before = row.hall
        row.hall, row.floors, row.identifier = hall, 1, identifier
        if before ~= hall and Props.StoreArea(houseId, Config.Garage.decoBase + row.deco) > 0 then
            Notify({ target = src, description = Lang.garage.deco_stored, type = 'inform' })
        end
    end

    if offer.share > 0 then
        Money.AddJob(Config.Agents.job, offer.share, Lang.booking.garage_share:format(houseId))
    end

    Log.Debug(RES, 'house %s: %s bought garage %s for %d (agency %d)', houseId, identifier, hall, offer.price, offer.share)
    Notify({ target = src, type = 'success', description = Lang.garage.done_buy:format(hallLabel(hall)) })
    Notify({ target = agent, type = 'success',
        description = Lang.garage.offer_done:format(FW.GetName(src) or '?', hallLabel(hall)) })
end

RegisterNetEvent('te_housing:garage:respond', function(accepted)
    local src = source
    local offer = offers[src]
    offers[src] = nil
    if not offer then return end

    Security.OnHouse(src, offer.houseId, function() respond(src, offer, accepted) end)
end)

AddEventHandler('playerDropped', function()
    offers[source] = nil
end)

RegisterNetEvent('te_housing:garage:toGarage', function(houseId)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:garage', 1500, src) then return end
    if not ready() then return Notify({ target = src, description = Lang.garage.missing, type = 'error' }) end

    local identifier = FW.GetIdentifier(src)
    if not identifier or PlayerInHouse[identifier] ~= houseId then return end

    local ok, reason = mayUse(src, houseId)
    if not ok then return Notify({ target = src, description = reason, type = 'error' }) end
    if not Garages.Get(houseId) then
        return Notify({ target = src, description = Lang.garage.not_bought, type = 'error' })
    end

    Housing.SetInside(src, nil)
    TriggerClientEvent('te_housing:garage:leftHouse', src)

    local entered, why = exports[GARAGE]:EnterHallFrom(src, garageId(houseId))
    if not entered then
        Housing.SetInside(src, houseId)
        TriggerClientEvent('te_housing:house:entered', src, houseId)
        Log.Debug(RES, 'house %s: %s could not enter the garage (%s)', houseId, identifier, tostring(why))
    end
end)

