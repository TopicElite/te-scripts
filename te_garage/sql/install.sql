-- te_garage – schema (ESX, owned_vehicles)
--
-- You do NOT have to run this by hand: server/schema.lua creates the same
-- at resource start when it is missing, on ESX as well as on QBCore/Qbox
-- (player_vehicles, plus an own `owner` column there). This file is for
-- those who prefer to apply the schema beforehand, for example when the
-- database user of the resource may not ALTER. It covers ESX; on QBCore/Qbox
-- use `player_vehicles` and add `owner VARCHAR(64) NULL` as well.
--
-- Idempotent: can be run several times.
--
-- NOTE: `ADD COLUMN IF NOT EXISTS` and `CREATE INDEX IF NOT EXISTS` are
-- MariaDB only, MySQL 8 does not know them. On MySQL 8 drop the
-- IF NOT EXISTS parts and ignore errors about existing columns.
-- server/schema.lua goes through INFORMATION_SCHEMA and runs on both.

-- ---------------------------------------------------------------------
-- owned_vehicles (belongs to ESX, we only add columns)
-- ---------------------------------------------------------------------
ALTER TABLE `owned_vehicles`
    ADD COLUMN IF NOT EXISTS `garage_id`  VARCHAR(64)  NULL DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS `type`       VARCHAR(16)  NOT NULL DEFAULT 'car',
    ADD COLUMN IF NOT EXISTS `fuel`       INT          NOT NULL DEFAULT 100,
    ADD COLUMN IF NOT EXISTS `engine`     FLOAT        NOT NULL DEFAULT 1000.0,
    ADD COLUMN IF NOT EXISTS `body`       FLOAT        NOT NULL DEFAULT 1000.0,
    ADD COLUMN IF NOT EXISTS `nickname`   VARCHAR(64)  NULL DEFAULT NULL,
    -- Minimum grade for fleet vehicles (owner = 'job:<jobname>').
    -- Means nothing for personal vehicles, stays 0 there.
    ADD COLUMN IF NOT EXISTS `min_grade`  INT          NOT NULL DEFAULT 0;

-- Indexes for the most frequent queries (list per player/job/garage)
CREATE INDEX IF NOT EXISTS idx_owned_vehicles_owner   ON `owned_vehicles` (`owner`);
CREATE INDEX IF NOT EXISTS idx_owned_vehicles_garage  ON `owned_vehicles` (`garage_id`, `stored`);
CREATE INDEX IF NOT EXISTS idx_owned_vehicles_stored  ON `owned_vehicles` (`stored`);
-- Fleet list in the admin tab: all vehicles of a job, whatever their state
CREATE INDEX IF NOT EXISTS idx_owned_vehicles_fleet   ON `owned_vehicles` (`owner`, `stored`);

-- ---------------------------------------------------------------------
-- impound_records – our own table
--
-- Plate as primary key: a vehicle can only be impounded once at a time.
-- The row is deleted when the vehicle is released (by the player or an
-- officer).
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `impound_records` (
    `plate`         VARCHAR(8)   NOT NULL,
    `reason`        VARCHAR(255) NOT NULL,
    `impounded_by`  VARCHAR(64)  NULL DEFAULT NULL,    -- character id of the officer
    `impounded_at`  DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `release_at`    DATETIME     NULL DEFAULT NULL,    -- when it can be picked up (NULL if permanent)
    `permanent`     TINYINT(1)   NOT NULL DEFAULT 0,
    `released`      TINYINT(1)   NOT NULL DEFAULT 0,   -- only for permanent: an officer released it
    `released_by`   VARCHAR(64)  NULL DEFAULT NULL,
    `released_at`   DATETIME     NULL DEFAULT NULL,
    `fee`           INT          NULL DEFAULT NULL,    -- fee set by the officer; NULL = Config.ImpoundFee[type]
    `garage_id`     VARCHAR(64)  NULL DEFAULT NULL,    -- impound lot the officer sent it to; NULL = any lot
    PRIMARY KEY (`plate`),
    INDEX `idx_impound_release_at` (`release_at`),
    INDEX `idx_impound_permanent`  (`permanent`, `released`)
);

-- For installations that created the table before these two columns.
ALTER TABLE `impound_records`
    ADD COLUMN IF NOT EXISTS `fee`       INT         NULL DEFAULT NULL,
    ADD COLUMN IF NOT EXISTS `garage_id` VARCHAR(64) NULL DEFAULT NULL;

-- ---------------------------------------------------------------------
-- te_garage_favourites – personal favourites
--
-- Per player, not per vehicle: when an officer marks "Patrol 01", the
-- colleagues do not see it. Only affects the sorting of the own view.
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS `te_garage_favourites` (
    `owner` VARCHAR(46) NOT NULL,
    `plate` VARCHAR(12) NOT NULL,
    PRIMARY KEY (`owner`, `plate`),
    INDEX `idx_fav_plate` (`plate`)
);
