-- Buying a vehicle: stock, balance, vehicle through te_bridge, then the coins; every step undone on failure.

Purchase = {}

local busy = {}
local PLATE_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'

local function randomPlate()
    local s = ''
    for _ = 1, 8 do
        local r = math.random(#PLATE_CHARS)
        s = s .. PLATE_CHARS:sub(r, r)
    end
    return s
end

local function uniquePlate()
    for _ = 1, 50 do
        local plate = randomPlate()
        if Bridge.PlateTaken(plate) == false then return plate end
    end
    return nil
end

local function takeStock(id)
    return MySQL.update.await('UPDATE `te_coinshop_items` SET `stock` = `stock` - 1 WHERE `id` = ? AND `stock` > 0', { id }) == 1
end

local function returnStock(id)
    MySQL.update.await('UPDATE `te_coinshop_items` SET `stock` = `stock` + 1 WHERE `id` = ? AND `stock` >= 0', { id })
end

--- The vehicle goes into the framework's vehicle table through te_bridge, parked in `garage`.
local function insertVehicle(src, item, garage)
    for _ = 1, 3 do
        local plate = uniquePlate()
        if not plate then break end
        local props = Bridge.Paint()
        props.model, props.plate = joaat(item.model), plate
        local ok, err = Bridge.AddVehicle(src, {
            plate = plate,
            props = props,
            model = item.model,
            type = item.vtype or 'car',
            garage = garage and garage.name or nil,
        })
        if ok then return plate end
        if ok == nil then
            -- no answer in time: the row may still arrive, and another try would add a second vehicle nobody pays for
            Bridge.DeleteVehicle(Bridge.CharacterId(src), plate)
            print(('[te_coinshop] vehicle %s: no answer from the database, the purchase was stopped'):format(plate))
            return nil
        end
        print(('[te_coinshop] vehicle could not be added: %s'):format(tostring(err)))
    end
    return nil
end

function Purchase.Run(src, id)
    local identifier = Bridge.CharacterId(src)
    if not identifier then return { ok = false, error = 'error' } end
    if busy[src] then return { ok = false, error = 'busy' } end
    busy[src] = true

    local result = (function()
        local item = Catalog.Fresh(tonumber(id))
        if not item then return { ok = false, error = 'gone' } end

        if item.stock == 0 then return { ok = false, error = 'soldout' } end
        local limited = item.stock > 0
        if limited and not takeStock(item.id) then return { ok = false, error = 'soldout' } end

        if item.final > 0 and Account.Balance(identifier) < item.final then
            if limited then returnStock(item.id) end
            return { ok = false, error = 'funds' }
        end

        local garage = Bridge.DeliveryGarage(item.vtype)
        local plate = insertVehicle(src, item, garage)
        if not plate then
            if limited then returnStock(item.id) end
            return { ok = false, error = 'error' }
        end

        local paid = item.final <= 0 or Account.Remove(identifier, item.final, 'purchase', ('%s · %s'):format(item.model, plate), Bridge.CharacterName(src))
        if not paid then
            Bridge.DeleteVehicle(identifier, plate)
            if limited then returnStock(item.id) end
            return { ok = false, error = 'funds' }
        end

        LogEvent('VehicleBought', 'info', src, {
            model = item.model, label = item.label, coins = item.final, discount = item.discount,
            plate = plate, garage = garage and garage.name or nil,
        })
        if limited then Catalog.Refresh(true) end
        return {
            ok = true, plate = plate, label = item.label, balance = Account.Balance(identifier),
            garage = garage and garage.label or '',
        }
    end)()

    busy[src] = nil
    return result
end

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)
