Apps = {}
Ops = Ops or {}

local registered = {}
local builtin = {}
for i = 1, #Config.apps do builtin[Config.apps[i].id] = true end

local pushAll, pushing = false, nil
local catalog, catalogSig = {}, ''
-- what each player sees right now, for a few seconds (the jobs come from another script)
local seen, SEEN_MS = {}, 5000

local access, accessProblems = PhoneAppRules.access(Config.appAccess)
for i = 1, #accessProblems do print('^3[te_phone] config ' .. accessProblems[i] .. ', skipped^0') end


local function writeList()
    if not DB.ready then return end
    local rows = {}
    for i = 1, #Config.apps do
        local app = Config.apps[i]
        rows[#rows + 1] = { app.id, TE.locale('app_' .. app.id), nil, app.system and 1 or 0, nil }
    end
    for id, app in pairs(registered) do
        rows[#rows + 1] = { id, app.name, app.resource, 0, app.jobs and json.encode(app.jobs) or nil }
    end
    local queries = { { query = 'UPDATE te_phone_app_list SET active = 0' } }
    for i = 1, #rows do
        local r = rows[i]
        queries[#queries + 1] = { query = 'INSERT INTO te_phone_app_list (id, name, resource, `system`, jobs, active) VALUES (?, ?, ?, ?, ?, 1) ON DUPLICATE KEY UPDATE name = VALUES(name), resource = VALUES(resource), `system` = VALUES(`system`), jobs = VALUES(jobs), active = 1', values = r }
    end
    pcall(MySQL.transaction.await, queries)
end

local function schedule()
    seen = {}
    pushAll = true
    if pushing then return end
    pushing = true
    SetTimeout(400, function()
        pushing = nil
        if not pushAll then return end
        pushAll = false
        writeList()
        for _, src in ipairs(TE.getPlayers()) do
            local xPlayer = TE.getPlayer(src)
            if xPlayer then TriggerClientEvent('te_phone:client:apps', src, Apps.For(xPlayer)) end
        end
    end)
end

local function hex(value)
    return type(value) == 'string' and value:match('^#%x%x%x%x%x%x$') and value or nil
end

exports('RegisterApp', function(def)
    local resource = GetInvokingResource()
    if not resource or type(def) ~= 'table' then return false, 'invalid' end
    local id = def.id
    if type(id) ~= 'string' or not id:match('^[%l%d_]+$') or #id < 2 or #id > 24 then return false, 'id' end
    if builtin[id] or (registered[id] and registered[id].resource ~= resource) then return false, 'taken' end
    local name = type(def.name) == 'string' and def.name:sub(1, 24) or ''
    if name == '' then return false, 'name' end
    local page = def.page
    if type(page) ~= 'string' or #page > 120 or page:find('%.%.') or not page:match('^[%w_%-][%w%._%-/]*%.html$') then return false, 'page' end

    local icon, image = 'store', nil
    if type(def.icon) == 'string' then
        if def.icon:match('^%l+$') then icon = def.icon
        elseif #def.icon <= 300 and def.icon:match('^https://') then image = def.icon end
    end
    local jobs = PhoneAppRules.jobs(def.jobs)
    local color = type(def.color) == 'table' and def.color or {}
    registered[id] = {
        id = id, resource = resource, name = name, icon = icon, image = image, jobs = jobs,
        color = { hex(color[1]) or '#5b8def', hex(color[2]) or '#1f4fbf', hex(color[3]) or '#ffffff' },
        summary = type(def.summary) == 'string' and def.summary:sub(1, 60) or nil,
        frame = { resource = resource, page = page, bar = hex(def.bar) },
    }
    schedule()
    return true
end)

TE.command('te_phone_apps', { restricted = true }, function(source)
    if source ~= 0 then return end
    local ids = {}
    for id, app in pairs(registered) do ids[#ids + 1] = id .. ' (' .. app.resource .. ')' end
    table.sort(ids)
    print('[te_phone] registered apps: ' .. (#ids > 0 and table.concat(ids, ', ') or 'none'))
end)

exports('UnregisterApp', function(id)
    local app = type(id) == 'string' and registered[id]
    if not app or app.resource ~= GetInvokingResource() then return false end
    registered[id] = nil
    schedule()
    return true
end)

AddEventHandler('onResourceStop', function(resource)
    for id, app in pairs(registered) do
        if app.resource == resource then
            registered[id] = nil
            pushAll = true
        end
    end
    if pushAll then schedule() end
end)

AddEventHandler('te_bridge:jobChanged', function(src)
    seen[src] = nil
    SetTimeout(0, function()
        local xPlayer = TE.getPlayer(src)
        if xPlayer then TriggerClientEvent('te_phone:client:apps', src, Apps.For(xPlayer)) end
    end)
end)

CreateThread(function()
    Wait(500)
    TriggerEvent('te_phone:ready')
end)

-- the other jobs of a multijob script count as well (te_bridge area multijob)
local function jobGrades(xPlayer)
    return TE.heldJobs(xPlayer.job, xPlayer.identifier)
end

local function parseJobs(raw)
    if type(raw) ~= 'string' or raw == '' then return nil end
    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then return nil end
    local jobs = {}
    for job, grade in pairs(data) do
        if type(job) == 'string' and tonumber(grade) then jobs[job] = math.floor(tonumber(grade)) end
    end
    return jobs
end

local function loadCatalog()
    local ok, rows = pcall(MySQL.query.await, 'SELECT id, name, enabled, jobs, UNIX_TIMESTAMP(updated_at) AS t FROM te_phone_apps')
    if not ok or type(rows) ~= 'table' then return end
    local fresh, sig = {}, {}
    for i = 1, #rows do
        local r = rows[i]
        fresh[r.id] = { name = type(r.name) == 'string' and r.name ~= '' and r.name:sub(1, 24) or nil, enabled = r.enabled == 1 or r.enabled == true, jobs = parseJobs(r.jobs) }
        sig[#sig + 1] = r.id .. ':' .. tostring(r.t)
    end
    table.sort(sig)
    sig = table.concat(sig, ',')
    catalog = fresh
    if sig ~= catalogSig then
        catalogSig = sig
        schedule()
    end
end

CreateThread(function()
    DB.Wait()
    writeList()
    while true do
        loadCatalog()
        Wait(60000)
    end
end)

function Apps.For(xPlayer)
    local list = {}
    local grades = jobGrades(xPlayer)
    for i = 1, #Config.apps do
        local app = Config.apps[i]
        local row = catalog[app.id]
        local frameOk = (not app.frame or GetResourceState(app.frame.resource) == 'started') and (not app.needs or GetResourceState(app.needs) == 'started')
        if frameOk and PhoneAppRules.visible(app.system, row, access[app.id], nil, grades) then
            list[#list + 1] = { id = app.id, system = app.system == true, dock = app.dock == true, frame = app.frame }
        end
    end
    local extra = {}
    for _, app in pairs(registered) do
        local row = catalog[app.id]
        if PhoneAppRules.visible(false, row, access[app.id], app.jobs, grades) then
            extra[#extra + 1] = { app = app, name = row and row.name or app.name }
        end
    end
    table.sort(extra, function(a, b) return a.name < b.name end)
    for i = 1, #extra do
        local app = extra[i].app
        list[#list + 1] = { id = app.id, name = extra[i].name, icon = app.icon, image = app.image, color = app.color, summary = app.summary, frame = app.frame, extern = true }
    end
    return list
end

--- Whether the player has the app right now: the same rules as the list the phone shows.
function Apps.Allowed(src, id)
    local now, entry = GetGameTimer(), seen[src]
    if not entry or now - entry.at > SEEN_MS then
        local xPlayer = TE.getPlayer(src)
        if not xPlayer then return false end
        entry = { at = now, ids = {} }
        for _, app in ipairs(Apps.For(xPlayer)) do entry.ids[app.id] = true end
        seen[src] = entry
    end
    return entry.ids[id] == true
end

-- for the resource of an app: the window hides an app, only the server can refuse it
exports('CanUseApp', function(src, id)
    src = tonumber(src)
    return src ~= nil and type(id) == 'string' and Apps.Allowed(src, id)
end)

AddEventHandler('playerDropped', function()
    seen[source] = nil
end)

function Apps.Alarms(number)
    return MySQL.query.await('SELECT id, hours, minutes, label, enabled FROM te_phone_alarms WHERE number = ? ORDER BY hours, minutes LIMIT 30', { number })
end

local function mine(src)
    return Devices.Of(src).number
end

local function text(value, max)
    if type(value) ~= 'string' then return '' end
    value = value:gsub('[\0-\9\11-\31]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(value)
    if len and len > max then value = value:sub(1, utf8.offset(value, max + 1) - 1) end
    return value
end

function Ops.layout(src, args)
    return Devices.Save(src, { hidden = type(args.hidden) == 'table' and args.hidden or {} }) and true or false
end

function Ops.placeList(src)
    return MySQL.query.await('SELECT id, name, x, y FROM te_phone_places WHERE number = ? ORDER BY name LIMIT 100', { mine(src) })
end

function Ops.placeSave(src, args)
    local number, name = mine(src), text(args.name, 50)
    if name == '' then return { ok = false, why = 'name' } end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM te_phone_places WHERE number = ?', { number }) or 0) >= 100 then return { ok = false, why = 'limit' } end
    local pos = GetEntityCoords(GetPlayerPed(src))
    MySQL.insert.await('INSERT INTO te_phone_places (number, name, x, y) VALUES (?, ?, ?, ?)', { number, name, pos.x, pos.y })
    return { ok = true }
end

function Ops.placeDelete(src, args)
    MySQL.update.await('DELETE FROM te_phone_places WHERE id = ? AND number = ?', { math.floor(tonumber(args.id) or 0), mine(src) })
    return true
end

function Ops.alarmSave(src, args)
    local number = mine(src)
    local hours, minutes = math.floor(tonumber(args.hours) or -1), math.floor(tonumber(args.minutes) or -1)
    if hours < 0 or hours > 23 or minutes < 0 or minutes > 59 then return false end
    local label, enabled, id = text(args.label, 50), args.enabled ~= false and 1 or 0, tonumber(args.id)
    if id then
        MySQL.update.await('UPDATE te_phone_alarms SET hours = ?, minutes = ?, label = ?, enabled = ? WHERE id = ? AND number = ?', { hours, minutes, label, enabled, math.floor(id), number })
    else
        if (MySQL.scalar.await('SELECT COUNT(*) FROM te_phone_alarms WHERE number = ?', { number }) or 0) >= 30 then return false end
        MySQL.insert.await('INSERT INTO te_phone_alarms (number, hours, minutes, label, enabled) VALUES (?, ?, ?, ?, ?)', { number, hours, minutes, label, enabled })
    end
    return Apps.Alarms(number)
end

function Ops.alarmDelete(src, args)
    local number = mine(src)
    MySQL.update.await('DELETE FROM te_phone_alarms WHERE id = ? AND number = ?', { math.floor(tonumber(args.id) or 0), number })
    return Apps.Alarms(number)
end

-- weather app: weather of te_bridge (area weather: te_weather, qb-weathersync or an export of your own); without a
-- weather script the app shows nothing
function Ops.weather(src)
    local pos = GetEntityCoords(GetPlayerPed(src))
    local ok, w = pcall(function() return exports.te_bridge:getWeather(pos.x, pos.y) end)
    if not ok or type(w) ~= 'table' then return false end
    return {
        weather = w.weather, temperature = w.temperature, name = w.name, forecast = w.forecast or {}, minute = w.minute,
        places = w.places or {}, wind = w.wind, heat = w.heat == true,
    }
end

local function memos(number)
    return MySQL.query.await('SELECT id, name, link, dur, UNIX_TIMESTAMP(created_at) AS at FROM te_phone_memos WHERE number = ? ORDER BY id DESC LIMIT 50', { number }) or {}
end

function Ops.memoList(src)
    return memos(mine(src))
end

function Ops.memoSave(src, args)
    local number = mine(src)
    if not MediaHosted(args.link) then return false end
    local count = MySQL.scalar.await('SELECT COUNT(*) FROM te_phone_memos WHERE number = ?', { number }) or 0
    if count >= 50 then return false end
    local dur = math.max(1, math.min(600, math.floor(tonumber(args.dur) or 1)))
    MySQL.insert.await('INSERT INTO te_phone_memos (number, name, link, dur) VALUES (?, ?, ?, ?)', { number, 'Aufnahme ' .. (count + 1), args.link, dur })
    return memos(number)
end

function Ops.memoRename(src, args)
    local number, name = mine(src), text(args.name, 50)
    if name == '' then return false end
    MySQL.update.await('UPDATE te_phone_memos SET name = ? WHERE id = ? AND number = ?', { name, math.floor(tonumber(args.id) or 0), number })
    return memos(number)
end

function Ops.memoDelete(src, args)
    local number = mine(src)
    MySQL.update.await('DELETE FROM te_phone_memos WHERE id = ? AND number = ?', { math.floor(tonumber(args.id) or 0), number })
    return memos(number)
end

local function songs(number)
    return MySQL.query.await('SELECT id, video, title, author FROM te_phone_songs WHERE number = ? ORDER BY id LIMIT 100', { number }) or {}
end

local function videoId(link)
    if type(link) ~= 'string' or #link > 200 then return nil end
    local id = link:match('^[%w_%-]+$') and #link == 11 and link
        or link:match('^https?://youtu%.be/([%w_%-]+)')
        or link:match('^https?://[%w%.]*youtube%.com/watch%?.-v=([%w_%-]+)')
        or link:match('^https?://[%w%.]*youtube%.com/shorts/([%w_%-]+)')
        or link:match('^https?://[%w%.]*youtube%.com/embed/([%w_%-]+)')
    return id and #id == 11 and id or nil
end

local function songInfo(id)
    local p = promise.new()
    -- through te_bridge (target "youtube" of its setting `external`): only te_bridge sends HTTP requests
    exports.te_bridge:externalRequest('youtube', { path = 'oembed?format=json&url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3D' .. id }, function(status, body)
        local ok, data = pcall(json.decode, body or '')
        p:resolve(status == 200 and ok and type(data) == 'table' and type(data.title) == 'string' and data or nil)
    end)
    return Citizen.Await(p)
end

function Ops.songList(src)
    return songs(mine(src))
end

function Ops.songAdd(src, args)
    local number, id = mine(src), videoId(args.link)
    if not id then return { ok = false, why = 'link' } end
    if MySQL.scalar.await('SELECT 1 FROM te_phone_songs WHERE number = ? AND video = ?', { number, id }) then return { ok = false, why = 'twice' } end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM te_phone_songs WHERE number = ?', { number }) or 0) >= 100 then return { ok = false, why = 'limit' } end
    local info = songInfo(id)
    if not info then return { ok = false, why = 'notfound' } end
    MySQL.insert.await('INSERT IGNORE INTO te_phone_songs (number, video, title, author) VALUES (?, ?, ?, ?)', { number, id, text(info.title, 120), text(info.author_name, 80) })
    return { ok = true, list = songs(number) }
end

function Ops.songDelete(src, args)
    local number = mine(src)
    MySQL.update.await('DELETE FROM te_phone_songs WHERE id = ? AND number = ?', { math.floor(tonumber(args.id) or 0), number })
    return songs(number)
end

function Ops.mapFirms()
    if GetResourceState('te_apps') ~= 'started' then return {} end
    local ok, firms = pcall(function() return exports.te_apps:MapFirms() end)
    if ok and type(firms) == 'table' then return firms end
    return {}
end
