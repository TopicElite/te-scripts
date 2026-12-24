local APP = 'games'
local GAMES = {
    snake = 5000, pairs = 2400, bricks = 200000, code = 1000,
    mines = 2500, echo = 2000, slide = 3000, aim = 15000, dodge = 100000, four = 1000,
}

MySQL.ready(function()
    TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_tablet_scores` (
            `identifier` VARCHAR(64) NOT NULL,
            `game` VARCHAR(16) NOT NULL,
            `score` INT UNSIGNED NOT NULL DEFAULT 0,
            `name` VARCHAR(60) NOT NULL DEFAULT '',
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`, `game`),
            KEY `idx_top` (`game`, `score`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]] })
end)

local function board(identifier)
    local best = {}
    for _, row in ipairs(MySQL.query.await('SELECT `game`, `score` FROM `te_tablet_scores` WHERE `identifier` = ?', { identifier }) or {}) do
        best[row.game] = row.score
    end
    local out = {}
    for game in pairs(GAMES) do
        local rows = MySQL.query.await(
            'SELECT `identifier`, `name`, `score` FROM `te_tablet_scores` WHERE `game` = ? AND `score` > 0 ORDER BY `score` DESC, `updated_at` LIMIT 5',
            { game }) or {}
        local top = {}
        for i, row in ipairs(rows) do
            top[i] = { name = row.name, score = row.score, me = row.identifier == identifier }
        end
        out[game] = {
            best = best[game] or 0,
            top = top,
        }
    end
    return out
end

Tablet.Apps[APP] = {
    scores = function(src, xPlayer)
        return { ok = true, data = board(xPlayer.identifier) }
    end,

    submit = function(src, xPlayer, a)
        local limit = type(a.game) == 'string' and GAMES[a.game]
        local score = tonumber(a.score)
        if not limit or not score then return { ok = false, reason = 'error' } end
        score = math.floor(score)
        if score < 0 or score > limit then return { ok = false, reason = 'error' } end
        if not Social.Rate(src, 'games:submit', 3000) then return { ok = false, reason = 'busy' } end

        if score > 0 then
            MySQL.query.await([[
                INSERT INTO `te_tablet_scores` (`identifier`, `game`, `score`, `name`) VALUES (?, ?, ?, ?)
                ON DUPLICATE KEY UPDATE `name` = VALUES(`name`), `score` = GREATEST(`score`, VALUES(`score`))
            ]], { xPlayer.identifier, a.game, score, tostring(xPlayer.getName() or ''):sub(1, 60) })
        end
        return { ok = true, data = board(xPlayer.identifier) }
    end,
}
