Messages = {}
Ops = Ops or {}

local REACTIONS = { ['❤️'] = true, ['😂'] = true, ['👍'] = true, ['👎'] = true, ['😮'] = true, ['😢'] = true }
-- preview texts of the message kinds (locale keys msg_<kind>)
local LABELED = { share = true, image = true, location = true, contact = true, voice = true, missed = true, pay = true, payreq = true, deleted = true }
local MAX_GROUP = 24
local rate = {}

local function mine(src)
    return Devices.Of(src).number
end

local function limited(src)
    local now = GetGameTimer()
    local state = rate[src] or { at = now, count = 0 }
    rate[src] = state
    if now - state.at > 3000 then state.at, state.count = now, 0 end
    state.count = state.count + 1
    return state.count > 5
end

local function canSend(src)
    local row = Devices.Of(src)
    if row.settings.flight then return false, 'flight' end
    local ped = GetPlayerPed(src)
    if ped == 0 or SignalBars(GetEntityCoords(ped)) == 0 then return false, 'signal' end
    return true
end

local function member(chat, number)
    return MySQL.single.await('SELECT is_owner, deleted FROM te_phone_chat_members WHERE chat_id = ? AND number = ?', { chat, number })
end

local function direct(a, b)
    return MySQL.scalar.await([[SELECT c.id FROM te_phone_chats c
        JOIN te_phone_chat_members x ON x.chat_id = c.id AND x.number = ?
        JOIN te_phone_chat_members y ON y.chat_id = c.id AND y.number = ?
        WHERE c.is_group = 0 ORDER BY c.id LIMIT 1]], { a, b })
end

local function clean(text, max)
    if type(text) ~= 'string' then return '' end
    text = text:gsub('[\0-\9\11-\31]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if #text <= max then return text end
    local cut = max
    while cut > 0 and (text:byte(cut + 1) or 0) & 0xC0 == 0x80 do cut = cut - 1 end
    return text:sub(1, cut)
end

function Messages.Chats(number)
    return MySQL.query.await([[SELECT c.id, c.is_group AS grp, c.name, c.photo, c.last_kind AS kind, c.last_text AS last,
        UNIX_TIMESTAMP(c.last_at) AS at, m.unread, m.is_owner AS owner,
        (SELECT o.number FROM te_phone_chat_members o WHERE o.chat_id = c.id AND o.number <> m.number LIMIT 1) AS other,
        (SELECT COUNT(*) FROM te_phone_chat_members o WHERE o.chat_id = c.id) AS size
        FROM te_phone_chat_members m JOIN te_phone_chats c ON c.id = m.chat_id
        WHERE m.number = ? AND m.deleted = 0 ORDER BY c.last_at DESC LIMIT 150]], { number })
end

function Messages.Page(number, chat, before)
    chat = tonumber(chat)
    if not chat or not member(chat, number) then return false end
    before = tonumber(before) or 4294967295
    local rows = MySQL.query.await([[SELECT id, sender, kind, content, data, reply_to AS reply, UNIX_TIMESTAMP(created_at) AS at
        FROM te_phone_messages WHERE chat_id = ? AND id < ? ORDER BY id DESC LIMIT 40]], { chat, before })
    local ids = {}
    for i = 1, #rows do ids[#ids + 1] = rows[i].id end
    local reactions = #ids > 0 and MySQL.query.await('SELECT message_id AS id, number, reaction FROM te_phone_reactions WHERE message_id IN (?)', { ids }) or {}
    if before == 4294967295 then MySQL.update('UPDATE te_phone_chat_members SET unread = 0 WHERE chat_id = ? AND number = ?', { chat, number }) end
    local members = MySQL.query.await('SELECT number, is_owner AS owner FROM te_phone_chat_members WHERE chat_id = ?', { chat })
    return { rows = rows, reactions = reactions, members = members, more = #rows == 40 }
end

local function deliver(chat, message, from)
    local info = MySQL.single.await('SELECT is_group, name FROM te_phone_chats WHERE id = ?', { chat })
    local members = MySQL.query.await('SELECT number FROM te_phone_chat_members WHERE chat_id = ?', { chat })
    local preview = message.kind == 'text' and message.content or (LABELED[message.kind] and TE.locale('msg_' .. message.kind)) or ''
    for i = 1, #members do
        local number = members[i].number
        local src = Devices.Source(number)
        if src then
            TriggerClientEvent('te_phone:client:message', src, { chat = chat, message = message })
            if number ~= from then
                local who = Contacts.Name(number, from) or Calls.Format(from)
                if info.is_group == 1 or info.is_group == true then who = TE.locale('who_in_group', who, info.name or TE.locale('group')) end
                exports.te_phone:Notify(src, { app = 'messages', title = who, text = preview, store = false, chat = chat, from = from })
            end
        end
    end
end

function Messages.Send(src, args)
    if limited(src) then return { ok = false, why = 'wait' } end
    local ok, why = canSend(src)
    if not ok then return { ok = false, why = why } end
    local from = mine(src)
    local kind = args.kind or 'text'
    local content, data, pay = clean(args.text, 1000), nil, nil

    if kind == 'text' then
        if content == '' then return { ok = false, why = 'empty' } end
    elseif kind == 'image' then
        local list = MediaPictures(from, args.images, 4)
        if #list == 0 then return { ok = false, why = 'image' } end
        data = json.encode(list)
    elseif kind == 'location' then
        local place = type(args.place) == 'table' and args.place or nil
        local x, y = place and tonumber(place.x), place and tonumber(place.y)
        if not x or not y or math.abs(x) > 10000 or math.abs(y) > 10000 then
            local pos = GetEntityCoords(GetPlayerPed(src))
            x, y = pos.x, pos.y
        end
        data = json.encode({ x = math.floor(x * 10) / 10, y = math.floor(y * 10) / 10, name = place and clean(place.name, 50) or nil })
        content = ''
    elseif kind == 'contact' then
        local number = Contacts.Number(type(args.contact) == 'table' and args.contact.number)
        local name = clean(type(args.contact) == 'table' and args.contact.name, 100)
        if not number or name == '' then return { ok = false, why = 'contact' } end
        local card = args.contact
        local email = clean(card.email, 50)
        if not email:match('^[%w%._%-]+@[%w%._%-]+%.%a+$') then email = nil end
        local avatar = MediaHosted(card.avatar, { jpg = true, jpeg = true, png = true, webp = true }) and card.avatar or nil
        data = json.encode({ name = name, number = number, email = email, avatar = avatar })
        content = ''
    elseif kind == 'voice' then
        local voice = type(args.voice) == 'table' and args.voice or {}
        if not MediaHosted(voice.src) then return { ok = false, why = 'voice' } end
        data = json.encode({ src = voice.src, dur = math.max(1, math.min(600, math.floor(tonumber(voice.dur) or 1))) })
        content = ''
    elseif kind == 'pay' then
        local amount = math.floor(tonumber(args.amount) or 0)
        if amount < 1 or amount > 1000000 then return { ok = false, why = 'amount' } end
        if not Config.payments then return { ok = false, why = 'payoff' } end
        pay = { amount = amount }
        content = clean(args.text, 60)
    elseif kind == 'share' then
        local share = type(args.share) == 'table' and args.share or {}
        local app, title = clean(share.app, 40), clean(share.title, 80)
        if app == '' or title == '' then return { ok = false, why = 'share' } end
        local image = MediaPictures(from, { share.image }, 1)
        data = json.encode({ app = app, title = title, text = clean(share.text, 140), ref = clean(tostring(share.ref or ''), 60), image = image[1], note = app == 'notes' and type(share.note) == 'string' and share.note ~= '' and clean(share.note, 2000) or nil })
    else
        return { ok = false, why = 'kind' }
    end

    local chat = tonumber(args.chat)
    if chat then
        if not member(chat, from) then return { ok = false, why = 'chat' } end
    else
        local to = Contacts.Number(args.to)
        if not to or to == from then return { ok = false, why = 'number' } end
        if not MySQL.scalar.await('SELECT 1 FROM te_phone_devices WHERE number = ? LIMIT 1', { to }) then return { ok = false, why = 'unknown' } end
        chat = direct(from, to)
        if not chat then
            chat = MySQL.insert.await('INSERT INTO te_phone_chats (is_group) VALUES (0)')
            MySQL.query.await('INSERT INTO te_phone_chat_members (chat_id, number, is_owner) VALUES (?, ?, 1), (?, ?, 0)', { chat, from, chat, to })
        end
    end

    local group = MySQL.scalar.await('SELECT is_group FROM te_phone_chats WHERE id = ?', { chat })
    if group == 0 or group == false then
        local other = MySQL.scalar.await('SELECT number FROM te_phone_chat_members WHERE chat_id = ? AND number <> ? LIMIT 1', { chat, from })
        if other and Contacts.Blocked(other, from) then return { ok = false, why = 'blocked' } end
    end

    if pay then
        if group ~= 0 and group ~= false then return { ok = false, why = 'paygroup' } end
        local other = MySQL.scalar.await('SELECT number FROM te_phone_chat_members WHERE chat_id = ? AND number <> ? LIMIT 1', { chat, from })
        local target = other and MySQL.scalar.await('SELECT owner FROM te_phone_devices WHERE number = ? LIMIT 1', { other })
        local xPlayer = TE.getPlayer(src)
        if not xPlayer or not target then return { ok = false, why = 'unknown' } end
        -- money moves between the bank accounts of the framework (te_bridge); the recipient must be online
        local okBank, result = pcall(function()
            local receiver = TE.getPlayerByIdentifier(target)
            if not receiver then return 'offline' end
            local reason = content ~= '' and content or 'phone transfer'
            local money = exports.te_bridge:getMoney(src) or {}
            if (tonumber(money.bank) or 0) < pay.amount then return 'funds' end
            if not exports.te_bridge:removeMoney(src, 'bank', pay.amount, reason) then return 'funds' end
            if not exports.te_bridge:addMoney(receiver.source, 'bank', pay.amount, reason) then
                exports.te_bridge:addMoney(src, 'bank', pay.amount, 'phone transfer refund')
                return 'bank'
            end
            return true
        end)
        if not okBank then return { ok = false, why = 'bank' } end
        if result ~= true then return { ok = false, why = result } end
        data = json.encode({ amount = pay.amount, note = content ~= '' and content or nil })
    end

    local reply = tonumber(args.reply)
    if reply and not MySQL.scalar.await('SELECT 1 FROM te_phone_messages WHERE id = ? AND chat_id = ?', { reply, chat }) then reply = nil end

    local id = MySQL.insert.await('INSERT INTO te_phone_messages (chat_id, sender, kind, content, data, reply_to) VALUES (?, ?, ?, ?, ?, ?)', { chat, from, kind, content, data, reply })
    MySQL.update.await('UPDATE te_phone_chats SET last_kind = ?, last_text = ?, last_at = NOW() WHERE id = ?', { kind, content:sub(1, 60), chat })
    MySQL.update.await('UPDATE te_phone_chat_members SET deleted = 0, unread = unread + IF(number = ?, 0, 1) WHERE chat_id = ?', { from, chat })

    local message = { id = id, sender = from, kind = kind, content = content, data = data, reply = reply, at = os.time() }
    deliver(chat, message, from)
    return { ok = true, chat = chat }
end

function Messages.Group(src, args)
    if limited(src) then return { ok = false, why = 'wait' } end
    local may, why = canSend(src)
    if not may then return { ok = false, why = why } end
    local from = mine(src)
    local name = clean(args.name, 50)
    if name == '' or type(args.numbers) ~= 'table' then return { ok = false, why = 'format' } end
    local numbers, seen = {}, { [from] = true }
    for i = 1, math.min(#args.numbers, MAX_GROUP) do
        local number = Contacts.Number(args.numbers[i])
        if number and not seen[number] and MySQL.scalar.await('SELECT 1 FROM te_phone_devices WHERE number = ? LIMIT 1', { number }) and not Contacts.Blocked(number, from) then
            seen[number] = true
            numbers[#numbers + 1] = number
        end
    end
    if #numbers < 2 then return { ok = false, why = 'few' } end
    local chat = MySQL.insert.await('INSERT INTO te_phone_chats (is_group, name, last_text) VALUES (1, ?, ?)', { name, TE.locale('group_created') })
    MySQL.insert.await('INSERT INTO te_phone_chat_members (chat_id, number, is_owner) VALUES (?, ?, 1)', { chat, from })
    for i = 1, #numbers do
        MySQL.insert.await('INSERT INTO te_phone_chat_members (chat_id, number) VALUES (?, ?)', { chat, numbers[i] })
    end
    return { ok = true, chat = chat }
end

function Messages.Edit(src, args)
    local from, chat = mine(src), tonumber(args.chat)
    local me = chat and member(chat, from)
    if not me then return false end
    local group = MySQL.scalar.await('SELECT is_group FROM te_phone_chats WHERE id = ?', { chat })
    group = group == 1 or group == true
    local owner = me.is_owner == 1 or me.is_owner == true

    if args.action == 'hide' then
        MySQL.update.await('UPDATE te_phone_chat_members SET deleted = 1, unread = 0 WHERE chat_id = ? AND number = ?', { chat, from })
    elseif args.action == 'leave' and group then
        MySQL.update.await('DELETE FROM te_phone_chat_members WHERE chat_id = ? AND number = ?', { chat, from })
        if owner then MySQL.update.await('UPDATE te_phone_chat_members SET is_owner = 1 WHERE chat_id = ? ORDER BY number LIMIT 1', { chat }) end
    elseif args.action == 'rename' and group and owner then
        local name = clean(args.name, 50)
        if name == '' then return false end
        MySQL.update.await('UPDATE te_phone_chats SET name = ? WHERE id = ?', { name, chat })
    elseif args.action == 'add' and group and owner then
        local number = Contacts.Number(args.number)
        if not number or MySQL.scalar.await('SELECT COUNT(*) FROM te_phone_chat_members WHERE chat_id = ?', { chat }) >= MAX_GROUP + 1 then return false end
        if not MySQL.scalar.await('SELECT 1 FROM te_phone_devices WHERE number = ? LIMIT 1', { number }) or Contacts.Blocked(number, from) then return false end
        MySQL.query.await('INSERT IGNORE INTO te_phone_chat_members (chat_id, number) VALUES (?, ?)', { chat, number })
    elseif args.action == 'remove' and group and owner then
        local number = Contacts.Number(args.number)
        if not number or number == from then return false end
        MySQL.update.await('DELETE FROM te_phone_chat_members WHERE chat_id = ? AND number = ?', { chat, number })
    else
        return false
    end
    return true
end

function Messages.Delete(src, args)
    local from, id = mine(src), tonumber(args.id)
    local row = id and MySQL.single.await('SELECT chat_id FROM te_phone_messages WHERE id = ? AND sender = ?', { id, from })
    if not row then return false end
    MySQL.update.await("UPDATE te_phone_messages SET kind = 'deleted', content = '', data = NULL WHERE id = ?", { id })
    MySQL.update.await('DELETE FROM te_phone_reactions WHERE message_id = ?', { id })
    local members = MySQL.query.await('SELECT number FROM te_phone_chat_members WHERE chat_id = ?', { row.chat_id })
    for i = 1, #members do
        local target = Devices.Source(members[i].number)
        if target then TriggerClientEvent('te_phone:client:message', target, { chat = row.chat_id, deleted = id }) end
    end
    return true
end

function Messages.React(src, args)
    if limited(src) then return false end
    local from, id = mine(src), tonumber(args.id)
    local chat = id and MySQL.scalar.await('SELECT chat_id FROM te_phone_messages WHERE id = ?', { id })
    if not chat or not member(chat, from) then return false end
    if args.reaction and REACTIONS[args.reaction] then
        MySQL.query.await('INSERT INTO te_phone_reactions (message_id, number, reaction) VALUES (?, ?, ?) ON DUPLICATE KEY UPDATE reaction = VALUES(reaction)', { id, from, args.reaction })
    else
        MySQL.update.await('DELETE FROM te_phone_reactions WHERE message_id = ? AND number = ?', { id, from })
    end
    local members = MySQL.query.await('SELECT number FROM te_phone_chat_members WHERE chat_id = ?', { chat })
    for i = 1, #members do
        local target = Devices.Source(members[i].number)
        if target then TriggerClientEvent('te_phone:client:message', target, { chat = chat, react = { id = id, number = from, reaction = REACTIONS[args.reaction or ''] and args.reaction or nil } }) end
    end
    return true
end

function Messages.Unread(number)
    return tonumber(MySQL.scalar.await('SELECT IFNULL(SUM(unread), 0) FROM te_phone_chat_members WHERE number = ? AND deleted = 0', { number })) or 0
end

AddEventHandler('playerDropped', function()
    rate[source] = nil
end)

function Ops.chats(src) return Messages.Chats(mine(src)) end
function Ops.messages(src, args) return Messages.Page(mine(src), args.chat, args.before) end
function Ops.send(src, args) return Messages.Send(src, args) end
function Ops.group(src, args) return Messages.Group(src, args) end
function Ops.chatEdit(src, args) return Messages.Edit(src, args) end
function Ops.messageDelete(src, args) return Messages.Delete(src, args) end
function Ops.react(src, args) return Messages.React(src, args) end
function Ops.readAll(src)
    MySQL.update.await('UPDATE te_phone_chat_members SET unread = 0 WHERE number = ? AND unread > 0', { mine(src) })
    return true
end

function Ops.read(src, args)
    MySQL.update('UPDATE te_phone_chat_members SET unread = 0 WHERE chat_id = ? AND number = ?', { tonumber(args.chat), mine(src) })
    return true
end

exports('SendMessage', function(from, to, text)
    from, to = Contacts.Number(from), Contacts.Number(to)
    text = clean(text, 1000)
    if not from or not to or text == '' then return false end
    local chat = direct(from, to)
    if not chat then
        chat = MySQL.insert.await('INSERT INTO te_phone_chats (is_group) VALUES (0)')
        MySQL.query.await('INSERT INTO te_phone_chat_members (chat_id, number, is_owner) VALUES (?, ?, 1), (?, ?, 0)', { chat, from, chat, to })
    end
    local id = MySQL.insert.await('INSERT INTO te_phone_messages (chat_id, sender, kind, content) VALUES (?, ?, ?, ?)', { chat, from, 'text', text })
    MySQL.update.await("UPDATE te_phone_chats SET last_kind = 'text', last_text = ?, last_at = NOW() WHERE id = ?", { text:sub(1, 60), chat })
    MySQL.update.await('UPDATE te_phone_chat_members SET deleted = 0, unread = unread + IF(number = ?, 0, 1) WHERE chat_id = ?', { from, chat })
    deliver(chat, { id = id, sender = from, kind = 'text', content = text, at = os.time() }, from)
    return true
end)
