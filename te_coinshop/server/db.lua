-- Tables of the coin shop, created at every start (CREATE TABLE IF NOT EXISTS). The panel module
-- "coinshop" reads and writes the same tables.

DB = {}

local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_meta` (
        `k` VARCHAR(40) NOT NULL,
        `v` VARCHAR(255) NOT NULL,
        PRIMARY KEY (`k`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_accounts` (
        `identifier` VARCHAR(64) NOT NULL,
        `coins` INT NOT NULL DEFAULT 0,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`identifier`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_ledger` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `identifier` VARCHAR(64) NOT NULL,
        `delta` INT NOT NULL,
        `balance` INT NOT NULL,
        `reason` VARCHAR(24) NOT NULL,
        `ref` VARCHAR(120) DEFAULT NULL,
        `actor` VARCHAR(120) DEFAULT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `identifier` (`identifier`, `id`),
        KEY `reason` (`reason`, `created_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_codes` (
        `code` VARCHAR(60) NOT NULL,
        `coins` INT NOT NULL,
        `uses` INT NOT NULL DEFAULT 1,
        `note` VARCHAR(120) DEFAULT NULL,
        `created_by` VARCHAR(120) DEFAULT NULL,
        `expires_at` DATETIME DEFAULT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`code`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_redeemed` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `code` VARCHAR(60) NOT NULL,
        `identifier` VARCHAR(64) NOT NULL,
        `coins` INT NOT NULL,
        `source` VARCHAR(12) NOT NULL,
        `unique_key` VARCHAR(140) NOT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `unique_key` (`unique_key`),
        KEY `code` (`code`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_packages` (
        `id` BIGINT NOT NULL,
        `label` VARCHAR(80) NOT NULL,
        `coins` INT NOT NULL,
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        PRIMARY KEY (`id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_categories` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `label` VARCHAR(40) NOT NULL,
        `sort` INT NOT NULL DEFAULT 0,
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        `publish_at` DATETIME DEFAULT NULL,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_releases` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `code` VARCHAR(60) NOT NULL,
        `reason` VARCHAR(120) NOT NULL,
        `actor` VARCHAR(120) NOT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `code` (`code`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_settings` (
        `k` VARCHAR(40) NOT NULL,
        `v` VARCHAR(255) NOT NULL,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`k`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_actions` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `action` VARCHAR(16) NOT NULL,
        `identifier` VARCHAR(64) DEFAULT NULL,
        `amount` INT DEFAULT NULL,
        `note` VARCHAR(120) DEFAULT NULL,
        `actor` VARCHAR(120) NOT NULL,
        `status` VARCHAR(8) NOT NULL DEFAULT 'pending',
        `result` VARCHAR(255) DEFAULT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `done_at` TIMESTAMP NULL DEFAULT NULL,
        PRIMARY KEY (`id`),
        KEY `status` (`status`, `id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
    [[CREATE TABLE IF NOT EXISTS `te_coinshop_items` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `category_id` INT NOT NULL,
        `model` VARCHAR(40) NOT NULL,
        `label` VARCHAR(80) NOT NULL,
        `vtype` VARCHAR(12) NOT NULL DEFAULT 'car',
        `price` INT NOT NULL,
        `discount` INT NOT NULL DEFAULT 0,
        `discount_until` DATETIME DEFAULT NULL,
        `stock` INT NOT NULL DEFAULT -1,
        `image` VARCHAR(255) DEFAULT NULL,
        `storage` INT NOT NULL DEFAULT 0,
        `testdrive` TINYINT(1) NOT NULL DEFAULT 1,
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        `publish_at` DATETIME DEFAULT NULL,
        `sort` INT NOT NULL DEFAULT 0,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `category_id` (`category_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

function DB.Meta(k)
    return MySQL.scalar.await('SELECT `v` FROM `te_coinshop_meta` WHERE `k` = ?', { k })
end

function DB.SetMeta(k, v)
    MySQL.query.await('INSERT INTO `te_coinshop_meta` (`k`, `v`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `v` = VALUES(`v`)', { k, tostring(v) })
end

DB.Ready = false

MySQL.ready(function()
    -- A failed CREATE is printed with its table; the shop then never reports ready.
    if not TESchema.new():runStatements(SCHEMA) then return end
    CoinshopSeed.run()
    DB.Ready = true
    TriggerEvent('te_coinshop:ready')
end)
