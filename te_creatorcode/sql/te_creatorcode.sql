-- Reference only: server/schema.lua creates the same tables at every start.
-- Start over by hand (deletes all creator data):
-- DROP TABLE IF EXISTS te_creatorcode_rewards, te_creatorcode_pending, te_creatorcode_redemptions, te_creatorcode_codes;

CREATE TABLE IF NOT EXISTS te_creatorcode_codes (
    id INT AUTO_INCREMENT PRIMARY KEY,
    code VARCHAR(50) NOT NULL,
    twitch_name VARCHAR(100) NOT NULL DEFAULT '',
    discord_id VARCHAR(32) NOT NULL DEFAULT '',
    creator_discord VARCHAR(64) NOT NULL DEFAULT '',
    tier TINYINT NOT NULL DEFAULT 1,
    redeem_count INT DEFAULT 0,
    UNIQUE KEY uk_code (code),
    UNIQUE KEY uk_discord_id (discord_id),
    UNIQUE KEY uk_creator_discord (creator_discord)
);

CREATE TABLE IF NOT EXISTS te_creatorcode_redemptions (
    id INT AUTO_INCREMENT PRIMARY KEY,
    identifier VARCHAR(64) NOT NULL,
    code VARCHAR(50) NOT NULL,
    account VARCHAR(80) NULL,              -- license of the player; one redemption each (redeemPer = "account")
    redeemed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    KEY idx_code (code),
    KEY idx_identifier (identifier),
    UNIQUE KEY uk_account (account)
);

CREATE TABLE IF NOT EXISTS te_creatorcode_pending (
    id INT AUTO_INCREMENT PRIMARY KEY,
    creator_discord VARCHAR(64) NOT NULL DEFAULT '',
    reward_type VARCHAR(50) NOT NULL,      -- money | item | vehicle | coins
    reward_amount INT DEFAULT 0,
    reward_item VARCHAR(50) DEFAULT NULL,
    reward_count INT DEFAULT 0,
    claimed TINYINT(1) DEFAULT 0,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    KEY idx_creator (creator_discord, claimed)
);

-- Rewards per tier (items, vehicles, coins), edited in the panel. Money: te_economy.
CREATE TABLE IF NOT EXISTS te_creatorcode_rewards (
    id INT AUTO_INCREMENT PRIMARY KEY,
    tier TINYINT NOT NULL,
    recipient VARCHAR(16) NOT NULL,   -- player | creator
    kind VARCHAR(16) NOT NULL,        -- item | vehicle | coins
    name VARCHAR(64) NULL,            -- item name or vehicle model
    amount INT NOT NULL DEFAULT 1,
    sort INT NOT NULL DEFAULT 0,
    updated_by VARCHAR(120) NULL,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    KEY idx_tier (tier, recipient)
);
