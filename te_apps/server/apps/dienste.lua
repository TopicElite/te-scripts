local APP = 'dienste'
local list, byJob, loadedAt = {}, {}, 0
local rate = {}

-- Company directory, job actions and members come from a job resource with the exports ServiceList,
-- GetManualOpenSocieties, GetOpenSocieties, JobState, JobLogo, JobAction, JobLeave, JobMembers, JobAdmin and
-- GetPlayersWithJob (setting Services.resource, default te_jobs). Without it the app lists nothing. Duty and the jobs of a
-- character come from te_bridge (areas duty and multijob).
local function jobsCall(name, ...)
    local resource = Config.Services.resource
    if type(resource) ~= 'string' or resource == '' or GetResourceState(resource) ~= 'started' then return false, 'no job resource' end
    local res = exports[resource]
    local args = table.pack(...)
    return pcall(function() return res[name](res, table.unpack(args, 1, args.n)) end)
end

local function yes(value)
    return value == 1 or value == true
end

local function load()
    local entries = {}
    local ok, socs = jobsCall('ServiceList')
    for _, soc in ipairs(ok and type(socs) == 'table' and socs or {}) do
        if soc.show then
            local logo = type(soc.logo) == 'string' and soc.logo ~= '' and soc.logo or nil
            local blips = type(soc.blips) == 'table' and soc.blips or {}
            local first = blips[1]
            entries[#entries + 1] = {
                job = soc.name, name = soc.label or soc.name, icon = logo,
                can_call = soc.call == false and 0 or 1, can_message = soc.message == false and 0 or 1,
                place = (type(soc.place) == 'string' and soc.place ~= '' and soc.place) or (first and first.title) or '', x = first and first.x, y = first and first.y, sort = soc.state and 1 or 1000,
                blips = blips,
            }
        end
    end
    table.sort(entries, function(a, b)
        local sa, sb = tonumber(a.sort) or 1000, tonumber(b.sort) or 1000
        if sa ~= sb then return sa < sb end
        return tostring(a.name):lower() < tostring(b.name):lower()
    end)

    list, byJob = entries, {}
    for i = 1, #entries do byJob[entries[i].job] = entries[i] end
    loadedAt = os.time()
end

local function current()
    if os.time() - loadedAt > 60 then
        local ok = pcall(load)
        if not ok then loadedAt = os.time() end
    end
    return list
end

-- server ids of the players on duty in the job
local function onDuty(job)
    local ok, sources = pcall(function() return exports.te_bridge:getOnDutySources({ job }) end)
    return ok and type(sources) == 'table' and sources or {}
end

local function jobsOf(xPlayer)
    local jobs = {}
    for name in pairs(TE.heldJobs(xPlayer.job, xPlayer.identifier)) do jobs[name] = true end
    return jobs
end

local function numberOf(src)
    local ok, number = Optional('te_phone', 'GetNumber', src)
    return ok and number or nil
end

local function clean(text, max)
    if type(text) ~= 'string' then return '' end
    text = text:gsub('[\0-\9\11-\31]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    return text:sub(1, max)
end

local function access(src, xPlayer, chat)
    local row = MySQL.single.await('SELECT id, number, company FROM te_phone_service_chats WHERE id = ?', { tonumber(chat) })
    if not row then return nil end
    if row.number == numberOf(src) then return row, false end
    current()
    if byJob[row.company] and jobsOf(xPlayer)[row.company] then return row, true end
    return nil
end

local handlers = {}

function handlers.list(src, xPlayer)
    local jobs = jobsOf(xPlayer)
    local okManual, manual = jobsCall('GetManualOpenSocieties')
    local okOpen, open = jobsCall('GetOpenSocieties')
    manual, open = okManual and manual or {}, okOpen and open or {}

    local firms, inbox = {}, {}
    for _, entry in ipairs(current()) do
        local isOpen
        if manual[entry.job] then isOpen = open[entry.job] == true else isOpen = #onDuty(entry.job) > 0 end
        firms[#firms + 1] = { job = entry.job, name = entry.name, icon = entry.icon, place = entry.place, call = yes(entry.can_call), message = yes(entry.can_message), open = isOpen }
        if jobs[entry.job] then inbox[#inbox + 1] = entry.job end
    end
    local openFirms, closedFirms = {}, {}
    for _, f in ipairs(firms) do
        if f.open then openFirms[#openFirms + 1] = f else closedFirms[#closedFirms + 1] = f end
    end
    for _, f in ipairs(closedFirms) do openFirms[#openFirms + 1] = f end
    firms = openFirms

    return { ok = true, firms = firms, inbox = inbox, number = numberOf(src) }
end

-- te_phone creates te_phone_service_chats in its own MySQL.ready. On a fresh database that may not have
-- happened yet, so wait for the table instead of letting the ALTER fail.
local hiddenReady = false
MySQL.ready(function()
    for _ = 1, 60 do
        local exists = (tonumber(MySQL.scalar.await([[SELECT COUNT(*) FROM information_schema.TABLES
            WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'te_phone_service_chats']])) or 0) > 0
        if exists then
            local ok = pcall(MySQL.query.await, 'ALTER TABLE `te_phone_service_chats` ADD COLUMN IF NOT EXISTS `hidden` TINYINT(1) NOT NULL DEFAULT 0')
            hiddenReady = ok
            return
        end
        Wait(5000)
    end
end)

local function oldPlace(text)
    if type(text) ~= 'string' then return nil end
    local x, y = text:match('^<!SENT%-LOCATION%-X=([%-%d%.]+)Y=([%-%d%.]+)')
    return tonumber(x), tonumber(y)
end

local function tidy(rows)
    for i = 1, #rows do
        if oldPlace(rows[i].last) or (type(rows[i].last) == 'string' and rows[i].last:find('^<!SENT%-LOCATION')) then rows[i].last = TE.locale('services_location') end
    end
    return rows
end

function handlers.chats(src, xPlayer, a)
    local company = type(a.company) == 'string' and a.company or nil
    local sql = "SELECT id, number, company, last_text AS last, UNIX_TIMESTAMP(last_at) AS at FROM te_phone_service_chats WHERE "
    if company then
        current()
        if not byJob[company] or not jobsOf(xPlayer)[company] then return { ok = false, why = 'denied' } end
        local rows = MySQL.query.await(sql .. 'company = ?' .. (hiddenReady and ' AND hidden = 0' or '') .. ' ORDER BY last_at DESC LIMIT 60', { company }) or {}
        tidy(rows)
        local own, names = numberOf(src), {}
        if own then
            for _, row in ipairs(MySQL.query.await('SELECT number, firstname, lastname FROM te_phone_contacts WHERE owner_number = ? LIMIT 1000', { own }) or {}) do
                names[row.number] = ((row.firstname or '') .. ' ' .. (row.lastname or '')):gsub('^%s+', ''):gsub('%s+$', '')
            end
        end
        for i = 1, #rows do rows[i].name = names[rows[i].number] end
        return { ok = true, rows = rows }
    end
    local own = numberOf(src)
    if not own then return { ok = true, rows = {} } end
    return { ok = true, rows = tidy(MySQL.query.await(sql .. 'number = ? ORDER BY last_at DESC LIMIT 60', { own }) or {}) }
end

function handlers.inboxDel(src, xPlayer, a)
    if not hiddenReady then return { ok = false, why = 'error' } end
    local row, staff = access(src, xPlayer, a.chat)
    if not row or not staff then return { ok = false, why = 'denied' } end
    MySQL.update.await('UPDATE te_phone_service_chats SET hidden = 1 WHERE id = ?', { row.id })
    return { ok = true }
end

function handlers.messages(src, xPlayer, a)
    local row, staff = access(src, xPlayer, a.chat)
    if not row then return { ok = false, why = 'denied' } end
    local rows = MySQL.query.await("SELECT id, staff, content, x, y, UNIX_TIMESTAMP(created_at) AS at FROM (SELECT * FROM te_phone_service_messages WHERE chat_id = ? ORDER BY id DESC LIMIT 60) t ORDER BY id", { row.id })
    rows = rows or {}
    for i = 1, #rows do
        local x, y = oldPlace(rows[i].content)
        if x and y then
            rows[i].content, rows[i].x, rows[i].y = TE.locale('services_location'), rows[i].x or x, rows[i].y or y
        end
    end
    return { ok = true, chat = row, staff = staff, rows = rows }
end

function handlers.send(src, xPlayer, a)
    local now = GetGameTimer()
    if (rate[src] or 0) + 1200 > now then return { ok = false, why = 'wait' } end
    rate[src] = now
    local own = numberOf(src)
    if not own then return { ok = false, why = 'nophone' } end
    local okFlight, flight = Optional('te_phone', 'IsFlightMode', src)
    if okFlight and flight then return { ok = false, why = 'flight' } end
    local okSignal, bars = Optional('te_phone', 'GetSignal', src)
    if okSignal and bars == 0 then return { ok = false, why = 'signal' } end

    local text = clean(a.text, 1000)
    local withPlace = a.location == true
    if text == '' and not withPlace then return { ok = false, why = 'empty' } end
    if text == '' then text = TE.locale('services_location') end

    local row, staff
    if a.chat then
        row, staff = access(src, xPlayer, a.chat)
        if not row then return { ok = false, why = 'denied' } end
    else
        current()
        local company = type(a.company) == 'string' and a.company or ''
        local entry = byJob[company]
        if not entry or not yes(entry.can_message) then return { ok = false, why = 'company' } end
        local id = MySQL.scalar.await('SELECT id FROM te_phone_service_chats WHERE number = ? AND company = ?', { own, company })
        if not id then id = MySQL.insert.await('INSERT INTO te_phone_service_chats (number, company) VALUES (?, ?)', { own, company }) end
        row, staff = { id = id, number = own, company = company }, false
    end

    local ped = GetPlayerPed(src)
    local pos = ped ~= 0 and GetEntityCoords(ped) or nil
    local x, y = withPlace and pos and pos.x or nil, withPlace and pos and pos.y or nil
    local id = MySQL.insert.await('INSERT INTO te_phone_service_messages (chat_id, sender, staff, content, x, y) VALUES (?, ?, ?, ?, ?, ?)', { row.id, own, staff and 1 or 0, text, x, y })
    MySQL.update.await('UPDATE te_phone_service_chats SET last_text = ?, last_at = NOW()' .. (hiddenReady and ', hidden = 0' or '') .. ' WHERE id = ?', { text:sub(1, 100), row.id })

    local entry = byJob[row.company]
    local name = entry and entry.name or row.company
    local payload = { chat = row.id, company = row.company, number = row.number, message = { id = id, staff = staff and 1 or 0, content = text, x = x, y = y, at = os.time() } }

    TriggerEvent('te_phone:companyMessage', {
        company = row.company, sender = own, source = src, sentByEmployee = staff == true, message = text,
        coords = x and { x = x, y = y } or nil, anonymous = false,
    })

    local okCustomer, customer = Optional('te_phone', 'GetSourceFromNumber', row.number)
    customer = okCustomer and customer or nil
    if customer then
        Apps.Push(customer, APP, payload)
        if staff then Optional('te_phone', 'Notify', customer, { app = APP, title = name, text = text, store = false }) end
    end
    for _, staffSrc in ipairs(onDuty(row.company)) do
        if staffSrc ~= customer then
            Apps.Push(staffSrc, APP, payload)
            if not staff and staffSrc ~= src then Optional('te_phone', 'Notify', staffSrc, { app = APP, title = name, text = TE.locale('services_new_message', text), store = false }) end
        end
    end
    return { ok = true, chat = row.id }
end

function handlers.call(src, xPlayer, a)
    current()
    local entry = type(a.company) == 'string' and byJob[a.company] or nil
    if not entry or not yes(entry.can_call) then return { ok = false, why = 'company' } end
    local ok, result = Optional('te_phone', 'CompanyCall', src, entry.job, entry.name, entry.icon)
    return ok and type(result) == 'table' and result or { ok = false, why = 'error' }
end

local JOB_WHY = { suspended = 'suspended', no_duty = 'noduty', no_shop = 'noshop', wrong_job = 'wrongjob', auto = 'auto', unknown_society = 'wrongjob' }

function handlers.job(src)
    local ok, state = jobsCall('JobState', src)
    if not ok or type(state) ~= 'table' then return { ok = false, why = 'error' } end
    local xPlayer = TE.getPlayer(src)
    current()
    for _, job in ipairs(type(state.jobs) == 'table' and state.jobs or {}) do
        job.mdt = Config.Mdt[job.name or job.job]
        job.logo = byJob[job.name] and byJob[job.name].icon or nil
        local okDesk, desk = Optional('te_phone', 'GetDispatch', job.name)
        if okDesk and type(desk) == 'table' and #desk > 0 then
            local names, mine = {}, false
            for _, d in ipairs(desk) do
                if xPlayer and d.identifier == xPlayer.identifier then mine = true else names[#names + 1] = d.name end
            end
            job.desk = { mine = mine, names = names, count = #desk }
        end
    end
    local okFirm, firmCalls = Optional('te_phone', 'GetFirmCalls', src)
    state.firmCalls = okFirm and firmCalls or nil
    return { ok = true, state = state }
end

function handlers.firmCalls(src, _, a)
    local now = GetGameTimer()
    if (rate[src] or 0) + 1500 > now then return { ok = false, why = 'wait' } end
    rate[src] = now
    local ok, on = Optional('te_phone', 'SetFirmCalls', src, a.on == true)
    if not ok or on == nil then return { ok = false, why = 'nophone' } end
    return { ok = true, on = on }
end

function handlers.logo(src, _, a)
    if type(a.job) ~= 'string' or type(a.url) ~= 'string' then return { ok = false, why = 'error' } end
    if (exports.te_bridge:getItemCount(src, Config.Items.tablet) or 0) < 1 then return { ok = false, why = 'denied' } end
    local now = GetGameTimer()
    if (rate[src] or 0) + 1500 > now then return { ok = false, why = 'wait' } end
    rate[src] = now
    local xPlayer = TE.getPlayer(src)
    local images = xPlayer and Social.Photos(xPlayer.identifier, { a.url }, 1)
    if not images or #images == 0 then return { ok = false, why = 'error' } end
    local ok, result = jobsCall('JobLogo', src, a.job, images[1])
    if not ok or type(result) ~= 'table' then return { ok = false, why = 'error' } end
    if not result.ok then return { ok = false, why = result.reason == 'not_boss' and 'denied' or 'error' } end
    loadedAt = 0
    return { ok = true }
end

function handlers.desk(src, _, a)
    if type(a.job) ~= 'string' then return { ok = false, why = 'error' } end
    local now = GetGameTimer()
    if (rate[src] or 0) + 1500 > now then return { ok = false, why = 'wait' } end
    rate[src] = now
    local ok, state = jobsCall('JobState', src)
    if not ok or type(state) ~= 'table' then return { ok = false, why = 'error' } end
    local job
    for _, j in ipairs(type(state.jobs) == 'table' and state.jobs or {}) do
        if j.name == a.job then job = j break end
    end
    if not job or not job.active then return { ok = false, why = 'wrongjob' } end
    if a.on == true and not job.duty and not job.autoDuty then return { ok = false, why = 'deskduty' } end
    local okSet, done = Optional('te_phone', 'SetDispatch', src, a.job, a.on == true)
    if not okSet or not done then return { ok = false, why = 'error' } end
    return { ok = true, on = a.on == true }
end

function handlers.jobAction(src, _, a)
    if type(a.job) ~= 'string' or (a.op ~= 'duty' and a.op ~= 'activate' and a.op ~= 'shop') then return { ok = false, why = 'error' } end
    local now = GetGameTimer()
    if (rate[src] or 0) + 1500 > now then return { ok = false, why = 'wait' } end
    rate[src] = now
    local ok, result = jobsCall('JobAction', src, a.job, a.op)
    if not ok or type(result) ~= 'table' then return { ok = false, why = 'error' } end
    if not result.ok then return { ok = false, why = JOB_WHY[result.reason] or 'error' } end
    return { ok = true, onDuty = result.onDuty, open = result.open }
end

function handlers.leave(src, _, a)
    if type(a.job) ~= 'string' then return { ok = false, why = 'error' } end
    local now = GetGameTimer()
    if (rate[src] or 0) + 1500 > now then return { ok = false, why = 'wait' } end
    rate[src] = now
    local ok, result = jobsCall('JobLeave', src, a.job)
    if not ok or type(result) ~= 'table' then return { ok = false, why = 'error' } end
    if not result.ok then return { ok = false, why = JOB_WHY[result.reason] or 'error' } end
    Optional('te_phone', 'SetDispatch', src, a.job, false)
    return { ok = true, ban = tonumber(result.ban) or 0 }
end

function handlers.members(src, _, a)
    if type(a.job) ~= 'string' then return { ok = false, why = 'error' } end
    local ok, members = jobsCall('JobMembers', src, a.job)
    if not ok or type(members) ~= 'table' then return { ok = false, why = 'denied' } end

    local numbers = {}
    if #members > 0 then
        local marks, ids = {}, {}
        for i = 1, #members do marks[i], ids[i] = '?', members[i].identifier end
        local rows = MySQL.query.await(('SELECT owner, number FROM te_phone_devices WHERE owner IN (%s) ORDER BY id DESC'):format(table.concat(marks, ',')), ids) or {}
        for i = 1, #rows do numbers[rows[i].owner] = rows[i].number end
    end

    local rows = {}
    for i = 1, #members do
        local m = members[i]
        rows[i] = { name = m.name, rank = m.gradeLabel, duty = m.duty == true, me = m.me == true, number = numbers[m.identifier] }
    end
    return { ok = true, rows = rows }
end

-- refusals of JobAdmin -> texts ui_services_why_*
local ADMIN_WHY = {
    denied = 'denied', suspended = 'suspended', rank = 'rank', member = 'member', money = 'funds', amount = 'amount', busy = 'wait',
    offline = 'absent', far = 'far', has_job = 'hasjob', asked = 'asked', link = 'link',
}
local ADMIN_READ = { menu = true, employees = true, grades = true, candidates = true, settings = true, akte = true, zones = true, uploadMenu = true }
local ADMIN_WRITE = { bonus = true, addAkte = true, suspend = true, setGrade = true, fire = true, hire = true, deposit = true, withdraw = true, hireDate = true, delAkte = true, saveMenu = true }

function handlers.admin(src, _, a)
    if type(a.job) ~= 'string' or type(a.op) ~= 'string' or not (ADMIN_READ[a.op] or ADMIN_WRITE[a.op]) then return { ok = false, why = 'error' } end
    if (exports.te_bridge:getItemCount(src, Config.Items.tablet) or 0) < 1 then return { ok = false, why = 'denied' } end
    if ADMIN_WRITE[a.op] then
        local now = GetGameTimer()
        if (rate[src] or 0) + 800 > now then return { ok = false, why = 'wait' } end
        rate[src] = now
    end
    local args = type(a.args) == 'table' and a.args or {}
    local ok, result = jobsCall('JobAdmin', src, a.job, a.op, { args[1], args[2], args[3] })
    if not ok or type(result) ~= 'table' then return { ok = false, why = 'error' } end
    if not result.ok then return { ok = false, why = ADMIN_WHY[result.reason] or 'error' } end
    return { ok = true, data = result.data }
end

-- last job of each player, so the members of the job left are told as well
local lastJob = {}

AddEventHandler('te_bridge:jobChanged', function(src, job)
    local before = lastJob[src]
    lastJob[src] = type(job) == 'table' and job.name or nil
    SetTimeout(1500, function()
        local told = {}
        if GetPlayerName(src) then
            told[src] = true
            Apps.Push(src, APP, { job = true })
        end
        for _, name in ipairs({ lastJob[src] or false, before or false }) do
            if type(name) == 'string' then
                local ok, members = jobsCall('GetPlayersWithJob', name)
                for _, member in ipairs(ok and type(members) == 'table' and members or {}) do
                    local target = tonumber(member.source)
                    if target and not told[target] then
                        told[target] = true
                        Apps.Push(target, APP, { job = true })
                    end
                end
            end
        end
    end)
end)

exports('MapFirms', function()
    local out = {}
    for _, entry in ipairs(current()) do
        local spots = type(entry.blips) == 'table' and #entry.blips > 0 and entry.blips or (entry.x and entry.y and { { x = entry.x, y = entry.y, title = entry.place } }) or {}
        for _, spot in ipairs(spots) do
            out[#out + 1] = { job = entry.job, name = entry.name, icon = entry.icon, place = spot.title or entry.place or '', x = spot.x, y = spot.y }
        end
    end
    return out
end)

exports('CompanyInfo', function(job)
    current()
    local entry = type(job) == 'string' and byJob[job] or nil
    if not entry then return nil end
    return { name = entry.name, logo = entry.icon, call = yes(entry.can_call) }
end)

Apps.Add({
    id = APP, name = TE.locale('app_name_dienste'), icon = 'svc', tabletIcon = 'case', color = { '#e8b95a', '#b97f1f', '#ffffff' },
    category = 'city', summary = TE.locale('app_summary_dienste'),
}, handlers)

AddEventHandler('playerDropped', function()
    rate[source] = nil
    lastJob[source] = nil
end)
