-- The points of the shells: search spots for burglars, power meter and defect spots.
--
-- An apartment from Config.Interiors brings these points along from the config. For a
-- shell they are walked once in game (/shellpoints, client/agency/points.lua) and then
-- apply to every house with this shell - to the ones that exist already and to every
-- one added later.
--
-- One row per shell is stored in te_housing_shells, the points measured from the
-- origin of the model:
--
--   { robbery = { { x, y, z }, ... }, power = { x, y, z }, damage = { { x, y, z }, ... },
--     door = { x, y, z, h } }
--
-- door is the exit: where you arrive in the shell and which way you face. When it is
-- set, it takes precedence over the value from Config.Shells.
--
-- On the single house they are in the catalog like for every apartment, there as spots
-- in the world. Housing.ShellPlan computes them from the location of the shell.

Shells = {}

local RES = GetCurrentResourceName()

local LISTS = { robbery = true, damage = true }
local MAX = { robbery = 8, damage = 8 }

-- shell -> points
local stored = {}

local function blank()
    return { robbery = {}, damage = {} }
end

--- The points of a shell, measured from the origin of the model. Never nil.
function Shells.Points(id)
    return stored[id] or blank()
end

--- Reads the points of all shells. Runs once at start.
function Shells.Load()
    stored = {}

    for _, row in ipairs(DB.Query('SELECT `shell`, `points` FROM `te_housing_shells`')) do
        local points = Housing.Decode(row.points)

        if type(points) == 'table' then
            points.robbery = type(points.robbery) == 'table' and points.robbery or {}
            points.damage = type(points.damage) == 'table' and points.damage or {}
            stored[row.shell] = points
        end
    end
end

local function copy(points)
    local out = { robbery = {}, damage = {}, power = points.power, door = points.door }

    for i, point in ipairs(points.robbery) do out.robbery[i] = point end
    for i, point in ipairs(points.damage) do out.damage[i] = point end

    return out
end

--- Writes the points of a shell and updates every house that has this shell. An
--- occupied house that gets a meter or defect spots for the first time starts fresh
--- with them. Returns: success and how many houses are affected.
local function save(id, points)
    local shell = Config.Shells.find(id)
    local now = os.time()

    local statements = { {
        query = [[
            INSERT INTO `te_housing_shells` (`shell`, `points`) VALUES (@shell, @points)
            ON DUPLICATE KEY UPDATE `points` = @points
        ]],
        values = { ['@shell'] = id, ['@points'] = json.encode(points) },
    } }

    local todo = {}

    for houseId, house in pairs(AllHouses) do
        if house.interior_id == id and house.shell_spawn and house.enter then
            local plan = Housing.ShellPlan(shell, house.enter, points)
            local all = Housing.InteriorPoints(plan)
            -- With the exit, the house menu and wardrobe the object places right behind it
            -- move too. What residents placed themselves stays.
            local fields = { robbery = all.robbery, power = all.power, damage = all.damage, points_checked = 1,
                door = all.door, menu = all.menu, wardrobe = all.wardrobe }
            local entry = { houseId = houseId, fields = fields }

            statements[#statements + 1] = Housing.CatalogUpdate(houseId, fields)

            local owner = Houses[houseId]
            local gotPower = house.power == nil and points.power ~= nil
            local gotDamage = #(house.damage or {}) == 0 and #points.damage > 0

            if owner and (gotPower or gotDamage) then
                entry.owner = owner
                entry.upkeep = Upkeep.Renewed(owner.upkeep, { power = gotPower, damage = gotDamage }, now)
                statements[#statements + 1] = Upkeep.Statement(houseId, entry.upkeep)
            end

            todo[#todo + 1] = entry
        end
    end

    if not DB.Transaction(statements) then return false, 0 end

    stored[id] = points

    for _, entry in ipairs(todo) do
        Housing.ApplyCatalog(entry.houseId, entry.fields)

        if entry.upkeep and Houses[entry.houseId] == entry.owner then
            entry.owner.upkeep = entry.upkeep
        end
    end

    if #todo > 0 then Housing.SyncCatalog() end

    return true, #todo
end

-- src -> { shell, spawn }: agents walking a shell right now without a house with it
-- existing yet (from the creator). Meanwhile they stand in a world of their own.
local walking = {}

local WALK_BUCKET = 2000000

--- The shell the player stands in and its location - or nil. That is the one of the
--- house they are in, or the one they are walking right now.
local function standingIn(src)
    if walking[src] then return walking[src].shell, walking[src].spawn end

    local houseId = PlayerInHouse[FW.GetIdentifier(src)]
    local house = houseId and AllHouses[houseId]

    if not house or not house.shell_spawn or not Config.Shells.find(house.interior_id) then return nil end

    return house.interior_id, house.shell_spawn
end

-- What the list in game shows: the points of the shell the player stands in, as spots
-- in the world.
TE.callback.register('shells:view', function(src)
    if not Housing.MayManage(src) then return false end

    local id, spawn = standingIn(src)
    if not id then return false end

    local points = Shells.Points(id)

    local function world(point)
        return { x = spawn.x + point.x, y = spawn.y + point.y, z = spawn.z + point.z }
    end

    local out = { shell = id, label = Config.Shells.find(id).label, robbery = {}, damage = {}, max = MAX }

    for i, point in ipairs(points.robbery) do out.robbery[i] = world(point) end
    for i, point in ipairs(points.damage) do out.damage[i] = world(point) end
    if points.power then out.power = world(points.power) end

    -- The exit as it currently applies, and whether it was set in game.
    local door = points.door or Config.Shells.find(id).door
    out.door = world(door)
    out.doorSet = points.door ~= nil

    return out
end)

-- kind: 'robbery', 'damage' or 'power'. action: 'add' sets the point where the player
-- stands (for lists as one more), 'remove' takes away the meter or the last point of
-- the list.
TE.callback.register('shells:point', function(src, kind, action)
    if not Housing.MayManage(src) then
        Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
        return false
    end

    if not Security.Cooldown('te_housing:shells', 800, src) then return false end
    if kind ~= 'power' and kind ~= 'door' and not LISTS[kind] then return false end
    if action ~= 'add' and action ~= 'remove' then return false end

    local id, spawn = standingIn(src)
    if not id then
        Notify({ target = src, description = Lang.shells.not_in_shell, type = 'error' })
        return false
    end

    local points = copy(Shells.Points(id))
    local label = Lang.shells[kind]

    if action == 'add' then
        local ped = GetPlayerPed(src)
        if not ped or ped == 0 then return false end

        local coords = GetEntityCoords(ped)
        local point = { x = coords.x - spawn.x, y = coords.y - spawn.y, z = coords.z - spawn.z }

        if LISTS[kind] then
            if #points[kind] >= MAX[kind] then
                Notify({ target = src, description = Lang.shells.full:format(MAX[kind], label), type = 'error' })
                return false
            end

            points[kind][#points[kind] + 1] = point
        elseif kind == 'door' then
            -- The exit includes which way you face on arrival.
            point.h = (GetEntityHeading(ped) or 0.0) + 0.0
            points.door = point
        else
            points.power = point
        end
    elseif kind == 'door' then
        if not points.door then return false end
        points.door = nil
    elseif LISTS[kind] then
        if #points[kind] == 0 then return false end
        points[kind][#points[kind]] = nil
    else
        if not points.power then return false end
        points.power = nil
    end

    local ok, houses = save(id, points)

    if not ok then
        Log.Error(RES, 'could not store the points of shell %s', id)
        Notify({ target = src, description = Lang.common.db_error, type = 'error' })
        return false
    end

    Notify({
        target = src,
        description = (action == 'add' and Lang.shells.added or Lang.shells.removed):format(label, houses),
        type = 'success',
    })

    Audit.Log('ShellPoints', src, nil, 'Shell', id, 'Point', label,
        'Process', action == 'add' and 'set' or 'removed', 'Houses', houses)

    return true
end)

-- Walk a shell before a house with it exists: the agent picks it in the creator and
-- sets its points right away. For that the shell is placed below them, and they stand
-- in a world of their own so nobody runs into them there. Returns: what the client
-- needs to build it, or false.
TE.callback.register('shells:walk', function(src, id)
    if not Housing.MayManage(src) then
        Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
        return false
    end

    local shell = type(id) == 'string' and Config.Shells.find(id)
    if not shell or walking[src] or PlayerInHouse[FW.GetIdentifier(src)] then return false end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end

    local coords = GetEntityCoords(ped)
    local plan = Housing.ShellPlan(shell, coords)

    walking[src] = { shell = id, spawn = plan.spawn }
    SetPlayerRoutingBucket(src, WALK_BUCKET + src)

    return {
        spawn = plan.spawn,
        door  = { x = plan.door.x, y = plan.door.y, z = plan.door.z, h = plan.door.w },
        back  = { x = coords.x, y = coords.y, z = coords.z },
    }
end)

local function endWalk(src)
    if not walking[src] then return end

    walking[src] = nil
    SetPlayerRoutingBucket(src, 0)
end

RegisterNetEvent('te_housing:shells:walkEnd', function()
    endWalk(source)
end)

-- Shells whose model a client does not know (pack not installed or not started). They are left out of the lists on
-- the client; here only a hint goes to the console: one line for all of them, each shell named once per resource
-- start (a later client only adds a line for shells nobody reported yet). Only ids from Config.Shells count, and
-- every player reports once.
local reportedBy, warned = {}, {}

RegisterNetEvent('te_housing:shells:missing', function(ids)
    local src = source
    if reportedBy[src] or type(ids) ~= 'table' then return end
    reportedBy[src] = true

    local fresh = {}
    for i = 1, math.min(#ids, #(Config.Shells.list or {})) do
        local id = ids[i]

        if type(id) == 'string' and not warned[id] and Config.Shells.find(id) then
            warned[id] = true
            fresh[#fresh + 1] = id
        end
    end

    if #fresh > 0 then
        Log.Warn('te_housing', '%d shell(s) not streamed on the clients and left out of the agent lists: %s '
            .. '(start their pack or remove them from Shells.list in the config)', #fresh, table.concat(fresh, ', '))
    end
end)

AddEventHandler('playerDropped', function()
    walking[source] = nil
    reportedBy[source] = nil
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    for src in pairs(walking) do SetPlayerRoutingBucket(src, 0) end
end)
