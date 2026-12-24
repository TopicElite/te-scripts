local APP = 'darkchat'
local MAX_CHANNELS = 30

local A = Social.Accounts(APP, 'te_apps_darkchat_accounts')

local function channelName(value)
    local name = Social.Clip(value, 50)
    if #name < 2 or name:find('[%c]') then return nil end
    return name
end

local function member(username, name)
    return MySQL.scalar.await(
        'SELECT `channel_name` FROM `te_apps_darkchat_members` WHERE `channel_name` = ? AND `username` = ?', { name, username })
end

Tablet.Apps[APP] = {
    login = function(src, xPlayer, a)
        local acc, token = A.login(xPlayer, a.username, a.password)
        if not acc then return { ok = false, reason = token } end
        return { ok = true, token = token, me = { username = acc.username } }
    end,

    register = function(src, xPlayer, a)
        local name = Social.Name(a.username)
        if not name or #name < 3 then return { ok = false, reason = 'badname' } end
        if type(a.password) ~= 'string' or #a.password < 4 or #a.password > 100 then return { ok = false, reason = 'short' } end
        local number = Tablet.PhoneNumber(xPlayer.identifier)
        if not number then return { ok = false, reason = 'nophone' } end
        if A.find(name) then return { ok = false, reason = 'taken' } end
        if not Social.Rate(src, 'darkchat:register', 15000) then return { ok = false, reason = 'busy' } end
        if not Social.OldPhone(xPlayer.identifier, number) then return { ok = false, reason = 'error' } end
        local ok = pcall(MySQL.insert.await, 'INSERT INTO `te_apps_darkchat_accounts` (`phone_number`, `username`, `password`) VALUES (?, ?, ?)',
            { tostring(number), name, GetPasswordHash(a.password) })
        if not ok then return { ok = false, reason = A.find(name) and 'taken' or 'error' } end
        local acc, token = A.login(xPlayer, name, a.password)
        if not acc then return { ok = false, reason = token } end
        return { ok = true, token = token, me = { username = acc.username } }
    end,

    logout = function(src, xPlayer, a)
        A.logout(xPlayer, a.token)
        return { ok = true }
    end,

    resume = function(src, xPlayer, a)
        local acc, token = A.resume(xPlayer, a.token)
        if not acc then return { ok = true } end
        return { ok = true, token = token, me = { username = acc.username } }
    end,

    me = function(src, xPlayer, a)
        local me = A.session(xPlayer, a.token)
        if not me then return { ok = false, reason = 'session' } end
        return { ok = true, data = { username = me.username } }
    end,

    channels = function(src, xPlayer, a)
        local me = A.session(xPlayer, a.token)
        if not me then return { ok = false, reason = 'session' } end
        local rows = MySQL.query.await([[
            SELECT m.`channel_name` AS `name`, (c.`password` IS NOT NULL) AS `locked`,
                   (SELECT COUNT(*) FROM `te_apps_darkchat_members` x WHERE x.`channel_name` = m.`channel_name`) AS `members`,
                   l.`content`, l.`sender`, UNIX_TIMESTAMP(l.`timestamp`) AS `ts`
            FROM `te_apps_darkchat_members` m
            JOIN `te_apps_darkchat_channels` c ON c.`name` = m.`channel_name`
            LEFT JOIN `te_apps_darkchat_messages` l ON l.`id` = (SELECT MAX(z.`id`) FROM `te_apps_darkchat_messages` z WHERE z.`channel` = m.`channel_name`)
            WHERE m.`username` = ? ORDER BY l.`timestamp` DESC, m.`channel_name` LIMIT 60
        ]], { me.username }) or {}
        local out = {}
        for i, row in ipairs(rows) do
            out[i] = { name = row.name, locked = Social.Flag(row.locked), members = row.members, last = row.content, sender = row.sender, ts = row.ts }
        end
        return { ok = true, data = out }
    end,

    join = function(src, xPlayer, a)
        local me = A.session(xPlayer, a.token)
        if not me then return { ok = false, reason = 'session' } end
        local name = channelName(a.name)
        if not name then return { ok = false, reason = 'name' } end
        if not Social.Rate(src, 'darkchat:join', 1500) then return { ok = false, reason = 'busy' } end

        local count = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_darkchat_members` WHERE `username` = ?', { me.username }) or 0
        if count >= MAX_CHANNELS then return { ok = false, reason = 'limit' } end

        local password = type(a.password) == 'string' and a.password ~= '' and #a.password <= 64 and a.password or nil
        local channel = MySQL.single.await('SELECT `name`, `password` FROM `te_apps_darkchat_channels` WHERE `name` = ?', { name })
        if channel then
            if channel.password then
                if Social.Locked(xPlayer.identifier) then return { ok = false, reason = 'locked' } end
                if not Social.Verify(password, channel.password) then
                    if password then Social.Fail(xPlayer.identifier) end
                    return { ok = false, reason = 'password' }
                end
            end
            name = channel.name
        elseif password then
            MySQL.insert.await('INSERT INTO `te_apps_darkchat_channels` (`name`, `password`) VALUES (?, ?)', { name, GetPasswordHash(password) })
        else
            MySQL.insert.await('INSERT INTO `te_apps_darkchat_channels` (`name`) VALUES (?)', { name })
        end
        MySQL.query.await('INSERT IGNORE INTO `te_apps_darkchat_members` (`channel_name`, `username`) VALUES (?, ?)', { name, me.username })
        return { ok = true, name = name, created = channel == nil }
    end,

    leave = function(src, xPlayer, a)
        local me = A.session(xPlayer, a.token)
        if not me then return { ok = false, reason = 'session' } end
        local name = channelName(a.name)
        if not name then return { ok = false, reason = 'gone' } end
        MySQL.update.await('DELETE FROM `te_apps_darkchat_members` WHERE `channel_name` = ? AND `username` = ?', { name, me.username })
        return { ok = true }
    end,

    messages = function(src, xPlayer, a)
        local me = A.session(xPlayer, a.token)
        if not me then return { ok = false, reason = 'session' } end
        local name = channelName(a.channel)
        name = name and member(me.username, name)
        if not name then return { ok = false, reason = 'gone' } end

        local rows = MySQL.query.await([[
            SELECT `id`, `sender`, `content`, UNIX_TIMESTAMP(`timestamp`) AS `ts` FROM `te_apps_darkchat_messages`
            WHERE `channel` = ? AND `id` < ? ORDER BY `id` DESC LIMIT 80
        ]], { name, math.floor(tonumber(a.before) or 2147483647) }) or {}
        local out = {}
        for i = #rows, 1, -1 do
            local row = rows[i]
            out[#out + 1] = { id = row.id, sender = row.sender, text = row.content or '', ts = row.ts, mine = row.sender == me.username }
        end
        return { ok = true, data = { channel = name, messages = out, more = #rows == 80 } }
    end,

    send = function(src, xPlayer, a)
        local me = A.session(xPlayer, a.token)
        if not me then return { ok = false, reason = 'session' } end
        local text = Social.Clip(a.text, 1000)
        if text == '' then return { ok = false, reason = 'empty' } end
        local name = channelName(a.channel)
        name = name and member(me.username, name)
        if not name then return { ok = false, reason = 'gone' } end
        if not Social.Rate(src, 'darkchat:send', 900) then return { ok = false, reason = 'busy' } end
        MySQL.insert.await('INSERT INTO `te_apps_darkchat_messages` (`channel`, `sender`, `content`) VALUES (?, ?, ?)', { name, me.username, text })
        return { ok = true }
    end,
}
