-- te_housing - tables for a fresh install. Usually nobody needs this file: the resource creates missing tables and
-- columns at start (server/house/main.lua, DB.Migrate). It is here to read.

CREATE TABLE IF NOT EXISTS `te_housing_all_houses` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `house_id` varchar(50) NOT NULL,
  `interior_id` varchar(50) DEFAULT NULL,
  `shell_spawn` varchar(255) DEFAULT NULL,
  `shell_rot` varchar(255) DEFAULT NULL,
  `door` varchar(255) DEFAULT NULL,
  `wardrobe` varchar(255) DEFAULT NULL,
  `menu` varchar(255) DEFAULT NULL,
  `robbery` text DEFAULT NULL,
  `risk` varchar(50) NOT NULL,
  `image` varchar(255) NOT NULL,
  `enter` longtext DEFAULT '[]',
  `garage` longtext DEFAULT '[]',
  `plant` varchar(255) DEFAULT NULL,
  `power` varchar(255) DEFAULT NULL,
  `damage` text DEFAULT NULL,
  `points_checked` tinyint(1) NOT NULL DEFAULT 0,
  `street` varchar(120) DEFAULT NULL,
  `postal` varchar(10) DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `house_id` (`house_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_owned_houses` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `house_id` varchar(50) NOT NULL,
  `owner` varchar(60) NOT NULL,
  `ownerName` varchar(100) DEFAULT 'Unbekannt',
  `sellerName` varchar(100) NOT NULL DEFAULT 'Unbekannt',
  `interiorId` varchar(50) DEFAULT 'default',
  `keys` longtext DEFAULT '[]',
  `locked` tinyint(1) DEFAULT 1,
  `posts` longtext DEFAULT '[]',
  `warehousedata` longtext DEFAULT '[]',
  `warehouse` varchar(60) NOT NULL DEFAULT 'default',
  `slots` int(11) NOT NULL DEFAULT 10,
  `settings` longtext DEFAULT '[]',
  `alarm` tinyint(3) unsigned NOT NULL DEFAULT 0,
  `type` varchar(50) NOT NULL DEFAULT 'bought',
  `rent_price` int(11) NOT NULL DEFAULT 1000,
  `rent_date` bigint(20) DEFAULT NULL,
  `rent_end` bigint(20) DEFAULT NULL,
  `kaution` int(11) NOT NULL DEFAULT 1000,
  -- Upkeep state as JSON, see server/upkeep/upkeep.lua
  `upkeep` longtext DEFAULT NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `house_id` (`house_id`),
  KEY `idx_owner` (`owner`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_inside` (
  `identifier` varchar(60) NOT NULL,
  `house_id` varchar(50) NOT NULL,
  PRIMARY KEY (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_robberies` (
  `house_id` varchar(50) NOT NULL,
  `last_robbed` bigint(20) NOT NULL DEFAULT 0,
  PRIMARY KEY (`house_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_agent_deals` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `agent_identifier` varchar(60) DEFAULT NULL,
  `agent_name` varchar(100) DEFAULT 'Unbekannt',
  `house_id` varchar(50) NOT NULL,
  `deal_type` varchar(20) NOT NULL DEFAULT 'bought',
  `amount` bigint(20) NOT NULL DEFAULT 0,
  `provision` bigint(20) NOT NULL DEFAULT 0,
  `created_at` bigint(20) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_agent` (`agent_identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_log` (
  `id` bigint(20) NOT NULL AUTO_INCREMENT,
  `house_id` varchar(50) NOT NULL,
  `created_at` bigint(20) NOT NULL DEFAULT 0,
  `kind` varchar(32) NOT NULL,
  `name` varchar(100) DEFAULT NULL,
  `data` text DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_house_time` (`house_id`,`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

-- te_housing_owned_houses also has `spots` longtext DEFAULT NULL and
-- `contract_start` bigint(20) DEFAULT NULL; the resource adds missing columns on start.

-- Stash contents saved on move-out (Housing.Delete).
CREATE TABLE IF NOT EXISTS `te_housing_stash_backup` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `name` varchar(100) NOT NULL,
  `data` longtext DEFAULT NULL,
  `saved_at` bigint(20) NOT NULL DEFAULT 0,
  `house_id` varchar(50) DEFAULT NULL,
  `owner` varchar(60) DEFAULT NULL,
  `owner_name` varchar(100) DEFAULT NULL,
  `reason` varchar(32) DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_house` (`house_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_props` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `house_id` varchar(50) NOT NULL,
  `model` varchar(64) NOT NULL,
  `state` varchar(10) NOT NULL DEFAULT 'stored',
  `area` tinyint(4) NOT NULL DEFAULT 0,
  `x` double NOT NULL DEFAULT 0,
  `y` double NOT NULL DEFAULT 0,
  `z` double NOT NULL DEFAULT 0,
  `rx` float NOT NULL DEFAULT 0,
  `ry` float NOT NULL DEFAULT 0,
  `rz` float NOT NULL DEFAULT 0,
  `created_at` bigint(20) NOT NULL DEFAULT 0,
  `watered` bigint(20) NOT NULL DEFAULT 0,
  `off` tinyint(1) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_house` (`house_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_shells` (
  `shell` varchar(64) NOT NULL,
  `points` longtext DEFAULT NULL,
  PRIMARY KEY (`shell`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;

CREATE TABLE IF NOT EXISTS `te_housing_traces` (
  `id` int(11) NOT NULL AUTO_INCREMENT,
  `house_id` varchar(50) NOT NULL,
  `created_at` bigint(20) NOT NULL DEFAULT 0,
  `data` text DEFAULT NULL,
  PRIMARY KEY (`id`),
  KEY `idx_house_time` (`house_id`,`created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
