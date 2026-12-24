-- Tables of te_sellshop. The resource creates them itself at every start (server/store.lua); this file is the
-- reference for operators who prefer to create them by hand.

CREATE TABLE IF NOT EXISTS `te_sellshop_counters` (
    `character_id` VARCHAR(64)  NOT NULL,
    `merchant`     VARCHAR(64)  NOT NULL,
    `item`         VARCHAR(64)  NOT NULL DEFAULT '',
    `window_start` BIGINT       NOT NULL,
    `amount`       INT          NOT NULL DEFAULT 0,
    PRIMARY KEY (`character_id`, `merchant`, `item`, `window_start`),
    KEY `idx_te_sellshop_counters_window` (`window_start`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

CREATE TABLE IF NOT EXISTS `te_sellshop_sales` (
    `id`           BIGINT       NOT NULL AUTO_INCREMENT,
    `merchant`     VARCHAR(64)  NOT NULL,
    `character_id` VARCHAR(64)  NOT NULL,
    `account`      VARCHAR(16)  NOT NULL,
    `pieces`       INT          NOT NULL,
    `total`        BIGINT       NOT NULL,
    `items`        TEXT         NOT NULL,
    `created_at`   BIGINT       NOT NULL,
    PRIMARY KEY (`id`),
    KEY `idx_te_sellshop_sales_merchant` (`merchant`, `created_at`),
    KEY `idx_te_sellshop_sales_character` (`character_id`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;

CREATE TABLE IF NOT EXISTS `te_sellshop_pending` (
    `id`           BIGINT       NOT NULL AUTO_INCREMENT,
    `character_id` VARCHAR(64)  NOT NULL,
    `account`      VARCHAR(16)  NOT NULL,
    `amount`       BIGINT       NOT NULL,
    `reason`       VARCHAR(64)  NOT NULL,
    `claimed`      TINYINT(1)   NOT NULL DEFAULT 0,
    `created_at`   BIGINT       NOT NULL,
    PRIMARY KEY (`id`),
    KEY `idx_te_sellshop_pending_character` (`character_id`, `claimed`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;
