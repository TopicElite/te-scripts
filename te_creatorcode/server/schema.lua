-- Tables, created at every start (CREATE TABLE IF NOT EXISTS). The TE Admin Panel (module "creator-codes")
-- writes te_creatorcode_codes and te_creatorcode_rewards; this resource reads both fresh at every redemption.
-- te_creatorcode_rewards is filled from Config.seedRewards only when it is created, so rewards the panel
-- deleted do not come back after a restart.

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS te_creatorcode_codes (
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
    )]],
    [[CREATE TABLE IF NOT EXISTS te_creatorcode_redemptions (
        id INT AUTO_INCREMENT PRIMARY KEY,
        identifier VARCHAR(64) NOT NULL,
        code VARCHAR(50) NOT NULL,
        account VARCHAR(80) NULL,
        redeemed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        KEY idx_code (code),
        KEY idx_identifier (identifier),
        UNIQUE KEY uk_account (account)
    )]],
    [[CREATE TABLE IF NOT EXISTS te_creatorcode_pending (
        id INT AUTO_INCREMENT PRIMARY KEY,
        creator_discord VARCHAR(64) NOT NULL DEFAULT '',
        reward_type VARCHAR(50) NOT NULL,
        reward_amount INT DEFAULT 0,
        reward_item VARCHAR(50) DEFAULT NULL,
        reward_count INT DEFAULT 0,
        claimed TINYINT(1) DEFAULT 0,
        created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
        KEY idx_creator (creator_discord, claimed)
    )]],
}

local REWARDS = [[CREATE TABLE IF NOT EXISTS te_creatorcode_rewards (
    id INT AUTO_INCREMENT PRIMARY KEY,
    tier TINYINT NOT NULL,
    recipient VARCHAR(16) NOT NULL,
    kind VARCHAR(16) NOT NULL,
    name VARCHAR(64) NULL,
    amount INT NOT NULL DEFAULT 1,
    sort INT NOT NULL DEFAULT 0,
    updated_by VARCHAR(120) NULL,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    KEY idx_tier (tier, recipient)
)]]

local function tableExists(name)
    return (tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM INFORMATION_SCHEMA.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?
    ]], { name })) or 0) > 0
end

--- Tables from before the limit per player lack the column; their rows stay without an account.
local function ensureAccount()
    local present = tonumber(MySQL.scalar.await([[
        SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'te_creatorcode_redemptions' AND COLUMN_NAME = 'account'
    ]])) or 0
    if present > 0 then return end
    MySQL.query.await('ALTER TABLE te_creatorcode_redemptions ADD COLUMN account VARCHAR(80) NULL,'
        .. ' ADD UNIQUE KEY uk_account (account)')
end

--- The items of the inventory; it may start after this resource. nil when it does not tell.
local function catalog()
    for _ = 1, 30 do
        local ok, items = pcall(function() return exports.te_bridge:getItems() end)
        if ok and type(items) == 'table' and next(items) then return items end
        Wait(1000)
    end
    return nil
end

--- The first name of a list the inventory knows, else the first one.
local function pickName(name, items)
    if type(name) ~= 'table' then return name end
    for _, candidate in ipairs(name) do
        if items and (items[candidate] or items[tostring(candidate):lower()]) then return candidate end
    end
    return name[1]
end

--- A reward nobody can receive is noticed here and not by the first player.
local function warnUnknownItems(items)
    if not items then return end
    for _, row in ipairs(MySQL.query.await("SELECT DISTINCT name FROM te_creatorcode_rewards WHERE kind = 'item'") or {}) do
        if row.name and not (items[row.name] or items[row.name:lower()]) then
            print(('^3[te_creatorcode] the reward item "%s" does not exist in your inventory; change it in the panel or in te_creatorcode_rewards^0'):format(row.name))
        end
    end
end

local function ensureRewards()
    local existed = tableExists('te_creatorcode_rewards')
    MySQL.query.await(REWARDS)
    if existed then return end

    local n, items = 0, catalog()
    for tier, parts in pairs(Config.seedRewards or {}) do
        for recipient, list in pairs(parts) do
            for i, r in ipairs(list) do
                MySQL.insert.await(
                    'INSERT INTO te_creatorcode_rewards (tier, recipient, kind, name, amount, sort, updated_by) VALUES (?, ?, ?, ?, ?, ?, ?)',
                    { tonumber(tier), recipient, r.kind, pickName(r.name, items), r.amount or 1, i, 'config' }
                )
                n = n + 1
            end
        end
    end
    print(('[te_creatorcode] table te_creatorcode_rewards created, %d reward(s) taken from the config.'):format(n))
end

MySQL.ready(function()
    local ok, err = pcall(function()
        for _, sql in ipairs(TABLES) do MySQL.query.await(sql) end
        ensureAccount()
        ensureRewards()
        warnUnknownItems(catalog())
    end)
    if not ok then
        print(('^1[te_creatorcode] creating the tables failed: %s^0'):format(tostring(err)))
    end
end)
