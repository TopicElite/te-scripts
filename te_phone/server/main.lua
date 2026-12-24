local hasPhone = PhoneItem.has

local function nameOf(src)
    local xPlayer = TE.getPlayer(src)
    return xPlayer and xPlayer.getName() or GetPlayerName(src) or TE.locale('player', src)
end

local function tagItem(src, number)
    local slots = PhoneItem.slots(src)
    if type(slots) ~= 'table' then return end
    for _, item in pairs(slots) do
        local meta = item.metadata or {}
        if not meta.number then
            meta.number = number
            PhoneItem.setMetadata(src, item.slot, meta)
            return
        end
    end
end

local function resolve(target)
    if type(target) == 'number' then
        local row = Devices.Of(target)
        return target, row and row.number
    end
    local number = tostring(target or '')
    return Devices.Source(number), number ~= '' and number or nil
end

local function notify(target, data)
    if type(data) ~= 'table' then return false end
    local src, number = resolve(target)
    local note = {
        app = tostring(data.app or 'system'):sub(1, 40),
        title = tostring(data.title or ''):sub(1, 60),
        text = tostring(data.text or ''):sub(1, 140),
        color = type(data.color) == 'string' and data.color:sub(1, 9) or nil,
        chat = tonumber(data.chat),
        from = type(data.from) == 'string' and data.from:match('^%d+$') and data.from or nil,
    }
    if number and data.store ~= false then
        MySQL.insert('INSERT INTO te_phone_notifications (number, app, title, body, color) VALUES (?, ?, ?, ?, ?)', { number, note.app, note.title, note.text, note.color })
    end
    if src then TriggerClientEvent('te_phone:client:notify', src, note) end
    return src ~= nil
end

exports('Notify', notify)

exports('HasPhone', hasPhone)

exports('GetNumber', function(target)
    if type(target) == 'number' then
        local row = Devices.Of(target)
        if row then return row.number end
        local xPlayer = TE.getPlayer(target)
        target = xPlayer and xPlayer.identifier
    end
    if type(target) ~= 'string' then return nil end
    return MySQL.scalar.await('SELECT number FROM te_phone_devices WHERE owner = ? ORDER BY id LIMIT 1', { target })
end)

exports('SetNumber', function(src, number)
    src = tonumber(src)
    if not src or Calls.Busy(src) then return false end
    local ok, old = Devices.SetNumber(src, number)
    if not ok then return false end
    if old then
        local slots = PhoneItem.slots(src)
        for _, item in pairs(type(slots) == 'table' and slots or {}) do
            local meta = item.metadata or {}
            if meta.number == old then
                meta.number = tostring(number)
                PhoneItem.setMetadata(src, item.slot, meta)
            end
        end
        TriggerClientEvent('te_phone:client:numberChanged', src)
    end
    return true
end)

exports('GetSourceFromNumber', function(number)
    return Devices.Source(number)
end)

exports('IsFlightMode', function(src)
    local row = Devices.Of(src)
    return row ~= nil and row.settings.flight == true
end)

TE.callback.register('open', function(src)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not hasPhone(src) then return { ok = false } end
    DB.Wait()
    local row = Devices.Ensure(xPlayer.identifier)
    if not row then return { ok = false } end
    Devices.Attach(src, row)
    Devices.Seen(src)
    tagItem(src, row.number)
    local notes = MySQL.query.await('SELECT app, title, body AS text, color, UNIX_TIMESTAMP(created_at) AS at FROM te_phone_notifications WHERE number = ? AND seen = 0 ORDER BY id DESC LIMIT 20', { row.number })
    return { ok = true, id = src, number = row.number, version = GetResourceMetadata(GetCurrentResourceName(), 'version', 0), season = Config.season ~= '' and Config.season or nil, locale = Config.locale, payments = Config.payments ~= false, name = nameOf(src), key = Config.key, pin = row.pin ~= nil, settings = row.settings, notes = notes, max = Config.maxCall, call = Calls.Of(src), unread = Messages.Unread(row.number), live = LiveAvailable(), apps = Apps.For(xPlayer), alarms = Apps.Alarms(row.number) }
end)

Ops = Ops or {}

function Ops.save(src, args)
    return Devices.Save(src, args) or false
end

function Ops.unlock(src, args)
    local ok, why, rest = Devices.CheckPin(src, args.pin)
    return { ok = ok, why = why, rest = rest }
end

function Ops.pin(src, args)
    local ok, why, rest = Devices.SetPin(src, args.current, args.new)
    local row = Devices.Of(src)
    return { ok = ok, why = why, rest = rest, pin = row ~= nil and row.pin ~= nil }
end

function Ops.seen(src)
    local row = Devices.Of(src)
    if row then MySQL.update('UPDATE te_phone_notifications SET seen = 1 WHERE number = ? AND seen = 0', { row.number }) end
    return true
end

-- map of the maps app for the NUI: own picture only as a plain file name in web/img/, bounds as numbers
local function mapSetting()
    local m = type(Config.map) == 'table' and Config.map or {}
    local b = type(m.bounds) == 'table' and m.bounds or {}
    local x0, x1, y0, y1 = tonumber(b.minX), tonumber(b.maxX), tonumber(b.minY), tonumber(b.maxY)
    if not (x0 and x1 and y0 and y1 and x1 > x0 and y1 > y0) then x0, x1, y0, y1 = -4151.0, 4854.0, -5104.0, 8415.0 end
    local image = type(m.image) == 'string' and m.image or ''
    local ext = image:match('^[%w_%-]+%.(%a+)$')
    ext = ext and ext:lower()
    if ext ~= 'png' and ext ~= 'jpg' and ext ~= 'jpeg' and ext ~= 'webp' then image = '' end
    return { image = image ~= '' and ('img/' .. image) or nil, x0 = x0, x1 = x1, y0 = y0, y1 = y1 }
end

TE.callback.register('boot', function(src)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not hasPhone(src) then return false end
    DB.Wait()
    local row = Devices.Of(src) or Devices.Load(xPlayer.identifier)
    if not row then return false end
    Devices.Attach(src, row)
    return { settings = row.settings, alarms = Apps.Alarms(row.number), unread = Messages.Unread(row.number), map = mapSetting() }
end)

local pace = {}

AddEventHandler('playerDropped', function()
    pace[source] = nil
end)

TE.callback.register('rpc', function(src, op, args)
    local fn = type(op) == 'string' and Ops[op]
    if not fn or not Devices.Of(src) or not hasPhone(src) then return false end
    -- a stream with many viewers connects with a burst of these; live.lua limits them itself
    if op ~= 'liveSignal' then
        local fine
        pace[src], fine = PhoneAppRules.pace(pace[src], GetGameTimer())
        if not fine then return false end
    end
    local app = PhoneAppRules.OP_APP[op]
    if app and not Apps.Allowed(src, app) then return false end
    return fn(src, type(args) == 'table' and args or {})
end)

local propModel = GetHashKey(Config.prop.model) & 0xFFFFFFFF

local function isProp(entity)
    return entity and entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 3 and (GetEntityModel(entity) & 0xFFFFFFFF) == propModel
end

TE.callback.register('propGone', function(src, net)
    local entity = math.type(net) == 'integer' and NetworkGetEntityFromNetworkId(net) or 0
    local ped = GetPlayerPed(src)
    if not isProp(entity) or not ped or ped == 0 then return false end
    local holder = GetEntityAttachedTo(entity)
    if holder ~= ped and (holder ~= 0 or #(GetEntityCoords(entity) - GetEntityCoords(ped)) > 10.0) then return false end
    DeleteEntity(entity)
    return true
end)

AddEventHandler('playerDropped', function()
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return end
    for _, object in ipairs(GetAllObjects()) do
        if isProp(object) and GetEntityAttachedTo(object) == ped then DeleteEntity(object) end
    end
end)

CreateThread(function()
    DB.Wait()
    while true do
        MySQL.update('DELETE FROM te_phone_notifications WHERE created_at < NOW() - INTERVAL 7 DAY')
        Wait(6 * 60 * 60 * 1000)
    end
end)

