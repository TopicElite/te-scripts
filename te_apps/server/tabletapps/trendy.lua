local APP = 'trendy'
local PAGE = 12
local FAR = 4102444800

local N = Social.Network({
    app = APP,
    accounts = 'te_apps_trendy_accounts',
    follows = 'te_apps_trendy_follows',
    display = 'name',
    avatar = 'avatar',
    count = 'video_count',
    bioMax = 100,
})

local SELECT = [[
    SELECT v.`id`, v.`username`, v.`src`, v.`caption`, v.`likes`, v.`comments`, v.`views`, v.`saves`,
           UNIX_TIMESTAMP(v.`timestamp`) AS `ts`, a.`name`, a.`avatar`, a.`verified`,
           EXISTS(SELECT 1 FROM `te_apps_trendy_likes` l WHERE l.`video_id` = v.`id` AND l.`username` = ?) AS `liked`,
           EXISTS(SELECT 1 FROM `te_apps_trendy_saves` s WHERE s.`video_id` = v.`id` AND s.`username` = ?) AS `saved`,
           EXISTS(SELECT 1 FROM `te_apps_trendy_follows` f WHERE f.`followed` = v.`username` AND f.`follower` = ?) AS `following`
    FROM `te_apps_trendy_videos` v JOIN `te_apps_trendy_accounts` a ON a.`username` = v.`username`
]]

local function out(row)
    local src = row.src
    if type(src) ~= 'string' or #src > 500 or not src:match('^https://[%w%.%-]+/') then src = nil end
    return {
        id = row.id,
        src = src,
        caption = row.caption or '',
        likes = math.max(0, row.likes or 0),
        comments = math.max(0, row.comments or 0),
        views = math.max(0, row.views or 0),
        saves = math.max(0, row.saves or 0),
        liked = Social.Flag(row.liked),
        saved = Social.Flag(row.saved),
        following = Social.Flag(row.following),
        ts = row.ts,
        account = { username = row.username, display = row.name, avatar = row.avatar, verified = Social.Flag(row.verified) },
    }
end

local function one(me, id)
    if type(id) ~= 'string' or #id > 10 then return nil end
    return MySQL.single.await(SELECT .. ' WHERE v.`id` = ?', { me.username, me.username, me.username, id })
end

local function toggle(tableName, me, id)
    local had = MySQL.update.await(('DELETE FROM `%s` WHERE `username` = ? AND `video_id` = ?'):format(tableName), { me.username, id })
    if had and had > 0 then return false end
    MySQL.query.await(('INSERT IGNORE INTO `%s` (`username`, `video_id`) VALUES (?, ?)'):format(tableName), { me.username, id })
    return true
end

local ops = {
    login = N.ops.login,
    register = N.ops.register,
    logout = N.ops.logout,
    resume = N.ops.resume,
    accounts = N.ops.accounts,
    switch = N.ops.switch,
    me = N.ops.me,
    edit = N.ops.edit,
    profile = N.ops.profile,
    follow = N.ops.follow,
    people = N.ops.people,
}

ops.feed = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end

    local where = { 'v.`timestamp` < FROM_UNIXTIME(?)' }
    local params = { me.username, me.username, me.username, math.floor(tonumber(a.before) or FAR) }
    if a.user ~= nil then
        local name = Social.Name(a.user)
        if not name then return { ok = false, reason = 'gone' } end
        where[#where + 1] = 'v.`username` = ?'
        params[#params + 1] = name
    elseif a.mode == 'following' then
        where[#where + 1] = 'EXISTS(SELECT 1 FROM `te_apps_trendy_follows` g WHERE g.`follower` = ? AND g.`followed` = v.`username`)'
        params[#params + 1] = me.username
    elseif a.mode == 'saved' then
        where[#where + 1] = 'EXISTS(SELECT 1 FROM `te_apps_trendy_saves` g WHERE g.`username` = ? AND g.`video_id` = v.`id`)'
        params[#params + 1] = me.username
    end

    local rows = MySQL.query.await(SELECT .. ' WHERE ' .. table.concat(where, ' AND ') .. (' ORDER BY v.`timestamp` DESC LIMIT %d'):format(PAGE + 1), params) or {}
    local list = {}
    for i = 1, math.min(#rows, PAGE) do list[i] = out(rows[i]) end
    return { ok = true, data = { videos = list, more = #rows > PAGE } }
end

ops.seen = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    if type(a.id) ~= 'string' or #a.id > 10 then return { ok = false, reason = 'gone' } end
    if not MySQL.scalar.await('SELECT 1 FROM `te_apps_trendy_videos` WHERE `id` = ?', { a.id }) then return { ok = false, reason = 'gone' } end
    MySQL.query.await('INSERT IGNORE INTO `te_apps_trendy_views` (`username`, `video_id`) VALUES (?, ?)', { me.username, a.id })
    return { ok = true }
end

ops.like = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    if not Social.Rate(src, 'trendy:like', 350) then return { ok = false, reason = 'busy' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    return { ok = true, liked = toggle('te_apps_trendy_likes', me, row.id) }
end

ops.save = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    if not Social.Rate(src, 'trendy:save', 350) then return { ok = false, reason = 'busy' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    return { ok = true, saved = toggle('te_apps_trendy_saves', me, row.id) }
end

ops.comments = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    local rows = MySQL.query.await([[
        SELECT c.`id`, c.`reply_to`, c.`username`, c.`comment`, UNIX_TIMESTAMP(c.`timestamp`) AS `ts`, a.`name`, a.`avatar`, a.`verified`
        FROM `te_apps_trendy_comments` c JOIN `te_apps_trendy_accounts` a ON a.`username` = c.`username`
        WHERE c.`video_id` = ? ORDER BY c.`timestamp` ASC LIMIT 150
    ]], { row.id }) or {}
    local list = {}
    for i, c in ipairs(rows) do
        list[i] = {
            id = c.id, reply = c.reply_to ~= nil, text = c.comment, ts = c.ts,
            mine = c.username == me.username or row.username == me.username,
            account = { username = c.username, display = c.name, avatar = c.avatar, verified = Social.Flag(c.verified) },
        }
    end
    return { ok = true, data = list }
end

ops.comment = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local text = Social.Clip(a.text, 550)
    if text == '' then return { ok = false, reason = 'empty' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    if not Social.Rate(src, 'trendy:comment', 3000) then return { ok = false, reason = 'busy' } end
    local id = Social.Id('te_apps_trendy_comments')
    if not id then return { ok = false, reason = 'error' } end
    MySQL.insert.await('INSERT INTO `te_apps_trendy_comments` (`id`, `video_id`, `username`, `comment`) VALUES (?, ?, ?, ?)', { id, row.id, me.username, text })
    return { ok = true }
end

local function dropComment(id)
    MySQL.update.await('DELETE FROM `te_apps_trendy_comments` WHERE `reply_to` = ?', { id })
    MySQL.update.await('DELETE FROM `te_apps_trendy_comments` WHERE `id` = ?', { id })
end

ops.removeComment = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    if type(a.id) ~= 'string' or #a.id > 10 then return { ok = false, reason = 'gone' } end
    local row = MySQL.single.await([[
        SELECT c.`id`, c.`username`, c.`reply_to`, v.`username` AS `host` FROM `te_apps_trendy_comments` c
        JOIN `te_apps_trendy_videos` v ON v.`id` = c.`video_id` WHERE c.`id` = ?
    ]], { a.id })
    if not row or (row.username ~= me.username and row.host ~= me.username) then return { ok = false, reason = 'gone' } end
    dropComment(row.id)
    return { ok = true }
end

ops.upload = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local files = Social.Photos(xPlayer.identifier, { a.video }, 1, true)
    if not files or #files == 0 then return { ok = false, reason = 'photo' } end
    if not Social.Rate(src, 'trendy:upload', 20000) then return { ok = false, reason = 'busy' } end
    local id = Social.Id('te_apps_trendy_videos')
    if not id then return { ok = false, reason = 'error' } end
    MySQL.insert.await('INSERT INTO `te_apps_trendy_videos` (`id`, `username`, `src`, `caption`) VALUES (?, ?, ?, ?)', { id, me.username, files[1], Social.Clip(a.caption, 100) })
    return { ok = true, id = id }
end

ops.videos = function(src, xPlayer)
    local number = Tablet.PhoneNumber(xPlayer.identifier)
    if not number then return { ok = true, data = {} } end
    local rows = MySQL.query.await('SELECT `link` FROM `te_phone_photos` WHERE `phone_number` = ? AND `is_video` = 1 ORDER BY `id` DESC LIMIT 30', { number }) or {}
    local list = {}
    for _, row in ipairs(rows) do
        if type(row.link) == 'string' and row.link:match('^https://[%w%.%-]+/') then list[#list + 1] = row.link end
    end
    return { ok = true, data = list }
end

ops.remove = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local row = one(me, a.id)
    if not row or row.username ~= me.username then return { ok = false, reason = 'gone' } end
    -- the triggers keep the counters of the video and the account
    MySQL.update.await('DELETE FROM `te_apps_trendy_comments` WHERE `video_id` = ?', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_trendy_likes` WHERE `video_id` = ?', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_trendy_saves` WHERE `video_id` = ?', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_trendy_views` WHERE `video_id` = ?', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_trendy_videos` WHERE `id` = ?', { row.id })
    return { ok = true }
end

Tablet.Apps[APP] = ops

-- One-time import from lb-phone (phone_tiktok_*): only with Config.Trendy.import, only when the old tables
-- exist and te_apps_trendy_accounts is still empty. Copies rows, the triggers count again. Columns the old
-- tables lack are left at their defaults.
local IMPORT = {
    { 'te_apps_trendy_accounts', 'phone_tiktok_accounts', { 'username', 'name', 'password', 'phone_number', 'avatar', 'bio', 'verified', 'date_joined' }, { 'username', 'name', 'password', 'phone_number' } },
    { 'te_apps_trendy_follows', 'phone_tiktok_follows', { 'followed', 'follower' } },
    { 'te_apps_trendy_videos', 'phone_tiktok_videos', { 'id', 'username', 'src', 'caption', 'timestamp' }, { 'id', 'username', 'src' } },
    { 'te_apps_trendy_likes', 'phone_tiktok_likes', { 'username', 'video_id' } },
    { 'te_apps_trendy_saves', 'phone_tiktok_saves', { 'username', 'video_id' } },
    { 'te_apps_trendy_views', 'phone_tiktok_views', { 'username', 'video_id' } },
    { 'te_apps_trendy_comments', 'phone_tiktok_comments', { 'id', 'video_id', 'username', 'reply_to', 'comment', 'timestamp' }, { 'id', 'video_id', 'username', 'comment' } },
}

local function columnsOf(tableName)
    local have = {}
    for _, row in ipairs(MySQL.query.await(
        'SELECT `COLUMN_NAME` AS `name` FROM information_schema.COLUMNS WHERE `TABLE_SCHEMA` = DATABASE() AND `TABLE_NAME` = ?', { tableName }) or {}) do
        have[row.name] = true
    end
    return have
end

local function importOld()
    if type(Config.Trendy) ~= 'table' or Config.Trendy.import == false then return end
    if not next(columnsOf('phone_tiktok_accounts')) then return end
    if MySQL.scalar.await('SELECT 1 FROM `te_apps_trendy_accounts` LIMIT 1') then return end
    print('[te_apps] Trendy: taking over the lb-phone tables phone_tiktok_* once')
    for _, step in ipairs(IMPORT) do
        local into, from, wanted, needed = step[1], step[2], step[3], step[4] or step[3]
        local have = columnsOf(from)
        local missing = false
        for _, col in ipairs(needed) do
            if not have[col] then missing = true end
        end
        if missing then
            print(('[te_apps] Trendy: %s skipped (table or columns missing)'):format(from))
        else
            local cols = {}
            for _, col in ipairs(wanted) do
                if have[col] then cols[#cols + 1] = '`' .. col .. '`' end
            end
            local list = table.concat(cols, ', ')
            local ok, n = pcall(MySQL.update.await, ('INSERT IGNORE INTO `%s` (%s) SELECT %s FROM `%s`'):format(into, list, list, from))
            print(('[te_apps] Trendy: %s -> %s: %s'):format(from, into, ok and tostring(n or 0) or tostring(n)))
        end
    end
end

CreateThread(function()
    Schema.Wait()
    local ok, err = pcall(importOld)
    if not ok then print(('^1[te_apps] Trendy import: %s^0'):format(tostring(err))) end
end)
