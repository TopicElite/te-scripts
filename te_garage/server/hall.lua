Hall = {}

local cfg = Config.Halls

local instances = {}
local members   = {}
local pending   = {}
local reserved  = {}
local layouts   = {}
local invites   = {}
local seatFor   = {}
local freeBuckets, bucketCount = {}, 0

local POINTS = { 'entry', 'exit', 'lift', 'terminal' }
local LISTS = { drive = 'drives', gate = 'gates' }

local function toPoint(v)
    if v == nil then return nil end
    local ok, x, y, z, w = pcall(function() return v.x, v.y, v.z, v.w or v.h end)
    if not ok or not tonumber(x) or not tonumber(y) or not tonumber(z) then return nil end
    local p = { x = tonumber(x) + 0.0, y = tonumber(y) + 0.0, z = tonumber(z) + 0.0, w = (tonumber(w) or 0.0) + 0.0 }
    if type(v) == 'table' and type(v.label) == 'string' then
        local label = v.label:gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
        if label ~= '' then p.label = label:sub(1, 32) end
    end
    return p
end

local function vec3Of(p) return vector3(p.x, p.y, p.z) end
local function vec4Of(p) return vector4(p.x, p.y, p.z, p.w or 0.0) end

local function styleDef(hallKey)
    local def = cfg.types[hallKey]
    return def and def.style
end

local function buildLayout(hallKey, stored)
    local def = cfg.types[hallKey]
    if not def then return nil end

    local layout = { key = hallKey, label = def.label, ipl = def.ipl, floors = def.floors or 1, slots = {} }

    for _, name in ipairs(POINTS) do
        layout[name] = toPoint(stored and stored[name]) or toPoint(def[name])
    end

    for single, list in pairs(LISTS) do
        local src = stored and stored[list]
        if type(src) ~= 'table' or #src == 0 then src = stored and stored[single] and { stored[single] } or nil end
        if not src then src = def[list] or (def[single] and { def[single] }) or {} end
        layout[list] = {}
        for _, v in ipairs(src) do
            local p = toPoint(v)
            if p then layout[list][#layout[list] + 1] = p end
        end
        layout[single] = layout[list][1]
    end

    local slots = (stored and type(stored.slots) == 'table' and #stored.slots > 0) and stored.slots or def.slots or {}
    for _, s in ipairs(slots) do
        local p = toPoint(s)
        if p then layout.slots[#layout.slots + 1] = p end
    end

    local style = def.style
    if style then
        layout.style = { shells = style.shells, tints = style.tints }
    end

    return layout
end

function Hall.Layout(hallKey)
    return layouts[hallKey]
end

local function shippedLayouts()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'data/hall_layouts.json')
    local ok, data = pcall(json.decode, raw or '')
    return ok and type(data) == 'table' and data or {}
end

local function loadLayouts()
    local shipped = shippedLayouts()
    for key in pairs(cfg.types) do
        layouts[key] = buildLayout(key, type(shipped[key]) == 'table' and shipped[key] or nil)
    end

    MySQL.query('SELECT hall, data FROM te_garage_hall_layouts', {}, function(rows)
        for _, r in ipairs(rows or {}) do
            local ok, data = pcall(json.decode, r.data)
            if ok and type(data) == 'table' and cfg.types[r.hall] then
                layouts[r.hall] = buildLayout(r.hall, data)
            end
        end
        TriggerClientEvent('te_garage:hall:layouts', -1, layouts)
    end)
end

local function usable(key, kind)
    local def = type(key) == 'string' and cfg.types[key]
    return def and type(def.use) == 'table' and def.use[kind] == true or false
end

function Hall.TypeFor(garageId, garage)
    if not cfg.enabled or not garage then return nil end
    if garage.kind ~= 'public' and garage.kind ~= 'job' then return nil end
    local key = garage.hall or (cfg.assign and cfg.assign[garageId])
    if not usable(key, garage.kind) then return nil end
    return key
end

local function stylePrice(hallKey)
    local style = styleDef(hallKey)
    if not style then return nil end
    return Garage.CatalogPrice('garage.hall.style.' .. hallKey, style.price)
end

local function seedEconomy()
    if GetResourceState('te_economy') ~= 'started' then return end
    local entries = {}
    for key, def in pairs(cfg.types) do
        if def.style and def.style.price then
            entries[#entries + 1] = {
                key = 'garage.hall.style.' .. key, category = 'shop',
                label = L('economy_hall_style', def.label),
                value = def.style.price, unit = 'usd', min = 0,
            }
        end
    end
    entries[#entries + 1] = {
        key = 'garage.hall.floor', category = 'shop', label = L('economy_hall_floor'),
        value = cfg.floorPrice or 50000, unit = 'usd', min = 0,
    }
    pcall(function() exports.te_economy:Seed(GetCurrentResourceName(), entries) end)
end

AddEventHandler('onServerResourceStart', function(resource)
    if resource == 'te_economy' or resource == GetCurrentResourceName() then seedEconomy() end
end)

local boughtFloors = {}

local function floorPrice()
    return Garage.CatalogPrice('garage.hall.floor', cfg.floorPrice or 50000)
end

local function resolve(src, xPlayer, garageId)
    local garage = Garage.Get(garageId)
    if not cfg.enabled or not garage then return nil, 'hall_none' end

    if garage.kind == 'public' or garage.kind == 'job' then
        local key = Hall.TypeFor(garageId, garage)
        if not key or not layouts[key] then return nil, 'hall_none' end
        local job = garage.kind == 'job'
        local scope = job and Garage.FleetOwner(xPlayer.job.name) or xPlayer.identifier
        return {
            garage = garage, hall = key, shared = job, scope = scope, autoFloors = not job,
            floors = job and math.max(1, boughtFloors[scope .. '|' .. garageId] or cfg.jobFloors or 1) or 1,
        }
    end

    if garage.kind == 'house' and garage.access and garage.access.resource then
        local resource, houseId = garage.access.resource, garage.access.id
        local ok, info, why = pcall(function() return exports[resource]:GarageHall(src, houseId) end)
        if not ok then return nil, 'hall_none' end
        if type(info) ~= 'table' then return nil, why or 'hall_not_bought' end
        if not usable(info.hall, 'house') or not layouts[info.hall] then return nil, 'hall_none' end
        return {
            garage = garage, hall = info.hall, shared = false, scope = xPlayer.identifier,
            floors = math.max(1, math.floor(tonumber(info.floors) or 1)),
            house = { resource = resource, id = houseId, deco = tonumber(info.deco), home = info.home == true, manage = info.manage == true },
        }
    end

    return nil, 'hall_none'
end

local function takeBucket()
    local b = table.remove(freeBuckets)
    if b then return b end
    bucketCount = bucketCount + 1
    b = cfg.bucketBase + bucketCount
    SetRoutingBucketPopulationEnabled(b, false)
    return b
end

local function blockedReason(src)
    local st = Player(src).state
    if st.isDead == true or st.dead == true then return 'hall_down' end
    if st.isHandcuffed == true or st.isCuffed == true then return 'hall_cuffed' end
    return nil
end

local function near(src, point, radius)
    local ped = GetPlayerPed(src)
    if ped == 0 or not point then return false end
    return #(GetEntityCoords(ped) - vector3(point.x, point.y, point.z)) <= radius
end

local function nearAny(src, points, radius)
    for _, p in ipairs(points or {}) do
        if near(src, p, radius) then return true end
    end
    return false
end

local function arrivalFor(layout, slot)
    local target = slot and layout.slots[slot]
    if not target then return layout.drive end
    local best, bestDist
    for _, d in ipairs(layout.drives) do
        local dist = #(vector3(d.x, d.y, d.z) - vector3(target.x, target.y, target.z))
        if not bestDist or dist < bestDist then best, bestDist = d, dist end
    end
    return best
end

local function nearGarage(src, garage, radius)
    if near(src, garage.coords, radius) then return true end
    if garage.gate and near(src, garage.gate, radius) then return true end
    for _, s in ipairs(garage.spawn or {}) do
        if near(src, s, radius) then return true end
    end
    return false
end

local function persistInside(identifier, garageId)
    if not identifier then return end
    if garageId then
        MySQL.update('REPLACE INTO te_garage_hall_inside (identifier, garage_id) VALUES (?, ?)', { identifier, garageId })
    else
        MySQL.update('DELETE FROM te_garage_hall_inside WHERE identifier = ?', { identifier })
    end
end

local function canDrive(m)
    return m ~= nil and m.role ~= 'visitor' and not m.showroom
end

local function leaderOf(src, inst)
    if not inst.shared then return false end
    local job = Garage.JobFromOwner(inst.scope)
    if not job then return false end
    -- Boss of the job that owns the hall (te_bridge: the boss flag of the grade).
    local player = TE.getPlayer(src)
    return player ~= nil and player.job.name == job and player.job.boss == true
end

local function mayStyle(src, inst, m)
    if inst.showroom or (m and m.showroom) then return false end
    if inst.shared then return leaderOf(src, inst) end
    if inst.house and not inst.house.manage then return false end
    return m ~= nil and m.role == 'owner'
end

local function isOwner(m)
    return m ~= nil and m.role == 'owner' and not m.showroom
end

local function statePayload(inst, src)
    local m = src and members[src]
    local garage = Garage.Get(inst.garageId)
    local outside = garage and garage.coords
    local out = {
        outside = outside and { x = outside.x, y = outside.y, z = outside.z } or nil,
        garageId = inst.garageId, hall = inst.hall, floors = inst.floors, floor = m and m.floor or 1,
        mine = canDrive(m), owner = isOwner(m), shared = inst.shared,
        showroom = inst.showroom == true,
        style = inst.style, ownerName = inst.ownerName,
        deco = inst.house and inst.house.deco or nil,
        houseId = inst.house and inst.house.id or nil,
        home = inst.house and inst.house.home or false,
        slots = {},
    }
    for floor, list in pairs(inst.slots) do
        for slot, plate in pairs(list) do
            local row = inst.rows[plate]
            if row and not inst.out[plate] then
                out.slots[#out.slots + 1] = {
                    floor = floor, slot = slot, plate = plate,
                    vehicle = row.vehicle, nickname = row.nickname,
                    body = row.body, engine = row.engine,
                }
            end
        end
    end
    return out
end

local function broadcast(inst)
    for src in pairs(inst.members) do
        TriggerClientEvent('te_garage:hall:state', src, statePayload(inst, src))
    end
end

local function slotOf(inst, plate)
    for floor, list in pairs(inst.slots) do
        for slot, p in pairs(list) do
            if p == plate then return floor, slot end
        end
    end
    return nil
end

local function freeSlot(inst, floor)
    local layout = layouts[inst.hall]
    local list = inst.slots[floor] or {}
    for i = 1, #layout.slots do
        if not list[i] then return i end
    end
    return nil
end

local slotWrites, slotWriting = {}, false

local function slotWrite(query, params)
    slotWrites[#slotWrites + 1] = { query, params }
    if slotWriting then return end
    slotWriting = true
    CreateThread(function()
        while #slotWrites > 0 do
            local job = table.remove(slotWrites, 1)
            pcall(MySQL.update.await, job[1], job[2])
        end
        slotWriting = false
    end)
end

local function assign(inst, plate, floor, slot)
    local f, s = slotOf(inst, plate)
    if f then inst.slots[f][s] = nil end
    inst.slots[floor] = inst.slots[floor] or {}
    inst.slots[floor][slot] = plate
    slotWrite('REPLACE INTO te_garage_hall_slots (scope, garage_id, floor, slot, plate) VALUES (?, ?, ?, ?, ?)',
        { inst.scope, inst.garageId, floor, slot, plate })
end

local function unassign(inst, plate)
    local f, s = slotOf(inst, plate)
    if f then inst.slots[f][s] = nil end
    inst.rows[plate] = nil
end

local function styleScope(inst)
    if inst.house then return inst.garageId end
    return inst.scope
end

local function loadVehicles(inst, cb)
    local garage = Garage.Get(inst.garageId)
    local layout = layouts[inst.hall]
    local typeCond, typeParams = Garage.TypeCondition(garage.type)
    local params = { inst.scope, inst.garageId }
    for _, p in ipairs(typeParams) do params[#params + 1] = p end

    -- adopt: on QBCore/Qbox, vehicles other scripts bought get their `owner` first (no-op on ESX).
    VehicleDb.adopt(function()
    MySQL.query(VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE owner = ? AND garage_id = ? AND {stored} = 1 AND %s ORDER BY plate')
        :format(Garage.VehicleColumns(), typeCond)), params, function(rows)
        -- the look a take-out would give a vehicle whose props leave it out, so the hall shows the same car
        Garage.CompleteLookRows(rows)

        MySQL.query('SELECT floor, slot, plate FROM te_garage_hall_slots WHERE scope = ? AND garage_id = ? ORDER BY floor, slot',
            { inst.scope, inst.garageId }, function(slotRows)

          MySQL.scalar('SELECT 1 FROM te_garage_hall_seeded WHERE scope = ? AND garage_id = ?',
            { inst.scope, inst.garageId }, function(seededRow)

            MySQL.scalar('SELECT style FROM te_garage_hall_styles WHERE scope = ? AND hall = ?',
                { styleScope(inst), inst.hall }, function(style)

                local ok, decoded = pcall(json.decode, style or '')
                inst.style = ok and type(decoded) == 'table' and decoded or nil

                inst.rows, inst.slots = {}, {}
                local count = 0
                for _, r in ipairs(rows or {}) do
                    local key = (r.plate or ''):gsub('^%s+', ''):gsub('%s+$', ''):upper()
                    if not inst.out[key] then
                        inst.rows[key] = r
                        count = count + 1
                    end
                end
                if inst.autoFloors then
                    local used = 0
                    for _, sr in ipairs(slotRows or {}) do
                        if inst.rows[(sr.plate or ''):upper()] then used = math.max(used, tonumber(sr.floor) or 0) end
                    end
                    for member in pairs(inst.members) do
                        local mm = members[member]
                        if mm then used = math.max(used, mm.floor or 1) end
                    end
                    local per = math.max(1, #layout.slots)
                    inst.floors = math.max(1, math.ceil(count / per), used)
                end
                local floors = inst.floors

                local placed = {}
                for _, s in ipairs(slotRows or {}) do
                    local floor, slot = tonumber(s.floor), tonumber(s.slot)
                    local key = (s.plate or ''):upper()
                    local valid = inst.rows[key] and not placed[key] and not inst.oversized[key]
                        and floor >= 1 and floor <= floors and slot >= 1 and slot <= #layout.slots
                        and not (inst.slots[floor] and inst.slots[floor][slot])
                    if valid then
                        inst.slots[floor] = inst.slots[floor] or {}
                        inst.slots[floor][slot] = key
                        placed[key] = true
                    end
                end

                if not seededRow and #(slotRows or {}) == 0 and #layout.slots > 0 then
                    local plates = {}
                    for plate in pairs(inst.rows) do plates[#plates + 1] = plate end
                    table.sort(plates)

                    for _, plate in ipairs(plates) do
                        if not placed[plate] and not inst.oversized[plate] then
                            for floor = 1, floors do
                                local slot = freeSlot(inst, floor)
                                if slot then
                                    assign(inst, plate, floor, slot)
                                    placed[plate] = true
                                    break
                                end
                            end
                        end
                    end
                end
                if not seededRow and #layout.slots > 0 then
                    slotWrite('INSERT IGNORE INTO te_garage_hall_seeded (scope, garage_id) VALUES (?, ?)',
                        { inst.scope, inst.garageId })
                end

                cb()
            end)
          end)
        end)
    end)
    end)
end

local function bucketFor(inst, floor)
    floor = floor or 1
    local b = inst.buckets[floor]
    if not b then
        b = takeBucket()
        inst.buckets[floor] = b
    end
    return b
end

local function getInstance(garageId, r, xPlayer)
    local key = garageId .. '|' .. r.scope
    local inst = instances[key]
    if not inst then
        inst = {
            key = key, garageId = garageId, hall = r.hall, scope = r.scope,
            shared = r.shared, house = r.house,
            ownerName = (not r.shared and xPlayer.getName and xPlayer.getName()) or nil,
            buckets = {}, members = {}, slots = {}, rows = {}, out = {}, oversized = {},
        }
        instances[key] = inst
    end
    inst.floors = r.floors
    inst.autoFloors = r.autoFloors == true
    if r.house then inst.house = r.house end
    return inst
end

local function storeLeftovers(inst)
    for plate in pairs(inst.out) do
        local _, rec = GarageFindActive(plate)
        Garage.DeleteWorldVehicle(plate, rec and rec.netId)
        MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {stored} = 1, garage_id = ? WHERE plate = ? AND {stored} = 0'),
            { inst.garageId, plate })
        Garage.Logger.Debug(('Hall %s: %s stored on leaving'):format(inst.key, plate))
    end
    if next(inst.out) then Garage.StockChanged(inst.garageId) end
    inst.out = {}
end

local function dropIfEmpty(inst)
    if next(inst.members) then return end
    storeLeftovers(inst)
    instances[inst.key] = nil
    for _, b in pairs(inst.buckets) do freeBuckets[#freeBuckets + 1] = b end
    inst.buckets = {}
end

local function join(inst, src, identifier, role, showroom, floor)
    floor = floor or 1
    members[src] = { key = inst.key, floor = floor, identifier = identifier, role = role, showroom = showroom == true }
    inst.members[src] = true
    invites[src] = nil
    SetPlayerRoutingBucket(src, bucketFor(inst, floor))
    if cfg.radioBlocked then Player(src).state:set('radioDeadZone', true, true) end
    persistInside(identifier, inst.garageId)
end

local leave

local function kickVisitors(inst)
    for src in pairs(inst.members) do
        local m = members[src]
        if m and m.role == 'visitor' then
            leave(src, 0)
            local garage = Garage.Get(inst.garageId)
            TriggerClientEvent('te_garage:hall:kicked', src, garage and garage.coords)
        end
    end
end

leave = function(src, toBucket)
    local m = members[src]
    if not m then return nil end
    members[src] = nil
    local inst = instances[m.key]
    SetPlayerRoutingBucket(src, toBucket or 0)
    Player(src).state:set('radioDeadZone', nil, true)
    persistInside(m.identifier, nil)
    if inst then
        inst.members[src] = nil
        if m.role == 'owner' then
            storeLeftovers(inst)
            kickVisitors(inst)
        end
        dropIfEmpty(inst)
    end
    return inst, m
end

local function instanceOf(src)
    local m = members[src]
    return m and instances[m.key], m
end

local function passengersOf(src, vehicle)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if p ~= src and GetVehiclePedIsIn(GetPlayerPed(p), false) == vehicle then
            list[#list + 1] = p
        end
    end
    return list
end

local function outsideSlot(garageId, garage)
    local now = GetGameTimer()
    local res = reserved[garageId] or {}
    reserved[garageId] = res

    local vehicles = {}
    for _, v in ipairs(GetAllVehicles()) do
        if GetEntityRoutingBucket(v) == 0 then vehicles[#vehicles + 1] = GetEntityCoords(v) end
    end

    local radius = Config.SpawnSlotRadius or 2.5
    for i, s in ipairs(garage.spawn or {}) do
        if not res[i] or res[i] < now then
            local free = true
            local pos = vector3(s.x, s.y, s.z)
            for _, c in ipairs(vehicles) do
                if #(c - pos) < radius then free = false break end
            end
            if free then
                res[i] = now + (cfg.outReserveMs or 15000)
                return s, i
            end
        end
    end
    return nil
end

local function vehicleOfDriver(src, netId)
    local ped = GetPlayerPed(src)
    local veh = ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return nil end
    if tonumber(netId) ~= NetworkGetNetworkIdFromEntity(veh) then return nil end
    return veh
end

local function cleanPlate(p)
    if type(p) ~= 'string' then return nil end
    p = p:gsub('^%s+', ''):gsub('%s+$', ''):upper()
    return p ~= '' and p or nil
end

local entryChecksInner

local function entryChecks(src, garageId, nearby)
    local xPlayer, r = entryChecksInner(src, garageId, nearby)
    if not xPlayer then
        Garage.Logger.Debug(('Hall refused (%s) | player=%s (%s) | garage=%s')
            :format(tostring(r), GetPlayerName(src) or '?', src, tostring(garageId)))
    end
    return xPlayer, r
end

entryChecksInner = function(src, garageId, nearby)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return nil, 'no_access' end
    local garage = Garage.Get(garageId)
    if not garage then return nil, 'hall_none' end
    if not Garage.CanAccess(xPlayer, garage) then return nil, 'no_access' end
    if members[src] then return nil, 'hall_inside' end
    local blocked = blockedReason(src)
    if blocked then return nil, blocked end
    if nearby ~= false and not nearGarage(src, garage, 25.0) then return nil, 'hall_too_far' end
    local r, why = resolve(src, xPlayer, garageId)
    if not r then return nil, why end
    return xPlayer, r
end

local function roleFor(r)
    return r.shared and 'member' or 'owner'
end

local function logLine(text, src, garageId, plate)
    Garage.Logger.Debug(('%s | player=%s (%s) | garage=%s%s'):format(text, GetPlayerName(src) or '?', src,
        tostring(garageId), plate and (' | plate=' .. plate) or ''))
end

local function openFor(src, xPlayer, r, garageId, cb)
    local inst = getInstance(garageId, r, xPlayer)
    loadVehicles(inst, function()
        join(inst, src, xPlayer.identifier, roleFor(r))
        logLine('Hall entered', src, garageId)
        local parts = {}
        for floor, list in pairs(inst.slots) do
            for slot, plate in pairs(list) do parts[#parts + 1] = ('F%d S%02d %s'):format(floor, slot, plate) end
        end
        table.sort(parts)
        local count = 0
        for _ in pairs(inst.rows) do count = count + 1 end
        Garage.Logger.Debug(('Hall %s (%s, scope %s): %d vehicles, occupied: %s'):format(
            inst.hall, inst.key, inst.scope, count, table.concat(parts, ', ')))
        cb(inst)
        for other in pairs(inst.members) do
            if other ~= src then
                TriggerClientEvent('te_garage:hall:state', other, statePayload(inst, other))
            end
        end
    end)
end

local touching = {}

function Hall.Touch(garageId)
    if not garageId or touching[garageId] then return end
    local found = false
    for _, inst in pairs(instances) do
        if inst.garageId == garageId and next(inst.members) then found = true break end
    end
    if not found then return end

    touching[garageId] = true
    SetTimeout(500, function()
        touching[garageId] = nil
        for _, inst in pairs(instances) do
            if inst.garageId == garageId and next(inst.members) then
                loadVehicles(inst, function() broadcast(inst) end)
            end
        end
    end)
end

TE.callback.registerCb('te_garage:hall:enter', function(src, cb, garageId)
    local xPlayer, r = entryChecks(src, garageId)
    if not xPlayer then return cb({ ok = false, reason = r }) end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return cb({ ok = false, reason = 'hall_on_foot' }) end

    openFor(src, xPlayer, r, garageId, function(inst)
        cb({ ok = true, state = statePayload(inst, src), layout = layouts[inst.hall] })
    end)
end)

exports('EnterHallFrom', function(src, garageId)
    src = tonumber(src)
    local xPlayer, r = entryChecks(src, garageId, false)
    if not xPlayer then return false, r end

    openFor(src, xPlayer, r, garageId, function(inst)
        TriggerClientEvent('te_garage:hall:open', src, statePayload(inst, src), layouts[inst.hall])
    end)
    return true
end)

local showCount = 0

exports('ShowHall', function(host, guest, garageId, hallKey)
    host, guest = tonumber(host), tonumber(guest)
    local garage = Garage.Get(garageId)
    if not cfg.enabled or not garage then return false, 'hall_none' end
    if not usable(hallKey, 'house') or not layouts[hallKey] then return false, 'hall_none' end

    local list = { host }
    if guest and guest ~= host then list[#list + 1] = guest end
    local people = {}
    for _, src in ipairs(list) do
        local xPlayer = TE.getPlayer(src)
        if not xPlayer then return false, 'player_offline' end
        if members[src] then return false, 'hall_inside' end
        local blocked = blockedReason(src)
        if blocked then return false, blocked end
        if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return false, 'hall_on_foot' end
        if not nearGarage(src, garage, 25.0) then return false, 'hall_too_far' end
        people[#people + 1] = xPlayer
    end

    showCount = showCount + 1
    local key = ('show|%s|%d'):format(garageId, showCount)
    local inst = {
        key = key, garageId = garageId, hall = hallKey, scope = 'show:' .. showCount,
        shared = false, showroom = true, ownerName = people[1].getName and people[1].getName() or nil,
        floors = math.max(1, layouts[hallKey].floors or 1),
        buckets = {}, members = {}, slots = {}, rows = {}, out = {}, oversized = {},
    }
    instances[key] = inst

    for i, xPlayer in ipairs(people) do
        local src = list[i]
        join(inst, src, xPlayer.identifier, i == 1 and 'owner' or 'visitor', true)
        logLine(('Show hall %s viewed'):format(hallKey), src, garageId)
        TriggerClientEvent('te_garage:hall:open', src, statePayload(inst, src), layouts[hallKey])
    end
    return true
end)

exports('HallTypes', function(kind)
    local list = {}
    for key, def in pairs(cfg.types) do
        if usable(key, kind) and layouts[key] then
            list[#list + 1] = { key = key, label = def.label, floors = def.floors or 1, style = def.style ~= nil }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    return list
end)

exports('HallFloors', function(hallKey)
    local def = cfg.types[hallKey]
    return def and (def.floors or 1) or 0
end)

exports('HallOf', function(src)
    local inst, m = instanceOf(tonumber(src))
    if not inst then return nil end
    local layout = layouts[inst.hall]
    return {
        garageId = inst.garageId, scope = inst.scope, hall = inst.hall,
        mine = m.identifier == inst.scope, entry = layout and layout.entry,
        houseId = inst.house and inst.house.id, deco = inst.house and inst.house.deco,
    }
end)

exports('RefreshHall', function(garageId, identifier)
    local inst = instances[garageId .. '|' .. identifier]
    if inst then broadcast(inst) end
end)

local function nearestDrive(layout, s)
    local best, bestDist
    for d, p in ipairs(layout.drives) do
        local dist = #(vector3(p.x, p.y, p.z) - vector3(s.x, s.y, s.z))
        if not bestDist or dist < bestDist then best, bestDist = d, dist end
    end
    return best
end

local function freeOn(inst, floor)
    local layout = layouts[inst.hall]
    local list = inst.slots[floor] or {}
    local n = 0
    for i = 1, #layout.slots do
        if not list[i] then n = n + 1 end
    end
    return n
end

local function freeSlotNear(inst, floor, drive)
    local layout = layouts[inst.hall]
    local list = inst.slots[floor] or {}
    for i, s in ipairs(layout.slots) do
        if not list[i] and (not drive or nearestDrive(layout, s) == drive) then return i end
    end
    return nil
end

TE.callback.registerCb('te_garage:hall:drives', function(src, cb, garageId)
    local xPlayer, r = entryChecks(src, garageId)
    if not xPlayer then return cb({ ok = false, reason = r }) end
    local layout = layouts[r.hall]
    if not layout or #layout.drives == 0 or #layout.slots == 0 then return cb({ ok = false, reason = 'hall_none' }) end

    local inst = getInstance(garageId, r, xPlayer)
    loadVehicles(inst, function()
        local total = #layout.slots
        local floors, anyFree = {}, false
        for f = 1, inst.floors do
            local free = freeOn(inst, f)
            floors[#floors + 1] = { floor = f, free = free, total = total }
            if free > 0 then anyFree = true end
        end
        if inst.autoFloors and not anyFree then
            floors[#floors + 1] = { floor = inst.floors + 1, free = total, total = total, new = true }
        end

        local owner = {}
        for i, s in ipairs(layout.slots) do owner[i] = nearestDrive(layout, s) end

        local drives = {}
        for d, p in ipairs(layout.drives) do
            local from, to, count = nil, nil, 0
            local free = {}
            for _, fl in ipairs(floors) do free[#free + 1] = 0 end
            for i in ipairs(layout.slots) do
                if owner[i] == d then
                    from, to, count = math.min(from or i, i), math.max(to or i, i), count + 1
                    for k, fl in ipairs(floors) do
                        if not (inst.slots[fl.floor] and inst.slots[fl.floor][i]) then free[k] = free[k] + 1 end
                    end
                end
            end
            drives[d] = { index = d, label = p.label or L('hall_drive_default', d), from = from, to = to, count = count, free = free }
        end

        dropIfEmpty(inst)
        cb({ ok = true, hall = layout.label, floors = floors, drives = drives })
    end)
end)

TE.callback.registerCb('te_garage:hall:driveIn', function(src, cb, payload)
    if type(payload) ~= 'table' then return cb({ ok = false, reason = 'bad_input' }) end
    local xPlayer, r = entryChecks(src, payload.garageId)
    if not xPlayer then return cb({ ok = false, reason = r }) end

    local veh = vehicleOfDriver(src, payload.netId)
    if not veh then return cb({ ok = false, reason = 'not_in_vehicle' }) end

    local plate = cleanPlate(payload.plate)
    if not plate then return cb({ ok = false, reason = 'bad_input' }) end

    local layout = layouts[r.hall]
    local inst = getInstance(payload.garageId, r, xPlayer)
    local passengers = passengersOf(src, veh)

    payload.silent = true
    GarageParkVehicle(src, payload, function(ok, reason)
        if not ok then
            dropIfEmpty(inst)
            return cb({ ok = false, reason = reason, notified = true })
        end

        loadVehicles(inst, function()
            local known = inst.rows[plate] ~= nil
            local f, s = slotOf(inst, plate)
            if f then inst.slots[f][s] = nil end

            local chosen = tonumber(payload.drive)
            if chosen and not layout.drives[chosen] then chosen = nil end
            local maxFloor = inst.floors + (inst.autoFloors and 1 or 0)
            local floor = math.floor(tonumber(payload.floor) or 1)
            if floor < 1 or floor > maxFloor then floor = 1 end
            local free = freeSlotNear(inst, floor, chosen) or freeSlot(inst, floor)
            if not free then
                for fl = 1, inst.floors do
                    free = freeSlot(inst, fl)
                    if free then floor = fl break end
                end
            end
            if not (known and layout.drive and free) then
                if f then inst.slots[f][s] = plate end
                dropIfEmpty(inst)
                return cb({ ok = true, parkedOnly = true })
            end

            local arrival = (chosen and layout.drives[chosen]) or arrivalFor(layout, free)
            inst.out[plate] = true
            inst.rows[plate] = nil
            inst.floors = math.max(inst.floors, floor)

            join(inst, src, xPlayer.identifier, roleFor(r), false, floor)
            for _, p in ipairs(passengers) do
                local xp = TE.getPlayer(p)
                if xp and not members[p] then
                    local role = (r.shared and Garage.CanAccess(xp, r.garage)) and 'member' or 'visitor'
                    join(inst, p, xp.identifier, role, false, floor)
                    TriggerClientEvent('te_garage:hall:follow', p, statePayload(inst, p), layout, arrival)
                end
            end

            pending[src] = {
                plate = plate, slot = vec4Of(arrival), bucket = bucketFor(inst, floor),
                garageId = payload.garageId, expires = GetGameTimer() + 20000,
                passengers = passengers, inst = inst.key,
            }

            broadcast(inst)
            logLine('Hall driven in', src, payload.garageId, plate)
            cb({ ok = true, state = statePayload(inst, src), layout = layout, plate = plate, arrival = arrival })
        end)
    end)
end)

TE.callback.registerCb('te_garage:hall:spawnPending', function(src, cb, clientType)
    local p = pending[src]
    pending[src] = nil
    if not p or p.expires < GetGameTimer() then return cb({ ok = false, reason = 'hall_expired' }) end

    GarageUnpark(src, function(res)
        local inst = p.inst and instances[p.inst]
        if res and res.ok then
            if p.passengers and #p.passengers > 0 then
                seatFor[src] = { netId = res.netId, passengers = p.passengers, expires = GetGameTimer() + 30000 }
            end
        elseif inst then
            inst.out[p.plate] = nil
            loadVehicles(inst, function() broadcast(inst) end)
        end
        cb(res)
    end, p.garageId, p.plate, p.slot, clientType, { bucket = p.bucket })
end)

TE.callback.registerCb('te_garage:hall:take', function(src, cb, slot, clientType)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not canDrive(m) then return cb({ ok = false, reason = 'not_owner' }) end

    local layout = layouts[inst.hall]
    local floor = m.floor
    slot = tonumber(slot)
    local pos = slot and layout.slots[slot]
    local plate = pos and inst.slots[floor] and inst.slots[floor][slot]
    local row = plate and inst.rows[plate]
    if not row or inst.out[plate] then return cb({ ok = false, reason = 'hall_slot_empty' }) end
    if not near(src, pos, 8.0) then return cb({ ok = false, reason = 'hall_too_far' }) end

    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not Garage.OwnsVehicle(xPlayer, row) then return cb({ ok = false, reason = 'no_grade' }) end

    inst.out[plate] = true
    inst.slots[floor][slot] = nil
    broadcast(inst)

    GarageUnpark(src, function(res)
        if not res or not res.ok then
            inst.out[plate] = nil
            loadVehicles(inst, function() broadcast(inst) end)
        end
        cb(res)
    end, inst.garageId, plate, vec4Of(pos), clientType, { bucket = bucketFor(inst, floor) })
end)

RegisterNetEvent('te_garage:hall:fit', function(list)
    local src = source
    local inst, m = instanceOf(src)
    if not inst or not canDrive(m) or type(list) ~= 'table' then return end
    local layout = layouts[inst.hall]
    inst.misfit = inst.misfit or {}

    local changed = false
    for i, e in ipairs(list) do
        if i > 60 then break end
        local plate = type(e) == 'table' and cleanPlate(e.plate)
        local floor, slot = type(e) == 'table' and tonumber(e.floor), type(e) == 'table' and tonumber(e.slot)
        if plate and floor and slot and inst.rows[plate] then
            local shift = tonumber(e.shift) or 0.0
            Garage.Logger.Debug(('Hall fit check | %s F%d S%02d | %s %s | box %s | %s%s%s'):format(
                inst.hall, floor, slot, plate, tostring(e.model):sub(1, 24), tostring(e.size):sub(1, 32),
                e.result == 'hit' and 'collides' or (e.result == 'free' and 'fits' or 'unknown'),
                e.at and (' at ' .. tostring(e.at):sub(1, 32)) or '',
                shift ~= 0.0 and (' | shifted %.2f m'):format(shift) or ''))

            if e.result == 'hit' and inst.slots[floor] and inst.slots[floor][slot] == plate then
                local bad = inst.misfit[plate] or {}
                inst.misfit[plate] = bad
                bad[slot] = true

                local tf, ts
                local order = { floor }
                for f = 1, inst.floors do
                    if f ~= floor then order[#order + 1] = f end
                end
                for _, f in ipairs(order) do
                    for s = 1, #layout.slots do
                        if not (inst.slots[f] and inst.slots[f][s]) and not bad[s] then
                            tf, ts = f, s
                            break
                        end
                    end
                    if tf then break end
                end

                if tf then
                    assign(inst, plate, tf, ts)
                else
                    inst.slots[floor][slot] = nil
                    slotWrite('DELETE FROM te_garage_hall_slots WHERE plate = ?', { plate })
                    inst.oversized[plate] = true
                end
                changed = true
            end
        end
    end
    if changed then broadcast(inst) end
end)

RegisterNetEvent('te_garage:hall:ready', function(netId)
    local src = source
    local s = seatFor[src]
    seatFor[src] = nil
    if not s or s.netId ~= tonumber(netId) or s.expires < GetGameTimer() then return end
    for _, passenger in ipairs(s.passengers) do
        TriggerClientEvent('te_garage:hall:seat', passenger, s.netId)
    end
end)

TE.callback.registerCb('te_garage:hall:parkSlot', function(src, cb, payload, slot)
    local inst, m = instanceOf(src)
    if not inst or type(payload) ~= 'table' then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not canDrive(m) then return cb({ ok = false, reason = 'not_owner' }) end

    local layout = layouts[inst.hall]
    local floor = m.floor
    slot = tonumber(slot)
    local pos = slot and layout.slots[slot]
    local plate = cleanPlate(payload.plate)
    if not pos or not plate or not inst.out[plate] then return cb({ ok = false, reason = 'bad_input' }) end
    if inst.slots[floor] and inst.slots[floor][slot] then return cb({ ok = false, reason = 'hall_slot_taken' }) end

    local entity = NetworkGetEntityFromNetworkId(tonumber(payload.netId) or 0)
    if entity == 0 or #(GetEntityCoords(entity) - vec3Of(pos)) > (cfg.slotRadius or 2.5) + 1.5 then
        return cb({ ok = false, reason = 'hall_too_far' })
    end

    payload.garageId = inst.garageId
    payload.silent = true
    GarageParkVehicle(src, payload, function(ok, reason)
        if not ok then return cb({ ok = false, reason = reason, notified = true }) end

        inst.out[plate] = nil
        MySQL.single(VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE plate = ?'):format(Garage.VehicleColumns())), { plate }, function(row)
            if row then
                Garage.CompleteLook(row)
                inst.rows[plate] = row
                assign(inst, plate, floor, slot)
            end
            broadcast(inst)
            cb({ ok = true })
        end)
    end)
end)

local function modelOf(row)
    local ok, props = pcall(json.decode, row.vehicle or '')
    return ok and type(props) == 'table' and props.model or nil
end

local function houseFloorPrice(src, inst, m)
    if not src or not inst.house or not isOwner(m) then return nil end
    local ok, price = pcall(function() return exports[inst.house.resource]:GarageFloorPrice(src, inst.house.id) end)
    return ok and tonumber(price) or nil
end

local function planPayload(inst, m, src)
    local layout = layouts[inst.hall]
    local styling = src ~= nil and mayStyle(src, inst, m)
    local plan = {
        floors = inst.floors, slotCount = #layout.slots, slots = {}, loose = {},
        owner = isOwner(m), shared = inst.shared, style = inst.style,
        styles = (styling and layout.style) or nil,
        stylePrice = styling and stylePrice(inst.hall) or nil,
        floorPrice = (inst.shared and src ~= nil and leaderOf(src, inst)) and floorPrice()
            or houseFloorPrice(src, inst, m),
        payer = inst.shared and 'job' or 'bank',
    }
    local placed = {}

    for floor, list in pairs(inst.slots) do
        for slot, plate in pairs(list) do
            local row = inst.rows[plate]
            if row and not inst.out[plate] then
                placed[plate] = true
                plan.slots[#plan.slots + 1] = {
                    floor = floor, slot = slot, plate = plate,
                    model = modelOf(row), nickname = row.nickname,
                }
            end
        end
    end

    for plate, row in pairs(inst.rows) do
        if not placed[plate] and not inst.out[plate] then
            plan.loose[#plan.loose + 1] = {
                plate = plate, model = modelOf(row), nickname = row.nickname, big = inst.oversized[plate] == true,
            }
        end
    end
    table.sort(plan.loose, function(a, b) return a.plate < b.plate end)

    return plan
end

TE.callback.registerCb('te_garage:hall:plan', function(src, cb)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not canDrive(m) then return cb({ ok = false, reason = 'not_owner' }) end
    cb({ ok = true, plan = planPayload(inst, m, src) })
end)

TE.callback.registerCb('te_garage:hall:arrange', function(src, cb, plate, floor, slot)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not canDrive(m) then return cb({ ok = false, reason = 'not_owner' }) end

    local layout = layouts[inst.hall]
    plate = cleanPlate(plate)
    floor, slot = tonumber(floor), tonumber(slot)
    if not plate or not inst.rows[plate] or inst.out[plate]
        or not floor or floor < 1 or floor > inst.floors
        or not slot or not layout.slots[slot] then
        return cb({ ok = false, reason = 'bad_input' })
    end
    local bad = inst.misfit and inst.misfit[plate]
    if bad and bad[slot] then return cb({ ok = false, reason = 'hall_slot_too_small' }) end
    inst.oversized[plate] = nil

    local other = inst.slots[floor] and inst.slots[floor][slot]
    if other and inst.out[other] then return cb({ ok = false, reason = 'hall_slot_taken' }) end

    if other ~= plate then
        local fromFloor, fromSlot = slotOf(inst, plate)
        if other then
            if fromFloor then
                assign(inst, other, fromFloor, fromSlot)
            else
                inst.slots[floor][slot] = nil
                slotWrite('DELETE FROM te_garage_hall_slots WHERE plate = ?', { other })
            end
        end
        assign(inst, plate, floor, slot)
        broadcast(inst)
    end

    cb({ ok = true, plan = planPayload(inst, m, src) })
end)

TE.callback.registerCb('te_garage:hall:buyStyle', function(src, cb, shell, tint)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not mayStyle(src, inst, m) then return cb({ ok = false, reason = 'not_owner' }) end

    local def = styleDef(inst.hall)
    if not def then return cb({ ok = false, reason = 'bad_input' }) end

    local shellOk, tintOk = false, false
    for _, s in ipairs(def.shells) do if s.key == shell then shellOk = true end end
    tint = tonumber(tint)
    for _, t in ipairs(def.tints) do if t.key == tint then tintOk = true end end
    if not shellOk or not tintOk then return cb({ ok = false, reason = 'bad_input' }) end

    if inst.style and inst.style.shell == shell and inst.style.tint == tint then
        return cb({ ok = true, plan = planPayload(inst, m, src) })
    end

    local price = stylePrice(inst.hall)
    if not price then return cb({ ok = false, reason = 'price_unavailable' }) end
    price = math.floor(price)

    local booking = L('economy_hall_style', layouts[inst.hall].label)
    if inst.shared then
        local job = Garage.JobFromOwner(inst.scope)
        if not job then return cb({ ok = false, reason = 'price_unavailable' }) end
        -- Business account of the job (te_bridge area `society`).
        if not exports.te_bridge:removeSocietyMoney(job, price, booking) then return cb({ ok = false, reason = 'no_money_job' }) end
    else
        local xPlayer = TE.getPlayer(src)
        local bank = xPlayer and xPlayer.getAccount('bank')
        if not bank or bank.money < price then return cb({ ok = false, reason = 'no_money' }) end
        if xPlayer.removeAccountMoney('bank', price, booking) ~= true then return cb({ ok = false, reason = 'no_money' }) end
    end

    local style = { shell = shell, tint = tint }
    MySQL.update('REPLACE INTO te_garage_hall_styles (scope, hall, style) VALUES (?, ?, ?)',
        { styleScope(inst), inst.hall, json.encode(style) })
    inst.style = style
    broadcast(inst)
    logLine(('Hall style bought (%s/%s, %d $)'):format(shell, tint, price), src, inst.garageId)
    cb({ ok = true, plan = planPayload(inst, m, src) })
end)

TE.callback.registerCb('te_garage:hall:nearby', function(src, cb)
    local inst, m = instanceOf(src)
    if not inst or not isOwner(m) then return cb({ ok = false, reason = 'not_owner' }) end

    local garage = Garage.Get(inst.garageId)
    local list = {}
    for _, id in ipairs(GetPlayers()) do
        local p = tonumber(id)
        if p ~= src and not members[p] and GetPlayerRoutingBucket(p) == 0 and nearGarage(p, garage, cfg.inviteRadius or 15.0) then
            local xp = TE.getPlayer(p)
            if xp then
                local inv = invites[p]
                list[#list + 1] = {
                    id = p, name = xp.getName and xp.getName() or GetPlayerName(p),
                    invited = inv ~= nil and inv.key == inst.key and inv.expires > GetGameTimer(),
                }
            end
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    cb({ ok = true, players = list })
end)

TE.callback.registerCb('te_garage:hall:invite', function(src, cb, target)
    local inst, m = instanceOf(src)
    if not inst or not isOwner(m) then return cb({ ok = false, reason = 'not_owner' }) end

    target = tonumber(target)
    local garage = Garage.Get(inst.garageId)
    if not target or members[target] or GetPlayerRoutingBucket(target) ~= 0
        or not nearGarage(target, garage, cfg.inviteRadius or 15.0) then
        return cb({ ok = false, reason = 'hall_too_far' })
    end

    invites[target] = { key = inst.key, garageId = inst.garageId, expires = GetGameTimer() + (cfg.inviteMs or 120000) }
    TriggerClientEvent('te_garage:hall:invited', target, inst.garageId, inst.ownerName or L('unknown_player'), cfg.inviteMs or 120000)
    logLine(('Visitor invited (%s)'):format(GetPlayerName(target) or target), src, inst.garageId)
    cb({ ok = true })
end)

TE.callback.registerCb('te_garage:hall:visit', function(src, cb, garageId)
    local inv = invites[src]
    invites[src] = nil
    local inst = inv and instances[inv.key]
    if not inv or inv.garageId ~= garageId or inv.expires < GetGameTimer() or not inst then
        return cb({ ok = false, reason = 'hall_no_invite' })
    end
    if members[src] then return cb({ ok = false, reason = 'hall_inside' }) end
    local blocked = blockedReason(src)
    if blocked then return cb({ ok = false, reason = blocked }) end
    local garage = Garage.Get(garageId)
    if not garage or not nearGarage(src, garage, 25.0) then return cb({ ok = false, reason = 'hall_too_far' }) end
    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return cb({ ok = false, reason = 'hall_on_foot' }) end

    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return cb({ ok = false, reason = 'no_access' }) end

    join(inst, src, xPlayer.identifier, 'visitor')
    logLine('Hall visited', src, garageId)
    cb({ ok = true, state = statePayload(inst, src), layout = layouts[inst.hall] })
end)

TE.callback.registerCb('te_garage:hall:move', function(src, cb, fromSlot, toSlot)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not canDrive(m) then return cb({ ok = false, reason = 'not_owner' }) end

    local layout = layouts[inst.hall]
    local list = inst.slots[m.floor] or {}
    fromSlot, toSlot = tonumber(fromSlot), tonumber(toSlot)
    local plate = fromSlot and list[fromSlot]
    if not plate or not toSlot or not layout.slots[toSlot] then return cb({ ok = false, reason = 'bad_input' }) end
    if list[toSlot] then return cb({ ok = false, reason = 'hall_slot_taken' }) end

    assign(inst, plate, m.floor, toSlot)
    broadcast(inst)
    cb({ ok = true })
end)

TE.callback.registerCb('te_garage:hall:driveOutStored', function(src, cb, slot)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not canDrive(m) then return cb({ ok = false, reason = 'not_owner' }) end

    local layout = layouts[inst.hall]
    local garage = Garage.Get(inst.garageId)
    slot = tonumber(slot)
    local plate = slot and inst.slots[m.floor] and inst.slots[m.floor][slot]
    local row = plate and inst.rows[plate]
    if not garage or not row or inst.out[plate] then return cb({ ok = false, reason = 'hall_slot_empty' }) end

    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not Garage.OwnsVehicle(xPlayer, row) then return cb({ ok = false, reason = 'no_grade' }) end
    if not nearAny(src, layout.gates, (cfg.gateRadius or 4.0) + 3.0) then
        return cb({ ok = false, reason = 'hall_too_far' })
    end

    local outside = outsideSlot(inst.garageId, garage)
    if not outside then return cb({ ok = false, reason = 'slots_full' }) end

    local garageId = inst.garageId
    unassign(inst, plate)
    broadcast(inst)
    leave(src, 0)
    pending[src] = {
        plate = plate, slot = outside, bucket = nil, garageId = garageId,
        expires = GetGameTimer() + 20000, passengers = {},
    }

    logLine('Hall driven out', src, garageId, plate)
    cb({ ok = true, slot = outside, plate = plate })
end)

TE.callback.registerCb('te_garage:hall:driveOut', function(src, cb, payload)
    local inst, m = instanceOf(src)
    if not inst or type(payload) ~= 'table' then return cb({ ok = false, reason = 'hall_not_inside' }) end
    if not canDrive(m) then return cb({ ok = false, reason = 'not_owner' }) end

    local layout = layouts[inst.hall]
    local garage = Garage.Get(inst.garageId)
    local plate = cleanPlate(payload.plate)
    local veh = vehicleOfDriver(src, payload.netId)
    if not garage or not veh or not plate or not inst.out[plate] then return cb({ ok = false, reason = 'bad_input' }) end
    if not nearAny(src, layout.gates, (cfg.gateRadius or 4.0) + 3.0) then
        return cb({ ok = false, reason = 'hall_too_far' })
    end

    local slot = outsideSlot(inst.garageId, garage)
    if not slot then return cb({ ok = false, reason = 'slots_full' }) end

    local passengers = passengersOf(src, veh)
    payload.garageId = inst.garageId
    payload.silent = true

    GarageParkVehicle(src, payload, function(ok, reason)
        if not ok then return cb({ ok = false, reason = reason, notified = true }) end

        inst.out[plate] = nil
        local key = inst.key
        for _, p in ipairs(passengers) do
            if members[p] and members[p].key == key then
                leave(p, 0)
                TriggerClientEvent('te_garage:hall:followOut', p, garage.coords)
            end
        end
        leave(src, 0)

        pending[src] = {
            plate = plate, slot = slot, bucket = nil, garageId = inst.garageId,
            expires = GetGameTimer() + 20000, passengers = passengers,
        }

        logLine('Hall driven out', src, inst.garageId, plate)
        cb({ ok = true, slot = slot })
    end)
end)

TE.callback.registerCb('te_garage:hall:leave', function(src, cb, toHouse)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end

    local house = inst.house
    local garage = Garage.Get(inst.garageId)
    leave(src, 0)

    if toHouse and house and house.home and m.role ~= 'visitor' then
        local ok = pcall(function() return exports[house.resource]:ReturnFromGarage(src, house.id) end)
        if ok then return cb({ ok = true, house = true }) end
    end

    cb({ ok = true, coords = garage and garage.coords })
end)

TE.callback.registerCb('te_garage:hall:floor', function(src, cb, floor)
    local inst, m = instanceOf(src)
    floor = tonumber(floor)
    if not inst or not floor or floor < 1 or floor > inst.floors then return cb({ ok = false }) end
    m.floor = math.floor(floor)
    SetPlayerRoutingBucket(src, bucketFor(inst, m.floor))
    cb({ ok = true, floor = m.floor })
end)

-- Id of the layout tool as an admin tool of te_bridge (area admin): the hub and te_staff list it and open it.
local TOOL = 'hall_tool'

-- The ACE always counts; TE.admin.allowed adds what te_bridge lets count on top (a staff right while te_staff runs).
local function toolAllowed(src)
    if not src or not cfg.toolAce then return false end
    if TE.admin then return TE.admin.allowed(src, TOOL, cfg.toolAce) end
    return Garage.AceAllowed(src, cfg.toolAce)
end

-- The hub shows the language of each viewer, so it gets the text of every locale file, not only Config.Locale.
local function textInAllLocales(key)
    local out = {}
    for _, lang in ipairs({ 'en', 'de' }) do
        local raw = LoadResourceFile(GetCurrentResourceName(), 'locales/' .. lang .. '.json')
        local ok, data = pcall(json.decode, raw or '')
        if ok and type(data) == 'table' and type(data[key]) == 'string' then out[lang] = data[key] end
    end
    return out.en and out or key
end

if cfg.enabled and cfg.toolAce and TE.admin then
    TE.admin.register({
        id = TOOL,
        label = textInAllLocales('admin_tool_hall_label'),
        description = textInAllLocales('admin_tool_hall_description'),
        icon = 'car',
        ace = cfg.toolAce,
        open = { event = 'te_garage:hall:openTool' },
    })
end

TE.callback.registerCb('te_garage:hall:layouts', function(src, cb)
    cb({ layouts = layouts, tool = toolAllowed(src) })
end)

local toolSessions = {}

TE.callback.registerCb('te_garage:hall:toolEnter', function(src, cb, hallKey)
    if not toolAllowed(src) then return cb({ ok = false, reason = 'no_permission' }) end
    if not layouts[hallKey] or members[src] or toolSessions[src] then return cb({ ok = false, reason = 'hall_inside' }) end

    local ped = GetPlayerPed(src)
    local bucket = takeBucket()
    toolSessions[src] = { bucket = bucket, back = GetEntityCoords(ped), prev = GetPlayerRoutingBucket(src) }
    SetPlayerRoutingBucket(src, bucket)
    Player(src).state:set('radioDeadZone', true, true)
    cb({ ok = true, layout = layouts[hallKey] })
end)

TE.callback.registerCb('te_garage:hall:toolLeave', function(src, cb)
    local t = toolSessions[src]
    if not t then return cb({ ok = false }) end
    toolSessions[src] = nil
    SetPlayerRoutingBucket(src, t.prev or 0)
    Player(src).state:set('radioDeadZone', nil, true)
    freeBuckets[#freeBuckets + 1] = t.bucket
    cb({ ok = true, back = t.back })
end)

TE.callback.registerCb('te_garage:hall:toolSave', function(src, cb, hallKey, data)
    if not toolAllowed(src) then return cb({ ok = false, reason = 'no_permission' }) end
    if not cfg.types[hallKey] or type(data) ~= 'table' then return cb({ ok = false, reason = 'bad_input' }) end

    local clean = { slots = {} }
    for _, name in ipairs(POINTS) do clean[name] = toPoint(data[name]) end
    for _, list in pairs(LISTS) do
        clean[list] = {}
        for i, v in ipairs(type(data[list]) == 'table' and data[list] or {}) do
            if i > 12 then break end
            local p = toPoint(v)
            if p then clean[list][#clean[list] + 1] = p end
        end
    end
    for i, s in ipairs(type(data.slots) == 'table' and data.slots or {}) do
        if i > 60 then break end
        local p = toPoint(s)
        if p then clean.slots[#clean.slots + 1] = p end
    end

    local xPlayer = TE.getPlayer(src)
    MySQL.update('REPLACE INTO te_garage_hall_layouts (hall, data, updated_by) VALUES (?, ?, ?)',
        { hallKey, json.encode(clean), xPlayer and xPlayer.identifier or tostring(src) }, function()
        layouts[hallKey] = buildLayout(hallKey, clean)
        TriggerClientEvent('te_garage:hall:layouts', -1, layouts)
        Garage.Logger.Info(('Hall layout %s saved | player=%s (%s) | %d slots')
            :format(hallKey, GetPlayerName(src) or '?', src, #clean.slots))
        cb({ ok = true })
    end)
end)

AddEventHandler('te_bridge:characterLoaded', function(src)
    if not xPlayer or not xPlayer.identifier then return end
    MySQL.single('SELECT garage_id FROM te_garage_hall_inside WHERE identifier = ?', { xPlayer.identifier }, function(row)
        if not row then return end
        persistInside(xPlayer.identifier, nil)
        CreateThread(function()
            local deadline = GetGameTimer() + 60000
            local garage = Garage.Get(row.garage_id)
            while not garage and GetGameTimer() < deadline do
                Wait(1000)
                garage = Garage.Get(row.garage_id)
            end
            if garage and garage.coords then
                TriggerClientEvent('te_garage:hall:restore', src, garage.coords)
            end
        end)
    end)
end)

AddEventHandler('playerDropped', function()
    local src = source
    pending[src] = nil
    seatFor[src] = nil
    invites[src] = nil
    local t = toolSessions[src]
    if t then
        toolSessions[src] = nil
        freeBuckets[#freeBuckets + 1] = t.bucket
    end
    local m = members[src]
    if not m then return end
    members[src] = nil
    local inst = instances[m.key]
    if inst then
        inst.members[src] = nil
        if m.role == 'owner' then
            storeLeftovers(inst)
            kickVisitors(inst)
        end
        dropIfEmpty(inst)
    end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    for src in pairs(members) do
        SetPlayerRoutingBucket(src, 0)
        Player(src).state:set('radioDeadZone', nil, true)
    end
    for src, t in pairs(toolSessions) do
        SetPlayerRoutingBucket(src, t.prev or 0)
        Player(src).state:set('radioDeadZone', nil, true)
    end
end)

MySQL.ready(function()
    Garage.EnsureSchema(function()
        loadLayouts()
        MySQL.query('SELECT scope, garage_id, floors FROM te_garage_hall_floors', {}, function(rows)
            for _, r in ipairs(rows or {}) do
                boughtFloors[r.scope .. '|' .. r.garage_id] = tonumber(r.floors) or 1
            end
        end)
    end)
end)

TE.callback.registerCb('te_garage:hall:buyFloor', function(src, cb)
    local inst, m = instanceOf(src)
    if not inst then return cb({ ok = false, reason = 'hall_not_inside' }) end

    if inst.house and not inst.showroom then
        if not isOwner(m) then return cb({ ok = false, reason = 'not_owner' }) end
        local ok, floors, why = pcall(function() return exports[inst.house.resource]:BuyGarageFloor(src, inst.house.id) end)
        if not ok then return cb({ ok = false, reason = 'price_unavailable' }) end
        if not floors then return cb({ ok = false, reason = why or 'price_unavailable' }) end
        inst.floors = math.max(inst.floors, math.floor(tonumber(floors) or inst.floors))
        logLine(('Floor %d bought in house garage'):format(inst.floors), src, inst.garageId)
        broadcast(inst)
        return cb({ ok = true, plan = planPayload(inst, m, src) })
    end

    if not inst.shared or inst.showroom or not leaderOf(src, inst) then return cb({ ok = false, reason = 'not_owner' }) end

    local price = floorPrice()
    if not price then return cb({ ok = false, reason = 'price_unavailable' }) end
    price = math.floor(price)

    local job = Garage.JobFromOwner(inst.scope)
    if not job then return cb({ ok = false, reason = 'price_unavailable' }) end
    local booking = L('economy_hall_floor')
    local ok, paid = pcall(function() return exports.te_bridge:removeSocietyMoney(job, price, booking) end)
    if not ok or not paid then return cb({ ok = false, reason = 'no_money_job' }) end

    local floors = inst.floors + 1

    boughtFloors[inst.scope .. '|' .. inst.garageId] = floors
    inst.floors = floors
    MySQL.update('REPLACE INTO te_garage_hall_floors (scope, garage_id, floors) VALUES (?, ?, ?)',
        { inst.scope, inst.garageId, floors })
    logLine(('Floor %d bought for %d'):format(floors, price), src, inst.garageId)
    broadcast(inst)
    cb({ ok = true, plan = planPayload(inst, m, src) })
end)
