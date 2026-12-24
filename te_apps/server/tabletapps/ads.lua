local PAGE = 24
local MAX_OWN = 10

local function board(app, tableName, many)
    local column = many and 'attachments' or 'attachment'

    local function images(row)
        if many then return Social.Links(row.media, 6) end
        local link = row.media
        if type(link) == 'string' and #link <= 500 and link:match('^https://[%w%.%-]+/') then return { link } end
        return {}
    end

    Tablet.Apps[app] = {
        list = function(src, xPlayer, a)
            local own = Tablet.PhoneNumber(xPlayer.identifier)
            local where = { '`id` < ?' }
            local params = { math.floor(tonumber(a.before) or 4294967295) }
            if a.mine == true then
                if not own then return { ok = true, data = { posts = {}, more = false, phone = false } } end
                where[#where + 1] = '`phone_number` = ?'
                params[#params + 1] = own
            end
            local q = Social.Clip(a.q, 40)
            if #q >= 2 then
                local like = Social.Like(q)
                where[#where + 1] = '(`title` LIKE ? OR `description` LIKE ?)'
                params[#params + 1] = like
                params[#params + 1] = like
            end

            local rows = MySQL.query.await(
                ('SELECT `id`, `phone_number`, `title`, `description`, `%s` AS `media`, `price`, UNIX_TIMESTAMP(`timestamp`) AS `ts` FROM `%s` WHERE %s ORDER BY `id` DESC LIMIT %d')
                    :format(column, tableName, table.concat(where, ' AND '), PAGE + 1), params) or {}
            local out = {}
            for i = 1, math.min(#rows, PAGE) do
                local row = rows[i]
                out[i] = {
                    id = row.id,
                    number = row.phone_number,
                    title = row.title,
                    text = row.description,
                    images = images(row),
                    price = row.price,
                    ts = row.ts,
                    mine = own ~= nil and row.phone_number == own,
                }
            end
            return { ok = true, data = { posts = out, more = #rows > PAGE, phone = own ~= nil } }
        end,

        create = function(src, xPlayer, a)
            local own = Tablet.PhoneNumber(xPlayer.identifier)
            if not own then return { ok = false, reason = 'nophone' } end
            local title = Social.Clip(a.title, 50)
            local text = Social.Clip(a.text, 1000)
            if #title < 3 or text == '' then return { ok = false, reason = 'empty' } end

            local price = tonumber(a.price)
            if price then price = math.floor(price) end
            if price and (price < 0 or price > 2000000000) then return { ok = false, reason = 'price' } end
            if many and not price then return { ok = false, reason = 'price' } end

            local files = Social.Photos(xPlayer.identifier, a.images, many and 4 or 1)
            if not files then return { ok = false, reason = 'photo' } end

            local count = MySQL.scalar.await(('SELECT COUNT(*) FROM `%s` WHERE `phone_number` = ?'):format(tableName), { own }) or 0
            if count >= MAX_OWN then return { ok = false, reason = 'limit' } end
            if not Social.Rate(src, app .. ':create', 20000) then return { ok = false, reason = 'busy' } end

            if many then
                MySQL.insert.await(
                    'INSERT INTO `te_apps_market_posts` (`phone_number`, `title`, `description`, `attachments`, `price`) VALUES (?, ?, ?, ?, ?)',
                    { own, title, text, json.encode(files), price })
            else
                MySQL.insert.await(
                    'INSERT INTO `te_apps_pages_posts` (`phone_number`, `title`, `description`, `attachment`, `price`) VALUES (?, ?, ?, NULLIF(?, \'\'), NULLIF(?, -1))',
                    { own, title, text, files[1] or '', price or -1 })
            end
            return { ok = true }
        end,

        remove = function(src, xPlayer, a)
            local own = Tablet.PhoneNumber(xPlayer.identifier)
            local id = math.floor(tonumber(a.id) or 0)
            local done = own and MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ? AND `phone_number` = ?'):format(tableName), { id, own }) or 0
            if done and done > 0 then return { ok = true } end
            if not Tablet.Moderator(src, app) then return { ok = false, reason = own and 'gone' or 'nophone' } end
            done = MySQL.update.await(('DELETE FROM `%s` WHERE `id` = ?'):format(tableName), { id })
            if not done or done < 1 then return { ok = false, reason = 'gone' } end
            Tablet.ModLog(src, xPlayer, app, 'ad', id)
            return { ok = true }
        end,
    }
end

board('pages', 'te_apps_pages_posts', false)
board('market', 'te_apps_market_posts', true)
