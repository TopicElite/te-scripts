local tables = {
    [[CREATE TABLE IF NOT EXISTS `te_phone_devices` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `owner` VARCHAR(100) NOT NULL,
        `number` VARCHAR(15) NOT NULL,
        `name` VARCHAR(50) NULL,
        `pin` VARCHAR(100) NULL,
        `settings` LONGTEXT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `last_seen` TIMESTAMP NULL,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_number` (`number`),
        KEY `idx_owner` (`owner`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_contacts` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `owner_number` VARCHAR(15) NOT NULL,
        `number` VARCHAR(15) NOT NULL,
        `firstname` VARCHAR(50) NOT NULL DEFAULT '',
        `lastname` VARCHAR(50) NULL,
        `avatar` VARCHAR(500) NULL,
        `email` VARCHAR(50) NULL,
        `address` VARCHAR(50) NULL,
        `favourite` TINYINT(1) NOT NULL DEFAULT 0,
        `ringtone` VARCHAR(24) NULL,
        `tone` VARCHAR(24) NULL,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_contact` (`owner_number`, `number`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_blocked` (
        `owner_number` VARCHAR(15) NOT NULL,
        `number` VARCHAR(15) NOT NULL,
        PRIMARY KEY (`owner_number`, `number`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_notifications` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `number` VARCHAR(15) NOT NULL,
        `app` VARCHAR(40) NOT NULL,
        `title` VARCHAR(60) NOT NULL,
        `body` VARCHAR(140) NOT NULL,
        `color` VARCHAR(9) NULL,
        `seen` TINYINT(1) NOT NULL DEFAULT 0,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`number`, `seen`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_calls` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `caller` VARCHAR(15) NOT NULL,
        `callee` VARCHAR(15) NOT NULL,
        `duration` INT NOT NULL DEFAULT 0,
        `answered` TINYINT(1) NOT NULL DEFAULT 0,
        `hidden` TINYINT(1) NOT NULL DEFAULT 0,
        `company` VARCHAR(600) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_caller` (`caller`, `id`),
        KEY `idx_callee` (`callee`, `id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_chats` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `is_group` TINYINT(1) NOT NULL DEFAULT 0,
        `name` VARCHAR(50) NULL,
        `photo` VARCHAR(500) NULL,
        `last_kind` VARCHAR(10) NOT NULL DEFAULT 'text',
        `last_text` VARCHAR(60) NOT NULL DEFAULT '',
        `last_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_last` (`last_at`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_chat_members` (
        `chat_id` INT UNSIGNED NOT NULL,
        `number` VARCHAR(15) NOT NULL,
        `is_owner` TINYINT(1) NOT NULL DEFAULT 0,
        `deleted` TINYINT(1) NOT NULL DEFAULT 0,
        `unread` INT NOT NULL DEFAULT 0,
        PRIMARY KEY (`chat_id`, `number`),
        KEY `idx_number` (`number`, `deleted`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_messages` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `chat_id` INT UNSIGNED NOT NULL,
        `sender` VARCHAR(15) NOT NULL,
        `kind` VARCHAR(10) NOT NULL DEFAULT 'text',
        `content` VARCHAR(1000) NULL,
        `data` TEXT NULL,
        `reply_to` INT UNSIGNED NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_chat` (`chat_id`, `id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_reactions` (
        `message_id` INT UNSIGNED NOT NULL,
        `number` VARCHAR(15) NOT NULL,
        `reaction` VARCHAR(16) NOT NULL,
        PRIMARY KEY (`message_id`, `number`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_places` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `number` VARCHAR(15) NOT NULL,
        `name` VARCHAR(50) NOT NULL,
        `x` FLOAT NOT NULL,
        `y` FLOAT NOT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`number`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_alarms` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `number` VARCHAR(15) NOT NULL,
        `hours` TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `minutes` TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `label` VARCHAR(50) NULL,
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`number`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_memos` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `number` VARCHAR(15) NOT NULL,
        `name` VARCHAR(50) NOT NULL,
        `link` VARCHAR(500) NOT NULL,
        `dur` SMALLINT UNSIGNED NOT NULL DEFAULT 1,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`number`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_meta` (
        `name` VARCHAR(32) NOT NULL,
        `value` VARCHAR(255) NULL,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`name`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_songs` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `number` VARCHAR(15) NOT NULL,
        `video` VARCHAR(11) NOT NULL,
        `title` VARCHAR(120) NOT NULL,
        `author` VARCHAR(80) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_song` (`number`, `video`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_services` (
        `job` VARCHAR(50) NOT NULL,
        `name` VARCHAR(60) NOT NULL,
        `icon` VARCHAR(300) NULL,
        `can_call` TINYINT(1) NOT NULL DEFAULT 1,
        `can_message` TINYINT(1) NOT NULL DEFAULT 1,
        `place` VARCHAR(60) NULL,
        `x` FLOAT NULL,
        `y` FLOAT NULL,
        `sort` INT NOT NULL DEFAULT 0,
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        PRIMARY KEY (`job`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_service_chats` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `number` VARCHAR(15) NOT NULL,
        `company` VARCHAR(50) NOT NULL,
        `last_text` VARCHAR(100) NOT NULL DEFAULT '',
        `last_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        UNIQUE KEY `uq_pair` (`number`, `company`),
        KEY `idx_company` (`company`, `last_at`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_service_messages` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `chat_id` INT UNSIGNED NOT NULL,
        `sender` VARCHAR(15) NOT NULL,
        `staff` TINYINT(1) NOT NULL DEFAULT 0,
        `content` VARCHAR(1000) NOT NULL,
        `x` FLOAT NULL,
        `y` FLOAT NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_chat` (`chat_id`, `id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_apps` (
        `id` VARCHAR(24) NOT NULL,
        `name` VARCHAR(24) NULL,
        `enabled` TINYINT(1) NOT NULL DEFAULT 1,
        `jobs` TEXT NULL,
        `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_app_list` (
        `id` VARCHAR(24) NOT NULL,
        `name` VARCHAR(40) NOT NULL,
        `resource` VARCHAR(64) NULL,
        `system` TINYINT(1) NOT NULL DEFAULT 0,
        `jobs` TEXT NULL,
        `active` TINYINT(1) NOT NULL DEFAULT 1,
        `seen_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_actions` (
        `id` INT NOT NULL AUTO_INCREMENT,
        `action` VARCHAR(16) NOT NULL,
        `owner` VARCHAR(60) NOT NULL,
        `value` VARCHAR(20) NULL,
        `state` VARCHAR(12) NOT NULL DEFAULT 'pending',
        `result` VARCHAR(160) NULL,
        `created_by` VARCHAR(80) NULL,
        `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        `done_at` TIMESTAMP NULL,
        PRIMARY KEY (`id`),
        KEY `idx_state` (`state`, `id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    -- photos and videos of a phone, also read by te_apps (gallery, chats, posts)
    [[CREATE TABLE IF NOT EXISTS `te_phone_photos` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `phone_number` VARCHAR(15) NOT NULL,
        `link` VARCHAR(500) NOT NULL,
        `is_video` TINYINT(1) NOT NULL DEFAULT 0,
        `is_favourite` TINYINT(1) NOT NULL DEFAULT 0,
        `metadata` VARCHAR(20) NULL,
        `timestamp` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`phone_number`, `is_video`, `id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_photo_albums` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `phone_number` VARCHAR(15) NOT NULL,
        `title` VARCHAR(50) NOT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_number` (`phone_number`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
    [[CREATE TABLE IF NOT EXISTS `te_phone_photo_album_photos` (
        `album_id` INT UNSIGNED NOT NULL,
        `photo_id` INT UNSIGNED NOT NULL,
        PRIMARY KEY (`album_id`, `photo_id`),
        KEY `idx_photo` (`photo_id`)
    ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci]],
}

-- Tables of te_phone, created on every start (nothing is migrated from other phone scripts).
DB = { ready = false }

-- A failed CREATE is printed with its table and leaves te_phone inactive (DB.Wait does not return).
MySQL.ready(function()
    if not TESchema.new():runStatements(tables) then return end
    DB.ready = true
end)

function DB.Wait()
    while not DB.ready do Wait(50) end
end
