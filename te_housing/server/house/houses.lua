-- Data store: the catalog of all objects, the assigned houses and everything that
-- hangs off them. Every other server file reaches in here through Housing.*.
--
-- AllHouses is the catalog (te_housing_all_houses), Houses are the assigned
-- objects (te_housing_owned_houses). Both are held completely in memory; the
-- database is the write path, not the read path.

local RES = GetCurrentResourceName()

AllHouses = {}
Houses = {}
HousingReady = false

-- houseId -> src of the burglar, src -> { houseId } of the running viewing
-- (agent and customer share the same one), houseId -> timestamp of the last
-- burglary. They are filled in server/robbery/robbery.lua and server/agency/agent.lua,
-- and read here and in main.lua as well.
ActiveRobbers = {}
ActiveViewings = {}
RobbedAt = {}

Housing = {}

-- Stands for SQL NULL in a fields table. A nil drops out of pairs() and would
-- leave the column as it is; oxmysql turns an @ parameter that is named in the SET
-- and missing from the values into a NULL by itself.
Housing.NULL = {}

function Housing.Decode(data)
    if type(data) == 'table' then return data end
    if type(data) ~= 'string' then return nil end

    local ok, decoded = pcall(json.decode, data)
    return (ok and type(decoded) == 'table') and decoded or nil
end

-- Date in the format of the language (locale key common.date_format).
function Housing.DateFormat(ts)
    ts = tonumber(ts)
    if not ts then return nil end
    return os.date(TE.locale('common.date_format'), ts)
end

function Housing.Today()
    return Housing.DateFormat(os.time())
end

function Housing.DateTimeFormat(ts)
    ts = tonumber(ts)
    if not ts then return nil end
    return Housing.DateFormat(ts) .. os.date(' %H:%M', ts)
end

function Housing.NormalizeRisk(value)
    local v = tostring(value or ''):lower():gsub('%s', '')

    if v == 'medium' or v == 'mittel' or v == 'mid' or v == '2' then
        return 'medium'
    elseif v == 'high' or v == 'hoch' or v == '3' then
        return 'high'
    end

    return 'low'
end

function Housing.Exists(houseId)
    return AllHouses[houseId]
end

--- The name of a house stash in the inventory. The first stash carries the name it
--- always had; the second appends '_2'.
function Housing.StashId(houseId, index)
    local id = Config.Warehouse.stashPrefix .. tostring(houseId)

    return index == 2 and (id .. '_2') or id
end

--- The slot count of a stash, or nil when the stash does not exist: the second one has
--- to be bought first.
function Housing.StashSlots(houseId, index)
    local house = Houses[houseId]
    if not house then return nil end

    if index == 2 then return house.spots and tonumber(house.spots.slots2) or nil end

    return house.slots
end

-- The config keeps alarm stages, stash types, key rights and bell colours as
-- lists. Lookups therefore go by a field instead of by the key.

local function findRow(list, field, value)
    for _, row in ipairs(list or {}) do
        if row[field] == value then return row end
    end
    return nil
end

--- Deviating rules for a single object, resolved against the defaults.
--- -1 and the empty text mean "as in the default setting".
function Housing.Rule(houseId)
    local rob = Config.Robbery
    local override = findRow(Config.HouseOverrides, 'house', tostring(houseId))

    if not override then
        return {
            robbery       = rob.enabled,
            cooldown      = rob.cooldown,
            minPolice     = rob.minPolice,
            maxKeys       = Config.MaxKeys,
            warehouseType = nil,
        }
    end

    local function num(value, fallback)
        value = tonumber(value)
        if not value or value < 0 then return fallback end
        return value
    end

    return {
        robbery       = override.robbery ~= false and rob.enabled,
        cooldown      = num(override.robCooldown, rob.cooldown),
        minPolice     = num(override.robMinPolice, rob.minPolice),
        maxKeys       = num(override.maxKeys, Config.MaxKeys),
        warehouseType = (override.warehouseType ~= '' and override.warehouseType) or nil,
    }
end

--- The stash type of a house: first its own rule, then the interior, then
--- 'default'. Without the 'default' row this falls back to the first row -
--- a house without a stash would be worse than one with the wrong one.
function Housing.WarehouseType(interiorId, houseId)
    local override = houseId and Housing.Rule(houseId).warehouseType
    if override and findRow(Config.Warehouse.types, 'interior', override) then
        return override
    end

    if findRow(Config.Warehouse.types, 'interior', interiorId) then
        return interiorId
    end

    return 'default'
end

function Housing.WarehouseConfig(interiorId, houseId)
    local wanted = Housing.WarehouseType(interiorId, houseId)

    return findRow(Config.Warehouse.types, 'interior', wanted)
        or findRow(Config.Warehouse.types, 'interior', 'default')
        or Config.Warehouse.types[1]
end

function Housing.AlarmStage(level)
    return findRow(Config.Alarm, 'stage', level)
end

function Housing.AlarmMax()
    local max = 0
    for _, row in ipairs(Config.Alarm) do
        if row.stage > max then max = row.stage end
    end
    return max
end

--- The rights of a key as a table name -> true/false, for every right from
--- Config.KeyRights. A key from the time of the levels (access 'key', 'keyplus')
--- gets what its level was allowed.
function Housing.KeyRights(key)
    local own = type(key) == 'table' and key.perms
    local legacy = Config.KeyLegacy[type(key) == 'table' and key.access or 'key'] or {}
    local rights = {}

    for _, right in ipairs(Config.KeyRights) do
        if type(own) == 'table' then
            rights[right.name] = own[right.name] == true
        else
            rights[right.name] = legacy[right.name] == true
        end
    end

    return rights
end

--- Cleans up what a client sent as rights: only known names, only
--- true. What only the owner may grant stays, for anyone else, as it is in keep
--- (keep = nil: not set).
function Housing.CleanRights(raw, byOwner, keep)
    local perms = {}

    for _, right in ipairs(Config.KeyRights) do
        local on

        if right.ownerOnly and not byOwner then
            on = keep ~= nil and keep[right.name] == true
        else
            on = type(raw) == 'table' and raw[right.name] == true
        end

        if on then perms[right.name] = true end
    end

    return perms
end

--- The granted rights as text for messages and logs.
function Housing.RightsText(perms)
    local names = {}

    for _, right in ipairs(Config.KeyRights) do
        if perms[right.name] then names[#names + 1] = right.label end
    end

    return #names > 0 and table.concat(names, ', ') or Lang.keys.door_only
end

function Housing.BellColour(name)
    return findRow(Config.BellSignColours, 'name', name)
end

--- Bought houses carry practically without limit, rented ones the limit of their type.
function Housing.MaxStorage(houseId, fallback)
    local house = Houses[houseId]
    if house and house.type == 'bought' then
        return Config.Warehouse.boughtStorage
    end
    return fallback
end

--- Registers the stashes of a house with the inventory: the first always, the second
--- when it has been bought.
function Housing.RegisterStash(houseId, slots, interiorId)
    local cfg = Housing.WarehouseConfig(interiorId, houseId)
    local storage = Housing.MaxStorage(houseId, cfg and cfg.storage or 80000)

    exports.te_bridge:registerStash({ name = Housing.StashId(houseId), label = Lang.warehouse.label:format(houseId),
        slots = slots or 10, maxWeight = storage, serverOnly = true })

    local second = Housing.StashSlots(houseId, 2)

    if second then
        exports.te_bridge:registerStash({ name = Housing.StashId(houseId, 2),
            label = Lang.warehouse.label2:format(houseId), slots = second, maxWeight = storage, serverOnly = true })
    end
end

--- The content of a house stash as a list. Every entry is the slot as
--- the inventory keeps it (name, label, count, slot, metadata, weight).
function Housing.StashItems(houseId, index)
    local list = {}

    for _, item in pairs(exports.te_bridge:getInventoryItems(Housing.StashId(houseId, index)) or {}) do
        if item and (item.count or 0) > 0 then list[#list + 1] = item end
    end

    return list
end

--- Used weight of a house stash.
function Housing.StashWeight(houseId, index)
    -- item.weight is already the stack weight, not the weight per piece.
    local weight = 0
    for _, item in pairs(exports.te_bridge:getInventoryItems(Housing.StashId(houseId, index)) or {}) do
        if item and (item.count or 0) > 0 then
            weight = weight + (item.weight or 0)
        end
    end

    return weight
end

--- Adjusts the slot count of a stash that is loaded already. RegisterStash alone no
--- longer changes a stash the inventory has loaded already.
function Housing.SetStashSlots(houseId, slots, index)
    exports.te_bridge:setStashSlots(Housing.StashId(houseId, index), slots)
end

--- Registers every stash again. Needed after a restart of the inventory, which
--- forgets every registration on it.
function Housing.RefreshStashes()
    local count = 0

    for houseId, house in pairs(Houses) do
        Housing.RegisterStash(houseId, house.slots, house.interiorId)
        count = count + 1
    end

    Log.Debug('te_housing', 're-registered %d house stash(es)', count)
end

-- An inventory forgets every stash on its restart; before HousingReady main.lua registers them anyway.
AddEventHandler('onResourceStart', function(resource)
    if not HousingReady or resource ~= exports.te_bridge:getInventorySystem() then return end

    Housing.RefreshStashes()
end)

--- The key entry of an identifier, or nil. The owner has his
--- own entry with access = 'owner', but is entitled without it as well.
function Housing.KeyEntry(house, identifier)
    if not house or not identifier then return nil end

    for _, key in ipairs(house.keys or {}) do
        local id = type(key) == 'table' and key.identifier or key
        if id == identifier then
            return type(key) == 'table' and key or { identifier = id, access = 'key' }
        end
    end

    return nil
end

--- Owner or key holder, regardless of the individual permission.
function Housing.HasAccess(houseId, identifier)
    local house = Houses[houseId]
    if not house or not identifier then return false end
    if house.owner == identifier then return true end

    return Housing.KeyEntry(house, identifier) ~= nil
end

--- Checks a single right from Config.KeyRights ('warehouse', 'build', 'settings',
--- 'management'). The second return value is the text for the player.
function Housing.Perm(src, houseId, check)
    local house = Houses[houseId]
    if not house then return false, Lang.common.no_house end

    local identifier = FW.GetIdentifier(src)
    if not identifier then return false, Lang.common.no_access end

    if house.owner == identifier then return true end

    if house.robbing then
        -- During a burglary no right applies, not even for the burglar: he
        -- only gets to the robbery stash, and te_housing:warehouse:open opens that without this
        -- check. A 'warehouse' for him also gave him buying and upgrading the stashes.
        return false, Lang.keys.robbing_only
    end

    local key = Housing.KeyEntry(house, identifier)
    if key and Housing.KeyRights(key)[check] then
        return true
    end

    local reason = {
        management = Lang.keys.no_management,
        warehouse  = Lang.keys.no_warehouse,
        settings   = Lang.keys.no_settings,
        build      = Lang.keys.no_build,
    }

    return false, reason[check] or Lang.common.no_access
end

--- Is the player standing at the house? The coordinates come from the catalog, not from the
--- client - it only sends the house number here.
function Housing.NearHouse(src, houseId)
    local house = AllHouses[houseId]
    if not house or not house.enter then return false end

    return Security.DistanceCheck(src, vec3(house.enter.x, house.enter.y, house.enter.z),
        Config.Marker.drawDistance)
end

function Housing.OwnerDate(keys)
    for _, key in ipairs(keys or {}) do
        if type(key) == 'table' and key.access == 'owner' then
            return key.date or Lang.common.unknown
        end
    end

    return Lang.common.unknown
end

function Housing.CountOwned(identifier)
    local count = 0
    for _, house in pairs(Houses) do
        if house.owner == identifier then count = count + 1 end
    end
    return count
end

-- The client gets the assigned houses as they are in memory. rent_date
-- goes out as a finished date text because the UI shows it that way. The upkeep
-- state is missing here on purpose: this table goes to every player, and whether
-- someone else's house has power is only its residents' business (server/upkeep/upkeep.lua). The same goes for the
-- mailbox, its residents fetch it (server/house/posts.lua).
local function payload()
    local out = {}

    for houseId, house in pairs(Houses) do
        out[houseId] = {
            owned        = true,
            id           = house.id,
            house_id     = house.house_id,
            owner        = house.owner,
            ownerName    = house.ownerName,
            sellerName   = house.sellerName,
            interiorId   = house.interiorId,
            alarm        = house.alarm,
            keys         = house.keys,
            locked       = house.locked,
            robbing      = house.robbing or false,
            settings     = house.settings,
            slots        = house.slots,
            -- Where stash and wardrobe stand, see server/house/spots.lua.
            spots        = house.spots,
            type         = house.type,
            rent_date    = Housing.DateFormat(house.rent_date),
            rent_end     = house.rent_end,
            kaution      = house.kaution,
            rent_price   = house.rent_price,
        }
    end

    return out
end

--- Sends the state of the assigned houses to one player or to everyone. Latent,
--- because the table grows to a few hundred kilobytes on a full server.
function Housing.Sync(target)
    TriggerLatentClientEvent('te_housing:houses:owned', target or -1, 128000, payload())
end

function Housing.SyncCatalog(target)
    TriggerClientEvent('te_housing:houses:catalog', target or -1, AllHouses)
end

--- Creates a house: database row, memory, stash. Returns success.
function Housing.Create(house, identifier, ownerName, sellerName, contractType, rentDate, kaution, rentPrice, rentEnd)
    local interiorId = house.interior_id or 'default'
    local warehouseType = Housing.WarehouseType(interiorId, house.house_id)
    local slots = Housing.WarehouseConfig(interiorId, house.house_id).slotsMin

    local keys = { {
        identifier = identifier,
        access     = 'owner',
        date       = Housing.Today(),
    } }

    local settings = { icon = 'icon_1', colour = 'red' }

    -- A new house starts well kept: freshly watered, without defects, with starting credit.
    local upkeep = Upkeep.Fresh()

    -- From here on the house log shows entries, see server/house/log.lua.
    local contractStart = os.time()

    local insertId = DB.Insert([[
        INSERT INTO `te_housing_owned_houses`
        (`house_id`, `owner`, `ownerName`, `sellerName`, `interiorId`, `keys`, `locked`, `posts`,
         `warehouse`, `slots`, `settings`, `type`, `rent_price`, `rent_date`, `rent_end`, `kaution`,
         `upkeep`, `contract_start`)
        VALUES (@house_id, @owner, @ownerName, @sellerName, @interiorId, @keys, 1, @posts,
                @warehouse, @slots, @settings, @type, @rent_price, @rent_date, @rent_end, @kaution,
                @upkeep, @contract_start)
    ]], {
        ['@house_id']   = house.house_id,
        ['@owner']      = identifier,
        ['@ownerName']  = ownerName,
        ['@sellerName'] = sellerName,
        ['@interiorId'] = interiorId,
        ['@keys']       = json.encode(keys),
        ['@posts']      = json.encode({}),
        ['@warehouse']  = warehouseType,
        ['@slots']      = slots,
        ['@settings']   = json.encode(settings),
        ['@type']       = contractType,
        ['@rent_price'] = rentPrice or 0,
        ['@rent_date']  = rentDate,
        ['@rent_end']   = rentEnd,
        ['@kaution']    = kaution,
        ['@upkeep']     = Upkeep.Encode(upkeep),
        ['@contract_start'] = contractStart,
    })

    if not insertId then return false end

    Houses[house.house_id] = {
        owned         = true,
        id            = insertId,
        house_id      = house.house_id,
        owner         = identifier,
        ownerName     = ownerName,
        sellerName    = sellerName,
        interiorId    = interiorId,
        alarm         = 0,
        keys          = keys,
        locked        = true,
        posts         = {},
        settings      = settings,
        slots         = slots,
        spots         = {},
        type          = contractType,
        rent_date     = rentDate,
        rent_end      = rentEnd,
        rent_price    = rentPrice or 0,
        kaution       = kaution,
        upkeep        = upkeep,
        contract_start = contractStart,
    }

    Housing.RegisterStash(house.house_id, slots, interiorId)
    Housing.Sync()

    return true
end

--- The content of a house stash as a JSON list, nil when it is empty; nil, true when it could not be read. Read from the inventory (te_bridge
--- getInventoryItems, it has the newest state in memory); with ox_inventory and a stash that is not loaded from its
--- table.
local function stashContent(name)
    local ok, items, reason = pcall(function()
        return exports.te_bridge:getInventoryItems(name)
    end)

    if ok and type(items) == 'table' then
        local list = {}

        for slot, item in pairs(items) do
            if type(item) == 'table' and (tonumber(item.count) or 0) > 0 then
                list[#list + 1] = {
                    name     = item.name,
                    count    = item.count,
                    slot     = item.slot or slot,
                    metadata = type(item.metadata) == 'table' and next(item.metadata) and item.metadata or nil,
                }
            end
        end

        return #list > 0 and json.encode(list) or nil
    end

    local list = {}
    if exports.te_bridge:getInventorySystem() ~= 'ox_inventory' then
        -- a stash nobody ever used, or an inventory without stashes, has nothing to back up
        local features = exports.te_bridge:getInventoryFeatures()
        return nil, reason ~= 'unknown_stash' and type(features) == 'table' and features.stashes == true
    end

    for _, row in ipairs(DB.Query('SELECT `data` FROM `ox_inventory` WHERE `name` = @name', { ['@name'] = name })) do
        for _, entry in ipairs(Housing.Decode(row.data) or {}) do
            list[#list + 1] = entry
        end
    end

    return #list > 0 and json.encode(list) or nil
end

--- The statements that keep both house stashes in te_housing_stash_backup, or nil when one of them could not be read -
--- then the house must not be deleted, the items would be lost with the clearing. Nothing is written here: a backup of
--- a deletion that did not happen would be handed out a second time later. Each row is only written while the house is
--- still assigned.
local function backupStatements(houseId, house, reason)
    local now = os.time()
    local statements = {}

    for index = 1, 2 do
        local name = Housing.StashId(houseId, index)
        local data, unreadable = stashContent(name)

        if unreadable then
            Log.Error(RES, 'could not read stash %s of house %s, the house was not deleted', name, houseId)
            return nil
        end

        if data then
            statements[#statements + 1] = {
                query = [[
                    INSERT INTO `te_housing_stash_backup`
                    (`name`, `data`, `saved_at`, `house_id`, `owner`, `owner_name`, `reason`)
                    SELECT @name, @data, @now, @house, @owner, @ownerName, @reason
                    FROM `te_housing_owned_houses` WHERE `house_id` = @house
                ]],
                values = {
                    ['@name']      = name,
                    ['@data']      = data,
                    ['@now']       = now,
                    ['@house']     = houseId,
                    ['@owner']     = house.owner,
                    ['@ownerName'] = house.ownerName,
                    ['@reason']    = reason,
                },
            }
        end
    end

    return statements
end

--- Empties both house stashes (te_bridge clearStash: in memory and in the table of the inventory, so a stash
--- that is not registered - second stash never bought - is empty as well).
local function clearStashes(houseId)
    for index = 1, 2 do
        exports.te_bridge:clearStash(Housing.StashId(houseId, index))
    end
end

--- Closes both house stashes for one player.
local function closeStashesOf(houseId, target)
    for index = 1, 2 do exports.te_bridge:closeStashForPlayer(target, Housing.StashId(houseId, index)) end
end

--- Closes the stashes for everybody in the house: what they take or put in while the stashes are read would be
--- there twice or not at all. May wait for the clients of an older inventory.
function Housing.CloseStashes(houseId)
    local targets = {}
    for identifier, inside in pairs(PlayerInHouse) do
        targets[#targets + 1] = inside == houseId and FW.GetSource(identifier) or nil
    end
    for _, target in ipairs(targets) do closeStashesOf(houseId, target) end
end

--- The same for one player who just lost the right to the stashes; the inventory only asks when a stash is opened.
function Housing.CloseStashFor(houseId, identifier)
    local target = PlayerInHouse[identifier] == houseId and FW.GetSource(identifier)
    if target then closeStashesOf(houseId, target) end
end

local function takeBack(houseId, reason)
    local house = Houses[houseId]
    if not house then return false end

    -- The loot stash of a running burglary holds things of the resident; they go back first, so they are in the backup.
    StopRobbery(houseId)
    Housing.CloseStashes(houseId)
    if not Housing.AwaitLootReturned(houseId, 12000) then
        Log.Warn(RES, 'house %s was not deleted: the loot stash of a burglary is still open', houseId)
        return false
    end

    -- Back up and delete in one step: the next resident must not inherit the stash, and what was in it has to be
    -- provable and returnable - exactly once.
    local statements = backupStatements(houseId, house, reason or 'deleted')
    if not statements then return false end

    if (tonumber(DB.Scalar('SELECT COUNT(*) FROM `te_housing_owned_houses` WHERE `house_id` = @id',
        { ['@id'] = houseId })) or 0) <= 0 then
        return false
    end

    local saved = #statements
    statements[saved + 1] = {
        query = 'DELETE FROM `te_housing_owned_houses` WHERE `house_id` = @id',
        values = { ['@id'] = houseId },
    }

    if not DB.Transaction(statements) then
        Log.Error(RES, 'could not delete house %s, nothing was changed', houseId)
        return false
    end

    if saved > 0 then
        Log.Info(RES, 'house %s (%s, %s): %d stash(es) saved to te_housing_stash_backup before clearing',
            houseId, tostring(house.ownerName), tostring(house.owner), saved)
    end

    Houses[houseId] = nil

    clearStashes(houseId)

    -- The house log stays, it is the record for stash and keys. The
    -- next resident sees nothing of it: the menu only shows entries from his
    -- contract start (contract_start, see server/house/log.lua).

    -- The upkeep state is in the deleted row. A standing order for
    -- power thus ends without a call of its own.

    -- The furniture goes with the resident: the next one starts empty.
    Props.Clear(houseId)
    Garages.ForgetHouse(houseId)

    Housing.Sync()

    return true
end

--- Takes a house out of assignment. The object itself stays in the catalog.
--- reason is stored in the stash backup (e.g. 'evicted', 'rent_overdue').
function Housing.Delete(houseId, reason)
    local done = false
    Security.Exclusive('delete:' .. tostring(houseId), function() done = takeBack(houseId, reason) end)
    return done
end

--- Removes a free object from the catalog. false when it is assigned or the database refused.
function Housing.RemoveObject(houseId)
    if not AllHouses[houseId] or Houses[houseId] then return false end

    if DB.Update('DELETE FROM `te_housing_all_houses` WHERE `house_id` = @id', { ['@id'] = houseId }) <= 0 then
        return false
    end

    AllHouses[houseId] = nil
    Housing.SyncGarage(houseId)
    Housing.SyncCatalog()

    return true
end

--- Sets a single value in the database and in memory. Column names come
--- exclusively from the code, never from an event.
function Housing.Set(houseId, column, value)
    local affected = DB.Update(
        ('UPDATE `te_housing_owned_houses` SET `%s` = @value WHERE `house_id` = @id'):format(column), {
            ['@value'] = value,
            ['@id']    = houseId,
        })

    if affected <= 0 then return false end
    return true
end

--- Does the config list anything to look after for this interior at all?
function Housing.InteriorHasCare(cfg)
    return cfg ~= nil and (cfg.plant ~= nil or cfg.power ~= nil or (cfg.damage ~= nil and #cfg.damage > 0))
end

--- The points of an interior as they are in the catalog: the exit with
--- heading under h, the rest only x/y/z. Plant, power meter and defect spots
--- are not in the config for every interior - without them the column is cleared,
--- otherwise a house would keep points in the old coordinate space after an interior change.
--- Where a shell for a house stands and where its points lie, in the shape of a row from
--- Config.Interiors (door as a vector with w) plus spawn. The exit follows from the
--- shell; house menu and wardrobe stand right behind it at first, until the residents
--- move them. Loot spots, meter and defect spots come from the points that were walked
--- for this shell in the game (server/agency/shells.lua); points sets them,
--- otherwise the stored ones apply.
function Housing.ShellPlan(shell, enter, points)
    local spawn = { x = enter.x + 0.0, y = enter.y + 0.0, z = enter.z - Config.Shells.depth }

    points = points or Shells.Points(shell.id)

    -- The exit set in the game takes precedence over the one from the config.
    local door = points.door or shell.door
    local heading = math.rad(door.h)
    -- The heading on arrival points into the room.
    local fx, fy = -math.sin(heading), math.cos(heading)

    local x, y, z = spawn.x + door.x, spawn.y + door.y, spawn.z + door.z

    local function moved(list)
        local out = {}

        for i, point in ipairs(list or {}) do
            out[i] = vector3(spawn.x + point.x, spawn.y + point.y, spawn.z + point.z)
        end

        return out
    end

    return {
        spawn    = spawn,
        door     = vector4(x, y, z, door.h + 0.0),
        menu     = vector3(x + fx * 1.5, y + fy * 1.5, z),
        wardrobe = vector3(x + fx * 3.0, y + fy * 3.0, z),
        robbery  = moved(points.robbery),
        damage   = moved(points.damage),
        power    = points.power and moved({ points.power })[1] or nil,
    }
end

function Housing.InteriorPoints(cfg)
    local function list(points)
        local out = {}
        for _, point in ipairs(points or {}) do
            out[#out + 1] = { x = point.x, y = point.y, z = point.z }
        end
        return out
    end

    local function optional(value)
        if not value then return Housing.NULL end
        return json.encode({ x = value.x, y = value.y, z = value.z })
    end

    local damage = list(cfg.damage)

    return {
        door     = json.encode({ x = cfg.door.x, y = cfg.door.y, z = cfg.door.z, h = cfg.door.w }),
        wardrobe = json.encode({ x = cfg.wardrobe.x, y = cfg.wardrobe.y, z = cfg.wardrobe.z }),
        menu     = json.encode({ x = cfg.menu.x, y = cfg.menu.y, z = cfg.menu.z }),
        robbery  = json.encode(list(cfg.robbery)),
        plant    = optional(cfg.plant),
        power    = optional(cfg.power),
        damage   = #damage > 0 and json.encode(damage) or Housing.NULL,
    }
end

-- What may be written to the catalog at all. The column name ends up in the SQL,
-- a field from an event has no business here.
local catalogColumns = {
    interior_id = true, shell_spawn = true, shell_rot = true, door = true,
    wardrobe = true, menu = true, robbery = true, plant = true, power = true,
    damage = true, risk = true, image = true, enter = true, garage = true,
    points_checked = true, plot = true,
}

--- Builds the UPDATE on the catalog without sending it - so it can also stand in a
--- transaction next to other queries. Returns nil when a column
--- is not in the list.
function Housing.CatalogUpdate(houseId, fields)
    local sets = {}
    local values = { ['@house_id'] = houseId }

    for column, value in pairs(fields) do
        if not catalogColumns[column] then
            Log.Error('te_housing', 'refused to write unknown catalog column %s', tostring(column))
            return nil
        end

        sets[#sets + 1] = ('`%s` = @%s'):format(column, column)
        if value ~= Housing.NULL then values['@' .. column] = value end
    end

    if #sets == 0 then return nil end

    return {
        query = ('UPDATE `te_housing_all_houses` SET %s WHERE `house_id` = @house_id')
            :format(table.concat(sets, ', ')),
        values = values,
    }
end

local pointColumns = {
    'shell_spawn', 'shell_rot', 'door', 'wardrobe', 'menu', 'plant', 'power', 'enter', 'garage',
}
local pointLists = { 'robbery', 'damage' }
local axes = { 'x', 'y', 'z', 'w', 'h' }

local function floatPoint(point)
    for _, axis in ipairs(axes) do
        if math.type(point[axis]) == 'integer' then point[axis] = point[axis] + 0.0 end
    end
end

--- Whole numbers come out of the JSON as integers, and a float native only reads their bit pattern
function Housing.FloatPoints(entry)
    for _, column in ipairs(pointColumns) do
        if entry[column] then floatPoint(entry[column]) end
    end

    for _, column in ipairs(pointLists) do
        for _, point in ipairs(entry[column] or {}) do
            floatPoint(point)
        end
    end

    return entry
end

--- Applies written catalog values in memory. JSON texts are kept in AllHouses
--- as a table, everything else as it is in the database.
function Housing.ApplyCatalog(houseId, fields)
    local entry = AllHouses[houseId]
    if not entry then return end

    for column, value in pairs(fields) do
        if column == 'points_checked' then
            -- 0 or 1 in the database, a boolean in memory: a 0 would be
            -- true in Lua.
            entry[column] = value == 1 or value == true
        elseif value == Housing.NULL then
            entry[column] = nil
        else
            entry[column] = Housing.Decode(value) or value
        end
    end

    Housing.FloatPoints(entry)

    if fields.enter ~= nil and Address then Address.Refresh(houseId) end
    if fields.garage ~= nil then Housing.SyncGarage(houseId) end
end

function Housing.LoadOwned()
    local rows = DB.Query('SELECT * FROM `te_housing_owned_houses`')
    local loaded = {}

    for _, row in ipairs(rows) do
        local posts = {}
        for _, raw in ipairs(Housing.Decode(row.posts) or {}) do
            local post = type(raw) == 'string' and Housing.Decode(raw) or raw
            if type(post) == 'table' then
                posts[#posts + 1] = {
                    id      = post.id,
                    type    = post.type,
                    titel   = post.titel,
                    sender  = post.sender,
                    message = post.message,
                    link    = post.link or Config.DefaultImageLink,
                    date    = post.date,
                }
            end
        end

        loaded[row.house_id] = {
            owned         = true,
            id            = row.id,
            house_id      = row.house_id,
            owner         = row.owner,
            ownerName     = row.ownerName,
            sellerName    = row.sellerName,
            interiorId    = row.interiorId,
            alarm         = tonumber(row.alarm) or 0,
            keys          = Housing.Decode(row.keys) or {},
            locked        = row.locked == 1 or row.locked == true,
            posts         = posts,
            settings      = Housing.Decode(row.settings) or { icon = 'icon_1', colour = 'red' },
            slots         = tonumber(row.slots) or 10,
            spots         = Housing.Decode(row.spots) or {},
            type          = row.type,
            rent_date     = tonumber(row.rent_date),
            rent_end      = tonumber(row.rent_end),
            kaution       = tonumber(row.kaution) or 0,
            rent_price    = tonumber(row.rent_price) or 0,
            upkeep        = Upkeep.FromRow(row),
            contract_start = tonumber(row.contract_start),
        }
    end

    return loaded
end

function Housing.LoadCatalog()
    local rows = DB.Query('SELECT * FROM `te_housing_all_houses`')
    local loaded = {}

    for _, row in ipairs(rows) do
        loaded[row.house_id] = Housing.FloatPoints({
            house_id    = row.house_id,
            interior_id = row.interior_id,
            shell_spawn = Housing.Decode(row.shell_spawn),
            shell_rot   = Housing.Decode(row.shell_rot),
            door        = Housing.Decode(row.door),
            wardrobe    = Housing.Decode(row.wardrobe),
            menu        = Housing.Decode(row.menu),
            robbery     = Housing.Decode(row.robbery),
            plant       = Housing.Decode(row.plant),
            power       = Housing.Decode(row.power),
            damage      = Housing.Decode(row.damage),
            risk        = row.risk,
            image       = row.image,
            enter       = Housing.Decode(row.enter),
            garage      = Housing.Decode(row.garage),
            -- The plot around the house, see server/agency/plot.lua. Missing for objects
            -- that have none drawn yet.
            plot        = Housing.Decode(row.plot),
            -- Whether plant, power meter and defect spots of this object have been
            -- decided on before: in the creator or by the retrofit
            -- (server/agency/admin.lua).
            points_checked = row.points_checked == 1 or row.points_checked == true,
        })
    end

    return loaded
end

-- For other resources (e.g. rewards from an event script): the houses that are registered to
-- this resident (te_housing_owned_houses.owner, bought or rented).
--   exports.te_housing:GetOwnedHouses(identifier) -> { { id = '12', label = 'House #12', type = 'buy' }, ... }
-- identifier as in the owner column (character identifier, see FW.GetIdentifier).
exports('GetOwnedHouses', function(identifier)
    if type(identifier) ~= 'string' or identifier == '' then return {} end

    local list = {}

    if HousingReady then
        for houseId, house in pairs(Houses) do
            if house.owner == identifier then
                list[#list + 1] = { id = tostring(houseId), label = Lang.house.label:format(houseId), type = house.type }
            end
        end
    else
        -- Still starting up: then straight from the table.
        for _, row in ipairs(DB.Query('SELECT `house_id`, `type` FROM `te_housing_owned_houses` WHERE `owner` = @owner',
            { ['@owner'] = identifier }) or {}) do
            list[#list + 1] = { id = tostring(row.house_id), label = Lang.house.label:format(row.house_id), type = row.type }
        end
    end

    table.sort(list, function(a, b)
        local na, nb = tonumber(a.id), tonumber(b.id)
        if na and nb then return na < nb end
        return a.id < b.id
    end)

    return list
end)