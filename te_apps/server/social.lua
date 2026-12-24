Social = {}

local CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789'
local fails = {}
local rates = {}

function Social.Clip(value, max)
    if type(value) ~= 'string' then return '' end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(value)
    if not len then return '' end
    if len <= max then return value end
    return value:sub(1, utf8.offset(value, max + 1) - 1)
end

function Social.Flag(value)
    return value == true or value == 1
end

function Social.Name(value)
    if type(value) ~= 'string' then return nil end
    local name = value:gsub('^@', '')
    if #name < 1 or #name > 20 or name:find('[^%w_%.%-]') then return nil end
    return name
end

function Social.Verify(password, hash)
    if type(password) ~= 'string' or password == '' or #password > 100 or type(hash) ~= 'string' then return false end
    local ok, result = pcall(VerifyPasswordHash, password, hash)
    return ok and (result == true or result == 1)
end

function Social.Locked(identifier)
    local f = fails[identifier]
    return f and f.untilAt and f.untilAt > os.time()
end

function Social.Fail(identifier)
    local f = fails[identifier] or { n = 0 }
    f.n = f.n + 1
    if f.n >= 5 then
        f.n = 0
        f.untilAt = os.time() + 300
    end
    fails[identifier] = f
end

function Social.Clear(identifier)
    fails[identifier] = nil
end

function Social.Rate(src, key, ms)
    local now = GetGameTimer()
    local mine = rates[src]
    if not mine then
        mine = {}
        rates[src] = mine
    end
    if mine[key] and now - mine[key] < ms then return false end
    mine[key] = now
    return true
end

function Social.Id(tableName)
    for _ = 1, 20 do
        local out = {}
        for i = 1, 5 do
            local at = math.random(1, #CHARS)
            out[i] = CHARS:sub(at, at)
        end
        local id = table.concat(out)
        if not MySQL.scalar.await(('SELECT 1 FROM `%s` WHERE `id` = ? LIMIT 1'):format(tableName), { id }) then return id end
    end
    return nil
end

function Social.Links(raw, max)
    local out = {}
    if type(raw) ~= 'string' or raw == '' then return out end
    local ok, decoded = pcall(json.decode, raw)
    if not ok or type(decoded) ~= 'table' then return out end
    for i = 1, math.min(#decoded, max or 10) do
        local link = decoded[i]
        if type(link) == 'string' and #link <= 500 and link:match('^https://[%w%.%-]+/') then out[#out + 1] = link end
    end
    return out
end

function Social.Hosted(link, video)
    if type(link) ~= 'string' or #link > 500 then return false end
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
    if video then return ext == 'mp4' or ext == 'webm' end
    return ext == 'png' or ext == 'jpg' or ext == 'jpeg' or ext == 'webp' or ext == 'gif'
end

function Social.Photos(identifier, input, max, video)
    local out, seen = {}, {}
    if type(input) ~= 'table' then return out end
    for i = 1, math.min(#input, max or 4) do
        local link = input[i]
        if type(link) == 'string' and #link <= 500 and link:match('^https://[%w%.%-]+/') and not seen[link] then
            seen[link] = true
            out[#out + 1] = link
        end
    end
    local check = {}
    for _, link in ipairs(out) do
        if not Social.Hosted(link, video) then check[#check + 1] = link end
    end
    if #check == 0 then return out end
    local number = Tablet.PhoneNumber(identifier)
    if not number then return nil end
    local rows = MySQL.query.await(
        'SELECT DISTINCT `link` FROM `te_phone_photos` WHERE `phone_number` = ? AND `link` IN (?) AND `is_video` = ?',
        { number, check, video and 1 or 0 })
    if not rows or #rows < #check then return nil end
    return out
end

function Social.Like(text)
    return '%' .. text:gsub('[%%_\\]', '\\%0') .. '%'
end

function Social.Notify(number, app, title, content)
    if not number or GetResourceState('te_phone') ~= 'started' then return end
    pcall(function()
        exports.te_phone:Notify(tostring(number), { app = app, title = title, text = content })
    end)
end

local function stampOf(hash)
    return tostring(GetHashKey(hash or ''))
end

local function activeKey(xPlayer, app)
    local active = Sessions.Active(xPlayer.identifier, app)
    return active and active:lower() or nil
end

local function resumeSession(xPlayer, app, tableName, token)
    local active = activeKey(xPlayer, app)
    local rows = MySQL.query.await(
        'SELECT `token`, `account`, `stamp` FROM `te_apps_sessions` WHERE `identifier` = ? AND `app` = ? ORDER BY `created_at` DESC, `token`',
        { xPlayer.identifier, app }) or {}
    local pick
    if active then
        for _, row in ipairs(rows) do
            if row.account:lower() == active then pick = row break end
        end
    end
    if not pick then
        for _, row in ipairs(rows) do
            if row.token == token then pick = row break end
        end
    end
    pick = pick or rows[1]
    if not pick then return nil end

    local acc = MySQL.single.await(('SELECT * FROM `%s` WHERE `username` = ?'):format(tableName), { pick.account })
    if not acc or pick.stamp ~= stampOf(acc.password) then
        MySQL.update.await('DELETE FROM `te_apps_sessions` WHERE `token` = ?', { pick.token })
        return nil
    end
    return acc, pick.token
end

function Social.Accounts(app, tableName)
    local A = {}

    function A.find(username)
        local name = Social.Name(username)
        if not name then return nil end
        return MySQL.single.await(('SELECT * FROM `%s` WHERE `username` = ?'):format(tableName), { name })
    end

    function A.session(xPlayer, token)
        if type(token) ~= 'string' or #token ~= 48 or token:find('[^%w]') then return nil end
        local row = MySQL.single.await(
            'SELECT `account`, `stamp` FROM `te_apps_sessions` WHERE `token` = ? AND `identifier` = ? AND `app` = ?',
            { token, xPlayer.identifier, app })
        if not row then return nil end
        local acc = MySQL.single.await(('SELECT * FROM `%s` WHERE `username` = ?'):format(tableName), { row.account })
        if not acc or row.stamp ~= stampOf(acc.password) then
            MySQL.update('DELETE FROM `te_apps_sessions` WHERE `token` = ?', { token })
            return nil
        end
        return acc
    end

    function A.login(xPlayer, username, password)
        if Social.Locked(xPlayer.identifier) then return nil, 'locked' end
        local acc = A.find(username)
        if not acc or not Social.Verify(password, acc.password) then
            Social.Fail(xPlayer.identifier)
            return nil, 'wrong'
        end
        Social.Clear(xPlayer.identifier)
        local token = Sessions.Create(xPlayer.identifier, app, acc.username, stampOf(acc.password))
        Sessions.Activate(xPlayer.identifier, app, acc.username)
        return acc, token
    end

    function A.resume(xPlayer, token)
        return resumeSession(xPlayer, app, tableName, token)
    end

    function A.logout(xPlayer, token)
        Sessions.Drop(xPlayer.identifier, app, token)
    end

    return A
end

function Social.Network(spec)
    local N = { spec = spec }
    local accounts, follows, requests, messages, notes = spec.accounts, spec.follows, spec.requests, spec.messages, spec.notifications

    function N.account(username)
        local name = Social.Name(username)
        if not name then return nil end
        return MySQL.single.await(('SELECT * FROM `%s` WHERE `username` = ?'):format(accounts), { name })
    end

    function N.public(acc)
        return {
            username = acc.username,
            display = acc[spec.display],
            avatar = acc[spec.avatar],
            bio = acc.bio,
            verified = Social.Flag(acc.verified),
            private = Social.Flag(acc.private),
            followers = acc.follower_count,
            followingCount = acc.following_count,
            posts = spec.count and acc[spec.count] or nil,
        }
    end

    function N.session(xPlayer, token)
        if type(token) ~= 'string' or #token ~= 48 or token:find('[^%w]') then return nil end
        local row = MySQL.single.await(
            'SELECT `account`, `stamp` FROM `te_apps_sessions` WHERE `token` = ? AND `identifier` = ? AND `app` = ?',
            { token, xPlayer.identifier, spec.app })
        if not row then return nil end
        local acc = MySQL.single.await(('SELECT * FROM `%s` WHERE `username` = ?'):format(accounts), { row.account })
        if not acc or row.stamp ~= stampOf(acc.password) then
            MySQL.update('DELETE FROM `te_apps_sessions` WHERE `token` = ?', { token })
            return nil
        end
        return acc
    end

    function N.follows(follower, followed)
        return MySQL.scalar.await(('SELECT 1 FROM `%s` WHERE `follower` = ? AND `followed` = ? LIMIT 1'):format(follows), { follower, followed }) ~= nil
    end

    function N.canSee(me, acc)
        return not Social.Flag(acc.private) or acc.username == me.username or N.follows(me.username, acc.username)
    end

    function N.note(target, from, kind, ref)
        if target == from then return end
        if not notes then return end
        local id = Social.Id(notes)
        if not id then return end
        if ref then
            MySQL.insert(('INSERT INTO `%s` (`id`, `username`, `from`, `type`, `%s`) VALUES (?, ?, ?, ?, ?)'):format(notes, spec.ref), { id, target, from, kind, ref })
        else
            MySQL.insert(('INSERT INTO `%s` (`id`, `username`, `from`, `type`) VALUES (?, ?, ?, ?)'):format(notes), { id, target, from, kind })
        end
    end

    N.ops = {
        login = function(src, xPlayer, a)
            if Social.Locked(xPlayer.identifier) then return { ok = false, reason = 'locked' } end
            local acc = N.account(a.username)
            if not acc or not Social.Verify(a.password, acc.password) then
                Social.Fail(xPlayer.identifier)
                return { ok = false, reason = 'wrong' }
            end
            Social.Clear(xPlayer.identifier)
            local token = Sessions.Create(xPlayer.identifier, spec.app, acc.username, stampOf(acc.password))
            Sessions.Activate(xPlayer.identifier, spec.app, acc.username)
            return { ok = true, token = token, me = N.public(acc) }
        end,

        register = spec.display and function(src, xPlayer, a)
            local name = Social.Name(a.username)
            if not name or #name < 3 then return { ok = false, reason = 'badname' } end
            name = name:lower()
            if type(a.password) ~= 'string' or #a.password < 4 or #a.password > 100 then return { ok = false, reason = 'short' } end
            local display = Social.Clip(a.display, 30)
            if display == '' then display = name end
            local okNum, number = Optional('te_phone', 'GetNumber', xPlayer.identifier)
            if not okNum or not number then return { ok = false, reason = 'nophone' } end
            if N.account(name) then return { ok = false, reason = 'taken' } end
            if not Social.Rate(src, spec.app .. ':register', 15000) then return { ok = false, reason = 'busy' } end
            local ok = pcall(MySQL.insert.await,
                ('INSERT INTO `%s` (`%s`, `username`, `password`, `phone_number`) VALUES (?, ?, ?, ?)'):format(accounts, spec.display),
                { display, name, GetPasswordHash(a.password), tostring(number) })
            local acc = N.account(name)
            if not ok or not acc then return { ok = false, reason = acc and 'taken' or 'error' } end
            local token = Sessions.Create(xPlayer.identifier, spec.app, acc.username, stampOf(acc.password))
            Sessions.Activate(xPlayer.identifier, spec.app, acc.username)
            return { ok = true, token = token, me = N.public(acc) }
        end or nil,

        -- own profile: shown name, bio and picture; the picture must come from the gallery (or a known host),
        -- an empty picture removes it
        edit = spec.display and function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            if not Social.Rate(src, spec.app .. ':edit', 2000) then return { ok = false, reason = 'busy' } end
            local display = Social.Clip(a.display, 30)
            if display == '' then return { ok = false, reason = 'noname' } end
            local bio = Social.Clip(a.bio, spec.bioMax or 500)
            local avatar = me[spec.avatar]
            if a.avatar == nil or a.avatar == false or a.avatar == '' then
                avatar = nil
            elseif a.avatar ~= avatar then
                local files = Social.Photos(xPlayer.identifier, { a.avatar }, 1)
                if not files or #files == 0 then return { ok = false, reason = 'photo' } end
                avatar = files[1]
            end
            MySQL.update.await(('UPDATE `%s` SET `%s` = ?, `bio` = ?, `%s` = ? WHERE `username` = ?'):format(accounts, spec.display, spec.avatar),
                { display, bio ~= '' and bio or nil, avatar, me.username })
            local acc = N.account(me.username)
            return { ok = true, me = acc and N.public(acc) or nil }
        end or nil,

        logout = function(src, xPlayer, a)
            Sessions.Drop(xPlayer.identifier, spec.app, a.token)
            return { ok = true }
        end,

        resume = function(src, xPlayer, a)
            local acc, token = resumeSession(xPlayer, spec.app, accounts, a.token)
            if not acc then return { ok = true } end
            return { ok = true, token = token, me = N.public(acc) }
        end,

        accounts = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end

            local rows = MySQL.query.await(
                'SELECT `account`, `stamp` FROM `te_apps_sessions` WHERE `identifier` = ? AND `app` = ? ORDER BY `account`',
                { xPlayer.identifier, spec.app }) or {}
            local list, seen = {}, {}
            for _, row in ipairs(rows) do
                local key = row.account:lower()
                if not seen[key] then
                    seen[key] = true
                    local acc = MySQL.single.await(('SELECT * FROM `%s` WHERE `username` = ?'):format(accounts), { row.account })
                    if acc and row.stamp == stampOf(acc.password) then
                        local entry = N.public(acc)
                        entry.current = acc.username == me.username
                        list[#list + 1] = entry
                    end
                end
            end
            return { ok = true, data = list }
        end,

        switch = function(src, xPlayer, a)
            local name = Social.Name(a.username)
            if not name then return { ok = false, reason = 'gone' } end
            local row = MySQL.single.await(
                'SELECT `token`, `account`, `stamp` FROM `te_apps_sessions` WHERE `identifier` = ? AND `app` = ? AND `account` = ? ORDER BY `created_at` DESC, `token` LIMIT 1',
                { xPlayer.identifier, spec.app, name })
            if not row then return { ok = false, reason = 'gone' } end
            local acc = MySQL.single.await(('SELECT * FROM `%s` WHERE `username` = ?'):format(accounts), { row.account })
            if not acc or row.stamp ~= stampOf(acc.password) then
                MySQL.update.await('DELETE FROM `te_apps_sessions` WHERE `token` = ?', { row.token })
                return { ok = false, reason = 'gone' }
            end
            Sessions.Activate(xPlayer.identifier, spec.app, acc.username)
            return { ok = true, token = row.token, me = N.public(acc) }
        end,

        me = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            return { ok = true, data = N.public(me) }
        end,

        profile = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            local acc = N.account(a.username)
            if not acc then return { ok = false, reason = 'gone' } end
            local out = N.public(acc)
            out.me = acc.username == me.username
            out.following = N.follows(me.username, acc.username)
            out.followsMe = N.follows(acc.username, me.username)
            out.requested = requests ~= nil and MySQL.scalar.await(('SELECT 1 FROM `%s` WHERE `requester` = ? AND `requestee` = ? LIMIT 1'):format(requests), { me.username, acc.username }) ~= nil
            out.visible = N.canSee(me, acc)
            return { ok = true, data = out }
        end,

        follow = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            if not Social.Rate(src, spec.app .. ':follow', 700) then return { ok = false, reason = 'busy' } end
            local acc = N.account(a.username)
            if not acc or acc.username == me.username then return { ok = false, reason = 'gone' } end

            if N.follows(me.username, acc.username) then
                MySQL.update.await(('DELETE FROM `%s` WHERE `follower` = ? AND `followed` = ?'):format(follows), { me.username, acc.username })
                return { ok = true, following = false }
            end
            if requests and Social.Flag(acc.private) then
                local had = MySQL.update.await(('DELETE FROM `%s` WHERE `requester` = ? AND `requestee` = ?'):format(requests), { me.username, acc.username })
                if had and had > 0 then return { ok = true, following = false, requested = false } end
                MySQL.query.await(('INSERT IGNORE INTO `%s` (`requester`, `requestee`) VALUES (?, ?)'):format(requests), { me.username, acc.username })
                return { ok = true, following = false, requested = true }
            end
            MySQL.query.await(('INSERT IGNORE INTO `%s` (`followed`, `follower`) VALUES (?, ?)'):format(follows), { acc.username, me.username })
            N.note(acc.username, me.username, 'follow', nil)
            return { ok = true, following = true }
        end,

        people = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            local q = Social.Clip(a.q, 20)
            if #q < 2 then return { ok = true, data = {} } end
            local like = Social.Like(q)
            local rows = MySQL.query.await(
                ('SELECT * FROM `%s` WHERE `username` LIKE ? OR `%s` LIKE ? ORDER BY `verified` DESC, `follower_count` DESC LIMIT 12'):format(accounts, spec.display),
                { like, like }) or {}
            local out = {}
            for i, acc in ipairs(rows) do out[i] = N.public(acc) end
            return { ok = true, data = out }
        end,

        notifications = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            local rows = MySQL.query.await(([[
                SELECT n.`from`, n.`type`, n.`%s` AS `ref`, UNIX_TIMESTAMP(n.`timestamp`) AS `ts`,
                       a.`%s` AS `display`, a.`%s` AS `avatar`, a.`verified`
                FROM `%s` n LEFT JOIN `%s` a ON a.`username` = n.`from`
                WHERE n.`username` = ? ORDER BY n.`timestamp` DESC LIMIT 40
            ]]):format(spec.ref, spec.display, spec.avatar, notes, accounts), { me.username }) or {}
            local out = {}
            for i, row in ipairs(rows) do
                out[i] = { from = row.from, type = row.type, ref = row.ref, ts = row.ts, display = row.display or row.from, avatar = row.avatar, verified = Social.Flag(row.verified) }
            end
            return { ok = true, data = out }
        end,

        dms = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            local rows = MySQL.query.await(([[
                SELECT `sender`, `recipient`, `content`, `attachments`, UNIX_TIMESTAMP(`timestamp`) AS `ts`
                FROM `%s` WHERE `sender` = ? OR `recipient` = ? ORDER BY `timestamp` DESC LIMIT 400
            ]]):format(messages), { me.username, me.username }) or {}

            local order, seen = {}, {}
            for _, row in ipairs(rows) do
                local partner = row.sender == me.username and row.recipient or row.sender
                local key = partner:lower()
                if not seen[key] and #order < 40 then
                    local text = row.content
                    if (not text or text == '') and row.attachments and row.attachments ~= '' and row.attachments ~= '[]' then text = TE.locale('social_photo') end
                    seen[key] = { username = partner, last = text or '', ts = row.ts, mine = row.sender == me.username }
                    order[#order + 1] = seen[key]
                end
            end
            if #order > 0 then
                local names = {}
                for i, item in ipairs(order) do names[i] = item.username end
                for _, acc in ipairs(MySQL.query.await(('SELECT * FROM `%s` WHERE `username` IN (?)'):format(accounts), { names }) or {}) do
                    local item = seen[acc.username:lower()]
                    if item then
                        item.display = acc[spec.display]
                        item.avatar = acc[spec.avatar]
                        item.verified = Social.Flag(acc.verified)
                    end
                end
            end
            return { ok = true, data = order }
        end,

        thread = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            local acc = N.account(a.username)
            if not acc then return { ok = false, reason = 'gone' } end
            local rows = MySQL.query.await(([[
                SELECT `id`, `sender`, `content`, `attachments`, UNIX_TIMESTAMP(`timestamp`) AS `ts`
                FROM `%s` WHERE (`sender` = ? AND `recipient` = ?) OR (`sender` = ? AND `recipient` = ?)
                ORDER BY `timestamp` DESC LIMIT 80
            ]]):format(messages), { me.username, acc.username, acc.username, me.username }) or {}
            local out = {}
            for i = #rows, 1, -1 do
                local row = rows[i]
                out[#out + 1] = { id = row.id, mine = row.sender == me.username, text = row.content or '', images = Social.Links(row.attachments, 4), ts = row.ts }
            end
            return { ok = true, data = { partner = N.public(acc), messages = out } }
        end,

        send = function(src, xPlayer, a)
            local me = N.session(xPlayer, a.token)
            if not me then return { ok = false, reason = 'session' } end
            local acc = N.account(a.username)
            if not acc or acc.username == me.username then return { ok = false, reason = 'gone' } end
            local text = Social.Clip(a.text, 1000)
            local images = Social.Photos(xPlayer.identifier, a.images, 2)
            if not images then return { ok = false, reason = 'photo' } end
            if text == '' and #images == 0 then return { ok = false, reason = 'empty' } end
            if not Social.Rate(src, spec.app .. ':dm', 1200) then return { ok = false, reason = 'busy' } end

            local id = Social.Id(messages)
            if not id then return { ok = false, reason = 'error' } end
            MySQL.insert.await(('INSERT INTO `%s` (`id`, `sender`, `recipient`, `content`, `attachments`) VALUES (?, ?, ?, ?, ?)'):format(messages),
                { id, me.username, acc.username, text, #images > 0 and json.encode(images) or '[]' })
            Social.Notify(acc.phone_number, spec.app, me[spec.display], text ~= '' and text or TE.locale('social_photo'))
            return { ok = true }
        end,
    }

    return N
end

AddEventHandler('playerDropped', function()
    rates[source] = nil
end)
