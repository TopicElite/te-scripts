-- Own tables of te_sellshop in the game database (created at every start, sql/te_sellshop.sql is the reference):
--   te_sellshop_counters  pieces sold per character, merchant, item ('' = whole merchant) and limit window
--   te_sellshop_sales     one row per sale, for statistics (merchant, character, total, items as JSON)
--   te_sellshop_pending   money the shop owes a character (a payout or a refund failed); paid at the next login
-- Counters are read once per character and merchant, then kept in memory; writes happen per sale only.

SellshopStore = { ready = false }

local TABLES = {
    [[CREATE TABLE IF NOT EXISTS `te_sellshop_counters` (
        `character_id` VARCHAR(64)  NOT NULL,
        `merchant`     VARCHAR(64)  NOT NULL,
        `item`         VARCHAR(64)  NOT NULL DEFAULT '',
        `window_start` BIGINT       NOT NULL,
        `amount`       INT          NOT NULL DEFAULT 0,
        PRIMARY KEY (`character_id`, `merchant`, `item`, `window_start`),
        KEY `idx_te_sellshop_counters_window` (`window_start`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin]],
    [[CREATE TABLE IF NOT EXISTS `te_sellshop_sales` (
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
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin]],
    [[CREATE TABLE IF NOT EXISTS `te_sellshop_pending` (
        `id`           BIGINT       NOT NULL AUTO_INCREMENT,
        `character_id` VARCHAR(64)  NOT NULL,
        `account`      VARCHAR(16)  NOT NULL,
        `amount`       BIGINT       NOT NULL,
        `reason`       VARCHAR(64)  NOT NULL,
        `claimed`      TINYINT(1)   NOT NULL DEFAULT 0,
        `created_at`   BIGINT       NOT NULL,
        PRIMARY KEY (`id`),
        KEY `idx_te_sellshop_pending_character` (`character_id`, `claimed`)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin]],
}

-- counters[characterId][merchant] = { loaded = true, [item .. "|" .. windowStart] = amount }
local counters = {}

local function key(item, windowStart) return (item or "") .. "|" .. tostring(windowStart) end

--- Loads the counters of a character at a merchant once (current windows only).
function SellshopStore.loadCounters(characterId, merchant)
    counters[characterId] = counters[characterId] or {}
    local cache = counters[characterId][merchant]
    if cache and not (cache.partial and SellshopStore.ready) then return cache end
    if not SellshopStore.ready then
        -- counts in memory until the database answers, then the stored sales are added
        cache = { partial = true }
        counters[characterId][merchant] = cache
        return cache
    end
    cache = {}
    local since = SellshopRules.windowStart("week", os.time())
    local rows = MySQL.query.await(
        "SELECT `item`, `window_start`, `amount` FROM `te_sellshop_counters` WHERE `character_id` = ? AND `merchant` = ? AND `window_start` >= ?",
        { characterId, merchant, since }) or {}
    for _, row in ipairs(rows) do cache[key(row.item, row.window_start)] = tonumber(row.amount) or 0 end
    -- a second request may have loaded and counted meanwhile
    counters[characterId] = counters[characterId] or {}
    local present = counters[characterId][merchant]
    if present and not present.partial then return present end
    for k, amount in pairs(present or {}) do
        if k ~= "partial" then cache[k] = (cache[k] or 0) + amount end
    end
    counters[characterId][merchant] = cache
    return cache
end

--- Pieces left under a limit for a character (nil without a limit). item = nil for the merchant limit.
function SellshopStore.left(characterId, merchant, item, limit)
    if not limit then return nil end
    local cache = SellshopStore.loadCounters(characterId, merchant)
    local used = cache[key(item, SellshopRules.windowStart(limit.period, os.time()))] or 0
    return math.max(0, limit.amount - used)
end

--- Counts sold pieces against a limit (memory at once, database in the background).
function SellshopStore.count(characterId, merchant, item, limit, pieces)
    if not limit or pieces <= 0 then return end
    local cache = SellshopStore.loadCounters(characterId, merchant)
    local windowStart = SellshopRules.windowStart(limit.period, os.time())
    local k = key(item, windowStart)
    cache[k] = (cache[k] or 0) + pieces
    if not SellshopStore.ready then return end
    MySQL.insert(
        "INSERT INTO `te_sellshop_counters` (`character_id`, `merchant`, `item`, `window_start`, `amount`) VALUES (?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE `amount` = `amount` + VALUES(`amount`)",
        { characterId, merchant, item or "", windowStart, pieces })
end

function SellshopStore.forget(characterId)
    if characterId then counters[characterId] = nil end
end

function SellshopStore.recordSale(characterId, merchant, account, plan)
    if not SellshopStore.ready then return end
    local items = {}
    for _, line in ipairs(plan.lines) do items[#items + 1] = { item = line.item, count = line.count, total = line.total } end
    MySQL.insert(
        "INSERT INTO `te_sellshop_sales` (`merchant`, `character_id`, `account`, `pieces`, `total`, `items`, `created_at`) VALUES (?, ?, ?, ?, ?, ?, ?)",
        { merchant, characterId, account, plan.count, plan.total, json.encode(items), os.time() })
end

--- Puts money the shop owes into the queue. Returns true when it is stored.
function SellshopStore.owe(characterId, account, amount, reason)
    if amount <= 0 then return true end
    if not SellshopStore.ready then return false end
    local id = MySQL.insert.await(
        "INSERT INTO `te_sellshop_pending` (`character_id`, `account`, `amount`, `reason`, `created_at`) VALUES (?, ?, ?, ?, ?)",
        { characterId, account, amount, reason, os.time() })
    return id ~= nil
end

--- Pays what the queue holds for a character. Each row is claimed first (only one server thread can), then paid;
--- a failed payment puts it back. A row still claimed after a crash may have been paid, so it is never paid again on
--- its own.
function SellshopStore.payOwed(src, characterId, pay)
    if not SellshopStore.ready then return 0 end
    local rows = MySQL.query.await(
        "SELECT `id`, `account`, `amount` FROM `te_sellshop_pending` WHERE `character_id` = ? AND `claimed` = 0",
        { characterId }) or {}
    local paid = 0
    for _, row in ipairs(rows) do
        local claimed = MySQL.update.await("UPDATE `te_sellshop_pending` SET `claimed` = 1 WHERE `id` = ? AND `claimed` = 0", { row.id })
        if claimed == 1 then
            if pay(src, row.account, tonumber(row.amount) or 0) then
                MySQL.update.await("DELETE FROM `te_sellshop_pending` WHERE `id` = ?", { row.id })
                paid = paid + (tonumber(row.amount) or 0)
            else
                MySQL.update.await("UPDATE `te_sellshop_pending` SET `claimed` = 0 WHERE `id` = ?", { row.id })
            end
        end
    end
    return paid
end

CreateThread(function()
    if not TESchema.new():runStatements(TABLES) then return end
    local unclear = tonumber(MySQL.scalar.await("SELECT COUNT(*) FROM `te_sellshop_pending` WHERE `claimed` = 1")) or 0
    if unclear > 0 then
        print(("^3[te_sellshop] %d owed payment(s) were interrupted by a stop and may have been paid already: check the rows with claimed = 1 in te_sellshop_pending, claimed = 0 pays them at the next login^0"):format(unclear))
    end
    MySQL.update.await("DELETE FROM `te_sellshop_counters` WHERE `window_start` < ?",
        { SellshopRules.windowStart("week", os.time()) - SellshopRules.PERIODS.week })
    SellshopStore.ready = true
    TriggerEvent("te_sellshop:storeReady")
end)
