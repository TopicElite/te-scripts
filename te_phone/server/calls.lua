Calls = {}
Ops = Ops or {}

local calls, callOf, lastDial, nextId, nextRing = {}, {}, {}, 0, 0
local waiting = {}

local function hasPhone(src)
    return PhoneItem.has(src)
end

local function bars(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return 0 end
    return SignalBars(GetEntityCoords(ped))
end

local function reachable(src)
    local row = Devices.Of(src)
    return row ~= nil and not row.settings.flight and hasPhone(src) and bars(src) > 0
end

-- Price of a booth call per second: from te_economy when it runs, else Config.booth.price.
local function boothPrice()
    if GetResourceState('te_economy') == 'started' then
        local ok, price = pcall(function() return exports.te_economy:Price('phone.booth.second') end)
        if ok and tonumber(price) then return tonumber(price) end
    end
    return tonumber(Config.booth.price)
end

if GetResourceState('te_economy') == 'started' then
    pcall(function()
        exports.te_economy:Seed('te_phone', {
            { key = 'phone.booth.second', category = 'fee', label = 'Phone booth: price per second', value = Config.booth.price or 1, unit = 'usd', min = 0 },
        })
    end)
end

local function boothBill(call)
    if not call.boothAt or call.boothBilled then return nil end
    call.boothBilled = true
    local xPlayer = TE.getPlayer(call.boothSrc)
    if not xPlayer then return nil end
    local cost = math.min((os.time() - call.boothAt) * call.boothPrice, xPlayer.getMoney())
    if cost > 0 then xPlayer.removeMoney(cost) end
    return cost
end

function Calls.Format(number)
    number = tostring(number or '')
    if #number == 10 then return ('(%s) %s-%s'):format(number:sub(1, 3), number:sub(4, 6), number:sub(7)) end
    return number
end

local function size(call)
    local n = 0
    for _ in pairs(call.members) do n = n + 1 end
    return n
end

local function shown(call, viewer, member)
    if member.booth then return TE.locale('booth'), nil end
    if member.hidden then return TE.locale('unknown'), nil end
    local me = call.members[viewer]
    if not me or not me.number then return nil, member.number end
    local key = me.number .. '>' .. member.number
    if call.names[key] == nil then
        local name, avatar = Contacts.Card(me.number, member.number)
        call.names[key] = { name = name, avatar = avatar }
    end
    return call.names[key].name, member.number, call.names[key].avatar
end

local function snapshot(call, viewer)
    local me = call.members[viewer]
    local list, pending = {}, false
    for src, member in pairs(call.members) do
        if src ~= viewer then
            if call.company and viewer == call.host and member.hunt and member.state == 'ringing' then
                pending = true
            elseif call.company and viewer == call.host and member.agent then
                list[#list + 1] = { key = src, name = call.company, avatar = call.logo, company = true, state = member.state, held = member.held == true }
            else
                local name, number, avatar = shown(call, viewer, member)
                list[#list + 1] = { key = src, name = name, number = number, avatar = avatar, state = member.state, held = member.held == true }
            end
        end
    end
    if pending then list[#list + 1] = { key = 0, name = call.company, avatar = call.logo, company = true, state = 'ringing', held = false } end
    table.sort(list, function(a, b) return a.key < b.key end)
    return {
        id = call.id, state = me.state, muted = me.muted == true, speaker = me.speaker == true, held = me.held == true,
        host = call.host == viewer, booth = me.booth == true, via = (me.hunt or me.agent) and call.company or nil, quiet = (Devices.Of(viewer) or { settings = {} }).settings.dnd == true, started = call.startedAt, now = os.time(), max = Config.maxCall, members = list,
    }
end

local function push(call)
    for src in pairs(call.members) do
        TriggerClientEvent('te_phone:client:call', src, snapshot(call, src))
    end
end

local function info(call, member)
    local record = member.record
    return { callId = call.id, caller = { source = record.from, number = record.caller }, callee = { source = member.src, number = record.callee } }
end

local function missed(caller, callee, hidden)
    local title = hidden and 'Unbekannt' or (Contacts.Name(callee, caller) or Calls.Format(caller))
    exports.te_phone:Notify(callee, { app = 'phone', title = title, text = TE.locale('missed_call') })
end

local function logRecord(call, member, reason)
    local record = member.record
    if not record or record.done then return end
    record.done = true
    if member.hunt and record.company then
        if not call.firmAnswered and not call.firmLogged then
            call.firmLogged = true
            MySQL.insert("INSERT INTO te_phone_calls (caller, callee, duration, answered, hidden, company) VALUES (?, '', 0, 0, ?, ?)", { record.caller, record.hidden and 1 or 0, record.company })
        end
        TriggerEvent('te_phone:callEnded', info(call, member))
        return
    end
    local duration = record.answeredAt and (os.time() - record.answeredAt) or 0
    MySQL.insert('INSERT INTO te_phone_calls (caller, callee, duration, answered, hidden, company) VALUES (?, ?, ?, ?, ?, ?)',
        { record.caller, record.callee, duration, record.answeredAt and 1 or 0, record.hidden and 1 or 0, record.company })
    if not record.answeredAt and reason ~= 'declined' and reason ~= 'taken' and not member.hunt then missed(record.caller, record.callee, record.hidden) end
    TriggerEvent('te_phone:callEnded', info(call, member))
end

local function remove(call, src, reason)
    local member = call.members[src]
    if not member then return end
    call.members[src] = nil
    callOf[src] = nil
    if member.voice then
        Voice.Leave(src)
    end
    logRecord(call, member, reason)
    local cost = src == call.boothSrc and boothBill(call) or nil
    TriggerClientEvent('te_phone:client:call', src, { ended = true, id = call.id, reason = reason, cost = cost })
end

local function settle(call)
    if size(call) >= 2 then return push(call) end
    for src in pairs(call.members) do remove(call, src, 'ended') end
    calls[call.id] = nil
end

local function joinVoice(call, src)
    local member = call.members[src]
    if member.voice then return end
    call.voice = call.voice or Voice.Create(call.old)
    if Voice.Join(call.voice, src) then member.voice = true end
    for other, held in pairs(call.members) do
        if held.held and held.voice then Voice.Hold(other, true) end
    end
end

local function fail(why)
    return { ok = false, why = why }
end

function Calls.Dial(src, args)
    local now = os.time()
    if (lastDial[src] or 0) + Config.call.cooldown > now then return fail('wait') end
    lastDial[src] = now

    local number = Contacts.Number(args.number)
    if not number then return fail('number') end

    local booth = args.booth == true
    local row = Devices.Of(src)
    local call = calls[callOf[src] or 0]
    local me = call and call.members[src]

    if call then
        if me.state ~= 'active' or me.held then return fail('busy_self') end
        if size(call) >= Config.maxCall then return fail('full') end
        booth = me.booth == true
    elseif not booth then
        if not row or not hasPhone(src) then return fail('none') end
        if row.settings.flight then return fail('flight') end
        if bars(src) == 0 then return fail('signal') end
    end

    local mine = not booth and row and row.number or nil
    if mine == number then return fail('self') end
    local hidden = booth or (me and me.hidden) or args.anonymous == true
    local from = mine or 'zelle'

    local target = Devices.Source(number)
    if not target and not MySQL.scalar.await('SELECT 1 FROM te_phone_devices WHERE number = ? LIMIT 1', { number }) then return fail('unknown') end
    if mine and Contacts.Blocked(number, mine) then return fail('unreachable') end

    local function lost(why)
        MySQL.insert('INSERT INTO te_phone_calls (caller, callee, duration, answered, hidden) VALUES (?, ?, 0, 0, ?)', { from, number, hidden and 1 or 0 })
        missed(from, number, hidden)
        return fail(why)
    end
    if not target or not reachable(target) then return lost('unreachable') end
    local knock = false
    if callOf[target] then
        local theirs = calls[callOf[target]]
        local busyMember = theirs and theirs.members[target]
        if call or waiting[target] or not busyMember or busyMember.state ~= 'active' then return lost('busy') end
        knock = true
    end

    local price
    if booth and not call and args.free == true then
        price = 0
    elseif booth and not call then
        price = boothPrice()
        if not price then return fail('closed') end
        local xPlayer = TE.getPlayer(src)
        if not xPlayer or xPlayer.getMoney() < price * Config.booth.reserve then return fail('money') end
    end

    if not call then
        nextId = nextId + 1
        call = { id = nextId, host = src, members = {}, names = {}, old = booth, boothSrc = booth and src or nil, boothPrice = price }
        calls[call.id] = call
        call.members[src] = { src = src, number = mine, hidden = hidden, booth = booth, state = 'calling' }
        callOf[src] = call.id
    end

    if knock then
        local id = call.id
        waiting[target] = { call = id, from = src, number = number, hidden = hidden, label = from }
        TriggerClientEvent('te_phone:client:waiting', target, { who = hidden and TE.locale('unknown') or (Contacts.Name(number, from) or Calls.Format(from)) })
        push(call)
        SetTimeout(Config.call.ring * 1000, function()
            local w = waiting[target]
            if not w or w.call ~= id then return end
            waiting[target] = nil
            TriggerClientEvent('te_phone:client:waiting', target, false)
            local current = calls[id]
            if current and current.members[src] then
                missed(from, number, hidden)
                settle(current)
            end
        end)
        return { ok = true }
    end

    nextRing = nextRing + 1
    local ring = nextRing
    local member = {
        src = target, number = number, state = 'ringing', ring = ring,
        record = { from = src, caller = from, callee = number, hidden = hidden },
    }
    call.members[target] = member
    callOf[target] = call.id
    TriggerEvent('te_phone:callStarted', info(call, member))
    push(call)

    SetTimeout(Config.call.ring * 1000, function()
        local current = calls[call.id]
        local still = current and current.members[target]
        if still and still.state == 'ringing' and still.ring == ring then
            remove(current, target, 'timeout')
            settle(current)
        end
    end)
    return { ok = true }
end

function Calls.Waiting(src, accept)
    local w = waiting[src]
    waiting[src] = nil
    local call = w and calls[w.call]
    if not call or not call.members[w.from] then return { ok = false } end
    if accept ~= true then
        settle(call)
        return { ok = true }
    end
    if callOf[src] then Calls.Hangup(src) end
    nextRing = nextRing + 1
    local member = { src = src, number = w.number, state = 'ringing', ring = nextRing, record = { from = w.from, caller = w.label, callee = w.number, hidden = w.hidden } }
    call.members[src] = member
    callOf[src] = call.id
    TriggerEvent('te_phone:callStarted', info(call, member))
    return Calls.Answer(src)
end

function Ops.waiting(src, args)
    return Calls.Waiting(src, args.accept == true)
end

CompanyDispatch = CompanyDispatch or {}

function Calls.Company(src, job, label, logo, anonymous)
    local now = os.time()
    if (lastDial[src] or 0) + Config.call.cooldown > now then return fail('wait') end
    lastDial[src] = now
    if callOf[src] then return fail('busy_self') end
    local row = Devices.Of(src)
    if not row or not hasPhone(src) then return fail('none') end
    if row.settings.flight then return fail('flight') end
    if bars(src) == 0 then return fail('signal') end
    local hidden = anonymous == true or (anonymous == nil and row.settings.hideId == true)

    local targets, desks = {}, {}
    local desk = CompanyDispatch[job] or {}
    -- who of the company is on duty: te_bridge area duty (falls back to the duty flag of the job)
    local ok, sources = pcall(function() return exports.te_bridge:getOnDutySources(job) end)
    for _, target in ipairs(ok and type(sources) == 'table' and sources or {}) do
        local identifier = exports.te_bridge:getCharacterId(target)
        if identifier and target ~= src and not callOf[target] and reachable(target) then
            if desk[identifier] then desks[#desks + 1] = target end
            if desk[identifier] or not Devices.Of(target).settings.noFirm then targets[#targets + 1] = target end
        end
    end
    if #desks > 0 then targets = desks end
    if #targets == 0 then return fail('unreachable') end

    nextId = nextId + 1
    local call = { id = nextId, host = src, members = {}, names = {}, old = false, company = label, logo = type(logo) == 'string' and logo or nil }
    local stamp = json.encode({ job = job, name = label, logo = call.logo })
    calls[call.id] = call
    call.members[src] = { src = src, number = row.number, hidden = hidden, state = 'calling' }
    callOf[src] = call.id
    nextRing = nextRing + 1
    local ring = nextRing
    for i = 1, #targets do
        local target = targets[i]
        local number = Devices.Of(target).number
        local member = { src = target, number = number, state = 'ringing', ring = ring, hunt = true, record = { from = src, caller = row.number, callee = number, hidden = hidden, company = stamp } }
        call.members[target] = member
        callOf[target] = call.id
    end
    push(call)
    SetTimeout(Config.call.ring * 1000, function()
        local current = calls[call.id]
        if not current then return end
        local any = false
        for target, member in pairs(current.members) do
            if member.hunt and member.state == 'ringing' and member.ring == ring then
                remove(current, target, 'taken')
                any = true
            end
        end
        if any then settle(current) end
    end)
    return { ok = true }
end

function Calls.Answer(src)
    local call = calls[callOf[src] or 0]
    local me = call and call.members[src]
    if not me or me.state ~= 'ringing' then return false end
    me.state = 'active'
    me.record.answeredAt = os.time()
    if me.hunt then
        me.hunt = nil
        me.agent = true
        call.firmAnswered = true
        for other, member in pairs(call.members) do
            if member.hunt and member.state == 'ringing' then remove(call, other, 'taken') end
        end
    end
    call.startedAt = call.startedAt or os.time()
    for other, member in pairs(call.members) do
        if member.state == 'calling' then
            member.state = 'active'
            joinVoice(call, other)
        end
    end
    joinVoice(call, src)
    if call.boothSrc and not call.boothAt then
        call.boothAt = os.time()
        local xPlayer = TE.getPlayer(call.boothSrc)
        if xPlayer and call.boothPrice > 0 then
            local id, booth = call.id, call.boothSrc
            SetTimeout(math.floor(xPlayer.getMoney() / call.boothPrice) * 1000, function()
                if calls[id] == call and call.members[booth] then Calls.Hangup(booth) end
            end)
        end
    end
    TriggerEvent('te_phone:callAnswered', info(call, me))
    push(call)
    return true
end

function Calls.Hangup(src)
    local call = calls[callOf[src] or 0]
    local me = call and call.members[src]
    if not me then return false end
    remove(call, src, me.state == 'ringing' and 'declined' or 'hangup')
    settle(call)
    return true
end

function Calls.Kick(src, key)
    local call = calls[callOf[src] or 0]
    key = tonumber(key)
    if not call or call.host ~= src or not key or key == src or not call.members[key] then return false end
    remove(call, key, 'kicked')
    settle(call)
    return true
end

local function flag(src, name, state, apply)
    local call = calls[callOf[src] or 0]
    local me = call and call.members[src]
    if not me or me.state ~= 'active' then return false end
    me[name] = state == true
    apply(src, me[name])
    push(call)
    return true
end

function Calls.Mute(src, state)
    return flag(src, 'muted', state, Voice.Mute)
end

function Calls.Speaker(src, state)
    return flag(src, 'speaker', state, Voice.Speaker)
end

function Calls.Hold(src, state)
    return flag(src, 'held', state, Voice.Hold)
end

function Calls.Of(src)
    local call = calls[callOf[src] or 0]
    return call and snapshot(call, src) or nil
end

function Calls.Busy(src)
    return callOf[src] ~= nil
end

AddEventHandler('playerDropped', function()
    local src = source
    lastDial[src] = nil
    Calls.Hangup(src)
end)

function Ops.dial(src, args)
    return Calls.Dial(src, { number = args.number, anonymous = args.anonymous == true })
end

function Ops.companyCall(src, args)
    if type(args.job) ~= 'string' or GetResourceState('te_apps') ~= 'started' then return { ok = false, why = 'unknown' } end
    local ok, firm = pcall(function() return exports.te_apps:CompanyInfo(args.job) end)
    if not ok or type(firm) ~= 'table' or not firm.call then return { ok = false, why = 'unknown' } end
    return Calls.Company(src, args.job, firm.name, firm.logo, args.anonymous == true)
end

function Ops.answer(src)
    return Calls.Answer(src)
end

function Ops.hangup(src)
    return Calls.Hangup(src)
end

function Ops.kick(src, args)
    return Calls.Kick(src, args.key)
end

function Ops.mute(src, args)
    return Calls.Mute(src, args.state)
end

function Ops.speaker(src, args)
    return Calls.Speaker(src, args.state)
end

function Ops.hold(src, args)
    return Calls.Hold(src, args.state)
end

function Ops.call(src)
    return Calls.Of(src) or false
end

function Ops.contacts(src)
    return Contacts.List(Devices.Of(src).number)
end

function Ops.contactSave(src, args)
    local ok, why = Contacts.Save(Devices.Of(src).number, args)
    return { ok = ok, why = why }
end

function Ops.contactDelete(src, args)
    return Contacts.Delete(Devices.Of(src).number, args.id)
end

function Ops.block(src, args)
    return Contacts.Block(Devices.Of(src).number, args.number, args.state == true)
end

function Ops.blocked(src)
    return Contacts.BlockedList(Devices.Of(src).number)
end

function Ops.recents(src)
    local mine = Devices.Of(src).number
    local rows = MySQL.query.await([[SELECT id, caller, callee, duration, answered, hidden, UNIX_TIMESTAMP(created_at) AS at
        , company FROM te_phone_calls WHERE caller = ? OR callee = ? ORDER BY id DESC LIMIT 60]], { mine, mine })
    local list = {}
    for i = 1, #rows do
        local row = rows[i]
        local out = row.caller == mine
        local other = out and row.callee or row.caller
        local secret = not out and (row.hidden == 1 or row.hidden == true)
        local firm
        if type(row.company) == 'string' and row.company ~= '' then
            local okFirm, data = pcall(json.decode, row.company)
            if okFirm and type(data) == 'table' then firm = { job = data.job, name = data.name, logo = data.logo } end
        end
        list[#list + 1] = {
            id = row.id, out = out, number = not secret and not (out and firm) and other or nil, firm = firm,
            answered = row.answered == 1 or row.answered == true, duration = row.duration, at = row.at,
        }
    end
    return list
end

TE.callback.register('booth', function(src, op, args)
    args = type(args) == 'table' and args or {}
    if op == 'price' then
        return boothPrice() or false
    elseif op == 'dial' then
        if callOf[src] then return fail('busy_self') end
        return Calls.Dial(src, { number = args.number, booth = true })
    elseif op == 'hangup' then
        local snap = Calls.Of(src)
        return snap ~= nil and snap.booth and Calls.Hangup(src)
    end
    return false
end)

exports('StartCall', function(src, number, opts)
    src = tonumber(src)
    if not src or not GetPlayerName(src) then return false, 'player' end
    if callOf[src] then return false, 'busy_self' end
    local res = Calls.Dial(src, { number = number, booth = true, free = type(opts) == 'table' and opts.free == true })
    return res.ok == true, res.why
end)

exports('EndCall', function(src)
    src = tonumber(src)
    local call = src and calls[callOf[src] or 0]
    local me = call and call.members[src]
    if not me or not me.booth then return false end
    return Calls.Hangup(src)
end)

exports('IsInCall', Calls.Busy)

exports('GetCall', Calls.Of)
