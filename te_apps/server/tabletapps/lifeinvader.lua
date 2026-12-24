local APP = 'lifeinvader'
local MAX_OPEN = 6
local PAGE = 20
local MAX_ID = 4294967295

local fails = {}
local pending = {}
local resets = {}
local codeSends = {}
local lastPost = {}
local lastComment = {}

-- Schema steps in file order. oxmysql runs every MySQL.ready callback in its own
-- thread, so separate callbacks race: on a fresh database an ALTER could run
-- before the CREATE it depends on. One callback runs all steps one after another.
local schema = {}

schema[#schema + 1] = function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_accounts` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `name` VARCHAR(20) NOT NULL,
            `display` VARCHAR(40) NOT NULL,
            `email` VARCHAR(100) NOT NULL,
            `password` VARCHAR(100) NOT NULL,
            `avatar` VARCHAR(500) DEFAULT NULL,
            `bio` VARCHAR(200) DEFAULT NULL,
            `verified` TINYINT(1) NOT NULL DEFAULT 0,
            `banned` TINYINT(1) NOT NULL DEFAULT 0,
            `created_by` VARCHAR(64) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            UNIQUE KEY `uq_name` (`name`),
            KEY `idx_creator` (`created_by`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_posts` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `account` INT UNSIGNED NOT NULL,
            `text` VARCHAR(600) NOT NULL DEFAULT '',
            `image` VARCHAR(500) DEFAULT NULL,
            `deleted` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_account` (`account`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_comments` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `post` INT UNSIGNED NOT NULL,
            `account` INT UNSIGNED NOT NULL,
            `text` VARCHAR(400) NOT NULL,
            `deleted` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_post` (`post`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_reports` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `kind` VARCHAR(10) NOT NULL,
            `target` INT UNSIGNED NOT NULL,
            `account` INT UNSIGNED NOT NULL,
            `reason` VARCHAR(200) NOT NULL DEFAULT '',
            `done` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_open` (`done`, `kind`, `target`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_access` (
            `account` INT UNSIGNED NOT NULL,
            `grantee` INT UNSIGNED NOT NULL,
            `granted_by` VARCHAR(64) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`account`, `grantee`),
            KEY `idx_grantee` (`grantee`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
end

local ACCOUNT = '`id`, `name`, `display`, `email`, `password`, `avatar`, `bio`, `verified`, `banned`, `created_by`, `cover`, `accent`, `location`, `contact`, `hours`, `pinned`, UNIX_TIMESTAMP(`created_at`) AS `since`'

local function clip(value, max)
    if type(value) ~= 'string' then return '' end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(value)
    if not len then return '' end
    if len <= max then return value end
    return value:sub(1, utf8.offset(value, max + 1) - 1)
end

local function flag(value)
    return value == true or value == 1
end

local function verify(password, hash)
    if type(password) ~= 'string' or type(hash) ~= 'string' then return false end
    local ok, result = pcall(VerifyPasswordHash, password, hash)
    return ok and (result == true or result == 1)
end

local function stampOf(acc)
    return tostring(GetHashKey(acc.password .. (flag(acc.banned) and ':1' or ':0')))
end

local function public(acc)
    return {
        id = acc.id,
        name = acc.name,
        display = acc.display,
        avatar = acc.avatar,
        bio = acc.bio,
        verified = flag(acc.verified),
        cover = acc.cover,
        accent = acc.accent,
    }
end

local emailCodes = {}

local function mailbox(value)
    local email = type(value) == 'string' and value:gsub('%s', '') or ''
    if email ~= '' and not email:find('@', 1, true) then email = email .. '@' .. Config.Mail.domain end
    if #email < 3 or #email > 100 then return nil end
    return MySQL.scalar.await('SELECT `address` FROM `te_apps_mail_accounts` WHERE `address` = ?', { email })
end

local function byName(value)
    if type(value) ~= 'string' then return nil end
    local name = value:lower():gsub('^@', '')
    if #name < 3 or #name > 20 or name:find('[^a-z0-9_%.]') then return nil end
    return MySQL.single.await('SELECT ' .. ACCOUNT .. ' FROM `te_apps_lifeinvader_accounts` WHERE `name` = ?', { name })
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

local function maySendCode(identifier)
    local now = os.time()
    local list = codeSends[identifier] or {}
    local recent = {}
    for _, at in ipairs(list) do
        if now - at < 600 then recent[#recent + 1] = at end
    end
    if #recent >= 3 then
        codeSends[identifier] = recent
        return false
    end
    recent[#recent + 1] = now
    codeSends[identifier] = recent
    return true
end

local function newCode()
    return ('%06d'):format(math.random(0, 999999))
end

local function mailCode(email, subject, text)
    local ok, success = pcall(function()
        return SendAppMail({ to = email, sender = Config.LifeInvader.sender, subject = subject, message = text })
    end)
    if not ok or not success then
        print(('[te_apps] lifeinvader: mail to %s failed: %s'):format(email, tostring(success)))
        return false
    end
    return true
end

local function ownPhoto(identifier, link)
    if link == nil or link == '' then return true, nil end
    if type(link) ~= 'string' or #link > 500 or not link:match('^https://[%w%.%-]+/') then return false end
    if Social.Hosted(link) then return true, link end
    local number = Tablet.PhoneNumber(identifier)
    if not number then return false end
    local hit = MySQL.scalar.await('SELECT 1 FROM `te_phone_photos` WHERE `phone_number` = ? AND `link` = ? LIMIT 1', { number, link })
    if not hit then return false end
    return true, link
end

local function context(xPlayer)
    local ctx = { accounts = {}, order = {}, own = {} }
    local rows = MySQL.query.await(
        'SELECT `token`, `account`, `stamp` FROM `te_apps_sessions` WHERE `identifier` = ? AND `app` = ? ORDER BY `created_at`, `token` LIMIT 40',
        { xPlayer.identifier, APP })
    if not rows or #rows == 0 then return ctx end

    local ids = {}
    for _, row in ipairs(rows) do ids[#ids + 1] = tonumber(row.account) or 0 end
    local accounts = {}
    for _, acc in ipairs(MySQL.query.await('SELECT ' .. ACCOUNT .. ' FROM `te_apps_lifeinvader_accounts` WHERE `id` IN (?)', { ids }) or {}) do
        accounts[acc.id] = acc
    end

    for _, row in ipairs(rows) do
        local acc = accounts[tonumber(row.account) or 0]
        if acc and not flag(acc.banned) and row.stamp == stampOf(acc) then
            if not ctx.accounts[acc.id] then
                ctx.accounts[acc.id] = { acc = acc, own = true, token = row.token }
                ctx.order[#ctx.order + 1] = acc.id
                ctx.own[#ctx.own + 1] = acc.id
            end
        else
            MySQL.update('DELETE FROM `te_apps_sessions` WHERE `token` = ?', { row.token })
        end
    end
    if #ctx.own == 0 then return ctx end

    local shared = MySQL.query.await([[
        SELECT a.`id`, a.`name`, a.`display`, a.`email`, a.`password`, a.`avatar`, a.`bio`, a.`verified`, a.`banned`, a.`created_by`, a.`cover`, a.`accent`, a.`pinned`, x.`grantee`, x.`role`
        FROM `te_apps_lifeinvader_access` x JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = x.`account`
        WHERE x.`grantee` IN (?) AND a.`banned` = 0 ORDER BY a.`name`
    ]], { ctx.own })
    for _, acc in ipairs(shared or {}) do
        local entry = ctx.accounts[acc.id]
        if not entry then
            ctx.accounts[acc.id] = { acc = acc, own = false, admin = acc.role == 'admin', via = ctx.accounts[acc.grantee] and ctx.accounts[acc.grantee].acc.name or nil }
            ctx.order[#ctx.order + 1] = acc.id
        elseif not entry.own and acc.role == 'admin' then
            entry.admin = true
        end
    end
    return ctx
end

local function actor(ctx, id)
    return ctx.accounts[tonumber(id) or 0]
end

local function manager(xPlayer, ctx, id)
    local entry = actor(ctx, id)
    if not entry then return nil end
    if entry.own and entry.acc.created_by == xPlayer.identifier then return entry, true end
    if entry.admin then return entry, false end
    return nil
end

local function openSession(xPlayer, acc)
    return Sessions.Create(xPlayer.identifier, APP, tostring(acc.id), stampOf(acc), 3)
end

local function notifyAccount(accountId, title, content, except)
    local rows = MySQL.query.await('SELECT DISTINCT `identifier` FROM `te_apps_sessions` WHERE `app` = ? AND `account` = ?', { APP, tostring(accountId) }) or {}
    for _, row in ipairs(rows) do
        if row.identifier ~= except then
            Social.Notify(Tablet.PhoneNumber(row.identifier), APP, title, content)
        end
    end
end

-- accounts taken over from the old phone (apps_birdy import) that belong to this character and have no
-- confirmed mail yet; the owner is the character that had the number of the old account
local function birdyOnPhone(identifier, ctx)
    local list = {}
    for _, acc in ipairs(MySQL.query.await('SELECT ' .. ACCOUNT .. " FROM `te_apps_lifeinvader_accounts` WHERE `source` = 'birdy' AND `email` = '' AND `banned` = 0 AND `created_by` = ?", { identifier }) or {}) do
        if not ctx.accounts[acc.id] then list[#list + 1] = acc end
    end
    return list
end

local function hudAds(src)
    local ok, on, set = Optional('te_hud', 'GetAdsPref', src)
    if not ok or on == nil then return nil end
    local license = GetPlayerIdentifierByType(src, 'license')
    local seen = license and GetResourceKvpInt('lihint:' .. license) == 1
    return { on = on ~= false, hint = not set and not seen }
end

local function hideHint(src)
    local license = GetPlayerIdentifierByType(src, 'license')
    if license then SetResourceKvpInt('lihint:' .. license, 1) end
end

local function adCooldown()
    return Config.LifeInvader.adCooldown * 60
end

local function postRow(row, ctx)
    return {
        id = row.id,
        text = row.text,
        image = row.image,
        ts = row.ts,
        comments = row.comments or 0,
        mine = ctx.accounts[row.aid] ~= nil,
        pinned = flag(row.pinned),
        ad = flag(row.ad),
        account = { id = row.aid, name = row.name, display = row.display, avatar = row.avatar, verified = flag(row.verified) },
    }
end

local REACTIONS = { like = true, love = true, haha = true, wow = true, sad = true, angry = true }

local function decorate(posts, viewer)
    if #posts == 0 then return end
    local ids, byId = {}, {}
    for i, post in ipairs(posts) do
        ids[i] = post.id
        byId[post.id] = post
        post.reacts = {}
        post.reactCount = 0
    end
    for _, row in ipairs(MySQL.query.await(
        'SELECT `post`, `kind`, COUNT(*) AS `n` FROM `te_apps_lifeinvader_reactions` WHERE `post` IN (?) GROUP BY `post`, `kind`', { ids }) or {}) do
        local post = byId[row.post]
        if post and REACTIONS[row.kind] then
            post.reacts[row.kind] = row.n
            post.reactCount = post.reactCount + row.n
        end
    end
    if not viewer then return end
    for _, row in ipairs(MySQL.query.await(
        'SELECT `post`, `kind` FROM `te_apps_lifeinvader_reactions` WHERE `account` = ? AND `post` IN (?)', { viewer, ids }) or {}) do
        if byId[row.post] then byId[row.post].myReact = row.kind end
    end
end

local function tagsOf(text)
    local out, seen = {}, {}
    if type(text) ~= 'string' then return out end
    for raw in text:gmatch('#([%w_\128-\255]+)') do
        local tag = clip(raw, 40)
        local key = tag:lower()
        if tag ~= '' and not seen[key] and #out < 10 then
            seen[key] = true
            out[#out + 1] = tag
        end
    end
    return out
end

local function saveTags(postId, text)
    for _, tag in ipairs(tagsOf(text)) do
        MySQL.query.await('INSERT IGNORE INTO `te_apps_lifeinvader_tags` (`post`, `tag`) VALUES (?, ?)', { postId, tag })
    end
end

schema[#schema + 1] = function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_reactions` (
            `post` INT UNSIGNED NOT NULL,
            `account` INT UNSIGNED NOT NULL,
            `kind` VARCHAR(10) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`post`, `account`),
            KEY `idx_account` (`account`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_tags` (
            `post` INT UNSIGNED NOT NULL,
            `tag` VARCHAR(40) NOT NULL,
            PRIMARY KEY (`post`, `tag`),
            KEY `idx_tag` (`tag`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    local rows = MySQL.query.await([[
        SELECT p.`id`, p.`text` FROM `te_apps_lifeinvader_posts` p
        WHERE p.`text` LIKE '%#%' AND NOT EXISTS (SELECT 1 FROM `te_apps_lifeinvader_tags` t WHERE t.`post` = p.`id`) LIMIT 2000
    ]]) or {}
    for _, row in ipairs(rows) do saveTags(row.id, row.text) end
end

local POST_SELECT = [[
    SELECT p.`id`, p.`text`, p.`image`, p.`ad`, UNIX_TIMESTAMP(p.`created_at`) AS `ts`,
           a.`id` AS `aid`, a.`name`, a.`display`, a.`avatar`, a.`verified`, (a.`pinned` = p.`id`) AS `pinned`,
           (SELECT COUNT(*) FROM `te_apps_lifeinvader_comments` c WHERE c.`post` = p.`id` AND c.`deleted` = 0) AS `comments`
    FROM `te_apps_lifeinvader_posts` p JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = p.`account`
]]

local NOTICES = [[
    SELECT n.`type`, n.`detail`, n.`ts`, n.`target`, n.`post`, n.`snippet`, a.`name`, a.`display`, a.`avatar`, a.`verified`
    FROM (
        SELECT 'react' AS `type`, r.`kind` AS `detail`, UNIX_TIMESTAMP(r.`created_at`) AS `ts`, p.`account` AS `target`, r.`account` AS `actor`, p.`id` AS `post`, LEFT(p.`text`, 90) AS `snippet`
        FROM `te_apps_lifeinvader_reactions` r JOIN `te_apps_lifeinvader_posts` p ON p.`id` = r.`post`
        WHERE p.`account` IN (?) AND p.`deleted` = 0 AND r.`account` <> p.`account`
        UNION ALL
        SELECT 'comment', NULL, UNIX_TIMESTAMP(c.`created_at`), p.`account`, c.`account`, p.`id`, LEFT(c.`text`, 90)
        FROM `te_apps_lifeinvader_comments` c JOIN `te_apps_lifeinvader_posts` p ON p.`id` = c.`post`
        WHERE p.`account` IN (?) AND p.`deleted` = 0 AND c.`deleted` = 0 AND c.`account` <> p.`account`
        UNION ALL
        SELECT 'creact', r.`kind`, UNIX_TIMESTAMP(r.`created_at`), c.`account`, r.`account`, c.`post`, LEFT(c.`text`, 90)
        FROM `te_apps_lifeinvader_comment_reactions` r JOIN `te_apps_lifeinvader_comments` c ON c.`id` = r.`comment`
        JOIN `te_apps_lifeinvader_posts` p ON p.`id` = c.`post`
        WHERE c.`account` IN (?) AND c.`deleted` = 0 AND p.`deleted` = 0 AND r.`account` <> c.`account`
        UNION ALL
        SELECT 'follow', NULL, UNIX_TIMESTAMP(f.`created_at`), f.`followed`, f.`follower`, NULL, NULL
        FROM `te_apps_lifeinvader_follows` f WHERE f.`followed` IN (?)
    ) n JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = n.`actor` AND a.`banned` = 0
    ORDER BY n.`ts` DESC LIMIT %d
]]

local function noticeList(xPlayer, ctx, limit)
    local ids = ctx.order
    if #ids == 0 then return {}, 0 end

    local now = os.time()
    local seen = {}
    for _, row in ipairs(MySQL.query.await(
        'SELECT `account`, UNIX_TIMESTAMP(`seen_at`) AS `ts` FROM `te_apps_lifeinvader_seen` WHERE `identifier` = ?', { xPlayer.identifier }) or {}) do
        seen[row.account] = tonumber(row.ts) or 0
    end
    for _, id in ipairs(ids) do
        if not seen[id] then
            seen[id] = now
            MySQL.query.await('INSERT IGNORE INTO `te_apps_lifeinvader_seen` (`identifier`, `account`) VALUES (?, ?)', { xPlayer.identifier, id })
        end
    end

    local items, unread = {}, 0
    for _, row in ipairs(MySQL.query.await(NOTICES:format(limit), { ids, ids, ids, ids }) or {}) do
        local ts = tonumber(row.ts) or 0
        local fresh = ts > (seen[row.target] or 0)
        if fresh then unread = unread + 1 end
        local target = ctx.accounts[row.target]
        items[#items + 1] = {
            type = row.type,
            detail = row.detail,
            ts = ts,
            post = row.post,
            snippet = row.snippet,
            fresh = fresh,
            to = target and target.acc.name or nil,
            from = { name = row.name, display = row.display, avatar = row.avatar, verified = flag(row.verified) },
        }
    end
    return items, unread
end

Tablet.Apps[APP] = {
    state = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local out = { accounts = {}, max = Config.LifeInvader.maxAccounts }
        out.created = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_accounts` WHERE `created_by` = ? AND `source` IS NULL', { xPlayer.identifier }) or 0
        out.birdy = {}
        for _, acc in ipairs(birdyOnPhone(xPlayer.identifier, ctx)) do
            out.birdy[#out.birdy + 1] = { name = acc.name, display = acc.display, avatar = acc.avatar }
        end
        out.trends = {}
        for _, row in ipairs(MySQL.query.await([[
            SELECT t.`tag`, COUNT(*) AS `n` FROM `te_apps_lifeinvader_tags` t
            JOIN `te_apps_lifeinvader_posts` p ON p.`id` = t.`post` JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = p.`account`
            WHERE p.`deleted` = 0 AND a.`banned` = 0 AND p.`created_at` > NOW() - INTERVAL 7 DAY
            GROUP BY t.`tag` ORDER BY `n` DESC, MAX(p.`id`) DESC LIMIT 8
        ]]) or {}) do
            out.trends[#out.trends + 1] = { tag = row.tag, n = row.n }
        end

        out.firms = {}
        for _, acc in ipairs(MySQL.query.await(
            [[
            SELECT a.`id`, a.`name`, a.`display`, a.`avatar` FROM `te_apps_lifeinvader_accounts` a
            LEFT JOIN `te_apps_lifeinvader_follows` f ON f.`followed` = a.`id`
            WHERE a.`verified` = 1 AND a.`banned` = 0
            GROUP BY a.`id` ORDER BY COUNT(f.`followed`) DESC, a.`display` LIMIT 12
        ]]) or {}) do
            out.firms[#out.firms + 1] = { id = acc.id, name = acc.name, display = acc.display, avatar = acc.avatar, verified = true }
        end

        if #ctx.order > 0 then
            local followers = {}
            for _, row in ipairs(MySQL.query.await(
                'SELECT `followed`, COUNT(*) AS `n` FROM `te_apps_lifeinvader_follows` WHERE `followed` IN (?) GROUP BY `followed`', { ctx.order }) or {}) do
                followers[row.followed] = row.n
            end
            local counts = {}
            for _, row in ipairs(MySQL.query.await(
                'SELECT `account`, COUNT(*) AS `n` FROM `te_apps_lifeinvader_posts` WHERE `account` IN (?) AND `deleted` = 0 GROUP BY `account`',
                { ctx.order }) or {}) do
                counts[row.account] = row.n
            end
            for _, id in ipairs(ctx.order) do
                local entry = ctx.accounts[id]
                local item = public(entry.acc)
                item.own = entry.own
                item.via = entry.via
                item.token = entry.token
                item.creator = entry.own and entry.acc.created_by == xPlayer.identifier
                item.admin = entry.admin == true
                item.posts = counts[id] or 0
                item.followers = followers[id] or 0
                item.location = entry.acc.location
                item.contact = entry.acc.contact
                item.hours = entry.acc.hours
                item.needsEmail = entry.acc.email == ''
                local waiting = emailCodes[id]
                if item.needsEmail and waiting and waiting.by == xPlayer.identifier and waiting.expires > os.time() then
                    item.pendingEmail = waiting.email
                end
                out.accounts[#out.accounts + 1] = item
            end
        end
        out.notices = select(2, noticeList(xPlayer, ctx, 30))
        out.hudAds = hudAds(src)
        return { ok = true, data = out }
    end,

    hudAds = function(src, xPlayer, a)
        if type(a.on) ~= 'boolean' then return { ok = false, reason = 'error' } end
        local ok, done = Optional('te_hud', 'SetAdsPref', src, a.on)
        if not ok or not done then return { ok = false, reason = 'error' } end
        hideHint(src)
        return { ok = true, data = hudAds(src) }
    end,

    hudHint = function(src)
        hideHint(src)
        return { ok = true }
    end,

    notices = function(src, xPlayer, a)
        local items, unread = noticeList(xPlayer, context(xPlayer, a.tokens), 40)
        return { ok = true, data = { items = items, unread = unread } }
    end,

    noticesSeen = function(src, xPlayer, a)
        for _, id in ipairs(context(xPlayer, a.tokens).order) do
            MySQL.query.await(
                'INSERT INTO `te_apps_lifeinvader_seen` (`identifier`, `account`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `seen_at` = CURRENT_TIMESTAMP',
                { xPlayer.identifier, id })
        end
        return { ok = true }
    end,

    register = function(src, xPlayer, a)
        local name = type(a.name) == 'string' and a.name:lower() or ''
        if #name < 3 or #name > 20 or name:find('[^a-z0-9_%.]') then return { ok = false, reason = 'name' } end
        local display = clip(a.display, 40)
        if #display < 2 then return { ok = false, reason = 'display' } end
        if type(a.password) ~= 'string' or #a.password < 6 or #a.password > 64 then return { ok = false, reason = 'password' } end

        local email = type(a.email) == 'string' and a.email:gsub('%s', '') or ''
        if email ~= '' and not email:find('@', 1, true) then email = email .. '@' .. Config.Mail.domain end
        email = #email >= 3 and #email <= 100 and MySQL.scalar.await('SELECT `address` FROM `te_apps_mail_accounts` WHERE `address` = ?', { email }) or nil
        if not email then return { ok = false, reason = 'email' } end

        local count = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_accounts` WHERE `created_by` = ? AND `source` IS NULL', { xPlayer.identifier }) or 0
        if count >= Config.LifeInvader.maxAccounts then return { ok = false, reason = 'limit' } end
        if MySQL.scalar.await('SELECT 1 FROM `te_apps_lifeinvader_accounts` WHERE `name` = ?', { name }) then return { ok = false, reason = 'taken' } end

        local okPhoto, avatar = ownPhoto(xPlayer.identifier, a.avatar)
        if not okPhoto then return { ok = false, reason = 'photo' } end
        if not maySendCode(xPlayer.identifier) then return { ok = false, reason = 'busy' } end

        local code = newCode()
        if not mailCode(email, TE.locale('li_mail_code_subject'), TE.locale('li_mail_signup_body', name, code)) then
            return { ok = false, reason = 'mail' }
        end
        pending[xPlayer.identifier] = {
            name = name, display = display, email = email, hash = GetPasswordHash(a.password), avatar = avatar,
            code = code, tries = 0, expires = os.time() + 900,
        }
        return { ok = true, email = email }
    end,

    pending = function(src, xPlayer)
        local p = pending[xPlayer.identifier]
        if not p or p.expires < os.time() then
            pending[xPlayer.identifier] = nil
            return { ok = true }
        end
        return { ok = true, data = { name = p.name, email = p.email, left = p.expires - os.time() } }
    end,

    cancel = function(src, xPlayer)
        pending[xPlayer.identifier] = nil
        return { ok = true }
    end,

    confirm = function(src, xPlayer, a)
        local p = pending[xPlayer.identifier]
        if not p or p.expires < os.time() then
            pending[xPlayer.identifier] = nil
            return { ok = false, reason = 'expired' }
        end
        if type(a.code) ~= 'string' or a.code:gsub('%s', '') ~= p.code then
            p.tries = p.tries + 1
            if p.tries >= 5 then pending[xPlayer.identifier] = nil end
            return { ok = false, reason = 'code' }
        end
        pending[xPlayer.identifier] = nil

        local count = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_accounts` WHERE `created_by` = ? AND `source` IS NULL', { xPlayer.identifier }) or 0
        if count >= Config.LifeInvader.maxAccounts then return { ok = false, reason = 'limit' } end
        if MySQL.scalar.await('SELECT 1 FROM `te_apps_lifeinvader_accounts` WHERE `name` = ?', { p.name }) then return { ok = false, reason = 'taken' } end

        local id = MySQL.insert.await(
            'INSERT INTO `te_apps_lifeinvader_accounts` (`name`, `display`, `email`, `password`, `avatar`, `created_by`) VALUES (?, ?, ?, ?, ?, ?)',
            { p.name, p.display, p.email, p.hash, p.avatar, xPlayer.identifier })
        if not id then return { ok = false, reason = 'error' } end
        return { ok = true, id = id, token = openSession(xPlayer, { id = id, password = p.hash, banned = 0 }) }
    end,

    login = function(src, xPlayer, a)
        if locked(xPlayer.identifier) then return { ok = false, reason = 'locked' } end
        local acc = byName(a.name)
        if not acc or not verify(a.password, acc.password) then
            noteFail(xPlayer.identifier)
            return { ok = false, reason = 'wrong' }
        end
        fails[xPlayer.identifier] = nil
        if flag(acc.banned) then return { ok = false, reason = 'banned' } end

        local open = MySQL.scalar.await(
            'SELECT COUNT(DISTINCT `account`) FROM `te_apps_sessions` WHERE `identifier` = ? AND `app` = ? AND `account` <> ?',
            { xPlayer.identifier, APP, tostring(acc.id) }) or 0
        if open >= MAX_OPEN then return { ok = false, reason = 'full' } end
        return { ok = true, id = acc.id, token = openSession(xPlayer, acc) }
    end,

    adopt = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        if #ctx.own >= MAX_OPEN then return { ok = false, reason = 'full' } end
        local name = type(a.name) == 'string' and a.name:lower() or ''
        for _, acc in ipairs(birdyOnPhone(xPlayer.identifier, ctx)) do
            if acc.name == name then return { ok = true, id = acc.id, token = openSession(xPlayer, acc) } end
        end
        return { ok = false, reason = 'gone' }
    end,

    logout = function(src, xPlayer, a)
        Sessions.Drop(xPlayer.identifier, APP, a.token)
        return { ok = true }
    end,

    resetStart = function(src, xPlayer, a)
        local acc = byName(a.name)
        if acc and not flag(acc.banned) and maySendCode(xPlayer.identifier) then
            local code = newCode()
            if mailCode(acc.email, TE.locale('li_mail_reset_subject'), TE.locale('li_mail_reset_body', acc.name, code)) then
                resets[acc.id] = { code = code, tries = 0, expires = os.time() + 900 }
            end
        end
        return { ok = true }
    end,

    resetConfirm = function(src, xPlayer, a)
        if locked(xPlayer.identifier) then return { ok = false, reason = 'locked' } end
        if type(a.password) ~= 'string' or #a.password < 6 or #a.password > 64 then return { ok = false, reason = 'password' } end
        local acc = byName(a.name)
        local r = acc and resets[acc.id]
        if not r or r.expires < os.time() then return { ok = false, reason = 'expired' } end
        if type(a.code) ~= 'string' or a.code:gsub('%s', '') ~= r.code then
            r.tries = r.tries + 1
            if r.tries >= 5 then resets[acc.id] = nil end
            noteFail(xPlayer.identifier)
            return { ok = false, reason = 'code' }
        end
        resets[acc.id] = nil
        if flag(acc.banned) then return { ok = false, reason = 'banned' } end

        acc.password = GetPasswordHash(a.password)
        MySQL.update.await('UPDATE `te_apps_lifeinvader_accounts` SET `password` = ? WHERE `id` = ?', { acc.password, acc.id })
        MySQL.update.await('DELETE FROM `te_apps_sessions` WHERE `app` = ? AND `account` = ?', { APP, tostring(acc.id) })
        return { ok = true, id = acc.id, token = openSession(xPlayer, acc) }
    end,

    latest = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local row = MySQL.single.await(POST_SELECT .. ' WHERE p.`deleted` = 0 AND a.`banned` = 0 ORDER BY p.`id` DESC LIMIT 1')
        return { ok = true, data = row and postRow(row, ctx) or nil }
    end,

    feed = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)

        local where = { 'p.`deleted` = 0', 'a.`banned` = 0', 'p.`id` < ?' }
        local params = { math.floor(tonumber(a.before) or MAX_ID) }
        local out = {}
        local pinned
        local viewer = actor(ctx, a.as)
        local single = tonumber(a.post)
        if single then
            where[#where + 1] = 'p.`id` = ?'
            params[#params + 1] = math.floor(single)
        end

        if a.filter == 'verified' then where[#where + 1] = 'a.`verified` = 1' end
        if a.filter == 'ads' and a.profile == nil then where[#where + 1] = 'p.`ad` = 1 AND a.`verified` = 1' end
        if a.filter == 'following' and a.profile == nil then
            if not viewer then return { ok = true, data = { posts = {}, more = false } } end
            where[#where + 1] = '(p.`account` = ? OR p.`account` IN (SELECT f.`followed` FROM `te_apps_lifeinvader_follows` f WHERE f.`follower` = ?))'
            params[#params + 1] = viewer.acc.id
            params[#params + 1] = viewer.acc.id
        end
        if a.profile ~= nil then
            local acc = byName(a.profile)
            if not acc or flag(acc.banned) then return { ok = false, reason = 'gone' } end
            where[#where + 1] = 'p.`account` = ?'
            params[#params + 1] = acc.id
            out.profile = public(acc)
            out.profile.location = acc.location
            out.profile.contact = acc.contact
            out.profile.hours = acc.hours
            out.profile.since = acc.since
            out.profile.followers = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_follows` WHERE `followed` = ?', { acc.id }) or 0
            out.profile.followingCount = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_follows` WHERE `follower` = ?', { acc.id }) or 0
            out.profile.following = viewer ~= nil and MySQL.scalar.await(
                'SELECT 1 FROM `te_apps_lifeinvader_follows` WHERE `follower` = ? AND `followed` = ?', { viewer.acc.id, acc.id }) ~= nil
            out.profile.posts = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_posts` WHERE `account` = ? AND `deleted` = 0', { acc.id }) or 0
            out.profile.likes = MySQL.scalar.await([[
                SELECT COUNT(*) FROM `te_apps_lifeinvader_reactions` r JOIN `te_apps_lifeinvader_posts` p ON p.`id` = r.`post`
                WHERE p.`account` = ? AND p.`deleted` = 0
            ]], { acc.id }) or 0
            if acc.pinned then
                if not a.before then
                    pinned = MySQL.single.await(POST_SELECT .. ' WHERE p.`id` = ? AND p.`account` = ? AND p.`deleted` = 0', { acc.pinned, acc.id })
                end
                where[#where + 1] = 'p.`id` <> ?'
                params[#params + 1] = acc.pinned
            end
        end

        local tag = clip(a.tag, 41):gsub('^#', '')
        if tag ~= '' then
            where[#where + 1] = 'EXISTS (SELECT 1 FROM `te_apps_lifeinvader_tags` t WHERE t.`post` = p.`id` AND t.`tag` = ?)'
            params[#params + 1] = tag
            out.tag = tag
        end

        local q = clip(a.q, 40)
        if #q >= 2 then
            local like = '%' .. q:gsub('[%%_\\]', '\\%0') .. '%'
            where[#where + 1] = 'p.`text` LIKE ?'
            params[#params + 1] = like
            out.people = {}
            for _, acc in ipairs(MySQL.query.await(
                'SELECT `id`, `name`, `display`, `avatar`, `verified` FROM `te_apps_lifeinvader_accounts` WHERE `banned` = 0 AND (`name` LIKE ? OR `display` LIKE ?) ORDER BY `verified` DESC, `display` LIMIT 8',
                { like, like }) or {}) do
                out.people[#out.people + 1] = { id = acc.id, name = acc.name, display = acc.display, avatar = acc.avatar, verified = flag(acc.verified) }
            end
        end

        local main = a.profile == nil and tag == '' and #q < 2 and a.filter ~= 'verified' and a.filter ~= 'ads' and not single
        if main then where[#where + 1] = 'p.`ad` = 0' end

        local rows = MySQL.query.await(
            POST_SELECT .. ' WHERE ' .. table.concat(where, ' AND ') .. (' ORDER BY p.`id` DESC LIMIT %d'):format(PAGE + 1), params) or {}
        out.posts = {}
        if pinned then out.posts[1] = postRow(pinned, ctx) end
        for i = 1, math.min(#rows, PAGE) do out.posts[#out.posts + 1] = postRow(rows[i], ctx) end
        out.more = #rows > PAGE

        if main and not a.before then
            local seed = math.floor(os.time() / 600) + (viewer and viewer.acc.id or 0)
            local ads = MySQL.query.await(POST_SELECT .. ([[
                WHERE p.`ad` = 1 AND p.`deleted` = 0 AND a.`banned` = 0 AND a.`verified` = 1
                  AND p.`created_at` > NOW() - INTERVAL %d DAY
                  AND p.`id` = (SELECT MAX(x.`id`) FROM `te_apps_lifeinvader_posts` x WHERE x.`account` = p.`account` AND x.`ad` = 1 AND x.`deleted` = 0)
                ORDER BY RAND(%d) LIMIT 3
            ]]):format(math.floor(Config.LifeInvader.adDays), seed)) or {}
            if #ads > 0 then
                local merged, at = {}, 1
                local function place()
                    local item = postRow(ads[at], ctx)
                    item.sponsored = true
                    merged[#merged + 1] = item
                    at = at + 1
                end
                local rule = (a.filter == 'following' and Config.LifeInvader.adFollowing) or Config.LifeInvader.adAll or {}
                local first = rule.first or 4
                local every = rule.every or 8
                local max = rule.max or 2
                for i, item in ipairs(out.posts) do
                    merged[#merged + 1] = item
                    if ads[at] and at <= max and i >= first and (i - first) % every == 0 and i < #out.posts then place() end
                end
                out.posts = merged
            end
        end
        decorate(out.posts, viewer and viewer.acc.id or nil)
        return { ok = true, data = out }
    end,

    photos = function(src, xPlayer)
        return Tablet.Apps.contacts.photos(src, xPlayer)
    end,

    comments = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local post = MySQL.single.await('SELECT `id`, `account` FROM `te_apps_lifeinvader_posts` WHERE `id` = ? AND `deleted` = 0', { tonumber(a.post) })
        if not post then return { ok = false, reason = 'gone' } end

        local rows = MySQL.query.await([[
            SELECT c.`id`, c.`text`, UNIX_TIMESTAMP(c.`created_at`) AS `ts`, a.`id` AS `aid`, a.`name`, a.`display`, a.`avatar`, a.`verified`
            FROM `te_apps_lifeinvader_comments` c JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = c.`account`
            WHERE c.`post` = ? AND c.`deleted` = 0 AND a.`banned` = 0 ORDER BY c.`id` LIMIT 100
        ]], { post.id }) or {}
        local out, ids, byId = {}, {}, {}
        local host = ctx.accounts[post.account] ~= nil
        for i, row in ipairs(rows) do
            out[i] = {
                id = row.id, text = row.text, ts = row.ts,
                mine = host or ctx.accounts[row.aid] ~= nil,
                account = { id = row.aid, name = row.name, display = row.display, avatar = row.avatar, verified = flag(row.verified) },
                reacts = {},
            }
            ids[i] = row.id
            byId[row.id] = out[i]
        end
        if #ids > 0 then
            for _, row in ipairs(MySQL.query.await(
                'SELECT `comment`, `kind`, COUNT(*) AS `n` FROM `te_apps_lifeinvader_comment_reactions` WHERE `comment` IN (?) GROUP BY `comment`, `kind`',
                { ids }) or {}) do
                if byId[row.comment] and REACTIONS[row.kind] then byId[row.comment].reacts[row.kind] = row.n end
            end
            local viewer = actor(ctx, a.as)
            if viewer then
                for _, row in ipairs(MySQL.query.await(
                    'SELECT `comment`, `kind` FROM `te_apps_lifeinvader_comment_reactions` WHERE `account` = ? AND `comment` IN (?)',
                    { viewer.acc.id, ids }) or {}) do
                    if byId[row.comment] then byId[row.comment].myReact = row.kind end
                end
            end
        end
        return { ok = true, data = out }
    end,

    post = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.as)
        if not entry then return { ok = false, reason = 'session' } end
        if entry.acc.email == '' then return { ok = false, reason = 'needemail' } end

        local text = clip(a.text, 500)
        local okPhoto, image = ownPhoto(xPlayer.identifier, a.image)
        if not okPhoto then return { ok = false, reason = 'photo' } end
        if text == '' and not image then return { ok = false, reason = 'empty' } end

        local now = GetGameTimer()
        if lastPost[src] and now - lastPost[src] < 15000 then return { ok = false, reason = 'busy' } end
        lastPost[src] = now

        local ad = a.ad == true
        if ad then
            if not flag(entry.acc.verified) then return { ok = false, reason = 'adfirm' } end
            local since = MySQL.scalar.await(
                'SELECT TIMESTAMPDIFF(SECOND, MAX(`created_at`), NOW()) FROM `te_apps_lifeinvader_posts` WHERE `account` = ? AND `ad` = 1', { entry.acc.id })
            local cooldown = adCooldown()
            if since and since < cooldown then
                lastPost[src] = nil
                return { ok = false, reason = 'adwait', wait = cooldown - since }
            end
        end

        local id = MySQL.insert.await('INSERT INTO `te_apps_lifeinvader_posts` (`account`, `text`, `image`, `ad`) VALUES (?, ?, ?, ?)', { entry.acc.id, text, image, ad and 1 or 0 })
        if not id then return { ok = false, reason = 'error' } end
        saveTags(id, text)
        if ad then
            Optional('te_hud', 'AdAll', {
                from = Config.LifeInvader.hudAd or TE.locale('li_hud_ad'),
                title = entry.acc.display,
                text = text ~= '' and text or Config.LifeInvader.hudAdPhoto or TE.locale('li_hud_ad_photo'),
                logo = entry.acc.avatar or '',
                round = true,
            })
        end
        return { ok = true, id = id }
    end,

    reactions = function(src, xPlayer, a)
        local target
        if a.comment then
            target = MySQL.scalar.await([[
                SELECT c.`id` FROM `te_apps_lifeinvader_comments` c JOIN `te_apps_lifeinvader_posts` p ON p.`id` = c.`post`
                WHERE c.`id` = ? AND c.`deleted` = 0 AND p.`deleted` = 0
            ]], { tonumber(a.comment) })
        else
            target = MySQL.scalar.await('SELECT `id` FROM `te_apps_lifeinvader_posts` WHERE `id` = ? AND `deleted` = 0', { tonumber(a.post) })
        end
        if not target then return { ok = false, reason = 'gone' } end
        local rows = MySQL.query.await(([[
            SELECT r.`kind`, a.`id`, a.`name`, a.`display`, a.`avatar`, a.`verified`
            FROM `%s` r JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = r.`account`
            WHERE r.`%s` = ? AND a.`banned` = 0 ORDER BY r.`created_at` DESC LIMIT 200
        ]]):format(a.comment and 'te_apps_lifeinvader_comment_reactions' or 'te_apps_lifeinvader_reactions', a.comment and 'comment' or 'post'),
            { target }) or {}
        local list = {}
        for _, row in ipairs(rows) do
            if REACTIONS[row.kind] then
                list[#list + 1] = { kind = row.kind, account = { id = row.id, name = row.name, display = row.display, avatar = row.avatar, verified = flag(row.verified) } }
            end
        end
        return { ok = true, data = list }
    end,

    emailStart = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.account)
        if not entry or not entry.own then return { ok = false, reason = 'session' } end
        if entry.acc.email ~= '' then return { ok = false, reason = 'done' } end
        local email = mailbox(a.email)
        if not email then return { ok = false, reason = 'email' } end
        if not maySendCode(xPlayer.identifier) then return { ok = false, reason = 'busy' } end

        local code = newCode()
        if not mailCode(email, TE.locale('li_mail_code_subject'), TE.locale('li_mail_link_body', entry.acc.name, code)) then
            return { ok = false, reason = 'mail' }
        end
        emailCodes[entry.acc.id] = { email = email, code = code, tries = 0, expires = os.time() + 900, by = xPlayer.identifier }
        return { ok = true, email = email }
    end,

    emailCancel = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.account)
        if not entry or not entry.own then return { ok = false, reason = 'session' } end
        emailCodes[entry.acc.id] = nil
        return { ok = true }
    end,

    emailConfirm = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.account)
        if not entry or not entry.own then return { ok = false, reason = 'session' } end
        local waiting = emailCodes[entry.acc.id]
        if not waiting or waiting.by ~= xPlayer.identifier or waiting.expires < os.time() then
            emailCodes[entry.acc.id] = nil
            return { ok = false, reason = 'expired' }
        end
        if type(a.code) ~= 'string' or a.code:gsub('%s', '') ~= waiting.code then
            waiting.tries = waiting.tries + 1
            if waiting.tries >= 5 then emailCodes[entry.acc.id] = nil end
            return { ok = false, reason = 'code' }
        end
        emailCodes[entry.acc.id] = nil
        MySQL.update.await(
            'UPDATE `te_apps_lifeinvader_accounts` SET `email` = ?, `created_by` = IF(`created_by` = \'\', ?, `created_by`) WHERE `id` = ? AND `email` = \'\'',
            { waiting.email, xPlayer.identifier, entry.acc.id })
        return { ok = true }
    end,

    react = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.as)
        if not entry then return { ok = false, reason = 'session' } end
        if entry.acc.email == '' then return { ok = false, reason = 'needemail' } end
        local post = MySQL.single.await('SELECT `id`, `account` FROM `te_apps_lifeinvader_posts` WHERE `id` = ? AND `deleted` = 0', { tonumber(a.post) })
        if not post then return { ok = false, reason = 'gone' } end
        if not Social.Rate(src, 'lifeinvader:react', 300) then return { ok = false, reason = 'busy' } end

        local kind = type(a.kind) == 'string' and REACTIONS[a.kind] and a.kind or nil
        local current = MySQL.scalar.await('SELECT `kind` FROM `te_apps_lifeinvader_reactions` WHERE `post` = ? AND `account` = ?', { post.id, entry.acc.id })
        if not kind or kind == current then
            MySQL.update.await('DELETE FROM `te_apps_lifeinvader_reactions` WHERE `post` = ? AND `account` = ?', { post.id, entry.acc.id })
            return { ok = true }
        end
        MySQL.query.await(
            'INSERT INTO `te_apps_lifeinvader_reactions` (`post`, `account`, `kind`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `kind` = VALUES(`kind`)',
            { post.id, entry.acc.id, kind })
        if not current and post.account ~= entry.acc.id then
            notifyAccount(post.account, 'Life Invader', TE.locale('li_notify_react_post', entry.acc.display), xPlayer.identifier)
        end
        return { ok = true, kind = kind }
    end,

    reactComment = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.as)
        if not entry then return { ok = false, reason = 'session' } end
        if entry.acc.email == '' then return { ok = false, reason = 'needemail' } end
        local target = MySQL.single.await([[
            SELECT c.`id`, c.`account` FROM `te_apps_lifeinvader_comments` c JOIN `te_apps_lifeinvader_posts` p ON p.`id` = c.`post`
            WHERE c.`id` = ? AND c.`deleted` = 0 AND p.`deleted` = 0
        ]], { tonumber(a.comment) })
        if not target then return { ok = false, reason = 'gone' } end
        if not Social.Rate(src, 'lifeinvader:react', 300) then return { ok = false, reason = 'busy' } end

        local kind = type(a.kind) == 'string' and REACTIONS[a.kind] and a.kind or nil
        local current = MySQL.scalar.await(
            'SELECT `kind` FROM `te_apps_lifeinvader_comment_reactions` WHERE `comment` = ? AND `account` = ?', { target.id, entry.acc.id })
        if not kind or kind == current then
            MySQL.update.await('DELETE FROM `te_apps_lifeinvader_comment_reactions` WHERE `comment` = ? AND `account` = ?', { target.id, entry.acc.id })
            return { ok = true }
        end
        MySQL.query.await(
            'INSERT INTO `te_apps_lifeinvader_comment_reactions` (`comment`, `account`, `kind`) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE `kind` = VALUES(`kind`)',
            { target.id, entry.acc.id, kind })
        if not current and target.account ~= entry.acc.id then
            notifyAccount(target.account, 'Life Invader', TE.locale('li_notify_react_comment', entry.acc.display), xPlayer.identifier)
        end
        return { ok = true, kind = kind }
    end,

    comment = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.as)
        if not entry then return { ok = false, reason = 'session' } end
        if entry.acc.email == '' then return { ok = false, reason = 'needemail' } end
        local text = clip(a.text, 300)
        if text == '' then return { ok = false, reason = 'empty' } end

        local post = MySQL.single.await('SELECT `id`, `account` FROM `te_apps_lifeinvader_posts` WHERE `id` = ? AND `deleted` = 0', { tonumber(a.post) })
        if not post then return { ok = false, reason = 'gone' } end

        local now = GetGameTimer()
        if lastComment[src] and now - lastComment[src] < 4000 then return { ok = false, reason = 'busy' } end
        lastComment[src] = now

        MySQL.insert.await('INSERT INTO `te_apps_lifeinvader_comments` (`post`, `account`, `text`) VALUES (?, ?, ?)', { post.id, entry.acc.id, text })
        if post.account ~= entry.acc.id then
            notifyAccount(post.account, 'Life Invader', TE.locale('li_notify_comment', entry.acc.display, text), xPlayer.identifier)
        end
        return { ok = true }
    end,

    deletePost = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local post = MySQL.single.await('SELECT `id`, `account` FROM `te_apps_lifeinvader_posts` WHERE `id` = ? AND `deleted` = 0', { tonumber(a.id) })
        if not post then return { ok = false, reason = 'gone' } end
        if not ctx.accounts[post.account] then
            if not Tablet.Moderator(src, APP) then return { ok = false, reason = 'gone' } end
            Tablet.ModLog(src, xPlayer, APP, 'post', post.id)
        end
        MySQL.update.await('UPDATE `te_apps_lifeinvader_posts` SET `deleted` = 1 WHERE `id` = ?', { post.id })
        return { ok = true }
    end,

    deleteComment = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local row = MySQL.single.await([[
            SELECT c.`id`, c.`account`, p.`account` AS `host` FROM `te_apps_lifeinvader_comments` c
            JOIN `te_apps_lifeinvader_posts` p ON p.`id` = c.`post` WHERE c.`id` = ? AND c.`deleted` = 0
        ]], { tonumber(a.id) })
        if not row then return { ok = false, reason = 'gone' } end
        if not (ctx.accounts[row.account] or ctx.accounts[row.host]) then
            if not Tablet.Moderator(src, APP) then return { ok = false, reason = 'gone' } end
            Tablet.ModLog(src, xPlayer, APP, 'comment', row.id)
        end
        MySQL.update.await('UPDATE `te_apps_lifeinvader_comments` SET `deleted` = 1 WHERE `id` = ?', { row.id })
        return { ok = true }
    end,

    report = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.as)
        if not entry then return { ok = false, reason = 'session' } end
        if entry.acc.email == '' then return { ok = false, reason = 'needemail' } end
        local kind = a.kind == 'comment' and 'comment' or 'post'
        local target = tonumber(a.id)
        if not target then return { ok = false, reason = 'gone' } end
        if not Social.Rate(src, 'lifeinvader:report', 3000) then return { ok = false, reason = 'busy' } end

        local known = MySQL.scalar.await(
            'SELECT 1 FROM `te_apps_lifeinvader_reports` WHERE `kind` = ? AND `target` = ? AND `account` = ? AND `done` = 0 LIMIT 1',
            { kind, target, entry.acc.id })
        if not known then
            MySQL.insert.await('INSERT INTO `te_apps_lifeinvader_reports` (`kind`, `target`, `account`, `reason`) VALUES (?, ?, ?, ?)',
                { kind, target, entry.acc.id, clip(a.reason, 200) })
        end
        return { ok = true }
    end,

    update = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.account)
        if not entry or not (entry.own or entry.admin) then return { ok = false, reason = 'session' } end
        local display = clip(a.display, 40)
        if #display < 2 then return { ok = false, reason = 'display' } end

        local avatar = entry.acc.avatar
        if a.avatar ~= avatar then
            local okPhoto, link = ownPhoto(xPlayer.identifier, a.avatar)
            if not okPhoto then return { ok = false, reason = 'photo' } end
            avatar = link
        end
        local cover = entry.acc.cover
        if a.cover ~= cover then
            local okPhoto, link = ownPhoto(xPlayer.identifier, a.cover)
            if not okPhoto then return { ok = false, reason = 'photo' } end
            cover = link
        end
        local accent = type(a.accent) == 'string' and a.accent:match('^#%x%x%x%x%x%x$') and a.accent:lower() or nil
        local function line(value)
            local text = clip(value, 60)
            return text ~= '' and text or nil
        end
        local bio = clip(a.bio, 160)
        MySQL.update.await(
            'UPDATE `te_apps_lifeinvader_accounts` SET `display` = ?, `bio` = ?, `avatar` = ?, `cover` = ?, `accent` = ?, `location` = ?, `contact` = ?, `hours` = ? WHERE `id` = ?',
            { display, bio ~= '' and bio or nil, avatar, cover, accent, line(a.location), line(a.contact), line(a.hours), entry.acc.id })
        return { ok = true }
    end,

    follow = function(src, xPlayer, a)
        local entry = actor(context(xPlayer, a.tokens), a.as)
        if not entry then return { ok = false, reason = 'session' } end
        if entry.acc.email == '' then return { ok = false, reason = 'needemail' } end
        local target = byName(a.name)
        if not target or flag(target.banned) then return { ok = false, reason = 'gone' } end
        if target.id == entry.acc.id then return { ok = false, reason = 'self' } end
        if not Social.Rate(src, 'lifeinvader:follow', 500) then return { ok = false, reason = 'busy' } end

        local has = MySQL.scalar.await(
            'SELECT 1 FROM `te_apps_lifeinvader_follows` WHERE `follower` = ? AND `followed` = ?', { entry.acc.id, target.id })
        if has then
            MySQL.update.await('DELETE FROM `te_apps_lifeinvader_follows` WHERE `follower` = ? AND `followed` = ?', { entry.acc.id, target.id })
        else
            MySQL.query.await('INSERT IGNORE INTO `te_apps_lifeinvader_follows` (`follower`, `followed`) VALUES (?, ?)', { entry.acc.id, target.id })
            notifyAccount(target.id, 'Life Invader', TE.locale('li_notify_follow', entry.acc.display), xPlayer.identifier)
        end
        local count = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_follows` WHERE `followed` = ?', { target.id }) or 0
        return { ok = true, following = not has, followers = count }
    end,

    follows = function(src, xPlayer, a)
        local target = byName(a.name)
        if not target or flag(target.banned) then return { ok = false, reason = 'gone' } end
        local mine, other = 'followed', 'follower'
        if a.kind == 'following' then mine, other = 'follower', 'followed' end
        local rows = MySQL.query.await(([[
            SELECT a.`id`, a.`name`, a.`display`, a.`avatar`, a.`verified`
            FROM `te_apps_lifeinvader_follows` f JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = f.`%s`
            WHERE f.`%s` = ? AND a.`banned` = 0 ORDER BY f.`created_at` DESC LIMIT 200
        ]]):format(other, mine), { target.id }) or {}
        local list = {}
        for i, row in ipairs(rows) do
            list[i] = { id = row.id, name = row.name, display = row.display, avatar = row.avatar, verified = flag(row.verified) }
        end
        return { ok = true, data = list }
    end,

    pin = function(src, xPlayer, a)
        local ctx = context(xPlayer, a.tokens)
        local post = MySQL.single.await('SELECT `id`, `account` FROM `te_apps_lifeinvader_posts` WHERE `id` = ? AND `deleted` = 0', { tonumber(a.post) })
        local entry = post and ctx.accounts[post.account]
        if not entry then return { ok = false, reason = 'gone' } end
        if entry.acc.email == '' then return { ok = false, reason = 'needemail' } end
        local on = a.on ~= false and entry.acc.pinned ~= post.id
        MySQL.update.await('UPDATE `te_apps_lifeinvader_accounts` SET `pinned` = ? WHERE `id` = ?', { on and post.id or nil, entry.acc.id })
        return { ok = true, pinned = on }
    end,

    password = function(src, xPlayer, a)
        if locked(xPlayer.identifier) then return { ok = false, reason = 'locked' } end
        local entry = actor(context(xPlayer, a.tokens), a.account)
        if not entry or not entry.own then return { ok = false, reason = 'session' } end
        if type(a.new) ~= 'string' or #a.new < 6 or #a.new > 64 then return { ok = false, reason = 'password' } end
        if not verify(a.old, entry.acc.password) then
            noteFail(xPlayer.identifier)
            return { ok = false, reason = 'wrong' }
        end
        entry.acc.password = GetPasswordHash(a.new)
        MySQL.update.await('UPDATE `te_apps_lifeinvader_accounts` SET `password` = ? WHERE `id` = ?', { entry.acc.password, entry.acc.id })
        return { ok = true, token = openSession(xPlayer, entry.acc) }
    end,

    shares = function(src, xPlayer, a)
        local entry, owner = manager(xPlayer, context(xPlayer, a.tokens), a.account)
        if not entry then return { ok = false, reason = 'owner' } end
        local rows = MySQL.query.await([[
            SELECT a.`id`, a.`name`, a.`display`, a.`avatar`, x.`role` FROM `te_apps_lifeinvader_access` x
            JOIN `te_apps_lifeinvader_accounts` a ON a.`id` = x.`grantee` WHERE x.`account` = ? ORDER BY (x.`role` = 'admin') DESC, a.`name`
        ]], { entry.acc.id })
        return { ok = true, data = rows or {}, owner = owner }
    end,

    share = function(src, xPlayer, a)
        local entry, owner = manager(xPlayer, context(xPlayer, a.tokens), a.account)
        if not entry then return { ok = false, reason = 'owner' } end
        local target = byName(a.name)
        if not target or flag(target.banned) then return { ok = false, reason = 'unknown' } end
        if target.id == entry.acc.id then return { ok = false, reason = 'self' } end
        local count = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_lifeinvader_access` WHERE `account` = ?', { entry.acc.id }) or 0
        if count >= Config.LifeInvader.maxShares then return { ok = false, reason = 'limit' } end
        MySQL.query.await('INSERT IGNORE INTO `te_apps_lifeinvader_access` (`account`, `grantee`, `granted_by`, `role`) VALUES (?, ?, ?, ?)',
            { entry.acc.id, target.id, xPlayer.identifier, owner and a.admin == true and 'admin' or 'member' })
        return { ok = true }
    end,

    shareRole = function(src, xPlayer, a)
        local entry, owner = manager(xPlayer, context(xPlayer, a.tokens), a.account)
        if not entry or not owner then return { ok = false, reason = 'owner' } end
        MySQL.update.await('UPDATE `te_apps_lifeinvader_access` SET `role` = ? WHERE `account` = ? AND `grantee` = ?',
            { a.admin == true and 'admin' or 'member', entry.acc.id, tonumber(a.grantee) or 0 })
        return { ok = true }
    end,

    unshare = function(src, xPlayer, a)
        local entry, owner = manager(xPlayer, context(xPlayer, a.tokens), a.account)
        if not entry then return { ok = false, reason = 'owner' } end
        local done = MySQL.update.await(
            'DELETE FROM `te_apps_lifeinvader_access` WHERE `account` = ? AND `grantee` = ?' .. (owner and '' or " AND `role` = 'member'"),
            { entry.acc.id, tonumber(a.grantee) or 0 })
        if not owner and (not done or done < 1) then return { ok = false, reason = 'owner' } end
        return { ok = true }
    end,
}

schema[#schema + 1] = function()
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_comment_reactions` (
            `comment` INT UNSIGNED NOT NULL,
            `account` INT UNSIGNED NOT NULL,
            `kind` VARCHAR(10) NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`comment`, `account`),
            KEY `idx_account` (`account`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_follows` (
            `follower` INT UNSIGNED NOT NULL,
            `followed` INT UNSIGNED NOT NULL,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`follower`, `followed`),
            KEY `idx_followed` (`followed`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await("ALTER TABLE `te_apps_lifeinvader_access` ADD COLUMN IF NOT EXISTS `role` VARCHAR(10) NOT NULL DEFAULT 'member'")
    MySQL.query.await([[
        CREATE TABLE IF NOT EXISTS `te_apps_lifeinvader_seen` (
            `identifier` VARCHAR(64) NOT NULL,
            `account` INT UNSIGNED NOT NULL,
            `seen_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`, `account`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]])
    MySQL.query.await('ALTER TABLE `te_apps_lifeinvader_comments` ADD INDEX IF NOT EXISTS `idx_account` (`account`)')
    MySQL.query.await('ALTER TABLE `te_apps_lifeinvader_posts` ADD COLUMN IF NOT EXISTS `ad` TINYINT(1) NOT NULL DEFAULT 0, ADD INDEX IF NOT EXISTS `idx_ad` (`ad`, `created_at`)')
    MySQL.query.await('ALTER TABLE `te_apps_lifeinvader_accounts` ADD COLUMN IF NOT EXISTS `source` VARCHAR(10) DEFAULT NULL')
    MySQL.query.await([[
        ALTER TABLE `te_apps_lifeinvader_accounts`
            ADD COLUMN IF NOT EXISTS `cover` VARCHAR(500) DEFAULT NULL,
            ADD COLUMN IF NOT EXISTS `accent` VARCHAR(7) DEFAULT NULL,
            ADD COLUMN IF NOT EXISTS `location` VARCHAR(60) DEFAULT NULL,
            ADD COLUMN IF NOT EXISTS `contact` VARCHAR(60) DEFAULT NULL,
            ADD COLUMN IF NOT EXISTS `hours` VARCHAR(60) DEFAULT NULL,
            ADD COLUMN IF NOT EXISTS `pinned` INT UNSIGNED DEFAULT NULL
    ]])
    MySQL.query.await('ALTER TABLE `te_apps_lifeinvader_posts` ADD COLUMN IF NOT EXISTS `legacy` VARCHAR(12) DEFAULT NULL, ADD INDEX IF NOT EXISTS `idx_legacy` (`legacy`)')
    MySQL.query.await('ALTER TABLE `te_apps_lifeinvader_comments` ADD COLUMN IF NOT EXISTS `legacy` VARCHAR(12) DEFAULT NULL, ADD INDEX IF NOT EXISTS `idx_legacy` (`legacy`)')
end

local NAME_OK = "LOWER(a.`username`) REGEXP '^[a-z0-9_.]{3,20}$'"

local function scalar(sql, params)
    return MySQL.scalar.await(sql, params or {}) or 0
end

local function birdyCheck()
    print('[te_apps] Birdy -> Life Invader, current state:')
    print(('  Birdy accounts total:                  %d'):format(scalar('SELECT COUNT(*) FROM `phone_twitter_accounts`')))
    print(('  of which invalid name (stay):          %d'):format(scalar('SELECT COUNT(*) FROM `phone_twitter_accounts` a WHERE NOT ' .. NAME_OK)))
    print(('  of which name taken in Life Invader:   %d'):format(scalar("SELECT COUNT(*) FROM `phone_twitter_accounts` a JOIN `te_apps_lifeinvader_accounts` l ON l.`name` = LOWER(a.`username`) WHERE IFNULL(l.`source`, '') <> 'birdy'")))
    print(('  already taken over:                    %d'):format(scalar("SELECT COUNT(*) FROM `te_apps_lifeinvader_accounts` WHERE `source` = 'birdy'")))
    print(('  of which e-mail confirmed:             %d'):format(scalar("SELECT COUNT(*) FROM `te_apps_lifeinvader_accounts` WHERE `source` = 'birdy' AND `email` <> ''")))
    print(('  Birdy posts (without replies):         %d'):format(scalar('SELECT COUNT(*) FROM `phone_twitter_tweets` WHERE `reply_to` IS NULL')))
    print(('  Birdy replies:                         %d'):format(scalar('SELECT COUNT(*) FROM `phone_twitter_tweets` WHERE `reply_to` IS NOT NULL')))
    print(('  posts of private accounts (stay):      %d'):format(scalar('SELECT COUNT(*) FROM `phone_twitter_tweets` t JOIN `phone_twitter_accounts` a ON a.`username` = t.`username` WHERE a.`private` = 1')))
    print(('  Birdy likes:                           %d'):format(scalar('SELECT COUNT(*) FROM `phone_twitter_likes`')))
    print(('  taken over posts / comments:           %d / %d'):format(
        scalar('SELECT COUNT(*) FROM `te_apps_lifeinvader_posts` WHERE `legacy` IS NOT NULL'),
        scalar('SELECT COUNT(*) FROM `te_apps_lifeinvader_comments` WHERE `legacy` IS NOT NULL')))
end

local function birdyImport()
    local accounts = MySQL.update.await([[
        INSERT INTO `te_apps_lifeinvader_accounts` (`name`, `display`, `email`, `password`, `avatar`, `bio`, `created_by`, `created_at`, `source`)
        SELECT LOWER(a.`username`), LEFT(IFNULL(NULLIF(TRIM(a.`display_name`), ''), a.`username`), 40), '', a.`password`,
               IF(a.`profile_image` LIKE 'https://%', LEFT(a.`profile_image`, 500), NULL), NULLIF(TRIM(IFNULL(a.`bio`, '')), ''),
               IFNULL((SELECT d.`owner` FROM `te_phone_devices` d WHERE d.`number` = a.`phone_number` LIMIT 1), ''), a.`date_joined`, 'birdy'
        FROM `phone_twitter_accounts` a
        WHERE ]] .. NAME_OK .. [[ AND NOT EXISTS (SELECT 1 FROM `te_apps_lifeinvader_accounts` l WHERE l.`name` = LOWER(a.`username`))
    ]]) or 0
    print(('[te_apps] Birdy import: %d accounts taken over'):format(accounts))

    local posts = MySQL.update.await([[
        INSERT INTO `te_apps_lifeinvader_posts` (`account`, `text`, `image`, `created_at`, `legacy`)
        SELECT y.`aid`, y.`text`, IF(y.`img` LIKE 'https://%' AND y.`img` NOT REGEXP '\\.(mp4|webm|mov|m4v)', LEFT(y.`img`, 500), NULL), y.`ts`, y.`id`
        FROM (
            SELECT l.`id` AS `aid`, LEFT(TRIM(IFNULL(t.`content`, '')), 600) AS `text`,
                   CASE WHEN JSON_VALID(t.`attachments`) THEN JSON_UNQUOTE(JSON_EXTRACT(t.`attachments`, '$[0]')) END AS `img`,
                   t.`timestamp` AS `ts`, t.`id`
            FROM `phone_twitter_tweets` t
            JOIN `phone_twitter_accounts` a ON a.`username` = t.`username`
            JOIN `te_apps_lifeinvader_accounts` l ON l.`name` = LOWER(a.`username`) AND l.`source` = 'birdy'
            WHERE t.`reply_to` IS NULL AND IFNULL(a.`private`, 0) = 0
              AND NOT EXISTS (SELECT 1 FROM `te_apps_lifeinvader_posts` p WHERE p.`legacy` = t.`id`)
        ) y
        WHERE y.`text` <> '' OR (y.`img` LIKE 'https://%' AND y.`img` NOT REGEXP '\\.(mp4|webm|mov|m4v)')
        ORDER BY y.`ts`, y.`id`
    ]]) or 0
    print(('[te_apps] Birdy import: %d posts taken over'):format(posts))

    local parent, private, postOf, accOf, known = {}, {}, {}, {}, {}
    for _, row in ipairs(MySQL.query.await('SELECT `username`, `private` FROM `phone_twitter_accounts`') or {}) do
        private[row.username:lower()] = flag(row.private)
    end
    for _, row in ipairs(MySQL.query.await('SELECT `id`, `legacy` FROM `te_apps_lifeinvader_posts` WHERE `legacy` IS NOT NULL') or {}) do
        postOf[row.legacy:lower()] = row.id
    end
    for _, row in ipairs(MySQL.query.await("SELECT `id`, `name` FROM `te_apps_lifeinvader_accounts` WHERE `source` = 'birdy'") or {}) do
        accOf[row.name] = row.id
    end
    for _, row in ipairs(MySQL.query.await('SELECT `legacy` FROM `te_apps_lifeinvader_comments` WHERE `legacy` IS NOT NULL') or {}) do
        known[row.legacy:lower()] = true
    end
    local tweets = MySQL.query.await('SELECT `id`, `reply_to`, `username`, `content`, UNIX_TIMESTAMP(`timestamp`) AS `ts` FROM `phone_twitter_tweets` ORDER BY `timestamp`') or {}
    for _, row in ipairs(tweets) do
        if row.reply_to then parent[row.id:lower()] = row.reply_to:lower() end
    end

    local comments = 0
    for index, row in ipairs(tweets) do
        local key = row.id:lower()
        if row.reply_to and not known[key] and not private[row.username:lower()] then
            local root, guard = parent[key], 0
            while root and parent[root] and guard < 30 do
                root = parent[root]
                guard = guard + 1
            end
            local post, account, text = root and postOf[root], accOf[row.username:lower()], clip(row.content, 400)
            if post and account and text ~= '' then
                MySQL.insert.await(
                    'INSERT INTO `te_apps_lifeinvader_comments` (`post`, `account`, `text`, `created_at`, `legacy`) VALUES (?, ?, ?, FROM_UNIXTIME(?), ?)',
                    { post, account, text, row.ts, row.id })
                comments = comments + 1
            end
        end
        if index % 100 == 0 then Wait(0) end
    end
    print(('[te_apps] Birdy import: %d replies taken over as comments'):format(comments))

    local likes = MySQL.update.await([[
        INSERT IGNORE INTO `te_apps_lifeinvader_reactions` (`post`, `account`, `kind`, `created_at`)
        SELECT p.`id`, l.`id`, 'like', k.`timestamp`
        FROM `phone_twitter_likes` k
        JOIN `te_apps_lifeinvader_posts` p ON p.`legacy` = k.`tweet_id`
        JOIN `te_apps_lifeinvader_accounts` l ON l.`name` = LOWER(k.`username`) AND l.`source` = 'birdy'
    ]]) or 0
    print(('[te_apps] Birdy import: %d likes taken over as "like" reactions'):format(likes))

    local replyLikes = MySQL.update.await([[
        INSERT IGNORE INTO `te_apps_lifeinvader_comment_reactions` (`comment`, `account`, `kind`, `created_at`)
        SELECT c.`id`, l.`id`, 'like', k.`timestamp`
        FROM `phone_twitter_likes` k
        JOIN `te_apps_lifeinvader_comments` c ON c.`legacy` = k.`tweet_id`
        JOIN `te_apps_lifeinvader_accounts` l ON l.`name` = LOWER(k.`username`) AND l.`source` = 'birdy'
    ]]) or 0
    print(('[te_apps] Birdy import: %d likes on replies taken over'):format(replyLikes))

    local followed = MySQL.update.await([[
        INSERT IGNORE INTO `te_apps_lifeinvader_follows` (`follower`, `followed`)
        SELECT f.`id`, t.`id`
        FROM `phone_twitter_follows` w
        JOIN `te_apps_lifeinvader_accounts` f ON f.`name` = LOWER(w.`follower`) AND f.`source` = 'birdy'
        JOIN `te_apps_lifeinvader_accounts` t ON t.`name` = LOWER(w.`followed`) AND t.`source` = 'birdy'
        WHERE f.`id` <> t.`id`
    ]]) or 0
    print(('[te_apps] Birdy import: %d follows taken over'):format(followed))

    local tagged = MySQL.query.await([[
        SELECT p.`id`, p.`text` FROM `te_apps_lifeinvader_posts` p
        WHERE p.`legacy` IS NOT NULL AND p.`text` LIKE '%#%' AND NOT EXISTS (SELECT 1 FROM `te_apps_lifeinvader_tags` t WHERE t.`post` = p.`id`)
    ]]) or {}
    for index, row in ipairs(tagged) do
        saveTags(row.id, row.text)
        if index % 100 == 0 then Wait(0) end
    end
    print(('[te_apps] Birdy import done, hashtags read from %d posts. Birdy itself is unchanged.'):format(#tagged))
end

local function birdyUndo()
    local ids = {}
    for _, row in ipairs(MySQL.query.await("SELECT `id` FROM `te_apps_lifeinvader_accounts` WHERE `source` = 'birdy' AND `email` = ''") or {}) do
        ids[#ids + 1] = row.id
    end
    local posts = 0
    for from = 1, #ids, 400 do
        local part, names = {}, {}
        for i = from, math.min(from + 399, #ids) do
            part[#part + 1] = ids[i]
            names[#names + 1] = tostring(ids[i])
        end
        local own = 'SELECT `id` FROM `te_apps_lifeinvader_posts` WHERE `legacy` IS NOT NULL AND `account` IN (?)'
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_reactions` WHERE `account` IN (?)', { part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_reactions` WHERE `post` IN (' .. own .. ')', { part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_follows` WHERE `follower` IN (?) OR `followed` IN (?)', { part, part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_comment_reactions` WHERE `account` IN (?)', { part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_comment_reactions` WHERE `comment` IN (SELECT `id` FROM `te_apps_lifeinvader_comments` WHERE `legacy` IS NOT NULL AND `account` IN (?))', { part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_comment_reactions` WHERE `comment` IN (SELECT `id` FROM `te_apps_lifeinvader_comments` WHERE `post` IN (' .. own .. '))', { part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_comments` WHERE `legacy` IS NOT NULL AND `account` IN (?)', { part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_comments` WHERE `post` IN (' .. own .. ')', { part })
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_tags` WHERE `post` IN (' .. own .. ')', { part })
        posts = posts + (MySQL.update.await('DELETE FROM `te_apps_lifeinvader_posts` WHERE `legacy` IS NOT NULL AND `account` IN (?)', { part }) or 0)
        MySQL.update.await('DELETE FROM `te_apps_lifeinvader_access` WHERE `account` IN (?) OR `grantee` IN (?)', { part, part })
        MySQL.update.await('DELETE FROM `te_apps_sessions` WHERE `app` = ? AND `account` IN (?)', { APP, names })
        MySQL.update.await("DELETE FROM `te_apps_lifeinvader_accounts` WHERE `source` = 'birdy' AND `email` = '' AND `id` IN (?)", { part })
        Wait(0)
    end
    print(('[te_apps] Birdy import undone: %d accounts without a confirmed e-mail and %d of their posts removed. Accounts with a confirmed e-mail stay.'):format(#ids, posts))
end

local birdyBusy = false
TE.command('apps_birdy', { restricted = true }, function(source, args)
    if source ~= 0 then return end
    local mode = args[1]
    local job = mode == 'check' and birdyCheck or mode == 'import' and birdyImport or mode == 'undo' and birdyUndo
    if not job then
        print('[te_apps] apps_birdy check | import | undo')
        return
    end
    if birdyBusy then
        print('[te_apps] A run is already in progress.')
        return
    end
    birdyBusy = true
    CreateThread(function()
        local ok, err = pcall(job)
        birdyBusy = false
        if not ok then print(('[te_apps] apps_birdy %s: %s'):format(mode, err)) end
    end)
end)

AddEventHandler('playerDropped', function()
    lastPost[source] = nil
    lastComment[source] = nil
end)

MySQL.ready(function()
    for _, step in ipairs(schema) do step() end
end)
