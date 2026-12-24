-- Open crafting orders, one row per order of a character (waiting, running, done but not collected yet).
-- te_crafting runs this file at every start; collected and cancelled orders are deleted (the log goes through
-- te_bridge). started_at: epoch seconds while the clock runs, NULL while the order waits or pauses.
-- data: what the order needs later without the catalog (labels, consumed ingredients, workbench point).
CREATE TABLE IF NOT EXISTS te_crafting_orders (
    id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    character_id VARCHAR(64) NOT NULL,
    workbench VARCHAR(64) NOT NULL,
    recipe VARCHAR(64) NOT NULL,
    variant VARCHAR(64) NOT NULL,
    item VARCHAR(64) NOT NULL,
    per_run INT UNSIGNED NOT NULL,
    runs INT UNSIGNED NOT NULL,
    seconds INT UNSIGNED NOT NULL,
    chance DECIMAL(5,2) NOT NULL DEFAULT 100,
    background TINYINT(1) NOT NULL DEFAULT 0,
    status VARCHAR(10) NOT NULL DEFAULT 'waiting',
    remaining INT UNSIGNED NOT NULL,
    started_at BIGINT NULL,
    produced INT UNSIGNED NULL,
    failed INT UNSIGNED NOT NULL DEFAULT 0,
    collected INT UNSIGNED NOT NULL DEFAULT 0,
    data LONGTEXT NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (id),
    KEY idx_character (character_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin;
