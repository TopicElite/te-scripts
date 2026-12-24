-- Where stash and wardrobe stand in the house. The residents set these points themselves:
-- whoever may furnish stands at the spot and sets it.
--
-- The state is kept on the assigned house in the column spots as JSON:
--
--   { wardrobe = { x, y, z }, menu = { x, y, z }, storage1 = { x, y, z }, storage2 = { x, y, z },
--     slots2 = 12 }
--
-- If a point is missing, the house does not have it yet - except wardrobe and house menu, which
-- then stand where the object puts them. slots2 only exists once the second stash has been bought,
-- and is its slot count.

Spots = {}

local RES = GetCurrentResourceName()

local KINDS = { wardrobe = true, menu = true, storage1 = true, storage2 = true }

--- Changes the state of a house and writes it. change gets the table and
--- changes it; if writing fails, everything stays as it was.
function Spots.Store(houseId, change)
    local house = Houses[houseId]
    if not house then return false end

    local before = house.spots or {}
    local after = {}

    for key, value in pairs(before) do after[key] = value end
    change(after)

    if not Housing.Set(houseId, 'spots', json.encode(after)) then return false end

    house.spots = after

    return true
end

--- Takes the points from a house, the second stash stays bought. Runs when the
--- interior changes: the old spots would end up anywhere in the new one.
function Spots.Reset(houseId)
    local house = Houses[houseId]
    if not house or not house.spots or not next(house.spots) then return end

    Spots.Store(houseId, function(spots)
        spots.wardrobe, spots.menu, spots.storage1, spots.storage2 = nil, nil, nil, nil
    end)

    Housing.Sync()
end

--- Is the player standing at this point of their house? The burglar finds the stash
--- even if the residents never set one up: then at the house menu.
function Spots.At(src, houseId, kind)
    local house = Houses[houseId]
    if not house or PlayerInHouse[FW.GetIdentifier(src)] ~= houseId then return false end

    local spot = house.spots and house.spots[kind]

    if not spot and kind == 'storage1' and house.robbing and ActiveRobbers[houseId] == src then
        spot = AllHouses[houseId] and AllHouses[houseId].menu
    end

    if not spot then return false end

    return Security.DistanceCheck(src, vec3(spot.x, spot.y, spot.z), Config.Warehouse.reach)
end

-- Puts a point where the player is standing. The position comes from the server, the
-- client only sends which point is meant.
local function setSpot(src, houseId, kind)
    local house = Houses[houseId]
    if not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    local ok, reason = Housing.Perm(src, houseId, 'build')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    if PlayerInHouse[FW.GetIdentifier(src)] ~= houseId then
        return Notify({ target = src, description = Lang.spots.go_inside, type = 'error' })
    end

    if kind == 'storage2' and not Housing.StashSlots(houseId, 2) then
        return Notify({ target = src, description = Lang.warehouse.second_missing, type = 'error' })
    end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return end

    local coords = GetEntityCoords(ped)
    local door = AllHouses[houseId] and AllHouses[houseId].door

    -- The same limit as for furnishing: no room lies further from the exit.
    if not door or #(coords - vec3(door.x, door.y, door.z)) > Config.Props.insideReach then
        return Notify({ target = src, description = Lang.props.outside_room, type = 'error' })
    end

    local spot = { x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z + 0.0 }

    if not Spots.Store(houseId, function(spots) spots[kind] = spot end) then
        Log.Error(RES, 'could not store the %s spot of house %s', kind, houseId)
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Housing.Sync()

    Notify({ target = src, description = Lang.spots.set:format(Lang.spots[kind]), type = 'success' })
    Audit.Log('SpotSet', src, houseId, 'Point', Lang.spots[kind])
end

RegisterNetEvent('te_housing:spots:set', function(houseId, kind)
    local src = source
    if type(houseId) ~= 'string' or not KINDS[kind] then return end
    if not Security.Cooldown('te_housing:spots', 1500, src) then return end
    Security.OnHouse(src, houseId, function() setSpot(src, houseId, kind) end)
end)

-- Buy the second stash. It starts as large as a new first one.
local function buySecond(src, houseId, seen)
    local ok, reason = Housing.Perm(src, houseId, 'warehouse')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    if not Security.Cooldown('te_housing:upgrade', Config.UpgradeCooldown * 1000, src) then
        return Notify({
            target = src,
            description = Lang.settings.upgrade_wait:format(Config.UpgradeCooldown),
            type = 'error',
        })
    end

    local house = Houses[houseId]

    if Housing.StashSlots(houseId, 2) then
        return Notify({ target = src, description = Lang.warehouse.second_owned, type = 'error' })
    end

    local cfg = Housing.WarehouseConfig(house.interiorId, houseId)
    local price = Economy.Price(Economy.Keys.warehouseSecond)
    if not price then
        return Notify({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end
    price = math.floor(price)
    if not Money.Agreed(src, price, seen) then return end

    if Money.Balance(src) < price then
        return Notify({ target = src, description = Lang.warehouse.second_cost:format(Audit.Money(price)), type = 'error' })
    end

    local booking = Lang.booking.second_stash:format(houseId)

    if price > 0 and not Money.Remove(src, price, booking) then
        return Notify({ target = src, description = Lang.warehouse.pay_failed, type = 'error' })
    end

    if not Spots.Store(houseId, function(spots) spots.slots2 = cfg.slotsMin end) then
        if price > 0 then Money.Add(src, price, Lang.booking.refund:format(booking)) end
        Log.Error(RES, 'could not store the second storage of house %s', houseId)
        return Notify({ target = src, description = Lang.warehouse.upgrade_fail, type = 'error' })
    end

    Housing.RegisterStash(houseId, house.slots, house.interiorId)
    Housing.Sync()

    Notify({ target = src, description = Lang.warehouse.second_done, type = 'success' })
    Housing.PaymentSlip(src, 'success', houseId, price, Lang.payment.second)
    Audit.Log('SecondWarehouse', src, houseId, 'Slots', cfg.slotsMin, 'Price', Audit.Money(price))
end

RegisterNetEvent('te_housing:warehouse:buySecond', function(houseId, seen)
    local src = source
    if type(houseId) ~= 'string' then return end
    Security.OnHouse(src, houseId, function() buySecond(src, houseId, seen) end)
end)
