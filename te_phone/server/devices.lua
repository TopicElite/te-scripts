Devices = {}

local online, byNumber, tries = {}, {}, {}
local CASES = { graphite = true, sand = true, moss = true, wine = true, ice = true }

local function layoutEntries(list, limit, seen, folders)
    local out = {}
    if type(list) ~= 'table' then return out end
    for i = 1, #list do
        if #out >= limit then break end
        local entry = list[i]
        if type(entry) == 'string' then
            if #entry <= 24 and entry:match('^[%l%d_]+$') and not seen[entry] then
                seen[entry] = true
                out[#out + 1] = entry
            end
        elseif folders and type(entry) == 'table' and entry.folder == true and type(entry.id) == 'string' and entry.id:match('^f%d+$') and #entry.id <= 20 and not seen[entry.id] then
            local apps = layoutEntries(entry.apps, 16, seen, false)
            local name = type(entry.name) == 'string' and entry.name:gsub('[%c<>]', ''):sub(1, 40) or ''
            if name == '' then name = TE.locale('folder') end
            if #apps > 0 then
                seen[entry.id] = true
                out[#out + 1] = { folder = true, id = entry.id, name = name, apps = apps }
            end
        end
    end
    return out
end

function Devices.Sanitize(input, base)
    local set = base or { theme = 'dark', case = 'graphite', peek = true, dnd = false, flight = false, size = 62 }
    if type(input) ~= 'table' then return set end
    if input.theme == 'dark' or input.theme == 'light' or input.theme == 'auto' then set.theme = input.theme end
    if CASES[input.case] then set.case = input.case end
    if input.style == 'ios' or input.style == 'android' then set.style = input.style end
    local size = math.floor(tonumber(input.size) or 0)
    if size >= 50 and size <= 80 then set.size = size end
    if type(input.hidden) == 'table' then
        local hidden = {}
        for i = 1, math.min(#input.hidden, 60) do
            local id = input.hidden[i]
            if type(id) == 'string' and #id <= 24 and id:match('^[%l%d_]+$') then hidden[#hidden + 1] = id end
        end
        set.hidden = hidden
    end
    for _, key in ipairs({ 'ring', 'tone' }) do
        if type(input[key]) == 'string' and #input[key] <= 24 and input[key]:match('^[%l%d_]+$') then set[key] = input[key] end
    end
    local vol = tonumber(input.vol)
    if vol then set.vol = math.max(0, math.min(100, math.floor(vol))) end
    if type(input.wall) == 'string' and #input.wall <= 300 and (input.wall:match('^[%l%d_]+$') or input.wall:match('^https://[%w%.%-]+/[^%s"\'<>()]*$')) then set.wall = input.wall end
    if type(input.appTones) == 'table' then
        local tones, n = {}, 0
        for id, tone in pairs(input.appTones) do
            if n < 60 and type(id) == 'string' and id:match('^[%l%d_]+$') and #id <= 24 and type(tone) == 'string' and tone:match('^[%l%d_]+$') and #tone <= 24 then
                tones[id] = tone
                n = n + 1
            end
        end
        set.appTones = tones
    end
    if type(input.festive) == 'boolean' then set.festive = input.festive end
    if type(input.card) == 'table' then
        local card = {}
        local name = type(input.card.name) == 'string' and input.card.name:gsub('[%c<>]', ''):sub(1, 60) or ''
        if name ~= '' then card.name = name end
        local email = type(input.card.email) == 'string' and input.card.email or ''
        if #email <= 50 and email:match('^[%w%._%-]+@[%w%._%-]+%.%a+$') then card.email = email end
        if MediaHosted(input.card.avatar, { jpg = true, jpeg = true, png = true, webp = true }) then card.avatar = input.card.avatar end
        set.card = card
    end
    if type(input.layout) == 'table' then
        local seen = {}
        set.layout = {
            dock = layoutEntries(input.layout.dock, 4, seen, true),
            grid = layoutEntries(input.layout.grid, 80, seen, true),
            hidden = layoutEntries(input.layout.hidden, 60, seen, false),
        }
    end
    local bright = tonumber(input.bright)
    if bright then set.bright = math.max(30, math.min(100, math.floor(bright))) end
    if type(input.muted) == 'table' then
        local muted = {}
        for i = 1, math.min(#input.muted, 60) do
            local id = input.muted[i]
            if type(id) == 'string' and #id <= 24 and id:match('^[%l%d_]+$') then muted[#muted + 1] = id end
        end
        set.muted = muted
    end
    local text = tonumber(input.textScale)
    if text then set.textScale = math.max(80, math.min(130, math.floor(text / 5 + 0.5) * 5)) end
    for _, key in ipairs({ 'peek', 'dnd', 'flight', 'hideId', 'widgets', 'badges', 'homeOnOpen', 'autolock', 'calm' }) do
        if type(input[key]) == 'boolean' then set[key] = input[key] end
    end
    return set
end

local function taken(number)
    return MySQL.scalar.await('SELECT 1 FROM te_phone_devices WHERE number = ? LIMIT 1', { number }) ~= nil
end

local function newNumber()
    local cfg = Config.number
    for _ = 1, 50 do
        local number = cfg.prefixes[math.random(#cfg.prefixes)]
        for _ = 1, cfg.length do number = number .. math.random(0, 9) end
        if not taken(number) then return number end
    end
end

local function decode(row)
    local ok, set = pcall(json.decode, row.settings or '')
    row.settings = Devices.Sanitize(ok and set or nil)
    if ok and type(set) == 'table' and set.noFirm == true then row.settings.noFirm = true end
    return row
end

function Devices.Load(identifier)
    local row = MySQL.single.await('SELECT * FROM te_phone_devices WHERE owner = ? ORDER BY id LIMIT 1', { identifier })
    return row and decode(row) or nil
end

function Devices.Ensure(identifier)
    local row = Devices.Load(identifier)
    if row then return row end
    local number = newNumber()
    if not number then return nil end
    MySQL.insert.await('INSERT INTO te_phone_devices (owner, number, settings) VALUES (?, ?, ?)', { identifier, number, json.encode(Devices.Sanitize()) })
    return Devices.Load(identifier)
end

function Devices.Attach(src, row)
    local before = online[src]
    if before then byNumber[before.number] = nil end
    online[src] = row
    if row then byNumber[row.number] = src end
end

local MOVE = {
    { 'te_phone_devices', 'number' }, { 'te_phone_alarms', 'number' }, { 'te_phone_blocked', 'owner_number' },
    { 'te_phone_contacts', 'owner_number' }, { 'te_phone_chat_members', 'number' }, { 'te_phone_messages', 'sender' },
    { 'te_phone_reactions', 'number' }, { 'te_phone_calls', 'caller' }, { 'te_phone_calls', 'callee' },
    { 'te_phone_memos', 'number' }, { 'te_phone_notifications', 'number' }, { 'te_phone_places', 'number' },
    { 'te_phone_service_chats', 'number' }, { 'te_phone_service_messages', 'sender' }, { 'te_phone_songs', 'number' },
    { 'te_phone_photos', 'phone_number' }, { 'te_phone_photo_albums', 'phone_number' },
}

Devices.NewNumber = function() return newNumber() end

function Devices.SetNumber(src, number)
    local row = online[src]
    if not row then
        local xPlayer = TE.getPlayer(src)
        row = xPlayer and Devices.Load(xPlayer.identifier)
    end
    return Devices.SetRowNumber(row, number, src)
end

function Devices.SetRowNumber(row, number, src)
    number = tostring(number or '')
    if not row or not number:match('^%d+$') or #number < 3 or #number > 15 then return false end
    local old = row.number
    if number == old then return true end
    if taken(number) then return false end
    local queries = {}
    for i = 1, #MOVE do
        queries[#queries + 1] = { query = ('UPDATE %s SET %s = ? WHERE %s = ?'):format(MOVE[i][1], MOVE[i][2], MOVE[i][2]), values = { number, old } }
    end
    local ok, done = pcall(MySQL.transaction.await, queries)
    if not ok or not done then
        print(('[te_phone] changing number %s -> %s failed'):format(old, number))
        return false
    end
    row.number = number
    if src and online[src] == row then
        if byNumber[old] == src then byNumber[old] = nil end
        byNumber[number] = src
    end
    return true, old
end

function Devices.Of(src)
    return online[src]
end

function Devices.Source(number)
    return byNumber[tostring(number)]
end

function Devices.Save(src, input)
    local row = online[src]
    if not row then return false end
    row.settings = Devices.Sanitize(input, row.settings)
    MySQL.update('UPDATE te_phone_devices SET settings = ? WHERE id = ?', { json.encode(row.settings), row.id })
    return row.settings
end

function Devices.Seen(src)
    local row = online[src]
    if row then MySQL.update('UPDATE te_phone_devices SET last_seen = NOW() WHERE id = ?', { row.id }) end
end

local function validPin(pin)
    pin = tostring(pin or '')
    return pin:match('^%d+$') and #pin >= Config.pin.min and #pin <= Config.pin.max and pin or nil
end

function Devices.CheckPin(src, pin)
    local row = online[src]
    if not row then return false, 'none' end
    if not row.pin then return true end
    local state = tries[row.id] or { count = 0, lock = 0 }
    tries[row.id] = state
    if state.lock > os.time() then return false, 'lock', state.lock - os.time() end
    if VerifyPasswordHash(tostring(pin or ''), row.pin) == 1 then
        state.count = 0
        return true
    end
    state.count = state.count + 1
    if state.count >= Config.pin.tries then
        state.count = 0
        state.lock = os.time() + Config.pin.lock
        return false, 'lock', Config.pin.lock
    end
    return false, 'wrong', Config.pin.tries - state.count
end

function Devices.SetPin(src, current, new)
    local row = online[src]
    if not row then return false, 'none' end
    if row.pin then
        local ok, why, rest = Devices.CheckPin(src, current)
        if not ok then return false, why, rest end
    end
    if new == nil or new == '' then
        row.pin = nil
    else
        local pin = validPin(new)
        if not pin then return false, 'format' end
        row.pin = GetPasswordHash(pin)
    end
    MySQL.update('UPDATE te_phone_devices SET pin = ? WHERE id = ?', { row.pin, row.id })
    return true
end

AddEventHandler('playerDropped', function()
    Devices.Attach(source, nil)
end)

local function attachLoaded(src, identifier)
    DB.Wait()
    local row = Devices.Load(identifier)
    if row then Devices.Attach(src, row) end
end

AddEventHandler('te_bridge:characterLoaded', function(src, character)
    if type(character) == 'table' and character.id then attachLoaded(src, character.id) end
end)

AddEventHandler('te_bridge:characterUnloaded', function(src)
    Devices.Attach(src, nil)
end)

CreateThread(function()
    DB.Wait()
    for _, src in ipairs(TE.getPlayers()) do
        local id = exports.te_bridge:getCharacterId(src)
        if id then attachLoaded(src, id) end
    end
end)
