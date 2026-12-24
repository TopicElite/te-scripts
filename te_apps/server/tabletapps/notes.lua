local APP = 'notes'
local MAX_NOTES = 200
local MAX_TEXT = 10000

local function clip(value, max)
    if type(value) ~= 'string' then return '' end
    local len = utf8.len(value)
    if not len then return '' end
    if len <= max then return value end
    return value:sub(1, utf8.offset(value, max + 1) - 1)
end

Tablet.Apps[APP] = {
    list = function(src, xPlayer)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        local rows = MySQL.query.await(
            'SELECT `id`, `title`, `content`, UNIX_TIMESTAMP(`timestamp`) AS `ts` FROM `te_apps_notes` WHERE `phone_number` = ? ORDER BY `timestamp` DESC, `id` DESC LIMIT ?',
            { own, MAX_NOTES }) or {}
        local list = {}
        for i, row in ipairs(rows) do
            list[i] = { id = row.id, title = row.title, text = clip(row.content or '', MAX_TEXT), ts = row.ts }
        end
        return { ok = true, data = list }
    end,

    save = function(src, xPlayer, a)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        if not Social.Rate(src, 'notes:save', 250) then return { ok = false, reason = 'busy' } end

        local title = clip(type(a.title) == 'string' and a.title:gsub('[%c]', ' ') or '', 50)
        if title:gsub('%s', '') == '' then title = TE.locale('notes_untitled') end
        local text = clip(a.text, MAX_TEXT)
        local id = tonumber(a.id)

        if id then
            local done = MySQL.update.await(
                'UPDATE `te_apps_notes` SET `title` = ?, `content` = ?, `timestamp` = NOW() WHERE `id` = ? AND `phone_number` = ?',
                { title, text, math.floor(id), own })
            if (done or 0) == 0 and not MySQL.scalar.await('SELECT 1 FROM `te_apps_notes` WHERE `id` = ? AND `phone_number` = ?', { math.floor(id), own }) then
                return { ok = false, reason = 'gone' }
            end
            return { ok = true, id = math.floor(id), title = title, ts = os.time() }
        end

        local count = MySQL.scalar.await('SELECT COUNT(*) FROM `te_apps_notes` WHERE `phone_number` = ?', { own }) or 0
        if count >= MAX_NOTES then return { ok = false, reason = 'limit' } end
        local new = MySQL.insert.await('INSERT INTO `te_apps_notes` (`phone_number`, `title`, `content`) VALUES (?, ?, ?)', { own, title, text })
        if not new then return { ok = false, reason = 'error' } end
        return { ok = true, id = new, title = title, ts = os.time() }
    end,

    remove = function(src, xPlayer, a)
        local own = Tablet.PhoneNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        MySQL.update.await('DELETE FROM `te_apps_notes` WHERE `id` = ? AND `phone_number` = ?', { math.floor(tonumber(a.id) or 0), own })
        return { ok = true }
    end,
}
