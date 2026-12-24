-- Live settings and jobs from the panel: te_coinshop_settings (seeded from config, the panel's value wins)
-- and the mailbox te_coinshop_actions (give/remove/set coins, reload), polled every few seconds.

Live = { open = true }

local DEFAULTS = {
    shop_open = '1',
    garage = Config.garage or '',
    store_url = Config.storeUrl or '',
    testdrive_enabled = Config.testDrive.enabled and '1' or '0',
    testdrive_seconds = tostring(Config.testDrive.seconds),
}

local stamp

local function apply(rows)
    local v = {}
    for k, d in pairs(DEFAULTS) do v[k] = d end
    for _, r in ipairs(rows or {}) do v[r.k] = r.v end
    Live.open = v.shop_open ~= '0'
    Config.garage = v.garage or DEFAULTS.garage
    Config.storeUrl = v.store_url
    Config.testDrive.enabled = v.testdrive_enabled ~= '0'
    Config.testDrive.seconds = math.max(15, math.min(600, tonumber(v.testdrive_seconds) or 60))
end

function Live.LoadSettings(force)
    local s = MySQL.scalar.await('SELECT CONCAT(COUNT(*), "/", COALESCE(MAX(`updated_at`), "")) FROM `te_coinshop_settings`')
    if not force and s == stamp then return false end
    stamp = s
    apply(MySQL.query.await('SELECT `k`, `v` FROM `te_coinshop_settings`'))
    return true
end

local function seedSettings()
    for k, d in pairs(DEFAULTS) do
        MySQL.insert.await('INSERT IGNORE INTO `te_coinshop_settings` (`k`, `v`) VALUES (?, ?)', { k, d })
    end
end

local function finish(id, status, result)
    MySQL.update.await('UPDATE `te_coinshop_actions` SET `status` = ?, `result` = ?, `done_at` = NOW() WHERE `id` = ?',
        { status, result and tostring(result):sub(1, 255) or nil, id })
end

local HANDLERS = {
    give = function(a)
        local ok, bal = Account.Add(a.identifier, a.amount, 'admin', a.note, a.actor)
        return ok, ok and ('new balance %d'):format(bal) or 'invalid amount'
    end,
    remove = function(a)
        local ok, bal = Account.Remove(a.identifier, a.amount, 'admin', a.note, a.actor)
        return ok, ok and ('new balance %d'):format(bal) or 'not enough coins or invalid amount'
    end,
    set = function(a)
        local ok, bal = Account.Set(a.identifier, a.amount, 'admin', a.actor, a.note)
        return ok, ok and ('new balance %d'):format(bal) or 'invalid amount'
    end,
    reload = function()
        Live.LoadSettings(true)
        Catalog.Refresh(true)
        return true, 'reloaded'
    end,
}

local function processActions()
    local rows = MySQL.query.await("SELECT `id`, `action`, `identifier`, `amount`, `note`, `actor` FROM `te_coinshop_actions` WHERE `status` = 'pending' ORDER BY `id` LIMIT 20") or {}
    for _, a in ipairs(rows) do
        if MySQL.update.await("UPDATE `te_coinshop_actions` SET `status` = 'running' WHERE `id` = ? AND `status` = 'pending'", { a.id }) == 1 then
            local h = HANDLERS[a.action]
            if not h then
                finish(a.id, 'error', 'unknown action')
            elseif a.action ~= 'reload' and not ValidCharacterId(a.identifier) then
                finish(a.id, 'error', 'invalid character id')
            else
                a.actor = ('Panel: %s'):format(a.actor)
                local ok, good, msg = pcall(h, a)
                if not ok then
                    finish(a.id, 'error', good)
                else
                    finish(a.id, good and 'done' or 'error', msg)
                end
            end
        end
    end
end

AddEventHandler('te_coinshop:ready', function()
    seedSettings()
    Live.LoadSettings(true)
    -- Interrupted while booking: whether the coins arrived is unknown, so it is not run again.
    MySQL.update.await("UPDATE `te_coinshop_actions` SET `status` = 'error', `result` = ?, `done_at` = NOW() WHERE `status` = 'running'",
        { 'interrupted by a restart: check the history of the account before you repeat it' })
    CreateThread(function()
        while true do
            Wait(Config.actionPoll * 1000)
            local ok, err = pcall(processActions)
            if not ok then print('[te_coinshop] panel jobs: ' .. tostring(err)) end
        end
    end)
    CreateThread(function()
        while true do
            Wait(Config.catalogRefresh * 1000)
            if Live.LoadSettings(false) then TriggerClientEvent('te_coinshop:stale', -1) end
        end
    end)
end)

TE.command('coinshop_reload', { localized = L('command.coinshop_reload'), key = 'command.coinshop_reload', text = L }, function(src)
    if not TE.aceAllowed(src, Config.adminAce) then return end
    Live.LoadSettings(true)
    Catalog.Refresh(true)
    print('[te_coinshop] catalogue and settings reloaded.')
end)
