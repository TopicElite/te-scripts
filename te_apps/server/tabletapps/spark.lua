local APP = 'spark'
local CHARS = 'abcdefghijklmnopqrstuvwxyz0123456789'

local handles = {}

local function handle(src, number)
    local mine = handles[src]
    if not mine then
        mine = { byNumber = {}, byKey = {} }
        handles[src] = mine
    end
    if mine.byNumber[number] then return mine.byNumber[number] end
    local key
    repeat
        local out = {}
        for i = 1, 10 do
            local at = math.random(1, #CHARS)
            out[i] = CHARS:sub(at, at)
        end
        key = table.concat(out)
    until not mine.byKey[key]
    mine.byNumber[number] = key
    mine.byKey[key] = number
    return key
end

local function numberOf(src, key)
    local mine = handles[src]
    return mine and type(key) == 'string' and mine.byKey[key] or nil
end

local function account(xPlayer)
    local number = Tablet.PhoneNumber(xPlayer.identifier)
    if not number then return nil, 'nophone' end
    local acc = MySQL.single.await(
        'SELECT `name`, `phone_number`, `photos`, `bio`, `is_male`, `interested_men`, `interested_women`, DATE_FORMAT(`dob`, \'%Y-%m-%d\') AS `dob`, TIMESTAMPDIFF(YEAR, `dob`, CURDATE()) AS `age` FROM `te_apps_spark_accounts` WHERE `phone_number` = ?',
        { tostring(number) })
    if not acc then return nil, 'noaccount' end
    return acc
end

local function match(me, other)
    return MySQL.single.await([[
        SELECT `phone_number_1`, `phone_number_2` FROM `te_apps_spark_matches`
        WHERE (`phone_number_1` = ? AND `phone_number_2` = ?) OR (`phone_number_1` = ? AND `phone_number_2` = ?) LIMIT 1
    ]], { me, other, other, me })
end

local function bit(value)
    return Social.Flag(value) and 1 or 0
end

local function birthday(value)
    if type(value) ~= 'string' then return nil end
    local y, m, d = value:match('^(%d%d%d%d)%-(%d%d)%-(%d%d)$')
    y, m, d = tonumber(y), tonumber(m), tonumber(d)
    if not y or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
    local t = os.time({ year = y, month = m, day = d, hour = 12 })
    local back = t and os.date('*t', t)
    if not back or back.day ~= d or back.month ~= m then return nil end
    local now = os.date('*t')
    local age = now.year - y - ((now.month < m or (now.month == m and now.day < d)) and 1 or 0)
    if age < 18 or age > 99 then return nil end
    return ('%04d-%02d-%02d'):format(y, m, d)
end

local function profile(acc)
    return {
        name = acc.name, age = acc.age, bio = acc.bio, photos = Social.Links(acc.photos, 6),
        dob = acc.dob, male = Social.Flag(acc.is_male), men = Social.Flag(acc.interested_men), women = Social.Flag(acc.interested_women),
    }
end

Tablet.Apps[APP] = {
    me = function(src, xPlayer)
        local acc, reason = account(xPlayer)
        if not acc then return { ok = false, reason = reason } end
        MySQL.update('UPDATE `te_apps_spark_accounts` SET `active` = 1, `last_seen` = NOW() WHERE `phone_number` = ?', { acc.phone_number })
        return { ok = true, data = profile(acc) }
    end,

    save = function(src, xPlayer, a)
        local number = Tablet.PhoneNumber(xPlayer.identifier)
        if not number then return { ok = false, reason = 'nophone' } end
        number = tostring(number)
        local name = Social.Clip(a.name, 50)
        if utf8.len(name) < 2 then return { ok = false, reason = 'name' } end
        local dob = birthday(a.dob)
        if not dob then return { ok = false, reason = 'dob' } end
        local men, women = a.men == true, a.women == true
        if not men and not women then return { ok = false, reason = 'interest' } end
        local photos = Social.Photos(xPlayer.identifier, a.photos, 6)
        if not photos then return { ok = false, reason = 'photo' } end
        if #photos == 0 then return { ok = false, reason = 'nophoto' } end
        local bio = Social.Clip(a.bio, 500)
        if not Social.Rate(src, 'spark:save', 3000) then return { ok = false, reason = 'busy' } end
        if not Social.OldPhone(xPlayer.identifier, number) then return { ok = false, reason = 'error' } end
        local ok = pcall(MySQL.query.await, [[
            INSERT INTO `te_apps_spark_accounts` (`name`, `phone_number`, `photos`, `bio`, `dob`, `is_male`, `interested_men`, `interested_women`, `active`)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, 1)
            ON DUPLICATE KEY UPDATE `name` = VALUES(`name`), `photos` = VALUES(`photos`), `bio` = VALUES(`bio`), `dob` = VALUES(`dob`),
                `is_male` = VALUES(`is_male`), `interested_men` = VALUES(`interested_men`), `interested_women` = VALUES(`interested_women`), `active` = 1
        ]], { name, number, json.encode(photos), bio ~= '' and bio or nil, dob, a.male == true and 1 or 0, men and 1 or 0, women and 1 or 0 })
        if not ok then return { ok = false, reason = 'error' } end
        local acc = account(xPlayer)
        if not acc then return { ok = false, reason = 'error' } end
        return { ok = true, data = profile(acc) }
    end,

    deck = function(src, xPlayer)
        local acc, reason = account(xPlayer)
        if not acc then return { ok = false, reason = reason } end
        local rows = MySQL.query.await([[
            SELECT a.`phone_number`, a.`name`, a.`photos`, a.`bio`, TIMESTAMPDIFF(YEAR, a.`dob`, CURDATE()) AS `age`
            FROM `te_apps_spark_accounts` a
            WHERE a.`phone_number` <> ? AND a.`active` = 1
              AND ((? = 1 AND a.`is_male` = 1) OR (? = 1 AND a.`is_male` = 0))
              AND ((a.`interested_men` = 1 AND ? = 1) OR (a.`interested_women` = 1 AND ? = 0))
              AND NOT EXISTS (SELECT 1 FROM `te_apps_spark_swipes` s WHERE s.`swiper` = ? AND s.`swipee` = a.`phone_number`)
            ORDER BY a.`last_seen` DESC LIMIT 15
        ]], { acc.phone_number, bit(acc.interested_men), bit(acc.interested_women), bit(acc.is_male), bit(acc.is_male), acc.phone_number }) or {}
        local out = {}
        for i, row in ipairs(rows) do
            out[i] = { id = handle(src, row.phone_number), name = row.name, age = row.age, bio = row.bio, photos = Social.Links(row.photos, 6) }
        end
        return { ok = true, data = out }
    end,

    swipe = function(src, xPlayer, a)
        local acc, reason = account(xPlayer)
        if not acc then return { ok = false, reason = reason } end
        local other = numberOf(src, a.id)
        if not other or other == acc.phone_number then return { ok = false, reason = 'gone' } end
        if not Social.Rate(src, 'spark:swipe', 400) then return { ok = false, reason = 'busy' } end

        local liked = a.liked == true
        MySQL.query.await('INSERT IGNORE INTO `te_apps_spark_swipes` (`swiper`, `swipee`, `liked`) VALUES (?, ?, ?)', { acc.phone_number, other, liked and 1 or 0 })
        if not liked then return { ok = true, match = false } end

        local back = MySQL.scalar.await('SELECT `liked` FROM `te_apps_spark_swipes` WHERE `swiper` = ? AND `swipee` = ?', { other, acc.phone_number })
        if not Social.Flag(back) then return { ok = true, match = false } end
        if not match(acc.phone_number, other) then
            MySQL.insert.await('INSERT INTO `te_apps_spark_matches` (`phone_number_1`, `phone_number_2`) VALUES (?, ?)', { acc.phone_number, other })
            Social.Notify(other, 'spark', 'Spark', TE.locale('spark_new_match', acc.name))
        end
        return { ok = true, match = true }
    end,

    matches = function(src, xPlayer)
        local acc, reason = account(xPlayer)
        if not acc then return { ok = false, reason = reason } end
        local me = acc.phone_number
        local rows = MySQL.query.await([[
            SELECT m.`phone_number_1`, m.`phone_number_2`, m.`latest_message`, UNIX_TIMESTAMP(m.`latest_message_timestamp`) AS `ts`,
                   m.`phone_number_1_has_unread`, m.`phone_number_2_has_unread`, m.`latest_sender`, a.`name`, a.`photos`
            FROM `te_apps_spark_matches` m
            JOIN `te_apps_spark_accounts` a ON a.`phone_number` = IF(m.`phone_number_1` = ?, m.`phone_number_2`, m.`phone_number_1`)
            WHERE m.`phone_number_1` = ? OR m.`phone_number_2` = ? ORDER BY m.`latest_message_timestamp` DESC LIMIT 60
        ]], { me, me, me }) or {}
        local out = {}
        for i, row in ipairs(rows) do
            local first = row.phone_number_1 == me
            local photos = Social.Links(row.photos, 1)
            out[i] = {
                id = handle(src, first and row.phone_number_2 or row.phone_number_1),
                name = row.name,
                photo = photos[1],
                last = row.latest_message,
                ts = row.ts,
                mine = row.latest_sender == me,
                unread = first and Social.Flag(row.phone_number_1_has_unread) or (not first and Social.Flag(row.phone_number_2_has_unread)),
            }
        end
        return { ok = true, data = out }
    end,

    messages = function(src, xPlayer, a)
        local acc, reason = account(xPlayer)
        if not acc then return { ok = false, reason = reason } end
        local me, other = acc.phone_number, numberOf(src, a.id)
        local pair = other and match(me, other)
        if not pair then return { ok = false, reason = 'gone' } end

        local rows = MySQL.query.await([[
            SELECT `id`, `sender`, `content`, `attachments`, UNIX_TIMESTAMP(`timestamp`) AS `ts` FROM `te_apps_spark_messages`
            WHERE (`sender` = ? AND `recipient` = ?) OR (`sender` = ? AND `recipient` = ?) ORDER BY `id` DESC LIMIT 80
        ]], { me, other, other, me }) or {}
        local out = {}
        for i = #rows, 1, -1 do
            local row = rows[i]
            out[#out + 1] = { id = row.id, mine = row.sender == me, text = row.content or '', images = Social.Links(row.attachments, 4), ts = row.ts }
        end
        local column = pair.phone_number_1 == me and 'phone_number_1_has_unread' or 'phone_number_2_has_unread'
        MySQL.update(('UPDATE `te_apps_spark_matches` SET `%s` = 0 WHERE `phone_number_1` = ? AND `phone_number_2` = ?'):format(column),
            { pair.phone_number_1, pair.phone_number_2 })

        local partner = MySQL.single.await(
            'SELECT `name`, `photos`, `bio`, TIMESTAMPDIFF(YEAR, `dob`, CURDATE()) AS `age` FROM `te_apps_spark_accounts` WHERE `phone_number` = ?', { other })
        return {
            ok = true,
            data = {
                messages = out,
                partner = partner and { name = partner.name, age = partner.age, bio = partner.bio, photos = Social.Links(partner.photos, 6) } or nil,
            },
        }
    end,

    send = function(src, xPlayer, a)
        local acc, reason = account(xPlayer)
        if not acc then return { ok = false, reason = reason } end
        local me, other = acc.phone_number, numberOf(src, a.id)
        local pair = other and match(me, other)
        if not pair then return { ok = false, reason = 'gone' } end
        local text = Social.Clip(a.text, 1000)
        if text == '' then return { ok = false, reason = 'empty' } end
        if not Social.Rate(src, 'spark:send', 1000) then return { ok = false, reason = 'busy' } end

        MySQL.insert.await('INSERT INTO `te_apps_spark_messages` (`sender`, `recipient`, `content`) VALUES (?, ?, ?)', { me, other, text })
        local column = pair.phone_number_1 == me and 'phone_number_2_has_unread' or 'phone_number_1_has_unread'
        MySQL.update.await(
            ('UPDATE `te_apps_spark_matches` SET `latest_message` = ?, `latest_message_timestamp` = NOW(), `latest_sender` = ?, `%s` = 1 WHERE `phone_number_1` = ? AND `phone_number_2` = ?'):format(column),
            { text, me, pair.phone_number_1, pair.phone_number_2 })
        Social.Notify(other, 'spark', acc.name, text)
        return { ok = true }
    end,
}

AddEventHandler('playerDropped', function()
    handles[source] = nil
end)
