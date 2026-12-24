-- Tables of te_banking, created at the start. Accounts are referenced by their id everywhere, never by the
-- account number: changing a number touches one row. Times are epoch seconds (UTC), amounts whole numbers.

local SCHEMA = {
    [[CREATE TABLE IF NOT EXISTS `te_banking_accounts` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `iban` VARCHAR(34) NOT NULL,
        `kind` VARCHAR(16) NOT NULL,
        `label` VARCHAR(64) NOT NULL,
        `owner` VARCHAR(64) NULL,
        `personal_of` VARCHAR(64) NULL,
        `job` VARCHAR(64) NULL,
        `balance` BIGINT NOT NULL DEFAULT 0,
        `score` INT NOT NULL DEFAULT 500,
        `deposit_bonus_at` BIGINT NULL,
        `pin_hash` CHAR(64) NULL,
        `pin_salt` VARCHAR(16) NULL,
        `pin_first` VARCHAR(4) NULL,
        `pin_failures` INT NOT NULL DEFAULT 0,
        `pin_locked_until` BIGINT NULL,
        `card` TINYINT NOT NULL DEFAULT 0,
        `closed_at` BIGINT NULL,
        `created_at` BIGINT NOT NULL,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_te_banking_iban` (`iban`),
        UNIQUE KEY `uq_te_banking_personal` (`personal_of`),
        UNIQUE KEY `uq_te_banking_job` (`job`),
        KEY `idx_te_banking_owner` (`owner`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `te_banking_members` (
        `account_id` INT UNSIGNED NOT NULL,
        `character_id` VARCHAR(64) NOT NULL,
        `name` VARCHAR(64) NULL,
        `role` VARCHAR(16) NOT NULL DEFAULT 'member',
        `joined_at` BIGINT NOT NULL,
        PRIMARY KEY (`account_id`, `character_id`),
        KEY `idx_te_banking_member` (`character_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `te_banking_bookings` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `from_account` INT UNSIGNED NULL,
        `to_account` INT UNSIGNED NULL,
        `amount` BIGINT NOT NULL,
        `kind` VARCHAR(16) NOT NULL,
        `reason` VARCHAR(128) NULL,
        `counterpart` VARCHAR(64) NULL,
        `from_balance` BIGINT NULL,
        `to_balance` BIGINT NULL,
        `actor` VARCHAR(64) NULL,
        `created_at` BIGINT NOT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_te_banking_from` (`from_account`, `id`),
        KEY `idx_te_banking_to` (`to_account`, `id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `te_banking_invoices` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `issuer_account` INT UNSIGNED NOT NULL,
        `recipient_account` INT UNSIGNED NOT NULL,
        `issuer_character` VARCHAR(64) NULL,
        `issuer_job` VARCHAR(64) NULL,
        `amount` BIGINT NOT NULL,
        `open_amount` BIGINT NOT NULL,
        `reason` VARCHAR(128) NULL,
        `due_at` BIGINT NOT NULL,
        `status` VARCHAR(16) NOT NULL DEFAULT 'open',
        `locked` TINYINT NOT NULL DEFAULT 0,
        `no_collect` TINYINT NOT NULL DEFAULT 0,
        `penalty_day` INT NULL,
        `created_at` BIGINT NOT NULL,
        `settled_at` BIGINT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_te_banking_inv_recipient` (`recipient_account`, `status`),
        KEY `idx_te_banking_inv_issuer` (`issuer_account`, `status`),
        KEY `idx_te_banking_inv_due` (`status`, `due_at`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `te_banking_orders` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `from_account` INT UNSIGNED NOT NULL,
        `to_account` INT UNSIGNED NOT NULL,
        `amount` BIGINT NOT NULL,
        `label` VARCHAR(64) NOT NULL,
        `interval_days` INT NOT NULL,
        `next_at` BIGINT NOT NULL,
        `active` TINYINT NOT NULL DEFAULT 1,
        `failures` INT NOT NULL DEFAULT 0,
        `created_by` VARCHAR(64) NULL,
        `created_at` BIGINT NOT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_te_banking_orders_due` (`active`, `next_at`),
        KEY `idx_te_banking_orders_from` (`from_account`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `te_banking_garnish_queue` (
        `invoice_id` INT UNSIGNED NOT NULL,
        `debtor` VARCHAR(64) NOT NULL,
        `mode` VARCHAR(16) NOT NULL,
        `protected` BIGINT NOT NULL DEFAULT 0,
        `wanted` BIGINT NOT NULL DEFAULT 0,
        `officer` VARCHAR(64) NULL,
        `officer_name` VARCHAR(64) NULL,
        `created_at` BIGINT NOT NULL,
        PRIMARY KEY (`invoice_id`),
        KEY `idx_te_banking_garnish_debtor` (`debtor`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],

    [[CREATE TABLE IF NOT EXISTS `te_banking_credit_queue` (
        `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
        `character_id` VARCHAR(64) NOT NULL,
        `amount` BIGINT NOT NULL,
        `reason` VARCHAR(128) NULL,
        `booking_id` BIGINT UNSIGNED NULL,
        `created_at` BIGINT NOT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_te_banking_credit_char` (`character_id`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]],
}

CreateThread(function()
    local schema = TESchema.new({ error = Log.error, warn = Log.warn, info = Log.info })
    if not schema:runStatements(SCHEMA) then return end
    Bank.ready = true
    TriggerEvent("te_banking:ready")
end)
