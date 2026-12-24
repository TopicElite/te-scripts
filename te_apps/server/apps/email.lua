local APP = 'mail'
local ID = 'email'
local MAX_OPEN = 8
local PAGE = 50

local fails = {}
local lastSend = {}

local function numberOf(identifier)
    local ok, number = Optional('te_phone', 'GetNumber', identifier)
    return ok and number or nil
end

local function hosted(link)
    local host, path = link:match('^https://([%w%.%-]+)(/[^%s"\'<>()\\]*)$')
    if not host then return false end
    host = host:lower()
    local known = false
    for _, allowed in ipairs(Config.PhotoHosts) do
        if host == allowed or host:sub(-(#allowed + 1)) == '.' .. allowed then
            known = true
            break
        end
    end
    if not known then return false end
    local ext = ((path:match('^[^?#]*') or ''):match('%.(%w+)$') or ''):lower()
    return ext == 'png' or ext == 'jpg' or ext == 'jpeg' or ext == 'webp' or ext == 'gif'
end

local function announce(address, sender, subject)
    local rows = MySQL.query.await([[
        SELECT DISTINCT s.`identifier` FROM `te_apps_sessions` s
        WHERE s.`app` = ? AND (s.`account` = ? OR s.`account` IN (SELECT `grantee` FROM `te_apps_mail_access` WHERE `address` = ?))
    ]], { APP, address, address }) or {}
    local name = sender:match('^[^@]+') or sender
    for _, row in ipairs(rows) do
        local target = TE.getPlayerByIdentifier(row.identifier)
        if target then
            Apps.Push(target.source, ID, { mail = true })
            Optional('te_phone', 'Notify', target.source, { app = ID, title = name, text = subject })
        end
    end
end

local function deliver(to, sender, subject, content, files)
    local id = MySQL.insert.await(
        'INSERT INTO `te_apps_mail_messages` (`recipient`, `sender`, `subject`, `content`, `attachments`) VALUES (?, ?, ?, ?, ?)',
        { to, sender, subject, content, files and #files > 0 and json.encode(files) or nil })
    if not id then return false end
    announce(to, sender, subject)
    return true
end

MySQL.ready(function()
    TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_apps_mail_owner` (
            `address` VARCHAR(100) NOT NULL,
            `owner` VARCHAR(64) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`address`),
            KEY `idx_owner` (`owner`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]] })
    TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_apps_mail_access` (
            `address` VARCHAR(100) NOT NULL,
            `grantee` VARCHAR(100) NOT NULL,
            `granted_by` VARCHAR(64) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`address`, `grantee`),
            KEY `idx_grantee` (`grantee`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]] })
end)

local function clip(value, max)
    if type(value) ~= 'string' then return '' end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(value)
    if not len then return '' end
    if len <= max then return value end
    return value:sub(1, utf8.offset(value, max + 1) - 1)
end

local function stampOf(hash)
    return tostring(GetHashKey(hash or ''))
end

local function fullAddress(value)
    if type(value) ~= 'string' then return nil end
    local address = value:gsub('%s', '')
    if address == '' or #address > 100 then return nil end
    if not address:find('@', 1, true) then address = address .. '@' .. Config.Mail.domain end
    return address
end

local function account(address)
    if not address then return nil end
    return MySQL.single.await('SELECT `address`, `password` FROM `te_apps_mail_accounts` WHERE `address` = ?', { address })
end

local function locked(identifier)
    local f = fails[identifier]
    return f and f.untilAt and f.untilAt > os.time()
end

local function noteFail(identifier)
    local f = fails[identifier] or { n = 0 }
    f.n = f.n + 1
    if f.n >= 5 then
        f.n = 0
        f.untilAt = os.time() + 300
    end
    fails[identifier] = f
end

local function context(xPlayer)
    local ctx = { boxes = {}, order = {}, own = {} }
    local rows = MySQL.query.await(
        'SELECT `token`, `account`, `stamp` FROM `te_apps_sessions` WHERE `identifier` = ? AND `app` = ? ORDER BY `created_at`, `token` LIMIT 24',
        { xPlayer.identifier, APP })
    if not rows or #rows == 0 then return ctx end

    local names = {}
    for _, row in ipairs(rows) do names[#names + 1] = row.account end
    local accounts = {}
    for _, acc in ipairs(MySQL.query.await('SELECT `address`, `password` FROM `te_apps_mail_accounts` WHERE `address` IN (?)', { names }) or {}) do
        accounts[acc.address:lower()] = acc
    end

    for _, row in ipairs(rows) do
        local acc = accounts[row.account:lower()]
        if acc and row.stamp == stampOf(acc.password) then
            local key = acc.address:lower()
            if not ctx.boxes[key] then
                ctx.boxes[key] = { address = acc.address, own = true, token = row.token }
                ctx.order[#ctx.order + 1] = key
                ctx.own[#ctx.own + 1] = acc.address
            end
        else
            MySQL.update('DELETE FROM `te_apps_sessions` WHERE `token` = ?', { row.token })
        end
    end
    if #ctx.own == 0 then return ctx end

    local shared = MySQL.query.await(
        'SELECT `address`, `grantee` FROM `te_apps_mail_access` WHERE `grantee` IN (?) ORDER BY `address`', { ctx.own })
    for _, row in ipairs(shared or {}) do
        local key = row.address:lower()
        if not ctx.boxes[key] then
            ctx.boxes[key] = { address = row.address, own = false, via = row.grantee }
            ctx.order[#ctx.order + 1] = key
        end
    end
    return ctx
end

local function boxOf(ctx, address)
    return type(address) == 'string' and ctx.boxes[address:lower()] or nil
end

local function ownedBox(xPlayer, ctx, address)
    local box = boxOf(ctx, address)
    if not box or not box.own then return nil end
    local owner = MySQL.scalar.await('SELECT `owner` FROM `te_apps_mail_owner` WHERE `address` = ?', { box.address })
    if owner ~= xPlayer.identifier then return nil end
    return box
end

local function message(id, box)
    if not id then return nil end
    local row = MySQL.single.await(
        'SELECT `id`, `sender`, `recipient`, `subject`, `content`, `attachments`, `actions`, `read`, UNIX_TIMESTAMP(`timestamp`) AS `ts` FROM `te_apps_mail_messages` WHERE `id` = ?',
        { id })
    if not row then return nil end
    local key = box.address:lower()
    local incoming = row.recipient:lower() == key
    if not incoming and row.sender:lower() ~= key then return nil end
    return row, incoming
end

local function links(raw)
    local out = {}
    if type(raw) ~= 'string' or raw == '' then return out end
    local ok, decoded = pcall(json.decode, raw)
    if not ok or type(decoded) ~= 'table' then return out end
    for i = 1, math.min(#decoded, 8) do
        local link = decoded[i]
        if type(link) == 'string' and #link <= 500 and link:match('^https://[%w%.%-]+/') then out[#out + 1] = link end
    end
    return out
end

local function attachments(identifier, input, carried)
    local out, check, seen = {}, {}, {}
    if type(input) ~= 'table' then return out end
    for i = 1, math.min(#input, 4) do
        local link = input[i]
        if type(link) == 'string' and #link <= 500 and link:match('^https://[%w%.%-]+/') and not seen[link] then
            seen[link] = true
            out[#out + 1] = link
            if not carried[link] and not hosted(link) then check[#check + 1] = link end
        end
    end
    if #check == 0 then return out end
    local number = numberOf(identifier)
    if not number then return nil end
    local rows = MySQL.query.await('SELECT DISTINCT `link` FROM `te_phone_photos` WHERE `phone_number` = ? AND `link` IN (?)', { number, check })
    if not rows or #rows < #check then return nil end
    return out
end

local function verify(password, hash)
    if type(password) ~= 'string' or type(hash) ~= 'string' then return false end
    local ok, result = pcall(VerifyPasswordHash, password, hash)
    return ok and (result == true or result == 1)
end

local function openSession(xPlayer, acc)
    MySQL.query.await('INSERT IGNORE INTO `te_apps_mail_owner` (`address`, `owner`) VALUES (?, ?)', { acc.address, xPlayer.identifier })
    local token = Sessions.Create(xPlayer.identifier, APP, acc.address, stampOf(acc.password))
    Sessions.Activate(xPlayer.identifier, APP, acc.address)
    return token
end

local duty = {}
local DUTY_FOLDERS = { inbox = true, sent = true, archive = true }

local function discordOf(src)
    for _, id in ipairs(GetPlayerIdentifiers(src)) do
        local discord = id:match('^discord:(%d+)$')
        if discord then return discord end
    end
end

local function dutyMailResource()
    for _, name in ipairs(Config.Mail.duty.resources or {}) do
        if GetResourceState(name) == 'started' then return name end
    end
end

local function dutyMailRequest(src, xPlayer, path, body)
    local resource = dutyMailResource()
    local discord = discordOf(src)
    if not Config.Mail.duty.enabled or not resource or not discord then return nil end
    body.discordId = discord
    body.identifier = xPlayer.identifier

    local p, settled = promise.new(), false
    local function settle(value)
        if settled then return end
        settled = true
        p:resolve(value)
    end
    local ok = pcall(function()
        exports[resource]:request('POST', path, body, function(success, data, status)
            settle({ success = success, data = data, status = status })
        end)
    end)
    if not ok then return nil end
    SetTimeout(15000, function() settle({ success = false, status = 0 }) end)
    local result = Citizen.Await(p)
    if type(result.data) ~= 'table' then return nil, result.status end
    return result.data, result.status
end

local function dutyBox(src, xPlayer, fresh)
    local cached = duty[src]
    if not fresh and cached and cached.identifier == xPlayer.identifier and os.time() - cached.at < Config.Mail.duty.cache then
        return cached.box
    end
    local data = dutyMailRequest(src, xPlayer, '/api/fivem/mail/box', {})
    local box = data and data.ok and type(data.box) == 'table' and data.box or nil
    duty[src] = { identifier = xPlayer.identifier, at = os.time(), box = box }
    return box
end

local function dutyCall(src, xPlayer, path, body)
    if not dutyBox(src, xPlayer) then return { ok = false, reason = 'duty' } end
    local data, status = dutyMailRequest(src, xPlayer, path, body)
    if status == 403 then
        duty[src] = nil
        return { ok = false, reason = 'duty' }
    end
    if not data then return { ok = false, reason = 'error' } end
    if not data.ok then return { ok = false, reason = data.reason == 'gone' and 'gone' or data.reason == 'readonly' and 'readonly' or 'error' } end
    return { ok = true, data = data }
end

local handlers = {
    state = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local out = { boxes = {}, domain = Config.Mail.domain, duty = dutyBox(src, xPlayer) }
        if #ctx.order == 0 then return { ok = true, data = out } end

        local addresses = {}
        for _, key in ipairs(ctx.order) do addresses[#addresses + 1] = ctx.boxes[key].address end

        local unread = {}
        local counts = MySQL.query.await([[
            SELECT m.`recipient`, COUNT(*) AS `n` FROM `te_apps_mail_messages` m
            WHERE m.`recipient` IN (?) AND m.`read` = 0
              AND NOT EXISTS (SELECT 1 FROM `te_apps_mail_deleted` d WHERE d.`message_id` = m.`id` AND d.`address` = m.`recipient`)
            GROUP BY m.`recipient`
        ]], { addresses })
        for _, row in ipairs(counts or {}) do unread[row.recipient:lower()] = (unread[row.recipient:lower()] or 0) + row.n end

        local owners = {}
        for _, row in ipairs(MySQL.query.await('SELECT `address`, `owner` FROM `te_apps_mail_owner` WHERE `address` IN (?)', { addresses }) or {}) do
            owners[row.address:lower()] = row.owner
        end

        for _, key in ipairs(ctx.order) do
            local box = ctx.boxes[key]
            out.boxes[#out.boxes + 1] = {
                address = box.address,
                own = box.own,
                via = box.via,
                token = box.token,
                owner = box.own and owners[key] == xPlayer.identifier,
                unread = unread[key] or 0,
            }
        end
        return { ok = true, data = out }
    end,

    news = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local out = { unread = 0, top = 0, mails = {}, logged = #ctx.order > 0 }
        if #ctx.order == 0 then return { ok = true, data = out } end

        local addresses = {}
        for _, key in ipairs(ctx.order) do addresses[#addresses + 1] = ctx.boxes[key].address end

        out.top = MySQL.scalar.await('SELECT MAX(`id`) FROM `te_apps_mail_messages` WHERE `recipient` IN (?)', { addresses }) or 0
        out.unread = MySQL.scalar.await([[
            SELECT COUNT(*) FROM `te_apps_mail_messages` m WHERE m.`recipient` IN (?) AND m.`read` = 0
              AND NOT EXISTS (SELECT 1 FROM `te_apps_mail_deleted` d WHERE d.`message_id` = m.`id` AND d.`address` = m.`recipient`)
        ]], { addresses }) or 0

        out.latest = {}
        if out.unread > 0 then
            local rows = MySQL.query.await([[
                SELECT m.`sender`, m.`subject` FROM `te_apps_mail_messages` m
                WHERE m.`recipient` IN (?) AND m.`read` = 0
                  AND NOT EXISTS (SELECT 1 FROM `te_apps_mail_deleted` d WHERE d.`message_id` = m.`id` AND d.`address` = m.`recipient`)
                ORDER BY m.`id` DESC LIMIT 3
            ]], { addresses }) or {}
            for i, row in ipairs(rows) do out.latest[i] = { sender = row.sender, subject = row.subject } end
        end

        local after = tonumber(a.after)
        if after and out.top > after then
            local rows = MySQL.query.await([[
                SELECT m.`id`, m.`sender`, m.`recipient`, m.`subject` FROM `te_apps_mail_messages` m
                WHERE m.`recipient` IN (?) AND m.`read` = 0 AND m.`id` > ?
                  AND NOT EXISTS (SELECT 1 FROM `te_apps_mail_deleted` d WHERE d.`message_id` = m.`id` AND d.`address` = m.`recipient`)
                ORDER BY m.`id` DESC LIMIT 5
            ]], { addresses, math.floor(after) }) or {}
            for i, row in ipairs(rows) do
                out.mails[i] = { id = row.id, sender = row.sender, box = row.recipient, subject = row.subject }
            end
        end
        return { ok = true, data = out }
    end,

    list = function(src, xPlayer, a)
        local box = boxOf(context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'session' } end

        local column = a.folder == 'sent' and 'sender' or 'recipient'
        local before = math.floor(tonumber(a.before) or 4294967295)
        local rows = MySQL.query.await(([[
            SELECT m.`id`, m.`sender`, m.`recipient`, m.`subject`, LEFT(m.`content`, 160) AS `preview`, m.`read`,
                   m.`attachments` AS `att`, UNIX_TIMESTAMP(m.`timestamp`) AS `ts`
            FROM `te_apps_mail_messages` m
            WHERE m.`%s` = ? AND m.`id` < ?
              AND NOT EXISTS (SELECT 1 FROM `te_apps_mail_deleted` d WHERE d.`message_id` = m.`id` AND d.`address` = ?)
            ORDER BY m.`id` DESC LIMIT %d
        ]]):format(column, PAGE + 1), { box.address, before, box.address }) or {}

        local out = {}
        for i = 1, math.min(#rows, PAGE) do
            local row = rows[i]
            out[i] = {
                id = row.id,
                sender = row.sender,
                recipient = row.recipient,
                subject = row.subject,
                preview = row.preview,
                read = row.read == true or row.read == 1,
                att = type(row.att) == 'string' and row.att ~= '' and row.att ~= '[]',
                ts = row.ts,
            }
        end
        return { ok = true, data = { mails = out, more = #rows > PAGE } }
    end,

    open = function(src, xPlayer, a)
        local box = boxOf(context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'session' } end
        local row, incoming = message(tonumber(a.id), box)
        if not row then return { ok = false, reason = 'gone' } end

        if incoming and not (row.read == true or row.read == 1) then
            MySQL.update.await('UPDATE `te_apps_mail_messages` SET `read` = 1 WHERE `id` = ?', { row.id })
        end
        return {
            ok = true,
            data = {
                id = row.id,
                sender = row.sender,
                recipient = row.recipient,
                subject = row.subject,
                content = row.content,
                attachments = links(row.attachments),
                buttons = type(row.actions) == 'string' and row.actions ~= '' and row.actions ~= '[]',
                incoming = incoming,
                ts = row.ts,
            },
        }
    end,

    mark = function(src, xPlayer, a)
        local box = boxOf(context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'session' } end
        local row, incoming = message(tonumber(a.id), box)
        if not row or not incoming then return { ok = false, reason = 'gone' } end
        MySQL.update.await('UPDATE `te_apps_mail_messages` SET `read` = ? WHERE `id` = ?', { a.read == false and 0 or 1, row.id })
        return { ok = true }
    end,

    remove = function(src, xPlayer, a)
        local box = boxOf(context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'session' } end
        local row = message(tonumber(a.id), box)
        if not row then return { ok = false, reason = 'gone' } end
        MySQL.query.await('INSERT IGNORE INTO `te_apps_mail_deleted` (`message_id`, `address`) VALUES (?, ?)', { row.id, box.address })
        return { ok = true }
    end,

    send = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local box = boxOf(ctx, a.from)
        if not box then return { ok = false, reason = 'session' } end

        local now = GetGameTimer()
        if lastSend[src] and now - lastSend[src] < 3000 then return { ok = false, reason = 'busy' } end

        local content = clip(a.text, 4000)
        if content == '' then return { ok = false, reason = 'empty' } end
        local subject = clip(a.subject, 100)
        if subject == '' then subject = TE.locale('mail_no_subject') end

        if type(a.to) ~= 'string' or #a.to > 1200 then return { ok = false, reason = 'norecipient' } end
        local to, seen = {}, {}
        for part in a.to:gmatch('[^,;%s]+') do
            local address = fullAddress(part)
            if address and not seen[address:lower()] then
                seen[address:lower()] = true
                to[#to + 1] = address
            end
        end
        if #to == 0 then return { ok = false, reason = 'norecipient' } end
        if #to > 10 then return { ok = false, reason = 'toomany' } end

        local known = {}
        for _, row in ipairs(MySQL.query.await('SELECT `address` FROM `te_apps_mail_accounts` WHERE `address` IN (?)', { to }) or {}) do
            known[row.address:lower()] = row.address
        end
        local missing = {}
        for _, address in ipairs(to) do
            if not known[address:lower()] then missing[#missing + 1] = address end
        end
        if #missing > 0 then return { ok = false, reason = 'unknown', missing = missing } end

        local carried = {}
        if type(a.fwd) == 'table' then
            local source = boxOf(ctx, a.fwd.box)
            local original = source and message(tonumber(a.fwd.id), source)
            for _, link in ipairs(original and links(original.attachments) or {}) do carried[link] = true end
        end
        local files = attachments(xPlayer.identifier, a.attachments, carried)
        if not files then return { ok = false, reason = 'photo' } end

        lastSend[src] = now
        local sent = 0
        for _, address in ipairs(to) do
            local ok, success = pcall(deliver, known[address:lower()], box.address, subject, content, files)
            if ok and success then
                sent = sent + 1
            else
                print(('[te_apps] mail.send to %s: %s'):format(address, tostring(success)))
            end
        end
        if sent == 0 then return { ok = false, reason = 'error' } end
        return { ok = true, sent = sent, total = #to }
    end,

    login = function(src, xPlayer, a)
        if locked(xPlayer.identifier) then return { ok = false, reason = 'locked' } end
        local address = fullAddress(a.address)
        if not address or type(a.password) ~= 'string' or a.password == '' or #a.password > 100 then
            return { ok = false, reason = 'wrong' }
        end

        local acc = account(address)
        if not acc or not verify(a.password, acc.password) then
            noteFail(xPlayer.identifier)
            return { ok = false, reason = 'wrong' }
        end
        fails[xPlayer.identifier] = nil

        local open = MySQL.scalar.await(
            'SELECT COUNT(DISTINCT `account`) FROM `te_apps_sessions` WHERE `identifier` = ? AND `app` = ? AND `account` <> ?',
            { xPlayer.identifier, APP, acc.address }) or 0
        if open >= MAX_OPEN then return { ok = false, reason = 'full' } end

        return { ok = true, token = openSession(xPlayer, acc), address = acc.address }
    end,

    create = function(src, xPlayer, a)
        local name = type(a.name) == 'string' and a.name:lower() or ''
        if #name < 3 or #name > 30 or not name:match('^[a-z0-9][a-z0-9%._%-]*[a-z0-9]$') then
            return { ok = false, reason = 'name' }
        end
        if type(a.password) ~= 'string' or #a.password < 6 or #a.password > 64 then
            return { ok = false, reason = 'password' }
        end

        if not Social.Rate(src, 'mail:create', 5000) then return { ok = false, reason = 'busy' } end
        local owned = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_mail_owner` WHERE `owner` = ?', { xPlayer.identifier }) or 0
        if owned >= Config.Mail.maxOwn then return { ok = false, reason = 'limit' } end

        local address = name .. '@' .. Config.Mail.domain
        if account(address) then return { ok = false, reason = 'taken' } end

        local hash = GetPasswordHash(a.password)
        MySQL.insert.await('INSERT INTO `te_apps_mail_accounts` (`address`, `password`) VALUES (?, ?)', { address, hash })
        return { ok = true, token = openSession(xPlayer, { address = address, password = hash }), address = address }
    end,

    password = function(src, xPlayer, a)
        if locked(xPlayer.identifier) then return { ok = false, reason = 'locked' } end
        local box = boxOf(context(xPlayer, a.tokens), a.box)
        if not box or not box.own then return { ok = false, reason = 'session' } end
        if type(a.new) ~= 'string' or #a.new < 6 or #a.new > 64 then return { ok = false, reason = 'password' } end

        local acc = account(box.address)
        if not acc or not verify(a.old, acc.password) then
            noteFail(xPlayer.identifier)
            return { ok = false, reason = 'wrong' }
        end

        local hash = GetPasswordHash(a.new)
        MySQL.update.await('UPDATE `te_apps_mail_accounts` SET `password` = ? WHERE `address` = ?', { hash, acc.address })
        return { ok = true, token = Sessions.Create(xPlayer.identifier, APP, acc.address, stampOf(hash)), address = acc.address }
    end,

    logout = function(src, xPlayer, a)
        Sessions.Drop(xPlayer.identifier, APP, a.token)
        return { ok = true }
    end,

    shares = function(src, xPlayer, a)
        local box = ownedBox(xPlayer, context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'owner' } end
        local rows = MySQL.query.await(
            'SELECT `grantee`, UNIX_TIMESTAMP(`created_at`) AS `ts` FROM `te_apps_mail_access` WHERE `address` = ? ORDER BY `grantee`',
            { box.address })
        return { ok = true, data = rows or {} }
    end,

    share = function(src, xPlayer, a)
        local box = ownedBox(xPlayer, context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'owner' } end
        local target = account(fullAddress(a.address))
        if not target then return { ok = false, reason = 'unknown' } end
        if target.address:lower() == box.address:lower() then return { ok = false, reason = 'self' } end

        local count = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_mail_access` WHERE `address` = ?', { box.address }) or 0
        if count >= Config.Mail.maxShares then return { ok = false, reason = 'limit' } end

        MySQL.query.await(
            'INSERT IGNORE INTO `te_apps_mail_access` (`address`, `grantee`, `granted_by`) VALUES (?, ?, ?)',
            { box.address, target.address, xPlayer.identifier })
        return { ok = true, address = target.address }
    end,

    unshare = function(src, xPlayer, a)
        local box = ownedBox(xPlayer, context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'owner' } end
        if type(a.address) ~= 'string' or #a.address > 100 then return { ok = false, reason = 'unknown' } end
        MySQL.update.await('DELETE FROM `te_apps_mail_access` WHERE `address` = ? AND `grantee` = ?', { box.address, a.address })
        return { ok = true }
    end,

    transfer = function(src, xPlayer, a)
        local box = ownedBox(xPlayer, context(xPlayer, a.tokens), a.box)
        if not box then return { ok = false, reason = 'owner' } end
        local target = account(fullAddress(a.address))
        if not target then return { ok = false, reason = 'unknown' } end
        local owner = MySQL.scalar.await('SELECT `owner` FROM `te_apps_mail_owner` WHERE `address` = ?', { target.address })
        if not owner then return { ok = false, reason = 'notablet' } end
        if owner == xPlayer.identifier then return { ok = false, reason = 'self' } end
        MySQL.update.await('UPDATE `te_apps_mail_owner` SET `owner` = ? WHERE `address` = ?', { owner, box.address })
        return { ok = true }
    end,

    dutyList = function(src, xPlayer, a)
        local folder = DUTY_FOLDERS[a.folder] and a.folder or 'inbox'
        local res = dutyCall(src, xPlayer, '/api/fivem/mail/threads', { folder = folder, offset = math.max(0, math.floor(tonumber(a.offset) or 0)) })
        if not res.ok then return res end
        return { ok = true, data = { threads = res.data.threads or {}, more = res.data.more == true } }
    end,

    dutyOpen = function(src, xPlayer, a)
        if type(a.id) ~= 'string' or #a.id > 64 or not a.id:match('^[%w%-]+$') then return { ok = false, reason = 'gone' } end
        local res = dutyCall(src, xPlayer, '/api/fivem/mail/thread', { threadId = a.id })
        if not res.ok then return res end
        return { ok = true, data = { thread = res.data.thread, messages = res.data.messages or {} } }
    end,

    dutyReply = function(src, xPlayer, a)
        if type(a.id) ~= 'string' or #a.id > 64 or not a.id:match('^[%w%-]+$') then return { ok = false, reason = 'gone' } end
        local now = GetGameTimer()
        if lastSend[src] and now - lastSend[src] < 3000 then return { ok = false, reason = 'busy' } end
        local text = clip(a.text, 4000)
        if text == '' then return { ok = false, reason = 'empty' } end
        lastSend[src] = now
        return dutyCall(src, xPlayer, '/api/fivem/mail/reply', { threadId = a.id, text = text })
    end,

    contacts = function(src, xPlayer)
        local number = numberOf(xPlayer.identifier)
        if not number then return { ok = true, data = {} } end
        local rows = MySQL.query.await([[
            SELECT `firstname`, `lastname`, `email` FROM `te_phone_contacts`
            WHERE `owner_number` = ? AND `email` IS NOT NULL AND `email` <> ''
            ORDER BY `firstname`, `lastname` LIMIT 200
        ]], { number })
        local out = {}
        for _, row in ipairs(rows or {}) do
            out[#out + 1] = { name = ((row.firstname or '') .. ' ' .. (row.lastname or '')):gsub('^%s+', ''):gsub('%s+$', ''), email = row.email }
        end
        return { ok = true, data = out }
    end,
}

AddEventHandler('playerDropped', function()
    lastSend[source] = nil
    duty[source] = nil
end)

function SendAppMail(data)
    if type(data) ~= 'table' or type(data.to) ~= 'string' or type(data.sender) ~= 'string' then return false end
    local target = account(fullAddress(data.to))
    local content = clip(data.message, 4000)
    if not target or content == '' then return false end
    local subject = clip(data.subject, 100)
    return deliver(target.address, clip(data.sender, 100), subject ~= '' and subject or TE.locale('mail_no_subject'), content, links(type(data.attachments) == 'table' and json.encode(data.attachments) or nil))
end

exports('SendMail', SendAppMail)

Apps.Add({
    id = ID, replaces = APP, name = 'Mail', icon = 'mail', tabletIcon = 'mail', color = { '#4b9bff', '#1660d8', '#ffffff' },
    category = 'communication', summary = TE.locale('app_summary_email'),
}, handlers)
