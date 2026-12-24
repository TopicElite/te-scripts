-- Taking over the data of lb-phone, only when the server console asks for it:
--   te_phone_import check        counts in the old and the new tables
--   te_phone_import run          takes over what is still missing (can run again, nothing is taken twice)
--   te_phone_import undo yes     removes everything the import brought (rows with old_id, devices with source 'lb')
-- The lb-phone tables are only read. Rows that came from it carry `old_id` (the id in lb-phone); the import adds
-- these columns on its first run, a server without lb-phone never gets them. Calls and service chats: the last
-- 90 days. Phones that already have a te_phone device (same number) are left alone.

local function say(text, ...)
    print(('[te_phone] ' .. text):format(...))
end

local function count(sql, params)
    return tonumber(MySQL.scalar.await(sql, params or {})) or 0
end

local function affected(result)
    return type(result) == 'table' and result.affectedRows or tonumber(result) or 0
end

local function oldPhone()
    return count([[SELECT COUNT(*) FROM information_schema.TABLES
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME IN ('phone_phones', 'phone_message_messages')]]) == 2
end

local function hasTable(name)
    return count('SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = ?', { name }) > 0
end

local MARKED = { 'te_phone_calls', 'te_phone_chats', 'te_phone_messages', 'te_phone_places', 'te_phone_alarms',
    'te_phone_service_chats', 'te_phone_service_messages' }

local function prepare()
    for _, name in ipairs(MARKED) do
        MySQL.query.await(('ALTER TABLE `%s` ADD COLUMN IF NOT EXISTS `old_id` INT UNSIGNED NULL, ADD UNIQUE INDEX IF NOT EXISTS `uq_old` (`old_id`)'):format(name))
    end
    MySQL.query.await("ALTER TABLE `te_phone_devices` ADD COLUMN IF NOT EXISTS `source` VARCHAR(8) NULL")
end

local function marked()
    return count([[SELECT COUNT(*) FROM information_schema.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'te_phone_messages' AND COLUMN_NAME = 'old_id']]) > 0
end

-- settings of an lb-phone phone in the layout of te_phone
local function settingsOf(raw)
    local ok, old = pcall(json.decode, raw or '')
    if not ok or type(old) ~= 'table' then return Devices.Sanitize() end
    local display = type(old.display) == 'table' and old.display or {}
    local sound = type(old.sound) == 'table' and old.sound or {}
    local wall = type(old.wallpaper) == 'table' and old.wallpaper.background or nil
    return Devices.Sanitize({
        theme = display.theme,
        dnd = old.doNotDisturb == true,
        flight = old.airplaneMode == true,
        wall = type(wall) == 'string' and wall:match('^https://') and wall or nil,
        bright = display.automatic ~= true and tonumber(display.brightness) and tonumber(display.brightness) * 100 or nil,
        vol = tonumber(sound.volume) and tonumber(sound.volume) * 100 or nil,
        hideId = type(old.phone) == 'table' and old.phone.showCallerId == false or nil,
    })
end

local function check()
    say('lb-phone: %d phones, %d contacts, %d chats, %d messages, %d photos',
        count('SELECT COUNT(*) FROM phone_phones'), count('SELECT COUNT(*) FROM phone_phone_contacts'),
        count('SELECT COUNT(*) FROM phone_message_channels'), count('SELECT COUNT(*) FROM phone_message_messages'),
        hasTable('phone_photos') and count('SELECT COUNT(*) FROM phone_photos') or 0)
    say('lb-phone without a number: %d, numbers used twice: %d',
        count("SELECT COUNT(*) FROM phone_phones WHERE phone_number IS NULL OR phone_number = ''"),
        count('SELECT COUNT(*) FROM (SELECT phone_number FROM phone_phones WHERE phone_number IS NOT NULL GROUP BY phone_number HAVING COUNT(*) > 1) x'))
    say('te_phone: %d devices, %d contacts, %d chats, %d messages, %d photos',
        count('SELECT COUNT(*) FROM te_phone_devices'), count('SELECT COUNT(*) FROM te_phone_contacts'),
        count('SELECT COUNT(*) FROM te_phone_chats'), count('SELECT COUNT(*) FROM te_phone_messages'),
        count('SELECT COUNT(*) FROM te_phone_photos'))
    if marked() then
        say('taken over so far: %d devices, %d chats, %d messages',
            count("SELECT COUNT(*) FROM te_phone_devices WHERE source = 'lb'"),
            count('SELECT COUNT(*) FROM te_phone_chats WHERE old_id IS NOT NULL'),
            count('SELECT COUNT(*) FROM te_phone_messages WHERE old_id IS NOT NULL'))
    end
    say('phones still to take over: %d', count([[SELECT COUNT(*) FROM phone_phones p LEFT JOIN te_phone_devices d ON d.number = p.phone_number
        WHERE p.phone_number IS NOT NULL AND p.phone_number <> '' AND d.id IS NULL]]))
end

local function devices()
    local rows = MySQL.query.await([[SELECT p.id, p.owner_id, p.phone_number, p.name, p.pin, p.settings, p.last_seen
        FROM phone_phones p LEFT JOIN te_phone_devices d ON d.number = p.phone_number
        WHERE p.phone_number IS NOT NULL AND p.phone_number <> '' AND d.id IS NULL]]) or {}
    local done, pins, queries = 0, 0, {}
    local function flush()
        if #queries == 0 then return end
        MySQL.transaction.await(queries)
        queries = {}
    end
    for i = 1, #rows do
        local row = rows[i]
        local pin
        if row.pin and row.pin ~= '' then
            pin = GetPasswordHash(tostring(row.pin))
            pins = pins + 1
            if pins % 10 == 0 then Wait(0) end
        end
        local seen = row.last_seen
        if type(seen) == 'number' then seen = os.date('!%Y-%m-%d %H:%M:%S', math.floor(seen / 1000)) end
        queries[#queries + 1] = {
            query = 'INSERT IGNORE INTO te_phone_devices (owner, number, name, pin, settings, source, last_seen) VALUES (?, ?, ?, ?, ?, ?, ?)',
            values = { row.owner_id or row.id, row.phone_number, row.name, pin, json.encode(settingsOf(row.settings)), 'lb', seen },
        }
        done = done + 1
        if #queries >= 250 then
            flush()
            say('%d of %d phones', done, #rows)
            Wait(0)
        end
    end
    flush()
    say('phones: %d taken over, %d of them with a PIN (now hashed)', done, pins)
end

local function run()
    local started = os.time()
    prepare()
    devices()

    say('contacts: %d', affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_contacts (owner_number, number, firstname, lastname, avatar, email, address, favourite)
        SELECT phone_number, contact_phone_number, IFNULL(firstname, ''), lastname, profile_image, email, address, IFNULL(favourite, 0) FROM phone_phone_contacts]])))
    say('blocked numbers: %d', affected(MySQL.query.await(
        'INSERT IGNORE INTO te_phone_blocked (owner_number, number) SELECT phone_number, blocked_number FROM phone_phone_blocked_numbers')))
    say('calls (90 days): %d', affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_calls (old_id, caller, callee, duration, answered, hidden, created_at)
        SELECT id, caller, callee, duration, IFNULL(answered, 0), IFNULL(hide_caller_id, 0), `timestamp` FROM phone_phone_calls
        WHERE `timestamp` >= NOW() - INTERVAL 90 DAY]])))
    say('chats: %d', affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_chats (old_id, is_group, name, photo, last_text, last_at)
        SELECT id, is_group, name, photo, IFNULL(LEFT(last_message, 60), ''), last_message_timestamp FROM phone_message_channels]])))
    say('chat members: %d', affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_chat_members (chat_id, number, is_owner, deleted, unread)
        SELECT c.id, m.phone_number, m.is_owner, m.deleted, m.unread FROM phone_message_members m JOIN te_phone_chats c ON c.old_id = m.channel_id]])))

    local top = count('SELECT IFNULL(MAX(id), 0) FROM phone_message_messages')
    local from, moved = count('SELECT IFNULL(MAX(old_id), 0) FROM te_phone_messages'), 0
    while from < top do
        moved = moved + affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_messages (old_id, chat_id, sender, kind, content, data, created_at)
            SELECT m.id, c.id, m.sender,
                CASE WHEN m.content = '<!CALL-NO-ANSWER!>' THEN 'missed'
                     WHEN m.content LIKE '<!SENT-PAYMENT-%' THEN 'pay'
                     WHEN m.content LIKE '<!REQUESTED-PAYMENT-%' THEN 'payreq'
                     WHEN m.content LIKE '<!SENT-LOCATION-%' THEN 'location'
                     WHEN m.content LIKE '<!AUDIO-MESSAGE-%' THEN 'voice'
                     WHEN m.attachments IS NOT NULL AND m.attachments NOT IN ('', '[]') THEN 'image'
                     ELSE 'text' END,
                LEFT(m.content, 1000), NULLIF(NULLIF(m.attachments, ''), '[]'), m.`timestamp`
            FROM phone_message_messages m JOIN te_phone_chats c ON c.old_id = m.channel_id
            WHERE m.id > ? AND m.id <= ?]], { from, from + 50000 }))
        from = from + 50000
        say('messages: %d', moved)
        Wait(0)
    end
    MySQL.query.await([[UPDATE te_phone_messages n JOIN phone_message_messages o ON o.id = n.old_id JOIN te_phone_messages r ON r.old_id = o.reply_to
        SET n.reply_to = r.id WHERE o.reply_to IS NOT NULL AND n.reply_to IS NULL]])
    say('reactions: %d', affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_reactions (message_id, number, reaction)
        SELECT n.id, r.phone_number, r.reaction FROM phone_message_reactions r JOIN te_phone_messages n ON n.old_id = r.message_id]])))

    if hasTable('phone_maps_locations') then
        say('places: %d', affected(MySQL.query.await(
            'INSERT IGNORE INTO te_phone_places (old_id, number, name, x, y) SELECT id, phone_number, name, x_pos, y_pos FROM phone_maps_locations')))
    end
    if hasTable('phone_clock_alarms') then
        say('alarms: %d', affected(MySQL.query.await(
            'INSERT IGNORE INTO te_phone_alarms (old_id, number, hours, minutes, label, enabled) SELECT id, phone_number, hours, minutes, label, IFNULL(enabled, 1) FROM phone_clock_alarms')))
    end
    if hasTable('phone_services_channels') then
        local chats = affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_service_chats (old_id, number, company, last_text, last_at)
            SELECT id, phone_number, company, IFNULL(LEFT(last_message, 100), ''), `timestamp` FROM phone_services_channels WHERE `timestamp` >= NOW() - INTERVAL 90 DAY]]))
        local messages = affected(MySQL.query.await([[INSERT IGNORE INTO te_phone_service_messages (old_id, chat_id, sender, staff, content, x, y, created_at)
            SELECT m.id, c.id, m.sender, IF(m.sender = c.number, 0, 1), m.message, m.x_pos, m.y_pos, m.`timestamp`
            FROM phone_services_messages m JOIN te_phone_service_chats c ON c.old_id = m.channel_id]]))
        say('service chats (90 days): %d, their messages: %d', chats, messages)
    end
    if hasTable('phone_voice_memos_recordings') then
        say('voice memos: %d', affected(MySQL.query.await([[INSERT INTO te_phone_memos (number, name, link, dur, created_at)
            SELECT v.phone_number, LEFT(v.file_name, 50), v.file_url, LEAST(GREATEST(v.file_length, 1), 65535), v.created_at FROM phone_voice_memos_recordings v
            WHERE v.file_url LIKE 'https://%' AND NOT EXISTS (SELECT 1 FROM te_phone_memos m WHERE m.number = v.phone_number AND m.link = v.file_url)]])))
    end
    if hasTable('phone_photos') then
        say('photos: %d', affected(MySQL.query.await([[INSERT INTO te_phone_photos (phone_number, link, is_video, is_favourite, metadata, `timestamp`)
            SELECT p.phone_number, p.link, IFNULL(p.is_video, 0), IFNULL(p.is_favourite, 0), LEFT(p.metadata, 20), p.`timestamp` FROM phone_photos p
            WHERE p.link LIKE 'https://%' AND NOT EXISTS (SELECT 1 FROM te_phone_photos t WHERE t.phone_number = p.phone_number AND t.link = p.link)]])))
    end
    say('done after %d seconds; the lb-phone tables are unchanged', os.time() - started)
    check()
end

local function undo(confirm)
    if confirm ~= 'yes' then
        say('Removes the devices, contacts and blocked numbers of taken-over phones and every row with old_id. To run it: te_phone_import undo yes')
        return
    end
    if not marked() then return say('nothing was taken over') end
    MySQL.query.await("DELETE c FROM te_phone_contacts c JOIN te_phone_devices d ON d.number = c.owner_number WHERE d.source = 'lb'")
    MySQL.query.await("DELETE b FROM te_phone_blocked b JOIN te_phone_devices d ON d.number = b.owner_number WHERE d.source = 'lb'")
    MySQL.query.await('DELETE r FROM te_phone_reactions r JOIN te_phone_messages m ON m.id = r.message_id WHERE m.old_id IS NOT NULL')
    MySQL.query.await('DELETE FROM te_phone_messages WHERE old_id IS NOT NULL')
    MySQL.query.await('DELETE m FROM te_phone_chat_members m JOIN te_phone_chats c ON c.id = m.chat_id WHERE c.old_id IS NOT NULL')
    for _, name in ipairs({ 'te_phone_chats', 'te_phone_calls', 'te_phone_places', 'te_phone_alarms', 'te_phone_service_messages', 'te_phone_service_chats' }) do
        MySQL.query.await(('DELETE FROM `%s` WHERE old_id IS NOT NULL'):format(name))
    end
    MySQL.query.await("DELETE FROM te_phone_devices WHERE source = 'lb'")
    say('taken-over rows removed (voice memos and photos stay); the lb-phone tables are unchanged')
end

local busy = false
TE.command('te_phone_import', { restricted = true }, function(src, args)
    if src ~= 0 then return end
    local mode = args[1]
    local job = mode == 'check' and check or mode == 'run' and run or mode == 'undo' and function() undo(args[2]) end
    if not job then return say('usage: te_phone_import check | run | undo yes') end
    if busy then return say('an import is already running') end
    busy = true
    CreateThread(function()
        DB.Wait()
        if not oldPhone() then
            say('no lb-phone tables in this database')
        else
            local ok, err = pcall(job)
            if not ok then say('te_phone_import %s failed: %s', mode, tostring(err)) end
        end
        busy = false
    end)
end)
