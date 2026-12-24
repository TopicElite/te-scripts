-- Logins of the tablet's own apps (online banking), kept in `te_tablet_sessions`: one row per login (token).
-- `active` marks the account the app opens with; dropping it makes the newest other login the active one.
-- The same layout as the sessions of te_apps.
Sessions = {}
local ready = false

MySQL.ready(function()
    -- A failed CREATE is printed with its table; the logins then stay unavailable.
    if not TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_tablet_sessions` (
            `token` CHAR(48) NOT NULL,
            `identifier` VARCHAR(64) NOT NULL,
            `app` VARCHAR(16) NOT NULL,
            `account` VARCHAR(100) NOT NULL,
            `stamp` VARCHAR(64) NOT NULL DEFAULT '',
            `active` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`token`),
            KEY `idx_owner` (`identifier`, `app`, `account`)
        ) DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]] }) then return end
    ready = true
end)

local CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'

local function newToken()
    local out = {}
    for i = 1, 48 do
        local at = math.random(1, #CHARS)
        out[i] = CHARS:sub(at, at)
    end
    return table.concat(out)
end

local function validToken(token)
    return type(token) == 'string' and #token == 48 and not token:find('[^%w]')
end

-- parallel: how many logins of the same account may exist at once (default 1, older ones are dropped)
function Sessions.Create(identifier, app, account, stamp, parallel)
    while not ready do Wait(50) end
    local token = newToken()
    if parallel and parallel > 1 then
        local rows = MySQL.query.await(
            'SELECT `token` FROM `te_tablet_sessions` WHERE `identifier` = ? AND `app` = ? AND `account` = ? ORDER BY `created_at` DESC, `token`',
            { identifier, app, account }) or {}
        for i = parallel, #rows do
            MySQL.update.await('DELETE FROM `te_tablet_sessions` WHERE `token` = ?', { rows[i].token })
        end
    else
        MySQL.update.await('DELETE FROM `te_tablet_sessions` WHERE `identifier` = ? AND `app` = ? AND `account` = ?', { identifier, app, account })
    end
    MySQL.insert.await('INSERT INTO `te_tablet_sessions` (`token`, `identifier`, `app`, `account`, `stamp`) VALUES (?, ?, ?, ?, ?)',
        { token, identifier, app, account, stamp or '' })
    return token
end

function Sessions.Check(identifier, app, token, stamp)
    if not validToken(token) then return nil end
    local row = MySQL.single.await('SELECT `identifier`, `account`, `stamp` FROM `te_tablet_sessions` WHERE `token` = ? AND `app` = ?', { token, app })
    if not row or row.identifier ~= identifier then return nil end
    if stamp ~= nil and row.stamp ~= stamp then
        MySQL.update.await('DELETE FROM `te_tablet_sessions` WHERE `token` = ?', { token })
        return nil
    end
    return row.account
end

-- makes `account` the one the apps open with
function Sessions.Activate(identifier, app, account)
    MySQL.update.await('UPDATE `te_tablet_sessions` SET `active` = IF(`account` = ?, 1, 0) WHERE `identifier` = ? AND `app` = ?',
        { account, identifier, app })
end

-- without an active login the newest one becomes active
local function ensureActive(identifier, app)
    if MySQL.scalar.await('SELECT 1 FROM `te_tablet_sessions` WHERE `identifier` = ? AND `app` = ? AND `active` = 1 LIMIT 1', { identifier, app }) then
        return
    end
    MySQL.update.await('UPDATE `te_tablet_sessions` SET `active` = 1 WHERE `identifier` = ? AND `app` = ? ORDER BY `created_at` DESC, `token` LIMIT 1',
        { identifier, app })
end

-- logs the account of the token out everywhere; returns the account
function Sessions.Drop(identifier, app, token)
    if not validToken(token) then return nil end
    local account = MySQL.scalar.await('SELECT `account` FROM `te_tablet_sessions` WHERE `token` = ? AND `identifier` = ? AND `app` = ?', { token, identifier, app })
    if not account then return nil end
    MySQL.update.await('DELETE FROM `te_tablet_sessions` WHERE `identifier` = ? AND `app` = ? AND `account` = ?', { identifier, app, account })
    ensureActive(identifier, app)
    return account
end

function Sessions.DropAll(identifier, app)
    MySQL.update.await('DELETE FROM `te_tablet_sessions` WHERE `identifier` = ? AND `app` = ?', { identifier, app })
end

-- the account the apps open with, or nil
function Sessions.Active(identifier, app)
    ensureActive(identifier, app)
    return MySQL.scalar.await('SELECT `account` FROM `te_tablet_sessions` WHERE `identifier` = ? AND `app` = ? AND `active` = 1 LIMIT 1',
        { identifier, app })
end

function Sessions.Latest(identifier, app)
    return MySQL.single.await('SELECT `token`, `account`, `stamp` FROM `te_tablet_sessions` WHERE `identifier` = ? AND `app` = ? ORDER BY `created_at` DESC LIMIT 1',
        { identifier, app })
end
