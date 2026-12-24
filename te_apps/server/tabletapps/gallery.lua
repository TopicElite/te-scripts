local APP = 'gallery'
local PAGE = 60
local MAX_ID = 2147483647

local function isLink(value)
    return type(value) == 'string' and #value <= 500 and value:match('^https://[%w%.%-]+/') ~= nil
end

Tablet.Apps[APP] = {
    albums = function(src, xPlayer)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        local rows = MySQL.query.await([[
            SELECT a.`id`, a.`title`, (SELECT COUNT(*) FROM `te_phone_photo_album_photos` p WHERE p.`album_id` = a.`id`) AS `n`
            FROM `te_phone_photo_albums` a WHERE a.`phone_number` = ? ORDER BY a.`title` LIMIT 40
        ]], { own }) or {}
        local list = {}
        for i, row in ipairs(rows) do list[i] = { id = row.id, title = row.title, count = row.n } end
        local total = MySQL.single.await([[
            SELECT COUNT(*) AS `n`, COALESCE(SUM(`is_favourite` = 1), 0) AS `fav`, COALESCE(SUM(`is_video` = 1), 0) AS `video`
            FROM `te_phone_photos` WHERE `phone_number` = ?
        ]], { own }) or {}
        return { ok = true, data = { albums = list, all = total.n or 0, fav = tonumber(total.fav) or 0, video = tonumber(total.video) or 0 } }
    end,

    list = function(src, xPlayer, a)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end

        local where = { 'p.`phone_number` = ?', 'p.`id` < ?' }
        local params = { own, math.floor(tonumber(a.before) or MAX_ID) }
        if a.filter == 'fav' then
            where[#where + 1] = 'p.`is_favourite` = 1'
        elseif a.filter == 'video' then
            where[#where + 1] = 'p.`is_video` = 1'
        elseif a.filter == 'album' then
            where[#where + 1] = 'EXISTS (SELECT 1 FROM `te_phone_photo_album_photos` x JOIN `te_phone_photo_albums` b ON b.`id` = x.`album_id` WHERE x.`photo_id` = p.`id` AND b.`id` = ? AND b.`phone_number` = ?)'
            params[#params + 1] = math.floor(tonumber(a.album) or 0)
            params[#params + 1] = own
        end

        local rows = MySQL.query.await(
            'SELECT p.`id`, p.`link`, p.`is_video`, p.`is_favourite`, p.`metadata`, UNIX_TIMESTAMP(p.`timestamp`) AS `ts` FROM `te_phone_photos` p WHERE '
            .. table.concat(where, ' AND ') .. (' ORDER BY p.`id` DESC LIMIT %d'):format(PAGE + 1), params) or {}
        local items = {}
        for i = 1, math.min(#rows, PAGE) do
            local row = rows[i]
            if isLink(row.link) then
                items[#items + 1] = {
                    id = row.id, link = row.link, ts = row.ts, kind = row.metadata,
                    video = row.is_video == true or row.is_video == 1,
                    fav = row.is_favourite == true or row.is_favourite == 1,
                }
            end
        end
        return { ok = true, data = { items = items, more = #rows > PAGE, last = rows[math.min(#rows, PAGE)] and rows[math.min(#rows, PAGE)].id or nil } }
    end,

    add = function(src, xPlayer, a)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        local link = type(a.link) == 'string' and a.link:gsub('^%s+', ''):gsub('%s+$', '') or ''
        local video = Social.Hosted(link, true)
        if not video and not Social.Hosted(link) then return { ok = false, reason = 'link' } end
        if not Social.Rate(src, 'gallery:add', 1500) then return { ok = false, reason = 'busy' } end
        if MySQL.scalar.await('SELECT 1 FROM `te_phone_photos` WHERE `phone_number` = ? AND `link` = ? LIMIT 1', { own, link }) then
            return { ok = false, reason = 'exists' }
        end
        local id = MySQL.insert.await(
            'INSERT INTO `te_phone_photos` (`phone_number`, `link`, `is_video`, `metadata`) VALUES (?, ?, ?, ?)', { own, link, video and 1 or 0, 'import' })
        if not id then return { ok = false, reason = 'error' } end
        return { ok = true, id = id }
    end,

    favourite = function(src, xPlayer, a)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        MySQL.update.await('UPDATE `te_phone_photos` SET `is_favourite` = ? WHERE `id` = ? AND `phone_number` = ?',
            { a.on == true and 1 or 0, math.floor(tonumber(a.id) or 0), own })
        return { ok = true }
    end,

    remove = function(src, xPlayer, a)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        local done = MySQL.update.await('DELETE FROM `te_phone_photos` WHERE `id` = ? AND `phone_number` = ?', { math.floor(tonumber(a.id) or 0), own })
        return { ok = (done or 0) > 0, reason = 'gone' }
    end,
}
