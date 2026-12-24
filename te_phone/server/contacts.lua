Contacts = {}

local function clean(text, max)
    if type(text) ~= 'string' then return nil end
    text = text:gsub('[%c]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    return text ~= '' and text:sub(1, max) or nil
end

function Contacts.Number(text)
    if type(text) == 'number' then text = tostring(math.floor(text)) end
    if type(text) ~= 'string' then return nil end
    text = text:gsub('[^%d]', '')
    return #text >= 1 and #text <= 15 and text or nil
end

function Contacts.Card(owner, number)
    if not owner or not number then return nil end
    local row = MySQL.single.await('SELECT firstname, lastname, avatar FROM te_phone_contacts WHERE owner_number = ? AND number = ? LIMIT 1', { owner, number })
    if not row then return nil end
    local name = ((row.firstname or '') .. ' ' .. (row.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
    local avatar = type(row.avatar) == 'string' and row.avatar:match('^https://') and row.avatar or nil
    return name ~= '' and name or nil, avatar
end

function Contacts.Name(owner, number)
    return (Contacts.Card(owner, number))
end

function Contacts.List(owner)
    return MySQL.query.await([[SELECT c.id, c.number, c.firstname, c.lastname, c.avatar, c.email, c.address, c.favourite, c.ringtone, c.tone,
        (SELECT 1 FROM te_phone_blocked b WHERE b.owner_number = c.owner_number AND b.number = c.number) AS blocked
        FROM te_phone_contacts c WHERE c.owner_number = ? ORDER BY c.favourite DESC, c.firstname, c.lastname LIMIT 1000]], { owner })
end

function Contacts.Save(owner, input)
    local number = Contacts.Number(input.number)
    local first = clean(input.firstname, 50)
    if not number or not first then return false, 'format' end
    local avatar = clean(input.avatar, 500)
    if avatar and not avatar:match('^https://') then avatar = nil end
    local function sound(value)
        return type(value) == 'string' and #value <= 24 and value:match('^[%l%d_]+$') and value or nil
    end
    local values = { number, first, clean(input.lastname, 50), avatar, clean(input.email, 50), clean(input.address, 50), input.favourite and 1 or 0, sound(input.ringtone), sound(input.tone) }
    local id = tonumber(input.id)
    if id then
        local ok = pcall(MySQL.update.await, 'UPDATE te_phone_contacts SET number = ?, firstname = ?, lastname = ?, avatar = ?, email = ?, address = ?, favourite = ?, ringtone = ?, tone = ? WHERE id = ? AND owner_number = ?',
            { values[1], values[2], values[3], values[4], values[5], values[6], values[7], values[8], values[9], id, owner })
        return ok, ok and nil or 'exists'
    end
    if MySQL.scalar.await('SELECT 1 FROM te_phone_contacts WHERE owner_number = ? AND number = ? LIMIT 1', { owner, number }) then return false, 'exists' end
    MySQL.insert.await('INSERT INTO te_phone_contacts (owner_number, number, firstname, lastname, avatar, email, address, favourite, ringtone, tone) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { owner, values[1], values[2], values[3], values[4], values[5], values[6], values[7], values[8], values[9] })
    return true
end

function Contacts.Delete(owner, id)
    return MySQL.update.await('DELETE FROM te_phone_contacts WHERE id = ? AND owner_number = ?', { tonumber(id), owner }) > 0
end

function Contacts.Block(owner, number, state)
    number = Contacts.Number(number)
    if not number then return false end
    if state then
        MySQL.query.await('INSERT IGNORE INTO te_phone_blocked (owner_number, number) VALUES (?, ?)', { owner, number })
    else
        MySQL.query.await('DELETE FROM te_phone_blocked WHERE owner_number = ? AND number = ?', { owner, number })
    end
    return true
end

function Contacts.Blocked(owner, number)
    return MySQL.scalar.await('SELECT 1 FROM te_phone_blocked WHERE owner_number = ? AND number = ? LIMIT 1', { owner, number }) ~= nil
end

function Contacts.BlockedList(owner)
    return MySQL.query.await('SELECT number FROM te_phone_blocked WHERE owner_number = ? ORDER BY number', { owner })
end
