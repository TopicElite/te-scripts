-- Furnishing: which furniture and objects a house owns and where they stand.
--
-- Every piece is a row in te_housing_props. It is either stored
-- (state = 'stored': it belongs to the house but stands nowhere) or placed
-- (state = 'placed'), and then either outside on the plot (area 0) or inside in the
-- interior (area 1).
--
-- Clients only get the placed pieces of a house when they ask for them -
-- on entering the plot or the house - and only for that area. Whoever
-- asked gets every change afterwards until they sign off. Each client builds the
-- objects itself; on the server they exist only as data.
--
-- Every spot is checked here: outside it has to lie on the plot, inside within
-- reach of the exit, and whoever places something has to stand there themselves.

Props = {}

local RES = GetCurrentResourceName()
local OUTSIDE, INSIDE = 0, 1

local cfg = Config.Props

-- Furniture areas of the house garages: decoBase + number of the garage (server/house/garage.lua).
local function isGarage(area)
    return math.type(area) == 'integer' and area >= Config.Garage.decoBase and area < 127
end

--- The hall from te_garage that src is standing in right now, if it belongs to this area.
local function hallFor(src, houseId, area)
    if not isGarage(area) or GetResourceState('te_garage') ~= 'started' then return nil end
    local ok, hall = pcall(function() return exports.te_garage:HallOf(src) end)
    if not ok or type(hall) ~= 'table' or tostring(hall.houseId) ~= houseId then return nil end
    if Config.Garage.decoBase + (tonumber(hall.deco) or -1000) ~= area then return nil end
    return hall
end

local function garageBuilder(src, houseId, area)
    if not hallFor(src, houseId, area) then return false, Lang.props.not_there end
    if Housing.Perm(src, houseId, 'build') then return true, false end
    if Housing.IsPropStaff(src) then return true, true end
    return false, Lang.keys.no_build
end

-- houseId -> { [id] = { id, model, area, state, x, y, z, rx, ry, rz } }
local items = {}

-- houseId -> { [area] = { [src] = true } }: who currently sees the placed pieces
local watchers = {}

-- model name -> catalogue row, built from Config.Catalog on first use
local catalog

local function catalogEntry(model)
    if not catalog then
        catalog = {}

        for _, category in ipairs(Config.Catalog or {}) do
            for _, item in ipairs(category.items or {}) do
                catalog[item.model] = item
            end
        end
    end

    return catalog[model]
end

--- The catalogue row of a model, or nil if it is not offered.
function Props.Catalog(model)
    return type(model) == 'string' and catalogEntry(model:lower()) or nil
end

local function finite(value)
    return type(value) == 'number' and value == value and value > -100000 and value < 100000
end

--- Position and rotation from a client message, or nil.
local function readPose(raw)
    if type(raw) ~= 'table' then return nil end

    for _, key in ipairs({ 'x', 'y', 'z', 'rx', 'ry', 'rz' }) do
        if not finite(raw[key]) then return nil end
    end

    return {
        x = raw.x + 0.0, y = raw.y + 0.0, z = raw.z + 0.0,
        rx = raw.rx % 360.0, ry = raw.ry % 360.0, rz = raw.rz % 360.0,
    }
end

--- Is the spot within the radius around the front door where cameras may hang? extra
--- widens it by that many metres.
local function nearDoor(houseId, x, y, z, extra)
    local enter = AllHouses[houseId] and AllHouses[houseId].enter
    if not enter then return false end

    local reach = Config.Camera.radius + (extra or 0.0)
    local dx, dy, dz = x - enter.x, y - enter.y, z - enter.z

    return dx * dx + dy * dy + dz * dz <= reach * reach
end

local function isCamera(model)
    local entry = catalogEntry(model)

    return entry ~= nil and entry.camera == true
end

Props.IsCamera = isCamera

--- May this model stand at this spot? The second return value is the text for
--- the player.
local function allowed(houseId, area, pose, model, src)
    local house = AllHouses[houseId]
    if not house then return false, Lang.common.no_house end

    if isGarage(area) then
        if isCamera(model) then return false, Lang.camera.outside_only end
        local hall = hallFor(src, houseId, area)
        local entry = hall and hall.entry
        if not entry then return false, Lang.props.not_there end
        local dx, dy, dz = pose.x - entry.x, pose.y - entry.y, pose.z - entry.z
        if dx * dx + dy * dy + dz * dz <= cfg.insideReach * cfg.insideReach then return true end
        return false, Lang.props.outside_room
    end

    -- Cameras hang outside at the door, even without a plot - and only there.
    if isCamera(model) then
        if area ~= OUTSIDE then return false, Lang.camera.outside_only end
        if not nearDoor(houseId, pose.x, pose.y, pose.z) then
            return false, Lang.camera.too_far:format(Config.Camera.radius)
        end

        return true
    end

    if area == OUTSIDE then
        if Plot.Contains(houseId, pose.x, pose.y, pose.z) then return true end
        return false, Lang.props.outside_plot
    end

    -- Inside there is no boundary that could be measured. The exit is the
    -- anchor: farther than the reach from it there is no room any more.
    local door = house.door
    if not door then return false end

    local dx, dy, dz = pose.x - door.x, pose.y - door.y, pose.z - door.z

    if dx * dx + dy * dy + dz * dz <= cfg.insideReach * cfg.insideReach then return true end

    return false, Lang.props.outside_room
end

--- Is the player standing where they want to build?
local function present(src, houseId, area)
    if isGarage(area) then return hallFor(src, houseId, area) ~= nil end

    if area == INSIDE then
        return PlayerInHouse[FW.GetIdentifier(src)] == houseId
    end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end

    local coords = GetEntityCoords(ped)

    return Plot.Contains(houseId, coords.x, coords.y, coords.z, Config.Plot.margin)
        or nearDoor(houseId, coords.x, coords.y, coords.z, Config.Plot.margin)
end

local function count(houseId, area)
    local n = 0

    for _, item in pairs(items[houseId] or {}) do
        if item.state == 'placed' and item.area == area then n = n + 1 end
    end

    return n
end

--- The mounted cameras of a house.
function Props.Cameras(houseId)
    local list = {}

    for _, item in pairs(items[houseId] or {}) do
        if item.state == 'placed' and item.area == OUTSIDE and isCamera(item.model) then list[#list + 1] = item end
    end

    table.sort(list, function(a, b) return a.id < b.id end)

    return list
end

--- Is there still room for this model in this area? adding = false means: the piece
--- stands there already and is only moved. Returns like allowed.
local function room(houseId, area, model, adding)
    if not adding then return true end

    if isCamera(model) and #Props.Cameras(houseId) >= Config.Camera.max then
        return false, Lang.camera.full:format(Config.Camera.max)
    end

    local limit = isGarage(area) and Config.Garage.maxDeco or (area == OUTSIDE and cfg.maxOutside or cfg.maxInside)
    if count(houseId, area) >= limit then return false, Lang.props.full:format(limit) end

    return true
end

--- Is the piece a plant that needs care? These are the plants from the catalogue
--- that stand inside; in the garden the rain waters them.
local function isPlant(item)
    if item.state ~= 'placed' or item.area ~= INSIDE then return false end

    local entry = catalogEntry(item.model)

    return entry ~= nil and entry.plant == true
end

local function isLamp(item)
    local entry = catalogEntry(item.model)

    return entry ~= nil and entry.light ~= nil
end

--- Does the lamp shine? It has to be switched on, and inside it needs power.
local function shines(houseId, item)
    if item.off then return false end

    return item.area == OUTSIDE or Upkeep.HasPower(houseId)
end

-- The ninth field exists only for plants: how they are doing. The tenth only for lamps:
-- whether they shine. The table therefore has gaps and travels with fixed slots,
-- not as a list.
local function wire(houseId, item)
    return {
        [1] = item.id, [2] = item.model, [3] = item.x, [4] = item.y, [5] = item.z,
        [6] = item.rx, [7] = item.ry, [8] = item.rz,
        [9] = isPlant(item) and Upkeep.PlantStage(os.time() - item.watered) or false,
        [10] = isLamp(item) and shines(houseId, item),
    }
end

local function tell(houseId, area, event, ...)
    local list = watchers[houseId] and watchers[houseId][area]
    if not list then return end

    for src in pairs(list) do
        TriggerClientEvent(event, src, houseId, area, ...)
    end
end

-- --------------------------------------------------------------------- Loading

--- Reads all pieces. Runs once at start.
function Props.Load()
    items = {}

    local n = 0

    for _, row in ipairs(DB.Query('SELECT * FROM `te_housing_props`')) do
        local houseId = tostring(row.house_id)

        items[houseId] = items[houseId] or {}
        items[houseId][row.id] = {
            id    = row.id,
            model = row.model,
            area  = tonumber(row.area) or OUTSIDE,
            state = row.state == 'placed' and 'placed' or 'stored',
            x = tonumber(row.x) or 0.0, y = tonumber(row.y) or 0.0, z = tonumber(row.z) or 0.0,
            rx = tonumber(row.rx) or 0.0, ry = tonumber(row.ry) or 0.0, rz = tonumber(row.rz) or 0.0,
            -- When it was last watered. While the piece is stored, this holds
            -- instead, negated, how long ago that was at storing time: in storage
            -- nothing dries out, and whoever stores a withered plant gets it back withered.
            watered = math.tointeger(tonumber(row.watered)) or 0,
            -- Lamps only: switched off by hand.
            off = tonumber(row.off) == 1,
        }

        n = n + 1
    end

    return n
end

-- ------------------------------------------------------------------- Storage

--- Puts count pieces of a model into the storage of the house. Returns how many
--- were created.
function Props.Grant(houseId, model, amount)
    local entry = Props.Catalog(model)
    if not entry or not AllHouses[houseId] then return 0 end

    local done = 0

    for _ = 1, math.max(1, math.floor(amount or 1)) do
        local id = DB.Insert([[
            INSERT INTO `te_housing_props` (`house_id`, `model`, `state`, `created_at`)
            VALUES (@house, @model, 'stored', @now)
        ]], { ['@house'] = houseId, ['@model'] = entry.model, ['@now'] = os.time() })

        if not id then break end

        items[houseId] = items[houseId] or {}
        items[houseId][id] = { id = id, model = entry.model, area = OUTSIDE, state = 'stored',
            x = 0.0, y = 0.0, z = 0.0, rx = 0.0, ry = 0.0, rz = 0.0, watered = 0 }

        done = done + 1
    end

    return done
end

--- Stores what stands in an area - everything or only what keep(item) does not
--- want to keep. Used when the interior or plot changes: the spots from before
--- are no longer valid then. Returns how many pieces it was.
function Props.StoreArea(houseId, area, keep)
    local moved = {}

    for id, item in pairs(items[houseId] or {}) do
        if item.state == 'placed' and item.area == area and not (keep and keep(item)) then
            moved[#moved + 1] = id
        end
    end

    if #moved == 0 then return 0 end

    local now = os.time()

    -- watered switches from a point in time to a duration on storing, see Props.Load.
    DB.Update(("UPDATE `te_housing_props` SET `state` = 'stored', `watered` = LEAST(0, `watered` - @now) WHERE `house_id` = @house AND `id` IN (%s)")
        :format(table.concat(moved, ',')), { ['@house'] = houseId, ['@now'] = now })

    for _, id in ipairs(moved) do
        local item = items[houseId][id]

        item.state = 'stored'
        item.watered = math.min(0, item.watered - now)
        tell(houseId, area, 'te_housing:props:gone', id)
    end

    return #moved
end

--- Takes everything from a house. Runs when it leaves the allocation.
function Props.Clear(houseId)
    if not items[houseId] then return end

    for _, area in ipairs({ OUTSIDE, INSIDE }) do
        for id, item in pairs(items[houseId]) do
            if item.state == 'placed' and item.area == area then
                tell(houseId, area, 'te_housing:props:gone', id)
            end
        end
    end

    items[houseId] = nil
    DB.Async('DELETE FROM `te_housing_props` WHERE `house_id` = @house', { ['@house'] = houseId })
end

--- The plants of a house that need care.
function Props.Plants(houseId)
    local list = {}

    for _, item in pairs(items[houseId] or {}) do
        if isPlant(item) then list[#list + 1] = item end
    end

    return list
end

--- A single plant that needs care, or nil.
function Props.Plant(houseId, id)
    local item = items[houseId] and items[houseId][math.tointeger(id) or -1]

    return item and isPlant(item) and item or nil
end

--- Waters the plants with these ids, or replaces dead ones: both mean that
--- they are fresh from now on. Returns success.
function Props.Water(houseId, ids)
    local now = os.time()

    if DB.Update(('UPDATE `te_housing_props` SET `watered` = @now WHERE `house_id` = @house AND `id` IN (%s)')
        :format(table.concat(ids, ',')), { ['@now'] = now, ['@house'] = houseId }) <= 0 then
        return false
    end

    for _, id in ipairs(ids) do
        local item = items[houseId][id]

        item.watered = now
        tell(houseId, INSIDE, 'te_housing:props:set', wire(houseId, item))
    end

    return true
end

--- The placed pieces of an area, for other server files (upkeep, camera).
function Props.Placed(houseId, area)
    local list = {}

    for _, item in pairs(items[houseId] or {}) do
        if item.state == 'placed' and item.area == area then list[#list + 1] = item end
    end

    return list
end

-- --------------------------------------------------------------------- Viewing

-- Whoever enters an area fetches what stands there and from then on gets every
-- change. Anyone who is there may see it - guests in the house as well as visitors in the
-- garden.
TE.callback.register('props:watch', function(src, houseId, area)
    if type(houseId) ~= 'string' or (area ~= OUTSIDE and area ~= INSIDE and not isGarage(area)) then return false end
    if not AllHouses[houseId] then return false end

    if isGarage(area) then
        if not hallFor(src, houseId, area) then return false end
    elseif area == INSIDE then
        if PlayerInHouse[FW.GetIdentifier(src)] ~= houseId then return false end
    else
        local ped = GetPlayerPed(src)
        if not ped or ped == 0 then return false end

        local coords = GetEntityCoords(ped)

        -- More generous than the loading margin: the client asks while it moves.
        if not Plot.Contains(houseId, coords.x, coords.y, coords.z, Config.Plot.margin + 60.0)
            and not nearDoor(houseId, coords.x, coords.y, coords.z, Config.Plot.margin + 60.0) then
            return false
        end
    end

    watchers[houseId] = watchers[houseId] or {}
    watchers[houseId][area] = watchers[houseId][area] or {}
    watchers[houseId][area][src] = true

    local list = {}

    for _, item in pairs(items[houseId] or {}) do
        if item.state == 'placed' and item.area == area then list[#list + 1] = wire(houseId, item) end
    end

    return list
end)

local function unwatch(src, houseId, area)
    local list = watchers[houseId] and watchers[houseId][area]
    if list then list[src] = nil end
end

RegisterNetEvent('te_housing:props:unwatch', function(houseId, area)
    if type(houseId) ~= 'string' then return end

    unwatch(source, houseId, area)
end)

AddEventHandler('playerDropped', function()
    local src = source

    for _, areas in pairs(watchers) do
        for _, list in pairs(areas) do list[src] = nil end
    end
end)

-- --------------------------------------------------------------------- Building

--- May src build here? Second value: true if they may only as staff of the real estate office
--- (Config.Agents.propsMinGrade). Staff edit what stands, but buy nothing and
--- get no money for deleting.
local function builder(src, houseId)
    local ok, reason = Housing.Perm(src, houseId, 'build')
    if ok then return true, false end
    if Housing.IsPropStaff(src) then return true, true end

    return false, reason
end

--- Shared check for everything that changes something on the house. Returns the piece
--- and whether only as staff, or nil and the text for the player.
local function mayBuild(src, houseId, id, target)
    if type(houseId) ~= 'string' or not Houses[houseId] then return nil, Lang.common.no_house end

    local item = items[houseId] and items[houseId][math.tointeger(id) or -1]
    if not item then return nil, Lang.props.unknown end

    local placedInGarage = item.state == 'placed' and isGarage(item.area)
    local ok, staff

    if placedInGarage then
        ok, staff = garageBuilder(src, houseId, item.area)
    else
        ok, staff = builder(src, houseId)
    end
    if not ok then return nil, staff end

    if target and isGarage(target) and not (placedInGarage and item.area == target) then
        local inGarage, why = garageBuilder(src, houseId, target)
        if not inGarage then return nil, why end
    end

    return item, staff
end

--- What a staff member does to the furnishing goes into the house log and to
--- Discord. action: put, store, delete.
local function staffLog(src, houseId, item, action)
    local entry = Props.Catalog(item.model)
    local label = entry and entry.label or item.model

    Housing.Log(houseId, 'prop_staff', src, { action = action, item = label })
    Audit.Log('PropStaff', src, houseId,
        'Action', ({ put = 'Moved', store = 'Stored', delete = 'Deleted' })[action] or action,
        'Piece', label, 'Model', item.model)
end

local function refuse(src, text)
    Notify({ target = src, description = text, type = 'error' })
    return false
end

--- Stands the player where this piece can be handled: at a placed one in its area, for a stored one anywhere at the
--- house (build mode opens in every area).
local function atPiece(src, houseId, item)
    if item.state == 'placed' then return present(src, houseId, item.area) end

    local garage = Garages.Get(houseId)
    return present(src, houseId, INSIDE) or present(src, houseId, OUTSIDE)
        or (garage ~= nil and present(src, houseId, Config.Garage.decoBase + garage.deco))
end

--- One change to the furnishing of a house at a time: the limits are counted before the database answers.
local function oneAtATime(fn)
    return function(src, houseId, ...)
        local args, result = table.pack(...), false
        local ran = Security.Exclusive('props:' .. tostring(houseId), function()
            result = fn(src, houseId, table.unpack(args, 1, args.n))
        end)

        if not ran then return refuse(src, Lang.common.house_busy) end
        return result
    end
end

-- The storage of a house for build mode: what is stored, counted per model,
-- and how much already stands in each area.
TE.callback.register('props:stock', function(src, houseId, area)
    if type(houseId) ~= 'string' or not Houses[houseId] then return false end

    local ok, staff
    if isGarage(area) then
        ok, staff = garageBuilder(src, houseId, area)
        local resident = builder(src, houseId)
        if ok and not resident and not staff then
            return {
                bank = Money.Balance(src), stored = {},
                outside = { placed = 0, max = 0, plot = false }, cameras = { placed = 0, max = 0 },
                inside = { placed = count(houseId, area), max = Config.Garage.maxDeco }, staff = false,
            }
        end
    else
        ok, staff = builder(src, houseId)
    end
    if not ok then return false end

    local stored = {}

    for id, item in pairs(items[houseId] or {}) do
        if item.state == 'stored' then
            local row = stored[item.model]

            if not row then
                local entry = Props.Catalog(item.model)
                row = { model = item.model, label = entry and entry.label or item.model, ids = {} }
                stored[item.model] = row
            end

            row.ids[#row.ids + 1] = id
        end
    end

    local list = {}
    for _, row in pairs(stored) do
        table.sort(row.ids)
        list[#list + 1] = row
    end
    table.sort(list, function(a, b) return a.label < b.label end)

    return {
        bank    = Money.Balance(src),
        stored  = list,
        outside = { placed = count(houseId, OUTSIDE), max = cfg.maxOutside, plot = AllHouses[houseId].plot ~= nil },
        cameras = { placed = #Props.Cameras(houseId), max = Config.Camera.max },
        inside  = isGarage(area) and { placed = count(houseId, area), max = Config.Garage.maxDeco }
            or { placed = count(houseId, INSIDE), max = cfg.maxInside },
        staff   = staff,
    }
end)

-- Place a piece from storage, or move a placed one.
TE.callback.register('props:put', oneAtATime(function(src, houseId, id, area, rawPose)
    if not Security.Cooldown('te_housing:props', 250, src) then return false end
    if area ~= OUTSIDE and area ~= INSIDE and not isGarage(area) then return false end

    local item, staff = mayBuild(src, houseId, id, area)
    if not item then return refuse(src, staff) end

    local pose = readPose(rawPose)
    if not pose then return refuse(src, Lang.props.bad_spot) end

    if not present(src, houseId, area) then return refuse(src, Lang.props.not_there) end

    local fits, whyNot = allowed(houseId, area, pose, item.model, src)
    if not fits then return refuse(src, whyNot) end

    local wasPlaced = item.state == 'placed'
    local oldArea = item.area

    fits, whyNot = room(houseId, area, item.model, not (wasPlaced and oldArea == area))
    if not fits then return refuse(src, whyNot) end

    -- From storage a plant comes back the way it was stored; a
    -- moved piece keeps what it has.
    local watered = wasPlaced and item.watered or (os.time() + item.watered)

    local written = DB.Update([[
        UPDATE `te_housing_props`
        SET `state` = 'placed', `area` = @area, `x` = @x, `y` = @y, `z` = @z, `rx` = @rx, `ry` = @ry, `rz` = @rz,
            `watered` = @watered
        WHERE `id` = @id AND `house_id` = @house
    ]], {
        ['@watered'] = watered,
        ['@area'] = area, ['@x'] = pose.x, ['@y'] = pose.y, ['@z'] = pose.z,
        ['@rx'] = pose.rx, ['@ry'] = pose.ry, ['@rz'] = pose.rz,
        ['@id'] = item.id, ['@house'] = houseId,
    })

    if written <= 0 then return refuse(src, Lang.common.db_error) end

    -- If it stood in the other area before, it disappears there.
    if wasPlaced and oldArea ~= area then tell(houseId, oldArea, 'te_housing:props:gone', item.id) end

    item.state, item.area, item.watered = 'placed', area, watered
    item.x, item.y, item.z = pose.x, pose.y, pose.z
    item.rx, item.ry, item.rz = pose.rx, pose.ry, pose.rz

    tell(houseId, area, 'te_housing:props:set', wire(houseId, item))

    if staff then staffLog(src, houseId, item, 'put') end

    return true
end))

-- Buy a piece from the catalogue and place it right away. Payment happens on placing,
-- from the bank account of whoever builds. First everything is checked, then charged, then
-- written; if writing fails, the money goes back.
TE.callback.register('props:buy', oneAtATime(function(src, houseId, model, area, rawPose, seen)
    if not Security.Cooldown('te_housing:props', 250, src) then return false end
    if area ~= OUTSIDE and area ~= INSIDE and not isGarage(area) then return false end
    if type(houseId) ~= 'string' or not Houses[houseId] then return refuse(src, Lang.common.no_house) end

    local ok, reason
    if isGarage(area) then
        local staff
        ok, staff = garageBuilder(src, houseId, area)
        if ok and staff then ok, reason = false, Lang.keys.no_build elseif not ok then reason = staff end
    else
        ok, reason = Housing.Perm(src, houseId, 'build')
    end
    if not ok then return refuse(src, reason) end

    local entry = Props.Catalog(model)
    if not entry then return refuse(src, Lang.props.not_in_catalog:format(tostring(model))) end
    -- Rewards (reward = true in the catalogue) are only available through GrantHouseProp.
    if entry.reward then
        return refuse(src, Lang.props.reward_only:format(entry.label))
    end

    local pose = readPose(rawPose)
    if not pose then return refuse(src, Lang.props.bad_spot) end

    if not present(src, houseId, area) then return refuse(src, Lang.props.not_there) end

    local fits, whyNot = allowed(houseId, area, pose, entry.model, src)
    if not fits then return refuse(src, whyNot) end

    fits, whyNot = room(houseId, area, entry.model, true)
    if not fits then return refuse(src, whyNot) end

    local price = Economy.Price(Economy.FurnitureKey(entry.model))
    if not price then return refuse(src, Lang.common.price_unavailable) end
    price = math.floor(price)
    if not Money.Agreed(src, price, seen) then return false end

    local missing = price - Money.Balance(src)
    if missing > 0 then return refuse(src, Lang.props.no_money:format(Audit.Money(missing))) end

    local booking = Lang.props.booking_buy:format(entry.label, houseId)
    if not Money.Remove(src, price, booking) then return refuse(src, Lang.props.no_money_plain) end

    local id = DB.Insert([[
        INSERT INTO `te_housing_props` (`house_id`, `model`, `state`, `area`, `x`, `y`, `z`, `rx`, `ry`, `rz`, `created_at`, `watered`)
        VALUES (@house, @model, 'placed', @area, @x, @y, @z, @rx, @ry, @rz, @now, @now)
    ]], {
        ['@house'] = houseId, ['@model'] = entry.model, ['@area'] = area,
        ['@x'] = pose.x, ['@y'] = pose.y, ['@z'] = pose.z,
        ['@rx'] = pose.rx, ['@ry'] = pose.ry, ['@rz'] = pose.rz, ['@now'] = os.time(),
    })

    if not id then
        if not Money.Add(src, price, booking) then
            Log.Error(RES, 'house %s: %s paid %d for %s, the row was not written and the refund failed',
                houseId, tostring(FW.GetIdentifier(src)), price, entry.model)
            Audit.Log('RefundStuck', src, houseId, 'Amount', Audit.Money(price), 'For', booking)
        end

        return refuse(src, Lang.common.db_error)
    end

    local item = { id = id, model = entry.model, area = area, state = 'placed', watered = os.time(),
        x = pose.x, y = pose.y, z = pose.z, rx = pose.rx, ry = pose.ry, rz = pose.rz }

    items[houseId] = items[houseId] or {}
    items[houseId][id] = item

    tell(houseId, area, 'te_housing:props:set', wire(houseId, item))

    Audit.Log('PropBought', src, houseId, 'Piece', entry.label, 'Model', entry.model,
        'Price', Audit.Money(price), 'Where', area == OUTSIDE and 'Plot' or (isGarage(area) and 'Garage' or 'Inside'))

    return true
end))

-- Sell a piece, whether it is placed or lies in storage. Back comes the
-- share Config.Props.sellBack of today's catalogue price; what is no longer in the catalogue
-- brings nothing. A staff member only deletes, nobody gets money for it.
TE.callback.register('props:sell', oneAtATime(function(src, houseId, id)
    if not Security.Cooldown('te_housing:props', 250, src) then return false end

    local item, staff = mayBuild(src, houseId, id)
    if not item then return refuse(src, staff) end
    if not atPiece(src, houseId, item) then return refuse(src, Lang.props.not_there) end

    local entry = Props.Catalog(item.model)
    local unit = 0
    if not staff and entry and not entry.reward then
        unit = Economy.Price(Economy.FurnitureKey(entry.model))
        if not unit then return refuse(src, Lang.common.price_unavailable) end
    end

    if DB.Update('DELETE FROM `te_housing_props` WHERE `id` = @id AND `house_id` = @house',
        { ['@id'] = item.id, ['@house'] = houseId }) <= 0 then
        return refuse(src, Lang.common.db_error)
    end

    if items[houseId] then items[houseId][item.id] = nil end
    if item.state == 'placed' then tell(houseId, item.area, 'te_housing:props:gone', item.id) end

    local label = entry and entry.label or item.model

    if staff then
        staffLog(src, houseId, item, 'delete')
        Notify({ target = src, description = Lang.props.deleted:format(label), type = 'success' })

        return true
    end

    local back = math.floor(unit * cfg.sellBack)

    if back > 0 and not Money.Add(src, back, Lang.props.booking_sell:format(label, houseId)) then
        Log.Error(RES, 'house %s: %s sold %s, the payout of %d failed', houseId,
            tostring(FW.GetIdentifier(src)), item.model, back)
        Audit.Log('RefundStuck', src, houseId, 'Amount', Audit.Money(back), 'For', 'Sale ' .. label)
        back = 0
    end

    Notify({ target = src, description = Lang.props.sold:format(label, Audit.Money(back)), type = 'success' })
    Audit.Log('PropSold', src, houseId, 'Piece', label, 'Model', item.model, 'Proceeds', Audit.Money(back))

    return true
end))

-- A placed piece back into storage.
TE.callback.register('props:store', oneAtATime(function(src, houseId, id)
    if not Security.Cooldown('te_housing:props', 250, src) then return false end

    local item, staff = mayBuild(src, houseId, id)
    if not item then return refuse(src, staff) end
    if not atPiece(src, houseId, item) then return refuse(src, Lang.props.not_there) end
    if item.state ~= 'placed' then return true end

    local age = math.min(0, item.watered - os.time())

    if DB.Update("UPDATE `te_housing_props` SET `state` = 'stored', `watered` = @age WHERE `id` = @id AND `house_id` = @house",
        { ['@id'] = item.id, ['@house'] = houseId, ['@age'] = age }) <= 0 then
        return refuse(src, Lang.common.db_error)
    end

    item.state, item.watered = 'stored', age
    tell(houseId, item.area, 'te_housing:props:gone', item.id)

    if staff then staffLog(src, houseId, item, 'store') end

    return true
end))

-- Switch a lamp on or off via the eye target. Anyone with a key standing at
-- the lamp may do that.
RegisterNetEvent('te_housing:props:light', function(houseId, id)
    local src = source
    if type(houseId) ~= 'string' or not Houses[houseId] then return end
    if not Security.Cooldown('te_housing:light', 400, src) then return end

    local item = items[houseId] and items[houseId][math.tointeger(id) or -1]
    if not item or item.state ~= 'placed' or not isLamp(item) then return end

    if not Housing.HasAccess(houseId, FW.GetIdentifier(src)) then
        return Notify({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 or #(GetEntityCoords(ped) - vec3(item.x, item.y, item.z)) > 4.0 then return end
    if item.area == INSIDE and PlayerInHouse[FW.GetIdentifier(src)] ~= houseId then return end

    local off = not item.off

    if DB.Update('UPDATE `te_housing_props` SET `off` = @off WHERE `id` = @id AND `house_id` = @house',
        { ['@off'] = off and 1 or 0, ['@id'] = item.id, ['@house'] = houseId }) <= 0 then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    item.off = off
    tell(houseId, item.area, 'te_housing:props:set', wire(houseId, item))

    -- Switched on and still dark: then the power is missing.
    if not off and not shines(houseId, item) then
        Notify({ target = src, description = Lang.props.light_no_power, type = 'info' })
    end
end)

-- For testing and for support, until ordering is in place:
--   /givehouseprop <house number> <model> [amount]
TE.command('givehouseprop', function(src, args)
    if src ~= 0 and not Housing.IsAdmin(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    local houseId, model = args[1] and tostring(args[1]), args[2] and tostring(args[2])
    local amount = math.min(50, math.max(1, math.floor(tonumber(args[3]) or 1)))

    local function say(text, kind)
        if src == 0 then return print(text) end
        Notify({ target = src, description = text, type = kind or 'info' })
    end

    if not houseId or not model then return say(Lang.props.give_usage:format(TE.commandName('givehouseprop')), 'error') end
    if not Houses[houseId] then return say(Lang.common.no_house, 'error') end
    if not Props.Catalog(model) then return say(Lang.props.not_in_catalog:format(model), 'error') end

    local done = Props.Grant(houseId, model, amount)

    say(Lang.props.given:format(done, model, houseId), done > 0 and 'success' or 'error')

    if src ~= 0 and done > 0 then
        Audit.Log('PropsGranted', src, houseId, 'Model', model, 'Count', done)
    end
end)

-- For other resources (e.g. rewards from an event script): puts amount pieces of a
-- catalogue model into the storage of an allocated house. Runs through Props.Grant, so the
-- memory (items) stays in line with the database. The resident finds the pieces
-- in build mode under "Storage". Returns how many were created (0 = nothing), and
-- on 0 a reason: 'no_house', 'not_owned', 'not_in_catalog' or 'db_error'.
--   exports.te_housing:GrantHouseProp('12', 'xm_prop_x17_xmas_tree_int', 1)
exports('GrantHouseProp', function(houseId, model, amount)
    houseId = houseId ~= nil and tostring(houseId) or nil
    if not houseId or not AllHouses[houseId] then return 0, 'no_house' end
    if not Houses[houseId] then return 0, 'not_owned' end

    local entry = Props.Catalog(model)
    if not entry then return 0, 'not_in_catalog' end

    amount = math.min(50, math.max(1, math.floor(tonumber(amount) or 1)))

    local done = Props.Grant(houseId, entry.model, amount)
    if done <= 0 then return 0, 'db_error' end

    Log.Info(RES, 'GrantHouseProp: %dx %s -> house %s (by %s)', done, entry.model, houseId,
        tostring(GetInvokingResource()))

    return done
end)

if not cfg then Log.Error(RES, 'Config.Props is missing') end
