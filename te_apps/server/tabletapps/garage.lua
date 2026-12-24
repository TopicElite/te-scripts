-- Garage app: the own vehicles through te_bridge (getOwnedVehicles with the garage script's place, garage names from
-- listGarages). Optional, only when the resource runs: te_garage (GarageLabel) for the name of a garage, te_mechanic for vehicles
-- held by a workshop (GetCustodyInfo) and the mileage (GetMileage).
local APP = 'garage'

local function started(resource)
    return GetResourceState(resource) == 'started'
end

local function optional(resource, name, ...)
    if not started(resource) then return nil end
    local res = exports[resource]
    local args = table.pack(...)
    local ok, result = pcall(function() return res[name](res, table.unpack(args, 1, args.n)) end)
    return ok and result or nil
end

local function ownedVehicles(identifier)
    local p = promise.new()
    local ok = pcall(function()
        exports.te_bridge:getOwnedVehicles(identifier, function(list) p:resolve(type(list) == 'table' and list or {}) end)
    end)
    if not ok then return {} end
    SetTimeout(5000, function() if p.state == 0 then p:resolve({}) end end)
    return Citizen.Await(p)
end

local function garageLabels()
    local labels = {}
    local ok, list = pcall(function() return exports.te_bridge:listGarages() end)
    for _, garage in ipairs(ok and type(list) == 'table' and list or {}) do
        if type(garage.name) == 'string' then labels[garage.name] = garage.label end
    end
    return labels
end

Tablet.Apps[APP] = {
    list = function(_, xPlayer)
        local labels = garageLabels()
        local list = {}
        for i, row in ipairs(ownedVehicles(xPlayer.identifier)) do
            if i > 200 then break end
            local where, place, order = 'out', nil, nil
            local held = optional('te_mechanic', 'GetCustodyInfo', row.plate)
            if type(held) == 'table' then
                where = 'workshop'
                place = held.label or held.workshop
                order = held.orderId
                if held.pickup then place = TE.locale('garage_pickup_ready', place or '') end
            elseif row.status == 'impound' then
                where = 'impound'
                place = row.impoundReason or row.place
            elseif row.status == 'stored' then
                where = 'garage'
                place = row.place or row.garage and (labels[row.garage] or optional('te_garage', 'GarageLabel', row.garage) or row.garage) or nil
            end
            list[#list + 1] = {
                plate = row.plate,
                model = row.model,
                kind = row.type,
                where = where,
                place = place,
                order = order,
                km = tonumber(optional('te_mechanic', 'GetMileage', row.plate)) or 0,
            }
        end
        table.sort(list, function(a, b) return tostring(a.plate) < tostring(b.plate) end)
        return { ok = true, data = { vehicles = list, inspection = false } }
    end,
}
