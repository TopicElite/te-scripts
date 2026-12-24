-- Sets up the schema at start.
--
-- te_garage needs columns the framework's vehicle table (VehicleDb.schema().table) lacks
-- (garage_id, type, fuel, engine, body, nickname, min_grade) and its own
-- table `impound_records`. If any of that is missing, the first vehicle
-- list aborts with "Unknown column".
--
-- So the resource creates it itself at start. `sql/install.sql` holds the
-- same for importing by hand – whoever runs it first finds nothing left to
-- do here.
--
-- Deliberately through INFORMATION_SCHEMA instead of
-- `ADD COLUMN IF NOT EXISTS`: MariaDB knows that, MySQL 8 does not. This way
-- both work.
--
-- This file comes BEFORE server/utils.lua in fxmanifest.lua – the column
-- detection there waits for Garage.EnsureSchema.

Garage = Garage or {}

-----------------------------------------------------------------------
-- Target state
-----------------------------------------------------------------------

-- Columns added to the vehicle table of the framework (VehicleDb.schema().table). Order does not matter.
local OWNED_COLUMNS = {
    { name = 'garage_id', ddl = 'VARCHAR(64)  NULL DEFAULT NULL' },
    { name = 'type',      ddl = "VARCHAR(16)  NOT NULL DEFAULT 'car'" },
    { name = 'fuel',      ddl = 'INT          NOT NULL DEFAULT 100' },
    { name = 'engine',    ddl = 'FLOAT        NOT NULL DEFAULT 1000.0' },
    { name = 'body',      ddl = 'FLOAT        NOT NULL DEFAULT 1000.0' },
    { name = 'nickname',  ddl = 'VARCHAR(64)  NULL DEFAULT NULL' },
    -- Minimum grade for fleet vehicles (owner = 'job:<jobname>').
    -- Meaningless for private vehicles, simply stays 0 there.
    { name = 'min_grade', ddl = 'INT          NOT NULL DEFAULT 0' },
}

-- Columns of `impound_records` missing in older installs.
-- The table itself is created by IMPOUND_TABLE.
local IMPOUND_COLUMNS = {
    { name = 'fee',       ddl = 'INT          NULL DEFAULT NULL' },
    { name = 'garage_id', ddl = 'VARCHAR(64)  NULL DEFAULT NULL' },
}

local IMPOUND_TABLE = [[
CREATE TABLE IF NOT EXISTS `impound_records` (
    `plate`         VARCHAR(8)   NOT NULL,
    `reason`        VARCHAR(255) NOT NULL,
    `impounded_by`  VARCHAR(64)  NULL DEFAULT NULL,
    `impounded_at`  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `release_at`    DATETIME     NULL DEFAULT NULL,
    `permanent`     TINYINT(1)   NOT NULL DEFAULT 0,
    `released`      TINYINT(1)   NOT NULL DEFAULT 0,
    `released_by`   VARCHAR(64)  NULL DEFAULT NULL,
    `released_at`   DATETIME     NULL DEFAULT NULL,
    `fee`           INT          NULL DEFAULT NULL,
    `garage_id`     VARCHAR(64)  NULL DEFAULT NULL,
    PRIMARY KEY (`plate`),
    INDEX `idx_impound_release_at` (`release_at`),
    INDEX `idx_impound_permanent`  (`permanent`, `released`)
)
]]

-- Favourites, deliberately PER PLAYER and not as a column in the vehicle table.
--
-- A faction vehicle belongs to the faction, not to a person. If an officer
-- marks "Patrol 01" as a favourite, that is his view of the fleet – his
-- colleagues should not notice anything. A column on the vehicle could not
-- do that, it only knows one state for everyone.
--
-- owner is the player's framework identifier (char1:...), plate the
-- vehicle. When a vehicle is sold an orphaned entry stays here; it does no
-- harm (the JOIN then finds nothing) and disappears once the plate is
-- assigned again and unmarked.
local FAVOURITE_TABLE = [[
CREATE TABLE IF NOT EXISTS `te_garage_favourites` (
    `owner` VARCHAR(46) NOT NULL,
    `plate` VARCHAR(12) NOT NULL,
    PRIMARY KEY (`owner`, `plate`),
    INDEX `idx_fav_plate` (`plate`)
)
]]

local HALL_TABLES = {
[[
CREATE TABLE IF NOT EXISTS `te_garage_hall_slots` (
    `scope`     VARCHAR(64) NOT NULL,
    `garage_id` VARCHAR(64) NOT NULL,
    `floor`     TINYINT UNSIGNED NOT NULL,
    `slot`      TINYINT UNSIGNED NOT NULL,
    `plate`     VARCHAR(12) NOT NULL,
    PRIMARY KEY (`scope`, `garage_id`, `floor`, `slot`),
    UNIQUE KEY `uq_hall_plate` (`plate`)
)
]],
[[
CREATE TABLE IF NOT EXISTS `te_garage_hall_layouts` (
    `hall`       VARCHAR(32) NOT NULL,
    `data`       LONGTEXT NOT NULL,
    `updated_by` VARCHAR(64) NULL,
    `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`hall`)
)
]],
[[
CREATE TABLE IF NOT EXISTS `te_garage_hall_styles` (
    `scope` VARCHAR(64) NOT NULL,
    `hall`  VARCHAR(32) NOT NULL,
    `style` VARCHAR(255) NOT NULL,
    PRIMARY KEY (`scope`, `hall`)
)
]],
[[
CREATE TABLE IF NOT EXISTS `te_garage_hall_floors` (
    `scope`     VARCHAR(64) NOT NULL,
    `garage_id` VARCHAR(64) NOT NULL,
    `floors`    SMALLINT UNSIGNED NOT NULL DEFAULT 1,
    PRIMARY KEY (`scope`, `garage_id`)
)
]],
[[
CREATE TABLE IF NOT EXISTS `te_garage_hall_seeded` (
    `scope`     VARCHAR(64) NOT NULL,
    `garage_id` VARCHAR(64) NOT NULL,
    `at`        TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`scope`, `garage_id`)
)
]],
[[
CREATE TABLE IF NOT EXISTS `te_garage_hall_inside` (
    `identifier` VARCHAR(64) NOT NULL,
    `garage_id`  VARCHAR(64) NOT NULL,
    `at`         TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`identifier`)
)
]],
}

-- Indexes for the most frequent queries (list per player/job/garage).
-- On the vehicle table of the framework; `{stored}` is replaced by the parking state column of the
-- framework. The names keep their old prefix so existing ESX installs do not get a second copy.
-- The owner index is skipped where VehicleDb.ensureOwnerColumn already created one (QBCore/Qbox).
local INDEXES = {
    { name = 'idx_owned_vehicles_owner',  cols = '(`owner`)', ownerOnly = true },
    { name = 'idx_owned_vehicles_garage', cols = '(`garage_id`, {stored})' },
    { name = 'idx_owned_vehicles_stored', cols = '({stored})' },
    { name = 'idx_owned_vehicles_fleet',  cols = '(`owner`, {stored})' },
}

--- The real name of the vehicle table (ESX owned_vehicles, QBCore/Qbox player_vehicles).
local function vehicleTable()
    return tostring(VehicleDb.schema().table)
end

local function quoteName(name)
    return '`' .. tostring(name):gsub('`', '') .. '`'
end

-----------------------------------------------------------------------
-- Read the actual state
-----------------------------------------------------------------------

--- Existing columns of both tables: { vehicles = { column = true }, impound_records = { ... } }
--- (`vehicles` = the vehicle table of the framework, whatever its real name)
--- Own aliases, because MySQL and MariaDB spell the INFORMATION_SCHEMA names
--- in different case.
local function readColumns(cb)
    MySQL.query([[
        SELECT TABLE_NAME AS t, COLUMN_NAME AS c
        FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME IN (?, 'impound_records')
    ]], { vehicleTable() }, function(rows)
        local out = { vehicles = {}, impound_records = {} }
        local real = vehicleTable():lower()
        for _, r in ipairs(rows or {}) do
            local t = tostring(r.t):lower()
            local key = (t == real) and 'vehicles' or t
            if out[key] then out[key][r.c] = true end
        end
        cb(out)
    end)
end

local function readIndexes(cb)
    MySQL.query([[
        SELECT TABLE_NAME AS t, INDEX_NAME AS i
        FROM INFORMATION_SCHEMA.STATISTICS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME IN (?, 'impound_records')
    ]], { vehicleTable() }, function(rows)
        local out = {}
        local real = vehicleTable():lower()
        for _, r in ipairs(rows or {}) do
            local t = tostring(r.t):lower()
            if t == real then t = 'vehicles' end
            out[t .. '.' .. r.i] = true
        end
        cb(out)
    end)
end

-----------------------------------------------------------------------
-- Apply
-----------------------------------------------------------------------

--- Runs a list of statements one after the other.
--- One after the other instead of in parallel: two simultaneous ALTERs on
--- the same table block each other.
---
--- A failed statement does NOT stop the chain. If e.g. the INDEX permission
--- is missing, the columns should still be created – without them every
--- vehicle list aborts, a missing index only costs speed.
---
--- lastProgress: time of the last completed step.
---
--- The safety net below measures standstill instead of total duration. On a
--- large vehicle table the ALTER steps of a first install can take longer
--- than 30 s – a fixed timeout released in the middle of the running changes,
--- and server/utils.lua read its column list against a half finished schema.
--- Then Garage.HasColumn('min_grade') was false and Garage.OwnsVehicle
--- refused EVERY access to fleet vehicles until the next restart. As long as
--- steps keep completing, it may take as long as it needs.
local lastProgress = GetGameTimer()
local function progress() lastProgress = GetGameTimer() end

local function runAll(statements, done)
    local i = 0
    local applied = 0

    local function step()
        i = i + 1
        local s = statements[i]
        if not s then return done(applied) end

        MySQL.query(s.sql, {}, function(ok)
            progress()
            if ok ~= nil then
                applied = applied + 1
                Garage.Logger.Debug(('Schema: %s'):format(s.label))
            else
                Garage.Logger.Warn(('Schema step failed: %s'):format(s.label))
            end
            step()
        end)
    end

    step()
end

-- Tables with a garage_id and whether their key contains it (then UPDATE IGNORE, see GarageLegacyIds.statement).
local LEGACY_ID_TABLES = {
    { name = 'impound_records' },
    { name = 'te_garage_hall_slots', ignore = true },
    { name = 'te_garage_hall_floors', ignore = true },
    { name = 'te_garage_hall_seeded', ignore = true },
    { name = 'te_garage_hall_inside' },
}

--- Moves rows still stored under the German ids of the old example garages to the English ones
--- (server/legacy_ids.lua). A second start finds nothing and logs nothing.
local function migrateLegacyIds(done)
    local plan = GarageLegacyIds.plan(Config.Garages, GarageFilesBroken)
    if #plan == 0 then return done() end

    local tables = { { name = vehicleTable() } }
    for _, t in ipairs(LEGACY_ID_TABLES) do tables[#tables + 1] = t end

    local renames = {}
    for _, p in ipairs(plan) do renames[#renames + 1] = p.from .. ' -> ' .. p.to end

    local i = 0
    local function step()
        i = i + 1
        local t = tables[i]
        if not t then return done() end
        local sql, params = GarageLegacyIds.statement(quoteName(t.name), plan, t.ignore)
        MySQL.update(sql, params, function(affected)
            progress()
            if affected == nil then
                Garage.Logger.Warn(('Old garage ids not moved in %s – parked vehicles may be missing from their garage.')
                    :format(t.name))
            elseif affected > 0 then
                Garage.Logger.Info(('Old garage ids moved: %d row(s) in %s (%s)')
                    :format(affected, t.name, table.concat(renames, ', ')))
            end
            step()
        end)
    end
    step()
end

local ensured = false
local started = false
local waiters = {}

--- Creates missing tables, columns and indexes, then calls `cb`.
--- Multiple calls are allowed: the first does the work, all others attach
--- to it or pass straight through.
function Garage.EnsureSchema(cb)
    if ensured then return cb() end

    waiters[#waiters + 1] = cb
    if #waiters > 1 then return end

    local function finish()
        ensured = true
        for _, w in ipairs(waiters) do w() end
        waiters = {}
    end

    -- Wait until te_bridge named the vehicle table of the framework (at most 30 s), then make sure
    -- the `owner` column exists there (added on QBCore/Qbox). Only then does the safety net below
    -- start counting, otherwise the wait for te_bridge would count as a stall.
    VehicleDb.ready(function()
    -- Only from here may the safety net apply. Before, the clock counts
    -- against oxmysql connecting – on a slow DB the watchdog would otherwise
    -- have set `ensured` before this function even ran, and the later real
    -- call would have passed through silently without creating a single
    -- column.
    started = true
    progress()
    VehicleDb.ensureOwnerColumn(function()
    -- Every completed step reports progress, so the safety net below can
    -- tell a long but running migration from a real hang.
    progress()

    local realTable = vehicleTable()

    -- Tables first: without them the column check on them gives nothing.
    MySQL.query(IMPOUND_TABLE, {}, function()
      progress()
      MySQL.query(FAVOURITE_TABLE, {}, function()
        progress()
        runAll((function()
            local list = {}
            for i, sql in ipairs(HALL_TABLES) do
                list[i] = { label = ('hall table %d checked'):format(i), sql = sql }
            end
            return list
        end)(), function()
        readColumns(function(cols)
            progress()
            readIndexes(function(idx)
                progress()
                local todo = {}

                if next(cols.vehicles) == nil then
                    -- The vehicle table belongs to the framework, not to us. If it is missing, the
                    -- framework is not running properly – staying silent would be wrong.
                    Garage.Logger.Warn(('Table %s missing – is the framework running?'):format(realTable))
                end

                for _, c in ipairs(OWNED_COLUMNS) do
                    if next(cols.vehicles) ~= nil and not cols.vehicles[c.name] then
                        todo[#todo + 1] = {
                            label = realTable .. '.' .. c.name .. ' created',
                            sql = ('ALTER TABLE %s ADD COLUMN `%s` %s'):format(quoteName(realTable), c.name, c.ddl),
                        }
                    end
                end

                for _, c in ipairs(IMPOUND_COLUMNS) do
                    if not cols.impound_records[c.name] then
                        todo[#todo + 1] = {
                            label = 'impound_records.' .. c.name .. ' created',
                            sql = ('ALTER TABLE `impound_records` ADD COLUMN `%s` %s'):format(c.name, c.ddl),
                        }
                    end
                end

                local storedCol = quoteName(VehicleDb.schema().stored)
                for _, ix in ipairs(INDEXES) do
                    local have = idx['vehicles.' .. ix.name]
                    local tableThere = next(cols.vehicles) ~= nil
                    local skip = ix.ownerOnly and VehicleDb.ownerIsOwn()
                    if tableThere and not have and not skip then
                        todo[#todo + 1] = {
                            label = 'index ' .. ix.name .. ' created',
                            sql = ('CREATE INDEX `%s` ON %s %s'):format(ix.name, quoteName(realTable),
                                (ix.cols:gsub('{stored}', storedCol))),
                        }
                    end
                end

                if #todo == 0 then return migrateLegacyIds(finish) end

                Garage.Logger.Debug(('Schema: %d change(s) needed.'):format(#todo))
                runAll(todo, function(applied)
                    Garage.Logger.Debug(('Schema: %d of %d applied.'):format(applied, #todo))
                    migrateLegacyIds(finish)
                end)
            end)
        end)
        end)
      end)
    end)
    end)
    end)
end

-- Safety net: if a query gets no answer (missing permission, locked table),
-- oxmysql never calls the callback. Without this everything waiting for the
-- schema would hang forever. We then simply continue with what is there.
local STALL_MS = 30000

CreateThread(function()
    while true do
        Wait(2000)
        if ensured then return end

        if not started then
            -- Not started yet (MySQL.ready / VehicleDb.ready pending). Move
            -- the clock along, otherwise the deadline would run against
            -- connecting instead of the schema work.
            progress()

        -- Only release on a real standstill. An ALTER running two minutes on
        -- a large table is no hang – a callback that never comes (missing
        -- permission, locked table) is.
        elseif GetGameTimer() - lastProgress >= STALL_MS then
            Garage.Logger.Warn(('Schema check without progress for %ds – continuing without it.')
                :format(STALL_MS // 1000))
            ensured = true
            for _, w in ipairs(waiters) do w() end
            waiters = {}
            return
        end
    end
end)
