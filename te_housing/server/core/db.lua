-- Database access through oxmysql. The await calls of oxmysql throw on an SQL error;
-- they are caught here so a handler can take its error path (money back, message to
-- the player) instead of dying in the middle of the booking.

DB = {}

local TAG = 'te_housing:db'

local function run(method, fallback, sql, params)
    local ok, result = pcall(method, sql, params or {})

    if not ok then
        Log.Error(TAG, '%s', tostring(result))
        return fallback
    end

    if result == nil then return fallback end
    return result
end

--- Rows as a list, an empty list on an error.
function DB.Query(sql, params)
    return run(MySQL.query.await, {}, sql, params)
end

--- First row or nil.
function DB.Single(sql, params)
    return run(MySQL.single.await, nil, sql, params)
end

--- First value of the first row or nil.
function DB.Scalar(sql, params)
    return run(MySQL.scalar.await, nil, sql, params)
end

--- insertId or nil.
function DB.Insert(sql, params)
    return run(MySQL.insert.await, nil, sql, params)
end

--- Number of affected rows, 0 on an error.
function DB.Update(sql, params)
    return run(MySQL.update.await, 0, sql, params)
end

--- Non-blocking, for writes without a return value.
function DB.Async(sql, params, cb)
    MySQL.query(sql, params or {}, cb)
end

--- List of { query = ..., values = ... }. true when everything was written.
function DB.Transaction(statements)
    local ok, result = pcall(MySQL.transaction.await, statements)

    if not ok then
        Log.Error(TAG, '%s', tostring(result))
        return false
    end

    return result == true
end

function DB.IsReady()
    if GetResourceState('oxmysql') ~= 'started' then return false end

    local ok, ready = pcall(function() return exports.oxmysql:isReady() end)
    return ok and ready == true
end

local function tableExists(name)
    return (tonumber(DB.Scalar([[
        SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = @name
    ]], { ['@name'] = name })) or 0) > 0
end

DB.TableExists = tableExists

local function createTable(spec)
    local parts = {}

    for _, column in ipairs(spec.columns) do
        parts[#parts + 1] = ('`%s` %s'):format(column.name, column.type)
    end

    if spec.primaryKey then
        parts[#parts + 1] = ('PRIMARY KEY (`%s`)'):format(spec.primaryKey)
    end

    for _, key in ipairs(spec.uniqueKeys or {}) do
        parts[#parts + 1] = ('UNIQUE KEY `%s` %s'):format(key.name, key.columns)
    end

    for _, index in ipairs(spec.indexes or {}) do
        parts[#parts + 1] = ('KEY `%s` %s'):format(index.name, index.columns)
    end

    local ok = pcall(MySQL.query.await, ('CREATE TABLE IF NOT EXISTS `%s` (%s) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci')
        :format(spec.name, table.concat(parts, ', ')))

    return ok
end

--- Creates missing tables and missing columns. Existing columns stay as they are -
--- this never changes a type. Returns false as soon as a step failed.
function DB.Migrate(schema)
    local fine = true

    for _, spec in ipairs(schema) do
        if not tableExists(spec.name) then
            if createTable(spec) then
                Log.Debug(TAG, 'created table %s', spec.name)
            else
                Log.Error(TAG, 'could not create table %s', spec.name)
                fine = false
            end
        else
            local have = {}
            for _, row in ipairs(DB.Query([[
                SELECT COLUMN_NAME AS name FROM INFORMATION_SCHEMA.COLUMNS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = @name
            ]], { ['@name'] = spec.name })) do
                have[row.name] = true
            end

            for _, column in ipairs(spec.columns) do
                if not have[column.name] then
                    local ok = pcall(MySQL.query.await, ('ALTER TABLE `%s` ADD COLUMN `%s` %s')
                        :format(spec.name, column.name, column.type))

                    if ok then
                        Log.Debug(TAG, 'added column %s.%s', spec.name, column.name)
                    else
                        Log.Error(TAG, 'could not add column %s.%s', spec.name, column.name)
                        fine = false
                    end
                end
            end

            -- A missing index only makes things slower. If it fails, the start goes on.
            local indexed = {}
            for _, row in ipairs(DB.Query([[
                SELECT DISTINCT INDEX_NAME AS name FROM INFORMATION_SCHEMA.STATISTICS
                WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = @name
            ]], { ['@name'] = spec.name })) do
                indexed[row.name] = true
            end

            for _, index in ipairs(spec.indexes or {}) do
                if not indexed[index.name] then
                    local ok = pcall(MySQL.query.await, ('ALTER TABLE `%s` ADD INDEX `%s` %s')
                        :format(spec.name, index.name, index.columns))

                    if ok then
                        Log.Debug(TAG, 'added index %s on %s', index.name, spec.name)
                    else
                        Log.Warn(TAG, 'could not add index %s on %s', index.name, spec.name)
                    end
                end
            end
        end
    end

    return fine
end
