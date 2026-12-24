Schema = {}

local ownedVehicleColumns = {
    { name = 'mileage',          definition = 'BIGINT NOT NULL DEFAULT 0' },
    { name = 'wear',             definition = 'JSON NULL DEFAULT NULL' },
    { name = 'service_log',      definition = 'JSON NULL DEFAULT NULL' },
    { name = 'inspection_until', definition = 'DATETIME NULL DEFAULT NULL' },
    { name = 'inspection_fake',  definition = 'TINYINT(1) NOT NULL DEFAULT 0' },
    { name = 'vin',              definition = 'VARCHAR(17) NULL DEFAULT NULL' },
}

local ownedVehicleIndexes = {
    { name = 'idx_mechanic_mileage',    columns = '`mileage`' },
    { name = 'idx_mechanic_inspection', columns = '`inspection_until`' },
}

local tables = {
    {
        name = 'te_mechanic_orders',
        create = [[
            CREATE TABLE `te_mechanic_orders` (
                `id`            INT AUTO_INCREMENT PRIMARY KEY,
                `workshop`      VARCHAR(32)  NOT NULL,
                `plate`         VARCHAR(8)   NOT NULL,
                `customer`      VARCHAR(64)  NOT NULL,
                `mechanic`      VARCHAR(64)  NULL DEFAULT NULL,
                `type`          VARCHAR(16)  NOT NULL DEFAULT 'tuning',
                `state`         VARCHAR(16)  NOT NULL DEFAULT 'open',
                `steps`         JSON         NOT NULL,
                `price`         INT          NOT NULL DEFAULT 0,
                `deposit`       INT          NOT NULL DEFAULT 0,
                `billed_amount` INT          NOT NULL DEFAULT 0,
                `custody`       TINYINT(1)   NOT NULL DEFAULT 0,
                `custody_since` DATETIME     NULL DEFAULT NULL,
                `custody_home`  VARCHAR(64)  NULL DEFAULT NULL,
                `pickup`        TINYINT(1)   NOT NULL DEFAULT 0,
                `discount`      TINYINT(1)   NOT NULL DEFAULT 0,
                `rush`          TINYINT(1)   NOT NULL DEFAULT 0,
                `approved`      INT          NULL DEFAULT NULL,
                `key_consent`   TINYINT(1)   NOT NULL DEFAULT 0,
                `key_until`     DATETIME     NULL DEFAULT NULL,
                `created_at`    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `updated_at`    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                INDEX `idx_orders_workshop_state` (`workshop`, `state`),
                INDEX `idx_orders_customer`       (`customer`),
                INDEX `idx_orders_plate`          (`plate`),
                INDEX `idx_orders_custody`        (`custody`, `custody_since`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]],
        columns = {
            { name = 'deposit',       definition = 'INT NOT NULL DEFAULT 0' },
            { name = 'billed_amount', definition = 'INT NOT NULL DEFAULT 0' },
            { name = 'custody',       definition = 'TINYINT(1) NOT NULL DEFAULT 0' },
            { name = 'custody_since', definition = 'DATETIME NULL DEFAULT NULL' },
            { name = 'custody_home',  definition = 'VARCHAR(64) NULL DEFAULT NULL' },
            -- Released for pickup: the vehicle is finished in the workshop garage and
            -- the customer may take it out there.
            { name = 'pickup',        definition = 'TINYINT(1) NOT NULL DEFAULT 0' },
            -- The discount the workshop gives on THIS order, in percent.
            { name = 'discount',      definition = 'TINYINT(1) NOT NULL DEFAULT 0' },
            { name = 'rush',          definition = 'TINYINT(1) NOT NULL DEFAULT 0' },
            -- The most the customer agreed to pay (order he placed, estimate he
            -- accepted). NULL: nobody agreed, the order cannot be charged.
            { name = 'approved',      definition = 'INT NULL DEFAULT NULL' },
            -- Somebody who may dispose of the car agreed that the workshop works on it
            -- (server/workshop/keys.lua).
            { name = 'key_consent',   definition = 'TINYINT(1) NOT NULL DEFAULT 0' },
            -- Billed, but the workshop keeps its key until then to park the car for pickup.
            { name = 'key_until',     definition = 'DATETIME NULL DEFAULT NULL' },
        },
        -- Columns the code relies on, checked after every run: a table with our name might
        -- exist and belong to somebody else. A clear message at start beats a broken query
        -- at the first request.
        required = {
            'id', 'workshop', 'plate', 'customer', 'mechanic', 'type', 'state',
            'steps', 'price', 'deposit', 'billed_amount',
            'custody', 'custody_since', 'custody_home', 'rush', 'approved', 'key_consent',
            'key_until', 'created_at', 'updated_at',
        },
    },
    -- Discounts a workshop grants itself.
    --
    -- One row per agreement. Split by 'scope', because every contract looks
    -- different: a faction negotiates other rates for its FLEET than for its
    -- members' private cars, and both can apply side by side.
    --
    --   kind   'job'    applies to a faction/company
    --          'player' applies to a single player
    --   target job name or identifier
    --   scope  'fleet'   company vehicles only (owner = 'job:<name>')
    --          'private' private vehicles only
    --          'all'     both
    {
        name = 'te_mechanic_discounts',
        create = [[
            CREATE TABLE `te_mechanic_discounts` (
                `id`         INT AUTO_INCREMENT PRIMARY KEY,
                `workshop`   VARCHAR(32) NOT NULL,
                `kind`       VARCHAR(16) NOT NULL,
                `target`     VARCHAR(64) NOT NULL,
                `scope`      VARCHAR(16) NOT NULL DEFAULT 'all',
                `percent`    TINYINT     NOT NULL DEFAULT 0,
                `note`       VARCHAR(64) NULL DEFAULT NULL,
                `created_by` VARCHAR(64) NULL DEFAULT NULL,
                `created_at` DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP,
                `updated_at` DATETIME    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
                UNIQUE KEY `idx_discount_target` (`workshop`, `kind`, `target`, `scope`),
                INDEX `idx_discount_workshop` (`workshop`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]],
        columns = {},
    },
    {
        name = 'te_mechanic_drafts',
        create = [[
            CREATE TABLE `te_mechanic_drafts` (
                `id`         INT AUTO_INCREMENT PRIMARY KEY,
                `owner`      VARCHAR(64)  NOT NULL,
                `code`       VARCHAR(16)  NOT NULL,
                `label`      VARCHAR(64)  NOT NULL,
                `services`   JSON         NOT NULL,
                `created_at` DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
                UNIQUE KEY `idx_drafts_code` (`code`),
                INDEX `idx_drafts_owner` (`owner`)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
        ]],
        columns = {},
        required = { 'id', 'owner', 'code', 'label', 'services', 'created_at' },
    },
}

-- The tuning table from te_tuner. Kept separate, because it is only needed
-- when te_mechanic does the tuning itself - and because it then usually
-- already exists: we take it over with its content instead of migrating.
-- 'purge_offset' is missing in the table te_tuner created - the point was
-- never stored there. So it is listed here as a column to add and not in the
-- required list.
local tuningColumns = {
    { name = 'purge_offset', definition = 'JSON NULL DEFAULT NULL' },
    { name = 'rgb_control', definition = 'TINYINT(1) NOT NULL DEFAULT 0' },
}

local tuningTable = {
    name = 'te_mechanic_tuning',
    create = [[
        CREATE TABLE `te_mechanic_tuning` (
            `plate`           VARCHAR(32)  NOT NULL PRIMARY KEY,
            `controlunit`     TINYINT(1)   NOT NULL DEFAULT 0,
            `antilag`         TINYINT(1)   NOT NULL DEFAULT 0,
            `antilag_enabled` TINYINT(1)   NOT NULL DEFAULT 0,
            `esp`             TINYINT(1)   NOT NULL DEFAULT 0,
            `nos`             TINYINT(1)   NOT NULL DEFAULT 0,
            `nos_level`       FLOAT        NOT NULL DEFAULT 0,
            `burst_config`    JSON         NULL DEFAULT NULL,
            `rgb`             TINYINT(1)   NOT NULL DEFAULT 0,
            `rgb_enabled`     JSON         NULL DEFAULT NULL,
            `rgb_profiles`    JSON         NULL DEFAULT NULL,
            `xenon_enabled`   JSON         NULL DEFAULT NULL,
            `exhaust_profile` JSON         NULL DEFAULT NULL,
            `purge_offset`    JSON         NULL DEFAULT NULL,
            `stancer`         TINYINT(1)   NOT NULL DEFAULT 0,
            `stancer_profile` JSON         NULL DEFAULT NULL,
            `rgb_control`     TINYINT(1)   NOT NULL DEFAULT 0
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]],
    columns = {},
    -- The columns te_tuner created. If one is missing, it is not the table we want
    -- to take over.
    required = {
        'plate', 'controlunit', 'antilag', 'antilag_enabled', 'esp', 'nos',
        'nos_level', 'burst_config', 'rgb', 'rgb_enabled', 'rgb_profiles',
        'xenon_enabled', 'exhaust_profile', 'stancer', 'stancer_profile',
    },
}

-- The protection table shared with te_carwax (server/vehicle/protection.lua): same definition there,
-- whoever starts first creates it.
local protectionTable = {
    name = 'te_vehicle_protection',
    create = [[
        CREATE TABLE `te_vehicle_protection` (
            `plate`      VARCHAR(16) NOT NULL,
            `data`       LONGTEXT    NULL DEFAULT NULL,
            `updated_at` TIMESTAMP   NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`plate`)
        )
    ]],
    columns = {},
    required = { 'plate', 'data' },
}

-- The vehicle table of the framework (ESX owned_vehicles, QBCore/Qbox player_vehicles), named by
-- te_bridge. On QBCore/Qbox it also gets the column 'owner' (te_bridge/imports/vehicledb.lua).
--
-- The table belongs to the framework, and other scripts add columns too (a garage script may
-- already have 'mileage' as DECIMAL): a column that is there with another type is kept and only
-- reported, never retyped.
local OWNER_COLUMN_TIMEOUT_MS = 90000

local function ensureOwnedVehicles(schema)
    -- VehicleDb.ready gives up after 30 s by itself; the owner column runs on callbacks, and
    -- oxmysql never answers a query that hangs (locked table). A start must not hang on it.
    local ready, done = promise.new(), false
    local function finish(ok)
        if done then return end
        done = true
        ready:resolve(ok)
    end
    VehicleDb.ready(function()
        VehicleDb.ensureOwnerColumn(function(ok) finish(ok) end)
    end)
    SetTimeout(OWNER_COLUMN_TIMEOUT_MS, function() finish('timeout') end)
    local result = Citizen.Await(ready)
    if result == 'timeout' then
        return schema:fail('the vehicle table did not answer within %d s (te_bridge running? table locked?)',
            OWNER_COLUMN_TIMEOUT_MS // 1000)
    end
    if not result then
        return schema:fail('could not add the column owner to the vehicle table')
    end

    local vehicleTable = VehicleDb.schema().table
    local exists = schema:tableExists(vehicleTable)
    if exists == nil then return false end
    if not exists then
        return schema:fail('table %s is missing – is the framework installed?', vehicleTable)
    end

    local ok = schema:ensureColumns(vehicleTable, ownedVehicleColumns, { foreign = true })
    for _, index in ipairs(ownedVehicleIndexes) do
        schema:ensureIndex(vehicleTable, index)
    end
    return ok
end

local function ensureTuning(schema)
    local hadTable = schema:tableExists('te_mechanic_tuning')
    if hadTable == nil then return end
    local before = hadTable and schema:columns('te_mechanic_tuning') or {}

    if not schema:ensureTable(tuningTable) then return end
    if not schema:ensureColumns('te_mechanic_tuning', tuningColumns) then return end

    if hadTable and before and not before.rgb_control then
        local ok, count = pcall(MySQL.update.await,
            'UPDATE `te_mechanic_tuning` SET `rgb_control` = 1 WHERE `rgb` = 1', {})
        if ok then
            Log.info('rgb_control: %s vehicles with underglow keep RGB', tostring(count))
        else
            Log.error('rgb_control: existing rows not migrated: %s', tostring(count))
        end
    end
end

--- Prepares every table. Each step runs on its own and logs its error, so one start names every
--- problem; false when anything the code needs is missing (te_mechanic then stays inactive).
function Schema.ensure()
    local schema = TESchema.new({ error = Log.error, warn = Log.warn, info = Log.info })

    ensureOwnedVehicles(schema)

    for _, definition in ipairs(tables) do
        schema:ensureTable(definition)
    end
    schema:ensureTable(protectionTable)

    -- Only if we really do the tuning ourselves. Otherwise the table belongs to
    -- the tuning script, and we do not touch it.
    if Config.Tuning.enabled then ensureTuning(schema) end

    Schema.failures = schema.failures
    return schema.ok
end
