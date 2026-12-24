local APP = 'instapic'
local PAGE = 18
local FAR = 4102444800

local N = Social.Network({
    app = APP,
    accounts = 'te_apps_instapic_accounts',
    follows = 'te_apps_instapic_follows',
    requests = 'te_apps_instapic_follow_requests',
    messages = 'te_apps_instapic_messages',
    notifications = 'te_apps_instapic_notifications',
    ref = 'post_id',
    display = 'display_name',
    avatar = 'profile_image',
    count = 'post_count',
})

local SELECT = [[
    SELECT p.`id`, p.`username`, p.`media`, p.`caption`, p.`location`, p.`like_count`, p.`comment_count`,
           UNIX_TIMESTAMP(p.`timestamp`) AS `ts`, a.`display_name`, a.`profile_image`, a.`verified`,
           EXISTS(SELECT 1 FROM `te_apps_instapic_likes` l WHERE l.`id` = p.`id` AND l.`username` = ? AND l.`is_comment` = 0) AS `liked`
    FROM `te_apps_instapic_posts` p JOIN `te_apps_instapic_accounts` a ON a.`username` = p.`username`
]]
local VISIBLE = '(IFNULL(a.`private`, 0) = 0 OR a.`username` = ? OR EXISTS(SELECT 1 FROM `te_apps_instapic_follows` f WHERE f.`follower` = ? AND f.`followed` = a.`username`))'

local function out(row)
    return {
        id = row.id,
        images = Social.Links(row.media, 10),
        caption = row.caption or '',
        location = row.location,
        likes = math.max(0, row.like_count or 0),
        comments = math.max(0, row.comment_count or 0),
        liked = Social.Flag(row.liked),
        ts = row.ts,
        account = { username = row.username, display = row.display_name, avatar = row.profile_image, verified = Social.Flag(row.verified) },
    }
end

local function one(me, id)
    if type(id) ~= 'string' or #id > 50 then return nil end
    return MySQL.single.await(SELECT .. ' WHERE p.`id` = ? AND ' .. VISIBLE, { me.username, id, me.username, me.username })
end

local ops = N.ops

ops.feed = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end

    local where = { VISIBLE, 'p.`timestamp` < FROM_UNIXTIME(?)' }
    local params = { me.username, me.username, me.username, math.floor(tonumber(a.before) or FAR) }

    if a.user ~= nil then
        local name = Social.Name(a.user)
        if not name then return { ok = false, reason = 'gone' } end
        where[#where + 1] = 'p.`username` = ?'
        params[#params + 1] = name
    elseif a.mode ~= 'explore' then
        where[#where + 1] = '(p.`username` = ? OR EXISTS(SELECT 1 FROM `te_apps_instapic_follows` g WHERE g.`follower` = ? AND g.`followed` = p.`username`))'
        params[#params + 1] = me.username
        params[#params + 1] = me.username
    end

    local rows = MySQL.query.await(SELECT .. ' WHERE ' .. table.concat(where, ' AND ') .. (' ORDER BY p.`timestamp` DESC LIMIT %d'):format(PAGE + 1), params) or {}
    local list = {}
    for i = 1, math.min(#rows, PAGE) do list[i] = out(rows[i]) end
    return { ok = true, data = { posts = list, more = #rows > PAGE } }
end

ops.view = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end

    local rows = MySQL.query.await([[
        SELECT c.`id`, c.`username`, c.`comment`, UNIX_TIMESTAMP(c.`timestamp`) AS `ts`, a.`display_name`, a.`profile_image`, a.`verified`
        FROM `te_apps_instapic_comments` c JOIN `te_apps_instapic_accounts` a ON a.`username` = c.`username`
        WHERE c.`post_id` = ? ORDER BY c.`timestamp` ASC LIMIT 150
    ]], { row.id }) or {}
    local comments = {}
    for i, c in ipairs(rows) do
        comments[i] = {
            id = c.id, text = c.comment, ts = c.ts,
            mine = c.username == me.username or row.username == me.username,
            account = { username = c.username, display = c.display_name, avatar = c.profile_image, verified = Social.Flag(c.verified) },
        }
    end
    return { ok = true, data = { post = out(row), comments = comments } }
end

ops.post = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local images = Social.Photos(xPlayer.identifier, a.images, 5)
    if not images then return { ok = false, reason = 'photo' } end
    if #images == 0 then return { ok = false, reason = 'empty' } end
    if not Social.Rate(src, 'instapic:post', 8000) then return { ok = false, reason = 'busy' } end

    local id = Social.Id('te_apps_instapic_posts')
    if not id then return { ok = false, reason = 'error' } end
    MySQL.insert.await(
        'INSERT INTO `te_apps_instapic_posts` (`id`, `media`, `caption`, `location`, `username`) VALUES (?, ?, ?, NULLIF(?, \'\'), ?)',
        { id, json.encode(images), Social.Clip(a.caption, 500), Social.Clip(a.location, 50), me.username })
    return { ok = true, id = id }
end

ops.like = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    if not Social.Rate(src, 'instapic:like', 350) then return { ok = false, reason = 'busy' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    if Social.Flag(row.liked) then
        MySQL.update.await('DELETE FROM `te_apps_instapic_likes` WHERE `id` = ? AND `username` = ? AND `is_comment` = 0', { row.id, me.username })
        return { ok = true, liked = false }
    end
    MySQL.query.await('INSERT IGNORE INTO `te_apps_instapic_likes` (`id`, `username`, `is_comment`) VALUES (?, ?, 0)', { row.id, me.username })
    N.note(row.username, me.username, 'like_photo', row.id)
    return { ok = true, liked = true }
end

ops.comment = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local text = Social.Clip(a.text, 500)
    if text == '' then return { ok = false, reason = 'empty' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    if not Social.Rate(src, 'instapic:comment', 3000) then return { ok = false, reason = 'busy' } end

    local id = Social.Id('te_apps_instapic_comments')
    if not id then return { ok = false, reason = 'error' } end
    MySQL.insert.await('INSERT INTO `te_apps_instapic_comments` (`id`, `post_id`, `username`, `comment`) VALUES (?, ?, ?, ?)', { id, row.id, me.username, text })
    N.note(row.username, me.username, 'comment', row.id)
    return { ok = true }
end

MySQL.ready(function()
    TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_apps_instapic_reports` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `kind` VARCHAR(10) NOT NULL,
            `target` VARCHAR(50) NOT NULL,
            `reporter` VARCHAR(50) NOT NULL,
            `reason` VARCHAR(200) NOT NULL DEFAULT '',
            `done` TINYINT(1) NOT NULL DEFAULT 0,
            `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`),
            KEY `idx_open` (`done`, `kind`, `target`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
    ]] })
end)

ops.report = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local kind = a.kind == 'comment' and 'comment' or 'post'
    if type(a.id) ~= 'string' or #a.id > 50 then return { ok = false, reason = 'gone' } end
    if not Social.Rate(src, 'instapic:report', 3000) then return { ok = false, reason = 'busy' } end
    local exists = kind == 'post'
        and MySQL.scalar.await('SELECT 1 FROM `te_apps_instapic_posts` WHERE `id` = ?', { a.id })
        or MySQL.scalar.await('SELECT 1 FROM `te_apps_instapic_comments` WHERE `id` = ?', { a.id })
    if not exists then return { ok = false, reason = 'gone' } end
    local known = MySQL.scalar.await(
        'SELECT 1 FROM `te_apps_instapic_reports` WHERE `kind` = ? AND `target` = ? AND `reporter` = ? AND `done` = 0 LIMIT 1',
        { kind, a.id, me.username })
    if not known then
        MySQL.insert.await('INSERT INTO `te_apps_instapic_reports` (`kind`, `target`, `reporter`, `reason`) VALUES (?, ?, ?, ?)',
            { kind, a.id, me.username, Social.Clip(a.reason, 200) })
    end
    return { ok = true }
end

ops.removeComment = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    if type(a.id) ~= 'string' or #a.id > 10 then return { ok = false, reason = 'gone' } end
    local row = MySQL.single.await([[
        SELECT c.`id`, c.`username`, p.`username` AS `host` FROM `te_apps_instapic_comments` c
        JOIN `te_apps_instapic_posts` p ON p.`id` = c.`post_id` WHERE c.`id` = ?
    ]], { a.id })
    if not row then return { ok = false, reason = 'gone' } end
    if row.username ~= me.username and row.host ~= me.username then
        if not Tablet.Moderator(src, APP) then return { ok = false, reason = 'gone' } end
        Tablet.ModLog(src, xPlayer, APP, 'comment', row.id)
    end
    MySQL.update.await('DELETE FROM `te_apps_instapic_likes` WHERE `id` = ? AND `is_comment` = 1', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_instapic_comments` WHERE `id` = ?', { row.id })
    return { ok = true }
end

ops.remove = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local row = one(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    if row.username ~= me.username then
        if not Tablet.Moderator(src, APP) then return { ok = false, reason = 'gone' } end
        Tablet.ModLog(src, xPlayer, APP, 'post', row.id)
    end
    for _, comment in ipairs(MySQL.query.await('SELECT `id` FROM `te_apps_instapic_comments` WHERE `post_id` = ?', { row.id }) or {}) do
        MySQL.update.await('DELETE FROM `te_apps_instapic_likes` WHERE `id` = ? AND `is_comment` = 1', { comment.id })
    end
    MySQL.update.await('DELETE FROM `te_apps_instapic_comments` WHERE `post_id` = ?', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_instapic_likes` WHERE `id` = ? AND `is_comment` = 0', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_instapic_notifications` WHERE `post_id` = ?', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_instapic_posts` WHERE `id` = ?', { row.id })
    return { ok = true }
end

local STORY_LIVE = 's.`timestamp` > NOW() - INTERVAL 24 HOUR'

local function storyText(meta)
    if type(meta) ~= 'string' or meta == '' then return nil end
    local ok, data = pcall(json.decode, meta)
    if ok and type(data) == 'table' and type(data.text) == 'string' then return data.text end
    return nil
end

local function storyRow(me, id)
    if type(id) ~= 'string' or #id > 10 then return nil end
    return MySQL.single.await(([[
        SELECT s.`id`, s.`username` FROM `te_apps_instapic_stories` s JOIN `te_apps_instapic_accounts` a ON a.`username` = s.`username`
        WHERE s.`id` = ? AND %s AND %s
    ]]):format(STORY_LIVE, VISIBLE), { id, me.username, me.username })
end

ops.stories = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local rows = MySQL.query.await(([[
        SELECT s.`id`, s.`username`, s.`image`, s.`metadata`, UNIX_TIMESTAMP(s.`timestamp`) AS `ts`,
               a.`display_name`, a.`profile_image`, a.`verified`,
               EXISTS(SELECT 1 FROM `te_apps_instapic_stories_views` v WHERE v.`story_id` = s.`id` AND v.`viewer` = ?) AS `seen`
        FROM `te_apps_instapic_stories` s JOIN `te_apps_instapic_accounts` a ON a.`username` = s.`username`
        WHERE %s AND (s.`username` = ? OR EXISTS(SELECT 1 FROM `te_apps_instapic_follows` f WHERE f.`follower` = ? AND f.`followed` = s.`username`))
        ORDER BY s.`timestamp` ASC LIMIT 300
    ]]):format(STORY_LIVE), { me.username, me.username, me.username }) or {}

    local groups, byName = {}, {}
    for _, row in ipairs(rows) do
        local g = byName[row.username]
        if not g then
            g = {
                account = { username = row.username, display = row.display_name, avatar = row.profile_image, verified = Social.Flag(row.verified) },
                mine = row.username == me.username, seen = true, last = 0, items = {},
            }
            byName[row.username] = g
            groups[#groups + 1] = g
        end
        local seen = g.mine or Social.Flag(row.seen)
        if not seen then g.seen = false end
        g.last = math.max(g.last, row.ts or 0)
        g.items[#g.items + 1] = { id = row.id, image = row.image, text = storyText(row.metadata), ts = row.ts, seen = seen }
    end
    table.sort(groups, function(x, y)
        if x.mine ~= y.mine then return x.mine end
        if x.seen ~= y.seen then return not x.seen end
        return x.last > y.last
    end)
    return { ok = true, data = groups }
end

ops.storySeen = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local row = storyRow(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    if row.username ~= me.username then
        MySQL.query.await('INSERT IGNORE INTO `te_apps_instapic_stories_views` (`story_id`, `viewer`) VALUES (?, ?)', { row.id, me.username })
    end
    return { ok = true }
end

ops.storyPost = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local images = Social.Photos(xPlayer.identifier, { a.image }, 1)
    if not images then return { ok = false, reason = 'photo' } end
    if #images == 0 then return { ok = false, reason = 'empty' } end
    if not Social.Rate(src, 'instapic:story', 8000) then return { ok = false, reason = 'busy' } end
    local id = Social.Id('te_apps_instapic_stories')
    if not id then return { ok = false, reason = 'error' } end
    local text = Social.Clip(a.text, 120)
    MySQL.insert.await('INSERT INTO `te_apps_instapic_stories` (`id`, `username`, `image`, `metadata`) VALUES (?, ?, ?, ?)',
        { id, me.username, images[1], text ~= '' and json.encode({ text = text }) or nil })
    return { ok = true, id = id }
end

ops.storyRemove = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local row = storyRow(me, a.id)
    if not row then return { ok = false, reason = 'gone' } end
    if row.username ~= me.username then
        if not Tablet.Moderator(src, APP) then return { ok = false, reason = 'gone' } end
        Tablet.ModLog(src, xPlayer, APP, 'story', row.id)
    end
    MySQL.update.await('DELETE FROM `te_apps_instapic_stories_views` WHERE `story_id` = ?', { row.id })
    MySQL.update.await('DELETE FROM `te_apps_instapic_stories` WHERE `id` = ?', { row.id })
    return { ok = true }
end

ops.storyViews = function(src, xPlayer, a)
    local me = N.session(xPlayer, a.token)
    if not me then return { ok = false, reason = 'session' } end
    local row = storyRow(me, a.id)
    if not row or row.username ~= me.username then return { ok = false, reason = 'gone' } end
    local rows = MySQL.query.await([[
        SELECT v.`viewer`, UNIX_TIMESTAMP(v.`timestamp`) AS `ts`, a.`display_name`, a.`profile_image`, a.`verified`
        FROM `te_apps_instapic_stories_views` v JOIN `te_apps_instapic_accounts` a ON a.`username` = v.`viewer`
        WHERE v.`story_id` = ? ORDER BY v.`timestamp` DESC LIMIT 200
    ]], { row.id }) or {}
    local list = {}
    for i, v in ipairs(rows) do
        list[i] = { username = v.viewer, display = v.display_name, avatar = v.profile_image, verified = Social.Flag(v.verified), ts = v.ts }
    end
    return { ok = true, data = list }
end

Tablet.Apps[APP] = ops
