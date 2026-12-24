-- Start, schema, entering and leaving, lock, keys and the rent check.
--
-- Who is inside a house is decided by this file alone. The client only asks
-- for it; bucket, teleport and the entry in te_housing_inside come from here.
-- A client that sets its bucket itself could get into any house.

local RES = GetCurrentResourceName()

-- identifier -> houseId, so a player stands in the house again after a restart
PlayerInHouse = {}

-- src -> { houseId, at }, so a bucket reset from outside comes back
local present = {}

-- src -> { houseId, till }: taken out by another script, see takenOut.
local awayFrom = {}
local AWAY_SECONDS = 1800

-- Above every server ID: multichar scripts like ZSX park the character selection in bucket = server ID
local BUCKET_BASE = 1000000

-- Metres around the exit in which leaving is the normal way out (/leavehouse works within 10).
local EXIT_REACH = 15.0

-- Imported old houses need not have a number as id, only the creator checks that
function Housing.Bucket(houseId)
    return BUCKET_BASE + (tonumber(houseId) or 0)
end

--- Is the player in a world of te_housing right now? Any other bucket belongs to another script (an arena, a jail, the
--- character selection) and is not ours to end.
local function inHousingBucket(src)
    return GetPlayerRoutingBucket(src) >= BUCKET_BASE
end

-- src -> { houseId, expires }: one-time admission granted through the bell
local invites = {}

-- identifier:houseId -> time of the last log entry for entering. Someone who
-- steps out briefly and back in should not fill up the log.
local entered = {}
local ENTER_LOG_GAP = 300

-- Guests and open doors are not logged, the burglary is written by
-- server/robbery/robbery.lua itself.
local loggedEntries = { owner = true, key = true, authority = true, viewing = true, staff = true }

local schema = {
    {
        name = 'te_housing_all_houses',
        columns = {
            { name = 'id',          type = 'INT NOT NULL AUTO_INCREMENT' },
            { name = 'house_id',    type = 'VARCHAR(50) NOT NULL' },
            { name = 'interior_id', type = 'VARCHAR(50) NULL' },
            { name = 'shell_spawn', type = 'VARCHAR(255) NULL' },
            { name = 'shell_rot',   type = 'VARCHAR(255) NULL' },
            { name = 'door',        type = 'VARCHAR(255) NULL' },
            { name = 'wardrobe',    type = 'VARCHAR(255) NULL' },
            { name = 'menu',        type = 'VARCHAR(255) NULL' },
            { name = 'robbery',     type = 'TEXT NULL' },
            { name = 'plant',       type = 'VARCHAR(255) NULL' },
            { name = 'power',       type = 'VARCHAR(255) NULL' },
            { name = 'damage',      type = 'TEXT NULL' },
            { name = 'risk',        type = "VARCHAR(50) NOT NULL DEFAULT 'low'" },
            { name = 'image',       type = "VARCHAR(255) NOT NULL DEFAULT ''" },
            { name = 'enter',       type = 'LONGTEXT NULL' },
            { name = 'garage',      type = 'LONGTEXT NULL' },
            -- Plot as JSON: corner points and height, see server/agency/plot.lua.
            { name = 'plot',        type = 'LONGTEXT NULL' },
            -- 1 as soon as plant, power meter and defect spots of this object are
            -- decided. Existing objects are at 0 and get retrofitted on
            -- start (Housing.RetrofitPoints).
            { name = 'points_checked', type = 'TINYINT(1) NOT NULL DEFAULT 0' },
            { name = 'street',      type = 'VARCHAR(120) NULL' },
            { name = 'postal',      type = 'VARCHAR(10) NULL' },
        },
        primaryKey = 'id',
        uniqueKeys = { { name = 'house_id', columns = '(`house_id`)' } },
    },
    {
        name = 'te_housing_owned_houses',
        columns = {
            { name = 'id',             type = 'INT NOT NULL AUTO_INCREMENT' },
            { name = 'house_id',       type = 'VARCHAR(50) NOT NULL' },
            { name = 'owner',          type = 'VARCHAR(60) NOT NULL' },
            { name = 'ownerName',      type = "VARCHAR(100) NOT NULL DEFAULT 'Unbekannt'" },
            { name = 'sellerName',     type = "VARCHAR(100) NOT NULL DEFAULT 'Unbekannt'" },
            { name = 'interiorId',     type = "VARCHAR(50) NOT NULL DEFAULT 'default'" },
            { name = 'keys',           type = 'LONGTEXT NULL' },
            { name = 'locked',         type = 'TINYINT(1) NOT NULL DEFAULT 1' },
            { name = 'posts',          type = 'LONGTEXT NULL' },
            { name = 'warehouse',      type = "VARCHAR(60) NOT NULL DEFAULT 'default'" },
            { name = 'slots',          type = 'INT NOT NULL DEFAULT 10' },
            { name = 'settings',       type = 'LONGTEXT NULL' },
            { name = 'alarm',          type = 'TINYINT UNSIGNED NOT NULL DEFAULT 0' },
            { name = 'type',           type = "VARCHAR(50) NOT NULL DEFAULT 'bought'" },
            { name = 'rent_price',     type = 'INT NOT NULL DEFAULT 1000' },
            { name = 'rent_date',      type = 'BIGINT NULL DEFAULT NULL' },
            { name = 'rent_end',       type = 'BIGINT NULL DEFAULT NULL' },
            { name = 'kaution',        type = 'INT NOT NULL DEFAULT 1000' },
            -- Upkeep state as JSON, see server/upkeep/upkeep.lua. Empty means:
            -- never written. The start then fills the column once, for a
            -- database from the time of the old upkeep from its columns (care_*). Those
            -- stay in such a database and are no longer read.
            { name = 'upkeep',         type = 'LONGTEXT NULL' },
            -- Where the residents placed stash and wardrobe and how big the
            -- second stash is, as JSON, see server/house/spots.lua.
            { name = 'spots',          type = 'LONGTEXT NULL' },
            -- Start of the current resident's contract. The house log only shows
            -- entries from here on. Empty for houses from before this column: their log
            -- was still deleted when the previous resident moved out.
            { name = 'contract_start', type = 'BIGINT NULL DEFAULT NULL' },
        },
        primaryKey = 'id',
        uniqueKeys = { { name = 'house_id', columns = '(`house_id`)' } },
        indexes    = { { name = 'idx_owner', columns = '(`owner`)' } },
    },
    {
        name = 'te_housing_robberies',
        columns = {
            { name = 'house_id',    type = 'VARCHAR(50) NOT NULL' },
            { name = 'last_robbed', type = 'BIGINT NOT NULL DEFAULT 0' },
        },
        primaryKey = 'house_id',
    },
    {
        name = 'te_housing_inside',
        columns = {
            { name = 'identifier', type = 'VARCHAR(60) NOT NULL' },
            { name = 'house_id',   type = 'VARCHAR(50) NOT NULL' },
        },
        primaryKey = 'identifier',
    },
    {
        name = 'te_housing_agent_deals',
        columns = {
            { name = 'id',               type = 'INT NOT NULL AUTO_INCREMENT' },
            { name = 'agent_identifier', type = 'VARCHAR(60) NULL' },
            { name = 'agent_name',       type = "VARCHAR(100) NOT NULL DEFAULT 'Unbekannt'" },
            { name = 'house_id',         type = 'VARCHAR(50) NOT NULL' },
            { name = 'deal_type',        type = "VARCHAR(20) NOT NULL DEFAULT 'bought'" },
            { name = 'amount',           type = 'BIGINT NOT NULL DEFAULT 0' },
            { name = 'provision',        type = 'BIGINT NOT NULL DEFAULT 0' },
            { name = 'created_at',       type = 'BIGINT NOT NULL DEFAULT 0' },
        },
        primaryKey = 'id',
        indexes    = { { name = 'idx_agent', columns = '(`agent_identifier`)' } },
    },
    {
        -- Written in server/house/log.lua. name is the name at the time of the action,
        -- a character renamed later does not change the log.
        name = 'te_housing_log',
        columns = {
            { name = 'id',         type = 'BIGINT NOT NULL AUTO_INCREMENT' },
            { name = 'house_id',   type = 'VARCHAR(50) NOT NULL' },
            { name = 'created_at', type = 'BIGINT NOT NULL DEFAULT 0' },
            { name = 'kind',       type = 'VARCHAR(32) NOT NULL' },
            { name = 'name',       type = 'VARCHAR(100) NULL' },
            { name = 'data',       type = 'TEXT NULL' },
        },
        primaryKey = 'id',
        indexes    = { { name = 'idx_house_time', columns = '(`house_id`, `created_at`)' } },
    },
    {
        -- Traces after a burglary, written and read in server/robbery/robbery.lua.
        name = 'te_housing_traces',
        columns = {
            { name = 'id',         type = 'INT NOT NULL AUTO_INCREMENT' },
            { name = 'house_id',   type = 'VARCHAR(50) NOT NULL' },
            { name = 'created_at', type = 'BIGINT NOT NULL DEFAULT 0' },
            { name = 'data',       type = 'TEXT NULL' },
        },
        primaryKey = 'id',
        indexes    = { { name = 'idx_house_time', columns = '(`house_id`, `created_at`)' } },
    },
    {
        -- Loot spots, power meter and defect spots per shell, see server/agency/shells.lua.
        name = 'te_housing_shells',
        columns = {
            { name = 'shell',  type = 'VARCHAR(64) NOT NULL' },
            { name = 'points', type = 'LONGTEXT NULL' },
        },
        primaryKey = 'shell',
    },
    {
        -- The furniture, one piece per row, see server/furniture/props.lua. state is
        -- 'stored' (in storage) or 'placed' (set up), area 0 outside on the
        -- plot and 1 inside.
        name = 'te_housing_props',
        columns = {
            { name = 'id',         type = 'INT NOT NULL AUTO_INCREMENT' },
            { name = 'house_id',   type = 'VARCHAR(50) NOT NULL' },
            { name = 'model',      type = 'VARCHAR(64) NOT NULL' },
            { name = 'state',      type = "VARCHAR(10) NOT NULL DEFAULT 'stored'" },
            { name = 'area',       type = 'TINYINT NOT NULL DEFAULT 0' },
            { name = 'x',          type = 'DOUBLE NOT NULL DEFAULT 0' },
            { name = 'y',          type = 'DOUBLE NOT NULL DEFAULT 0' },
            { name = 'z',          type = 'DOUBLE NOT NULL DEFAULT 0' },
            { name = 'rx',         type = 'FLOAT NOT NULL DEFAULT 0' },
            { name = 'ry',         type = 'FLOAT NOT NULL DEFAULT 0' },
            { name = 'rz',         type = 'FLOAT NOT NULL DEFAULT 0' },
            { name = 'created_at', type = 'BIGINT NOT NULL DEFAULT 0' },
            -- Only for plants: when they were last watered, see Props.Load.
            { name = 'watered',    type = 'BIGINT NOT NULL DEFAULT 0' },
            -- Only for lamps: 1 when switched off by hand.
            { name = 'off',        type = 'TINYINT(1) NOT NULL DEFAULT 0' },
        },
        primaryKey = 'id',
        indexes    = { { name = 'idx_house', columns = '(`house_id`)' } },
    },
    {
        -- Bought house garages, one per house, see server/house/garage.lua.
        -- deco is the number of the furniture surface (Config.Garage.decoBase + deco).
        name = 'te_housing_garages',
        columns = {
            { name = 'id',         type = 'INT NOT NULL AUTO_INCREMENT' },
            { name = 'house_id',   type = 'VARCHAR(50) NOT NULL' },
            { name = 'identifier', type = 'VARCHAR(64) NOT NULL' },
            { name = 'level',      type = 'TINYINT NOT NULL DEFAULT 1' },
            { name = 'hall',       type = 'VARCHAR(32) NULL' },
            { name = 'floors',     type = 'TINYINT NOT NULL DEFAULT 1' },
            { name = 'deco',       type = 'TINYINT NOT NULL DEFAULT 1' },
            { name = 'created_at', type = 'BIGINT NOT NULL DEFAULT 0' },
        },
        primaryKey = 'id',
        indexes    = { { name = 'idx_house', columns = '(`house_id`)' } },
    },
    {
        -- Stash contents that are no longer in the inventory: when a resident moves out (Housing.Delete). name is
        -- the name of the stash, data its content as a JSON list. Given back by hand.
        name = 'te_housing_stash_backup',
        columns = {
            { name = 'id',         type = 'INT NOT NULL AUTO_INCREMENT' },
            { name = 'name',       type = 'VARCHAR(100) NOT NULL' },
            { name = 'data',       type = 'LONGTEXT NULL' },
            { name = 'saved_at',   type = 'BIGINT NOT NULL DEFAULT 0' },
            { name = 'house_id',   type = 'VARCHAR(50) NULL' },
            { name = 'owner',      type = 'VARCHAR(60) NULL' },
            { name = 'owner_name', type = 'VARCHAR(100) NULL' },
            { name = 'reason',     type = 'VARCHAR(32) NULL' },
        },
        primaryKey = 'id',
        indexes    = { { name = 'idx_house', columns = '(`house_id`)' } },
    },
}

-- DB.Migrate creates missing tables and columns, but does not change existing
-- types - that stays manual work.
local function columnType(tableName, column)
    return tostring(DB.Scalar([[
        SELECT DATA_TYPE FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = @table AND COLUMN_NAME = @column
    ]], { ['@table'] = tableName, ['@column'] = column }) or ''):lower()
end

-- Older databases have rent_date as DATE.
local function rentDateType()
    return columnType('te_housing_owned_houses', 'rent_date')
end

local function fixLegacyColumns()
    -- Older databases have INT for created_at of the log. That lasts until
    -- 2038, the other time columns are BIGINT.
    if columnType('te_housing_log', 'created_at') == 'int' then
        DB.Update('ALTER TABLE `te_housing_log` MODIFY `created_at` BIGINT NOT NULL DEFAULT 0')
        Log.Info(RES, 'converted te_housing_log.created_at to BIGINT')
    end

    if rentDateType() ~= 'bigint' then
        DB.Update([[
            ALTER TABLE `te_housing_owned_houses`
              MODIFY `rent_date`  BIGINT NULL DEFAULT NULL,
              MODIFY `slots`      INT NOT NULL DEFAULT 10,
              MODIFY `rent_price` INT NOT NULL DEFAULT 1000,
              MODIFY `kaution`    INT NOT NULL DEFAULT 1000
        ]])

        -- Check instead of hope: had the ALTER not taken effect, the
        -- updates below would write timestamps into a DATE column.
        if rentDateType() ~= 'bigint' then
            Log.Box('error', {
                'te_housing could not convert rent_date to BIGINT.',
                'Rental dates are left untouched, the rent cycle stays off.',
                'Convert the column by hand, then restart te_housing.',
            })
            return
        end

        Log.Info(RES, 'converted rent_date/slots/rent_price/kaution to numeric columns')
    end

    -- A date below this threshold cannot be a Unix timestamp, it
    -- comes from the former DATE column.
    local fixedDates = DB.Update([[
        UPDATE `te_housing_owned_houses` SET `rent_date` = @next
        WHERE `type` = 'rented' AND (`rent_date` IS NULL OR `rent_date` < 1000000000)
    ]], { ['@next'] = os.time() + Config.Rent.interval })

    if fixedDates > 0 then
        Log.Info(RES, '%d rental(s) put back on the payment cycle', fixedDates)
    end

    local fixedEnd = DB.Update([[
        UPDATE `te_housing_owned_houses` SET `rent_end` = @end
        WHERE `type` = 'rented' AND (`rent_end` IS NULL OR `rent_end` < 1000000000)
    ]], { ['@end'] = os.time() + Config.Rent.defaultDuration * 86400 })

    if fixedEnd > 0 then
        Log.Info(RES, '%d rental(s) got the default duration of %d days', fixedEnd, Config.Rent.defaultDuration)
    end

    local fixedSlots = DB.Update([[
        UPDATE `te_housing_owned_houses` SET `slots` = @slots WHERE `slots` IS NULL OR `slots` <= 0
    ]], { ['@slots'] = Housing.WarehouseConfig('default').slotsMin })

    if fixedSlots > 0 then
        Log.Info(RES, '%d house(s) had no storage slots and were set to %d', fixedSlots,
            Housing.WarehouseConfig('default').slotsMin)
    end
end

CreateThread(function()
    local waited = 0
    while not DB.IsReady() and waited < 30000 do
        Wait(250)
        waited = waited + 250
    end

    if not DB.IsReady() then
        Log.Box('error', {
            'te_housing cannot start.',
            'The database did not answer. No house was loaded.',
        })
        return
    end

    if not DB.Migrate(schema) then
        Log.Box('error', {
            'te_housing cannot start.',
            'The database schema could not be brought up to date, see the lines above.',
        })
        return
    end

    fixLegacyColumns()

    AllHouses = Housing.LoadCatalog()
    Houses = Housing.LoadOwned()

    -- Houses without an upkeep state got one while loading, either fresh
    -- or from the columns of the old upkeep. Here it is written for the first time.
    local adopted, notAdopted = Upkeep.SaveAdopted()

    if adopted > 0 then
        Log.Info(RES, 'set up the upkeep state of %d house(s)', adopted)
    end

    if #notAdopted > 0 then
        Log.Error(RES, 'could not store the upkeep state of %d house(s), they get a new one at the next start: %s',
            #notAdopted, table.concat(notAdopted, ', '))
    end

    local orders = Upkeep.AdoptOrders()

    if orders > 0 then
        Log.Info(RES, 'turned %d open order(s) of the old upkeep into power credit', orders)
    end

    Props.Load()
    Shells.Load()
    Garages.Load()

    for houseId, house in pairs(Houses) do
        Housing.RegisterStash(houseId, house.slots, house.interiorId)
    end

    for _, row in ipairs(DB.Query('SELECT `house_id`, `last_robbed` FROM `te_housing_robberies`')) do
        RobbedAt[row.house_id] = tonumber(row.last_robbed) or 0
    end

    for _, row in ipairs(DB.Query('SELECT `identifier`, `house_id` FROM `te_housing_inside`')) do
        PlayerInHouse[row.identifier] = tostring(row.house_id)
    end

    -- Retrofit old objects without care points before the first client gets the catalog.
    if Config.Upkeep.retrofit then
        local fixed, failed = Housing.RetrofitPoints(false)

        if fixed > 0 then
            Log.Info(RES, 'retrofitted care points for %d object(s)', fixed)
        end

        if #failed > 0 then
            Log.Error(RES, 'could not retrofit care points for %d object(s): %s', #failed, table.concat(failed, ', '))
        end
    end

    HousingReady = true

    local catalog, owned = 0, 0
    for _ in pairs(AllHouses) do catalog = catalog + 1 end
    for _ in pairs(Houses) do owned = owned + 1 end
    Log.Debug(RES, 'loaded %d object(s), %d of them taken', catalog, owned)

    -- After a restart during operation players are already there. Whoever asked before
    -- HousingReady was turned away and gets the state now.
    Housing.SyncCatalog()
    Housing.Sync()

    for _, src in ipairs(FW.GetPlayers()) do
        Housing.RestorePlayer(src)
    end

    Address.Start()
end)

local function persistInside(identifier, houseId)
    if houseId then
        DB.Async([[
            INSERT INTO `te_housing_inside` (`identifier`, `house_id`) VALUES (@id, @house)
            ON DUPLICATE KEY UPDATE `house_id` = @house
        ]], { ['@id'] = identifier, ['@house'] = houseId })
        return
    end

    DB.Async('DELETE FROM `te_housing_inside` WHERE `identifier` = @id', { ['@id'] = identifier })
end

--- The player stands in the bucket of the house from now on. houseId = nil puts him back
--- into the normal world.
function Housing.SetInside(src, houseId)
    -- Remembered on entering: while te_bridge restarts nobody has an identifier, and the way out must still work.
    local identifier = FW.GetIdentifier(src) or (present[src] and present[src].identifier)

    Camera.Forget(src)

    if houseId then
        SetPlayerRoutingBucket(src, Housing.Bucket(houseId))
    elseif inHousingBucket(src) then
        SetPlayerRoutingBucket(src, 0)
    end
    present[src] = houseId and { houseId = houseId, at = os.time(), identifier = identifier }
    awayFrom[src] = nil

    if not identifier then return end

    PlayerInHouse[identifier] = houseId
    persistInside(identifier, houseId)
end

--- Another script took the player out of the house (a spawn selection, an admin, a jail): he is outside from now on,
--- also for his client, or no door would answer him any more. He is not moved.
local function takenOut(src, houseId)
    Housing.SetInside(src, nil)
    ActiveViewings[src] = nil
    if ActiveRobbers[houseId] == src then StopRobbery(houseId) end

    -- The selection may have been open for long and bring him back to where he logged out: inside.
    awayFrom[src] = { houseId = houseId, till = os.time() + AWAY_SECONDS }
    TriggerClientEvent('te_housing:house:taken', src, houseId)
    Log.Debug(RES, '%d is no longer at house %s, the house let him go', src, houseId)
end

--- Logged out in the house without leaving the server (character selection). As with a disconnect the entry stays, so
--- choosing the last place brings him back inside; only what belongs to the character that was played ends. `present`
--- stays until the next login: if te_bridge was only restarting, the watch judges him again.
local function loggedOut(src, entry)
    if entry.loggedOut then return end
    entry.loggedOut = true

    ActiveViewings[src] = nil
    if ActiveRobbers[entry.houseId] == src then StopRobbery(entry.houseId) end
    if inHousingBucket(src) then SetPlayerRoutingBucket(src, 0) end
    TriggerClientEvent('te_housing:house:taken', src, entry.houseId)
end

local function doorReach(src, houseId, reach)
    local door = AllHouses[houseId] and AllHouses[houseId].door
    return door ~= nil and Security.DistanceCheck(src, vec3(door.x, door.y, door.z), reach)
end

-- Multichar and spawn scripts sometimes still set the bucket to 0 after RestorePlayer
CreateThread(function()
    while true do
        Wait(2000)

        for src, entry in pairs(present) do
            local houseId = entry.houseId
            local bucket = Housing.Bucket(houseId)
            local current = GetPlayerRoutingBucket(src)
            local house = AllHouses[houseId]

            -- Whoever is looking through a camera right now stands in the normal world on purpose
            -- (server/furniture/camera.lua).
            if house and house.door and GetPlayerPed(src) ~= 0 and not Camera.Viewing(src) then
                if doorReach(src, houseId, 100.0) then
                    if current ~= bucket and FW.GetIdentifier(src) then
                        SetPlayerRoutingBucket(src, bucket)
                        Log.Debug(RES, 'bucket of %d was %d, put back into house %s', src, current, houseId)
                    end
                elseif os.time() - entry.at > 30 then
                    -- the restore teleport is long done
                    if FW.GetIdentifier(src) then takenOut(src, houseId) else loggedOut(src, entry) end
                end
            end
        end

        for src, away in pairs(awayFrom) do
            if os.time() > away.till then
                awayFrom[src] = nil
            elseif GetPlayerRoutingBucket(src) == 0 and FW.GetIdentifier(src) and doorReach(src, away.houseId, 30.0) then
                Housing.SetInside(src, away.houseId)
                TriggerClientEvent('te_housing:house:restore', src, away.houseId)
            end
        end
    end
end)

--- One-time admission, granted by the bell.
function Housing.Invite(src, houseId, seconds)
    invites[src] = { houseId = houseId, expires = os.time() + (seconds or 60) }
end

local function takeInvite(src, houseId)
    local invite = invites[src]
    if not invite then return false end
    if invite.houseId ~= houseId then return false end

    if invite.expires < os.time() then
        invites[src] = nil
        return false
    end

    return true
end

--- May the player enter? Returns the reason he may enter for - it
--- also appears like that in the log of authority entries.
local function entryReason(src, houseId)
    local identifier = FW.GetIdentifier(src)
    if not identifier then return nil end

    local house = Houses[houseId]
    local viewing = ActiveViewings[src]

    if house and house.owner == identifier then return 'owner' end
    if house and Housing.KeyEntry(house, identifier) then return 'key' end
    if ActiveRobbers[houseId] == src then return 'robbery' end
    if not house and viewing and viewing.houseId == houseId then return 'viewing' end
    if takeInvite(src, houseId) then return 'invite' end

    local job = FW.GetJob(src)
    if job and Util.contains(Config.AuthorityJobs, job.name) then return 'authority' end

    -- Staff of the real estate office who edit the furniture: only into assigned houses.
    if house and Housing.IsPropStaff(src) then return 'staff' end

    -- An unlocked house is open to everyone, a free object is not: only someone
    -- the agent sent to a viewing gets there.
    if house and not house.locked then return 'open' end

    return nil
end

RegisterNetEvent('te_housing:house:enter', function(houseId)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:enter', 500, src) then return end

    local house = Housing.Exists(houseId)
    if not house then return end

    local reason = entryReason(src, houseId)

    -- For a viewing the agent picks the customer up at the office, not at the door
    if reason ~= 'viewing' and not Housing.NearHouse(src, houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    if not reason then
        return Notify({ target = src, description = Lang.house.locked:format(houseId), type = 'error' })
    end

    invites[src] = nil
    Housing.SetInside(src, houseId)
    TriggerClientEvent('te_housing:house:entered', src, houseId)

    if reason == 'robbery' then
        Housing.RobberEntered(houseId, src)
    end

    if Houses[houseId] and loggedEntries[reason] then
        local key = FW.GetIdentifier(src) .. ':' .. houseId
        local now = os.time()

        if (entered[key] or 0) + ENTER_LOG_GAP <= now then
            entered[key] = now
            Housing.Log(houseId, 'enter', src, { role = reason })
        end
    end

    -- Whoever lives here finds what has become due in the meantime.
    -- Burglars, authorities and viewings have nothing to do with the upkeep.
    if reason == 'owner' or reason == 'key' then
        Upkeep.Visit(houseId, src)
    end

    if reason == 'staff' then
        return Audit.Log('StaffEntry', src, houseId, 'Owner', Audit.Code(Houses[houseId].owner))
    end

    if reason ~= 'authority' then return end

    local owned = Houses[houseId]
    local job = FW.GetJob(src)

    Audit.Log('AuthorityEntry', src, houseId,
        'Agency', job and job.name or 'unknown',
        'Occasion', (owned and owned.robbing) and 'burglary running' or 'on duty',
        'Owner', owned and Audit.Code(owned.owner) or 'Object is free')
end)

RegisterNetEvent('te_housing:house:leave', function()
    local src = source
    local identifier = FW.GetIdentifier(src) or (present[src] and present[src].identifier)
    local houseId = identifier and PlayerInHouse[identifier]

    -- Whoever is neither registered in a house nor in one of its worlds has nothing to leave; another script may hold
    -- them (an arena, a jail).
    if not houseId and not inHousingBucket(src) then return end

    -- Really inside: always out, wherever they stand. The house ends stays from any spot itself (death, end of a
    -- viewing, a contract that ended), and a refusal here would leave them locked in an empty world. Only a burglar who
    -- walks off far from the exit has no such reason.
    local house = houseId and AllHouses[houseId]
    if house and house.door and ActiveRobbers[houseId] == src and not FW.IsDead(src)
        and not Security.DistanceCheck(src, vec3(house.door.x, house.door.y, house.door.z), EXIT_REACH)
        and not Housing.NearHouse(src, houseId) then
        Log.Warn(RES, 'burglar %d left house %s away from its exit', src, houseId)
    end

    Housing.SetInside(src, nil)
    ActiveViewings[src] = nil

    -- Whoever leaves the crime scene ends his burglary.
    if houseId and ActiveRobbers[houseId] == src then
        StopRobbery(houseId)
    end
end)

--- Puts a player back into his interior after login or restart.
function Housing.RestorePlayer(src)
    local identifier = FW.GetIdentifier(src)
    if not identifier then return end

    -- Only the entry counts, never the bucket: ZSX_Multicharacter parks every player
    -- in the character selection in the bucket of his server ID, and that read as a
    -- house number here.
    local houseId = PlayerInHouse[identifier]
    if not houseId then
        present[src] = nil
        return
    end

    if not Housing.Exists(houseId) then
        Housing.SetInside(src, nil)
        return
    end

    Housing.SetInside(src, houseId)

    SetTimeout(1500, function()
        if not FW.GetIdentifier(src) then return end
        TriggerClientEvent('te_housing:house:restore', src, houseId)
    end)
end

FW.OnPlayerLoaded(function(src)
    -- Relog: the src stays, otherwise the new character inherits viewing, invitation and house
    invites[src] = nil
    ActiveViewings[src] = nil
    present[src] = nil
    awayFrom[src] = nil

    CreateThread(function()
        local waited = 0
        while not HousingReady and waited < 20000 do
            Wait(200)
            waited = waited + 200
        end

        if not HousingReady then return end
        if not FW.GetIdentifier(src) then return end

        Housing.SyncCatalog(src)
        Housing.Sync(src)
        Housing.RestorePlayer(src)

        -- Charge this player's due rents right at login, otherwise the
        -- arrears keep running for someone who is rarely online.
        for _, due in ipairs(Housing.DueRentals(FW.GetIdentifier(src))) do
            Housing.ProcessDue(due)
        end

        Address.Offer(src)
    end)
end)

-- On a restart the server does not know when the handlers on the client side
-- are in place. That is why the client asks by itself.
RegisterNetEvent('te_housing:houses:request', function()
    local src = source
    if not Security.Cooldown('te_housing:sync', 5000, src) then return end

    -- Not loaded yet: the start thread will send to everyone shortly.
    if not HousingReady then return end
    if not FW.GetIdentifier(src) then return end

    Housing.SyncCatalog(src)
    Housing.Sync(src)
    -- Asked for by the client at any time: whoever another script holds in its own world stays there.
    if GetPlayerRoutingBucket(src) == 0 or inHousingBucket(src) then Housing.RestorePlayer(src) end
    Address.Offer(src)
end)

AddEventHandler('playerDropped', function()
    awayFrom[source] = nil
    invites[source] = nil
    ActiveViewings[source] = nil
    present[source] = nil

    -- The identifier can no longer be had reliably here. Expired is expired,
    -- no matter whose entry - so the table does not grow with every player.
    local now = os.time()
    for key, at in pairs(entered) do
        if at + ENTER_LOG_GAP <= now then entered[key] = nil end
    end
end)

RegisterNetEvent('te_housing:house:lock', function(houseId)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:lock', 1000, src) then return end

    local house = Houses[houseId]
    if not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if not Housing.NearHouse(src, houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    if not Housing.HasAccess(houseId, FW.GetIdentifier(src)) then
        return Notify({ target = src, description = Lang.common.no_access, type = 'error' })
    end

    local locked = not house.locked

    if not Housing.Set(houseId, 'locked', locked and 1 or 0) then
        Log.Error(RES, 'could not store the lock state of house %s', houseId)
        return Notify({ target = src, description = Lang.house.lock_failed, type = 'error' })
    end

    house.locked = locked
    Housing.Sync()

    Notify({
        target = src,
        description = locked and Lang.house.locked_now or Lang.house.unlocked_now,
        type = 'success',
    })

    Audit.Log('LockToggled', src, houseId, 'Lock', locked and 'locked' or 'unlocked')
end)

local function storeKeys(houseId, keys)
    return Housing.Set(houseId, 'keys', json.encode(keys))
end

RegisterNetEvent('te_housing:key:add', function(houseId, targetId, rights)
    local src = source
    if type(houseId) ~= 'string' then return end

    targetId = tonumber(targetId)
    if not targetId or not FW.GetIdentifier(targetId) then
        return Notify({ target = src, description = Lang.common.player_offline, type = 'error' })
    end

    local ok, reason = Housing.Perm(src, houseId, 'management')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    local house = Houses[houseId]
    local targetIdentifier = FW.GetIdentifier(targetId)
    local perms = Housing.CleanRights(rights, FW.GetIdentifier(src) == house.owner)

    if targetIdentifier == house.owner then
        return Notify({ target = src, description = Lang.keys.owner_no_key, type = 'error' })
    end

    if Housing.KeyEntry(house, targetIdentifier) then
        return Notify({ target = src, description = Lang.keys.already, type = 'error' })
    end

    -- The owner's entry is in the list as well and does not count here.
    local handed = 0
    for _, key in ipairs(house.keys) do
        local id = type(key) == 'table' and key.identifier or key
        if id ~= house.owner then handed = handed + 1 end
    end

    -- The job of the one granting is checked: the framework does not know that of an
    -- offline owner, and only someone with 'management' may grant anyway.
    local maxKeys = Housing.Rule(houseId).maxKeys
    if handed >= maxKeys and not FW.HasJob(src, Config.KeyExemptJobs) then
        return Notify({
            target = src,
            description = Lang.keys.too_many:format(handed, maxKeys),
            type = 'error',
        })
    end

    local keys = house.keys
    keys[#keys + 1] = {
        identifier = targetIdentifier,
        access     = 'key',
        perms      = perms,
        date       = Housing.Today(),
    }

    if not storeKeys(houseId, keys) then
        keys[#keys] = nil
        Log.Error(RES, 'could not add a key for house %s', houseId)
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Housing.Sync()

    local targetName = FW.GetName(targetId) or Lang.common.unknown
    Notify({ target = targetId, description = Lang.keys.granted_target:format(houseId), type = 'success' })
    Notify({ target = src, description = Lang.keys.granted_owner:format(targetName, houseId), type = 'success' })

    Housing.Log(houseId, 'key_give', src, { target = targetName })

    Audit.Log('KeyGiven', src, houseId,
        'To', targetName,
        'Identifier', Audit.Code(targetIdentifier),
        'Rights', Housing.RightsText(perms),
        'Given', ('%d of %d'):format(handed + 1, maxKeys))
end)

RegisterNetEvent('te_housing:key:update', function(houseId, identifier, rights)
    local src = source
    if type(houseId) ~= 'string' or type(identifier) ~= 'string' then return end

    local ok, reason = Housing.Perm(src, houseId, 'management')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    local house = Houses[houseId]
    local entry = Housing.KeyEntry(house, identifier)
    if not entry or identifier == house.owner then
        return Notify({ target = src, description = Lang.keys.not_yet, type = 'error' })
    end

    local actor = FW.GetIdentifier(src)

    -- Whoever may manage keys sets up those of the others, not his own.
    if actor == identifier then
        return Notify({ target = src, description = Lang.keys.not_own, type = 'error' })
    end

    local before = Housing.KeyRights(entry)
    local previous, previousAccess = entry.perms, entry.access

    entry.perms = Housing.CleanRights(rights, actor == house.owner, before)
    entry.access = 'key'

    if not storeKeys(houseId, house.keys) then
        entry.perms, entry.access = previous, previousAccess
        Log.Error(RES, 'could not update a key for house %s', houseId)
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Housing.Sync()

    local now = Housing.RightsText(entry.perms)
    local targetSrc = FW.GetSource(identifier)

    if targetSrc then
        Notify({
            target = targetSrc,
            description = Lang.keys.changed_target:format(houseId, now),
            type = 'info',
        })
    end

    Notify({ target = src, description = Lang.keys.changed_owner, type = 'success' })

    Audit.Log('KeyUpdated', src, houseId,
        'Key of', Housing.NameOf(identifier),
        'Identifier', Audit.Code(identifier),
        'Before', Housing.RightsText(before),
        'Now', now)

    if not entry.perms.warehouse then Housing.CloseStashFor(houseId, identifier) end
end)

RegisterNetEvent('te_housing:key:remove', function(houseId, identifier)
    local src = source
    if type(houseId) ~= 'string' or type(identifier) ~= 'string' then return end

    local ok, reason = Housing.Perm(src, houseId, 'management')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    local house = Houses[houseId]
    if identifier == house.owner then
        return Notify({ target = src, description = Lang.keys.owner_stays, type = 'error' })
    end

    local kept, removed = {}, false
    for _, key in ipairs(house.keys) do
        local id = type(key) == 'table' and key.identifier or key
        if id == identifier then
            removed = true
        else
            kept[#kept + 1] = key
        end
    end

    if not removed then
        return Notify({ target = src, description = Lang.keys.not_yet, type = 'error' })
    end

    if not storeKeys(houseId, kept) then
        Log.Error(RES, 'could not remove a key from house %s', houseId)
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    house.keys = kept
    Housing.Sync()

    local targetSrc = FW.GetSource(identifier)
    if targetSrc then
        Notify({
            target = targetSrc,
            description = Lang.keys.removed_target:format(houseId),
            type = 'error',
        })
    end

    Notify({ target = src, description = Lang.keys.removed_owner, type = 'success' })

    Housing.Log(houseId, 'key_remove', src, { target = Housing.NameOf(identifier) })

    Audit.Log('KeyRemoved', src, houseId,
        'Key of', Housing.NameOf(identifier),
        'Identifier', Audit.Code(identifier))

    Housing.CloseStashFor(houseId, identifier)
end)

TE.callback.register('key:list', function(src, houseId)
    houseId = houseId and tostring(houseId)
    if not houseId or not Houses[houseId] then
        return { success = false, message = Lang.common.no_house }
    end

    local ok, reason = Housing.Perm(src, houseId, 'management')
    if not ok then
        return { success = false, message = reason }
    end

    local list = {}
    for _, key in ipairs(Houses[houseId].keys) do
        local identifier = type(key) == 'table' and key.identifier or key
        local targetSrc = FW.GetSource(identifier)
        local name = targetSrc and FW.GetName(targetSrc) or Housing.NameOf(identifier)

        list[#list + 1] = {
            identifier = identifier,
            name       = name,
            -- 'owner' here is only the owner of the house. A key of the old
            -- "owner" level also has access = 'owner' in the list, but is
            -- a key like any other: it can be configured and revoked.
            keyType    = identifier == Houses[houseId].owner and 'owner' or 'key',
            -- The owner may do everything, his rights are not up for choice.
            perms      = identifier ~= Houses[houseId].owner and Housing.KeyRights(key) or nil,
            date       = type(key) == 'table' and key.date or Lang.common.unknown,
            status     = targetSrc and 'Online' or 'Offline',
        }
    end

    return { success = true, list = list }
end)

-- Name of a player, offline as well. Only the names from the database
-- are cached, online the current one comes straight from the framework.
local nameCache = {}

function Housing.NameOf(identifier)
    if not identifier then return Lang.common.unknown end
    if nameCache[identifier] then return nameCache[identifier] end

    local src = FW.GetSource(identifier)
    if src then
        local name = FW.GetName(src)
        if name then return name end
    end

    local name = FW.GetOfflineName(identifier)
    if not name then return identifier end

    nameCache[identifier] = name
    return name
end

-- Due and expired rental contracts.

function Housing.DueRentals(identifier)
    local now = os.time()
    local due = {}

    for houseId, house in pairs(Houses) do
        if house.type == 'rented' and house.rent_date and (not identifier or house.owner == identifier) then
            if house.rent_date <= now then
                due[#due + 1] = {
                    houseId    = houseId,
                    owner      = house.owner,
                    rentPrice  = house.rent_price,
                    sellerName = house.sellerName,
                    rentDate   = house.rent_date,
                    overdueBy  = now - house.rent_date,
                }
            end
        end
    end

    return due
end

--- An entry for "Last payment" in the house menu of the one who paid: rent,
--- upgrades, power, craftsman. purpose says what for; state is 'success' or 'failed'.
--- The list lives in the player's UI and starts empty with every connect.
function Housing.PaymentSlip(src, state, houseId, amount, purpose)
    if not src then return end

    TriggerClientEvent('te_housing:rent:payment', src, {
        houseId = houseId,
        renter  = FW.GetName(src),
        payment = Config.Account,
        amount  = amount,
        date    = Housing.Today(),
        sender  = purpose,
        state   = state,
    })
end

function Housing.ProcessDue(due)
    local src = FW.GetSource(due.owner)
    local logSource = src or nil

    -- The framework only books for players who are online: the rent of an offline tenant waits. A tenant who comes
    -- back after the grace period and can pay now pays one period per run instead of losing the house.
    if not src and Config.Rent.chargeOnlineOnly then return end
    if src and due.overdueBy > Config.Rent.grace and Money.Balance(src) >= due.rentPrice then
        due.overdueBy = 0
    end

    if due.overdueBy > Config.Rent.grace then
        local days = math.floor(due.overdueBy / 86400)
        -- If that fails (the stash backup, say), the contract stays until the next
        -- check instead of telling the tenant about an end that did not happen.
        if not Housing.Delete(due.houseId, 'rent_overdue') then return end

        if src then
            Notify({
                target = src,
                description = Lang.rent.cancelled:format(due.houseId, days),
                type = 'error',
            })
        end

        Audit.Log('ContractAutoCancelled', logSource or due.owner, due.houseId,
            'Overdue for', days .. ' days',
            'Open rent', Audit.Money(due.rentPrice))
        return
    end

    local balance = Money.Balance(src or due.owner)
    if balance < due.rentPrice then
        Housing.PaymentSlip(src, 'failed', due.houseId, due.rentPrice, Lang.payment.rent)

        local remaining = math.max(0, math.floor((Config.Rent.grace - due.overdueBy) / 86400))
        if src then
            Notify({
                target = src,
                description = Lang.rent.missing:format(Audit.Money(due.rentPrice), due.houseId, remaining),
                type = 'error',
            })
        end

        local accounts = Money.Breakdown(src or due.owner)

        Audit.Log('RentOverdue', logSource or due.owner, due.houseId,
            'Cause', 'Account does not cover it',
            'Rent', Audit.Money(due.rentPrice),
            'Account in the game', Audit.Money(accounts.live or balance),
            'Bank account', accounts.cached and Audit.Money(accounts.cached) or nil,
            'Deadline', remaining .. ' days until cancellation')
        return
    end

    local payer = src or due.owner
    if not Money.Remove(payer, due.rentPrice, Lang.booking.rent:format(due.houseId)) then
        Housing.PaymentSlip(src, 'failed', due.houseId, due.rentPrice, Lang.payment.rent)

        if src then
            Notify({ target = src, description = Lang.rent.failed:format(due.houseId), type = 'error' })
        end

        local accounts = Money.Breakdown(payer)

        Audit.Log('RentOverdue', logSource or due.owner, due.houseId,
            'Cause', 'Booking refused by the bank',
            'Rent', Audit.Money(due.rentPrice),
            'Account in the game', accounts.live and Audit.Money(accounts.live) or nil,
            'Bank account', accounts.cached and Audit.Money(accounts.cached) or nil)
        return
    end

    local nextDate = due.rentDate + Config.Rent.interval
    if not Housing.Set(due.houseId, 'rent_date', nextDate) then
        Money.Add(payer, due.rentPrice, Lang.booking.rent_refund:format(due.houseId))
        Log.Error(RES, 'could not move the rent date of house %s, refunded the tenant', due.houseId)
        return
    end

    Money.AddJob(Config.Agents.job, due.rentPrice, Lang.booking.rent:format(due.houseId))
    Houses[due.houseId].rent_date = nextDate

    Housing.PaymentSlip(src, 'success', due.houseId, due.rentPrice, Lang.payment.rent)
    if src then
        Notify({
            target = src,
            description = Lang.rent.paid:format(due.houseId, Audit.Money(due.rentPrice)),
            type = 'success',
        })
    end

    Audit.Log('RentPaid', logSource or due.owner, due.houseId,
        'Rent', Audit.Money(due.rentPrice),
        'Next charge', Audit.When(nextDate))
end

local function processExpired(house)
    local houseId = house.house_id
    local owner = house.owner
    local kaution = math.floor(house.kaution or 0)

    if not Housing.Delete(houseId, 'rent_expired') then return end

    local refund = Config.Rent.refundKaution and kaution > 0
    if refund then
        refund = Money.PayFromJob(Config.Agents.job, owner, kaution, Lang.booking.deposit_refund_end:format(houseId))
        if not refund then
            Log.Error(RES, 'deposit of %d$ for %s (house %s) could not be paid back', kaution, tostring(owner), houseId)
        end
    end

    local src = FW.GetSource(owner)
    if src then
        Notify({
            target = src,
            description = Lang.rent.expired:format(houseId) .. (refund and Lang.rent.refunded:format(Audit.Money(kaution)) or ''),
            type = 'info',
        })
    end

    Audit.Log('ContractExpired', src or owner, houseId,
        'Deposit', Audit.Money(kaution),
        'Paid back', refund and true or false)
end

CreateThread(function()
    while not HousingReady do Wait(500) end
    Wait(10000)

    while true do
        local now = os.time()
        local expired = {}

        for _, house in pairs(Houses) do
            if house.type == 'rented' and house.rent_end and house.rent_end >= 1000000000 and house.rent_end <= now then
                expired[#expired + 1] = house
            end
        end

        for _, house in ipairs(expired) do
            processExpired(house)
        end

        for _, due in ipairs(Housing.DueRentals()) do
            Housing.ProcessDue(due)
        end

        Wait(Config.Rent.cronInterval * 1000)
    end
end)
