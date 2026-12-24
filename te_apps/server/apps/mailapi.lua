-- Mail from outside the game (e.g. a court system that informs players). HTTP lives only in te_bridge: its
-- signed routes /v1/apps/mail/address and /v1/apps/mail/send hand over to the two exports below, so a caller
-- needs this server's te_bridge key and an address in te_bridge_allowed_ips. Off unless Mail.api.enabled;
-- senders only from Mail.api.senders. Each export answers { status = <HTTP status>, body = { ... } }.
local enabled = Config.Mail.api.enabled == true
local domain = '@' .. Config.Mail.domain:lower()

local senders = {}
for _, name in ipairs(Config.Mail.api.senders or {}) do senders[name] = true end

MySQL.ready(function()
    Schema.Wait()
    TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_apps_mail_api_keys` (
            `idem_key` VARCHAR(100) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`idem_key`),
            KEY `idx_created` (`created_at`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]] })
end)

CreateThread(function()
    while true do
        Wait(3600000)
        MySQL.update('DELETE FROM `te_apps_mail_api_keys` WHERE `created_at` < NOW() - INTERVAL 2 DAY')
    end
end)

local function clip(value, max)
    if type(value) ~= 'string' then return '' end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(value)
    if not len then return '' end
    if len <= max then return value end
    return value:sub(1, utf8.offset(value, max + 1) - 1)
end

local function normalize(value)
    if type(value) ~= 'string' then return nil end
    local address = value:gsub('%s', ''):lower()
    if #address < 3 or #address > 100 or not address:match('^[^@]+@[^@]+$') then return nil end
    return address
end

local function lookup(address)
    local row = MySQL.single.await('SELECT `address` FROM `te_apps_mail_accounts` WHERE `address` = ?', { address })
    if not row then return nil end
    local owner = MySQL.scalar.await('SELECT `owner` FROM `te_apps_mail_owner` WHERE `address` = ?', { row.address })
    return { address = row.address, owner = owner or '' }
end

local function onDomain(address)
    return address:sub(-#domain) == domain
end

local function answer(status, body)
    return { status = status, body = body }
end

local function lookupAddress(raw)
    local address = normalize(raw)
    if not address then return answer(400, { ok = false, error = 'invalid_address' }) end
    local hit = lookup(address)
    return answer(200, {
        ok = true,
        address = hit and hit.address or address,
        exists = hit ~= nil,
        domainOk = onDomain(address),
        owner = hit and hit.owner or '',
    })
end

local function sendMail(body)
    local sender = type(body.sender) == 'string' and body.sender or ''
    if not senders[sender] then return answer(400, { ok = false, error = 'invalid_sender' }) end

    local address = normalize(body.to)
    local hit = address and onDomain(address) and lookup(address)
    if not hit then return answer(404, { ok = false, error = 'unknown_address' }) end

    local subject = clip(body.subject, 100)
    local message = clip(body.message, 4000)
    if subject == '' or message == '' then return answer(400, { ok = false, error = 'empty' }) end

    local key = type(body.key) == 'string' and #body.key > 0 and #body.key <= 100 and body.key or nil
    if key then
        local fresh = MySQL.update.await('INSERT IGNORE INTO `te_apps_mail_api_keys` (`idem_key`) VALUES (?)', { key })
        if fresh == 0 then return answer(200, { ok = true, duplicate = true }) end
    end

    local ok, success = pcall(SendAppMail, { to = hit.address, sender = sender, subject = subject, message = message })
    if not ok or not success then
        if key then MySQL.update.await('DELETE FROM `te_apps_mail_api_keys` WHERE `idem_key` = ?', { key }) end
        print(('[te_apps] api mail/send to %s: %s'):format(hit.address, tostring(success)))
        return answer(502, { ok = false, error = 'send_failed' })
    end
    return answer(200, { ok = true, address = hit.address, owner = hit.owner })
end

exports('MailApiAddress', function(address)
    if not enabled then return answer(403, { ok = false, error = 'disabled' }) end
    return lookupAddress(address)
end)

exports('MailApiSend', function(body)
    if not enabled then return answer(403, { ok = false, error = 'disabled' }) end
    if type(body) ~= 'table' then return answer(400, { ok = false, error = 'invalid_body' }) end
    return sendMail(body)
end)
