-- Reputation with the broker, per character. Read once per character and server start, written on
-- every change.

Reputation = {}


-- identifier -> { points, delivered, failed, earned }
local cache = {}

local ready = false

CreateThread(function()
    -- A failed CREATE is printed with its table; reputation stays unavailable instead of failing per query.
    if not TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_carsteal_reputation` (
            `identifier` VARCHAR(60) NOT NULL,
            `points` INT NOT NULL DEFAULT 0,
            `delivered` INT NOT NULL DEFAULT 0,
            `failed` INT NOT NULL DEFAULT 0,
            `earned` BIGINT NOT NULL DEFAULT 0,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]] }) then return end

    ready = true
end)

function Reputation.Get(identifier)
    if cache[identifier] then return cache[identifier] end

    while not ready do Wait(100) end

    local row = MySQL.single.await(
        'SELECT `points`, `delivered`, `failed`, `earned` FROM `te_carsteal_reputation` WHERE `identifier` = ?',
        { identifier })

    local entry = {
        points    = row and tonumber(row.points) or 0,
        delivered = row and tonumber(row.delivered) or 0,
        failed    = row and tonumber(row.failed) or 0,
        earned    = row and tonumber(row.earned) or 0,
    }

    cache[identifier] = entry
    return entry
end

local function save(identifier, entry)
    MySQL.insert([[
        INSERT INTO `te_carsteal_reputation` (`identifier`, `points`, `delivered`, `failed`, `earned`)
        VALUES (?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE `points` = VALUES(`points`), `delivered` = VALUES(`delivered`),
            `failed` = VALUES(`failed`), `earned` = VALUES(`earned`)
    ]], { identifier, entry.points, entry.delivered, entry.failed, entry.earned })
end

--- Books a delivery. Returns the new reputation and whether a new tier was reached.
function Reputation.Delivered(identifier, points, paid)
    local entry = Reputation.Get(identifier)
    local before = Orders.Tier(entry.points)

    entry.points = entry.points + points
    entry.delivered = entry.delivered + 1
    entry.earned = entry.earned + paid
    save(identifier, entry)

    local after = Orders.Tier(entry.points)
    return entry.points, after > before
end

function Reputation.Failed(identifier)
    local entry = Reputation.Get(identifier)

    entry.points = math.max(0, entry.points - Config.Reputation.loss)
    entry.failed = entry.failed + 1
    save(identifier, entry)
end

--- What the UI shows about the own reputation.
function Reputation.Summary(identifier)
    local entry = Reputation.Get(identifier)
    local index, tier = Orders.Tier(entry.points)

    return {
        points    = entry.points,
        tier      = index,
        label     = tier.label,
        from      = tier.from,
        nextAt    = Orders.NextTier(entry.points),
        delivered = entry.delivered,
        failed    = entry.failed,
        earned    = entry.earned,
    }
end
