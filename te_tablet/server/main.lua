Tablet = { Apps = {} }

local RESOURCE = GetCurrentResourceName()
local VERSION = GetResourceMetadata(RESOURCE, 'version', 0) or '0'

local appById = {}
local catalog = {}
local registered = {}
local lastRows = nil

local function decode(raw)
    if type(raw) ~= 'string' or raw == '' then return nil end
    local ok, value = pcall(json.decode, raw)
    return ok and type(value) == 'table' and value or nil
end

local function jobsOf(raw)
    local value = decode(raw)
    if not value then return nil end
    local jobs, any = {}, false
    for job, grade in pairs(value) do
        if type(job) == 'string' and #job <= 50 and tonumber(grade) then
            jobs[job] = math.floor(tonumber(grade))
            any = true
        end
    end
    return any and jobs or nil
end

local function colorOf(raw)
    local value = decode(raw)
    if not value or #value < 2 or #value > 3 then return nil end
    for _, entry in ipairs(value) do
        if type(entry) ~= 'string' or not entry:match('^#%x%x%x%x%x%x$') then return nil end
    end
    return value
end

local function webUrl(value)
    return type(value) == 'string' and #value <= 255 and value:match('^https://[%w%.%-]+') ~= nil and value or nil
end

local function iconOf(value)
    if type(value) ~= 'string' then return nil end
    if #value <= 24 and value:match('^%l+$') then return value end
    if #value > 255 then return nil end
    local host = value:match('^https://([%w%.%-]+)/[^%s"\'<>`\\]*$')
    if not host then return nil end
    host = host:lower()
    for _, allowed in ipairs(Config.PhotoHosts) do
        if host == allowed or host:sub(-(#allowed + 1)) == '.' .. allowed then return value end
    end
    return nil
end

local function rebuild(rows)
    rows = rows or lastRows
    lastRows = rows

    local list, byId = {}, {}
    for index, base in ipairs(Config.Apps) do
        local app = {}
        for key, value in pairs(base) do app[key] = value end
        if type(app.name) ~= 'string' or app.name == '' then app.name = TE.locale('app_name_' .. tostring(app.id)) end
        app.sort = index * 10
        byId[app.id] = app
        list[#list + 1] = app
    end

    local replaced = {}
    for _, ext in pairs(registered) do
        local target = ext.replaces and byId[ext.replaces]
        if target and ext.type == 'frame' then
            target.type = 'frame'
            target.resource = ext.resource
            target.page = ext.page
            target.keep = ext.keep
            replaced[ext.id] = true
        end
    end

    local extra = {}
    for _, base in pairs(registered) do
        if not replaced[base.id] then extra[#extra + 1] = base end
    end
    table.sort(extra, function(a, b) return a.id < b.id end)
    for index, base in ipairs(extra) do
        if not byId[base.id] then
            local app = {}
            for key, value in pairs(base) do app[key] = value end
            app.sort = 50000 + index * 10
            byId[app.id] = app
            list[#list + 1] = app
        end
    end

    for _, row in ipairs(rows or {}) do
        local app = byId[row.id]
        local enabled = row.enabled == true or row.enabled == 1
        if app then
            if type(row.name) == 'string' and row.name ~= '' then app.name = row.name end
            app.enabled = enabled
            app.jobs = jobsOf(row.jobs)
            if tonumber(row.sort) and tonumber(row.sort) ~= 0 then app.sort = tonumber(row.sort) end
            if app.type == 'web' then
                app.url = webUrl(row.url) or app.url
                if type(row.title) == 'string' and row.title ~= '' then app.title = row.title end
                app.icon = iconOf(row.icon) or app.icon
                app.color = colorOf(row.color) or app.color
            end
        elseif row.type == 'web' and type(row.id) == 'string' and row.id:match('^[%l%d_]+$') and #row.id >= 2 and #row.id <= 24 and webUrl(row.url) then
            app = {
                id = row.id,
                name = type(row.name) == 'string' and row.name ~= '' and row.name or row.id,
                title = type(row.title) == 'string' and row.title ~= '' and row.title or nil,
                icon = iconOf(row.icon) or 'globe',
                type = 'web',
                url = webUrl(row.url),
                color = colorOf(row.color) or { '#5b8def', '#1f4fbf', '#ffffff' },
                jobs = jobsOf(row.jobs),
                enabled = enabled,
                sort = tonumber(row.sort) and tonumber(row.sort) ~= 0 and tonumber(row.sort) or 100000,
            }
            byId[app.id] = app
            list[#list + 1] = app
        end
    end

    table.sort(list, function(a, b)
        if a.sort ~= b.sort then return a.sort < b.sort end
        return a.id < b.id
    end)
    catalog = list
    appById = byId
end

rebuild()

local function loadCatalog()
    local ok, rows = pcall(MySQL.query.await, 'SELECT `id`, `type`, `name`, `title`, `icon`, `url`, `color`, `jobs`, `enabled`, `sort` FROM `te_tablet_apps`')
    if ok and type(rows) == 'table' then rebuild(rows) end
end

-- 'leaf' is the former id of 'accent'; settings and configs that still say so keep their choice.
local function wallpaperId(id) return id == 'leaf' and 'accent' or id end

local wallpapers = {}
for i, id in ipairs(Config.Wallpapers) do
    Config.Wallpapers[i] = wallpaperId(id)
    wallpapers[Config.Wallpapers[i]] = true
end

local lastSave = {}
local rpcWindow = {}
local lastWidgets = {}

MySQL.ready(function()
    TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_tablet_settings` (
            `identifier` VARCHAR(64) NOT NULL,
            `data` LONGTEXT NOT NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`identifier`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]] })
    TESchema.new():runStatements({ [[
        CREATE TABLE IF NOT EXISTS `te_tablet_apps` (
            `id` VARCHAR(24) NOT NULL,
            `type` VARCHAR(12) NOT NULL DEFAULT 'web',
            `name` VARCHAR(40) DEFAULT NULL,
            `title` VARCHAR(60) DEFAULT NULL,
            `icon` VARCHAR(255) DEFAULT NULL,
            `url` VARCHAR(255) DEFAULT NULL,
            `color` VARCHAR(60) DEFAULT NULL,
            `jobs` TEXT DEFAULT NULL,
            `enabled` TINYINT(1) NOT NULL DEFAULT 1,
            `sort` INT NOT NULL DEFAULT 0,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
            PRIMARY KEY (`id`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    ]] })
    loadCatalog()
    CreateThread(function()
        while true do
            Wait(60000)
            loadCatalog()
        end
    end)
end)

local MODERATED = { 'lifeinvader', 'instapic', 'pages', 'market' }

function Tablet.Moderator(src, app)
    return TE.aceAllowed(src, 'te_apps.moderate.' .. app)
end

function Tablet.ModLog(src, xPlayer, app, what, id)
    print(('[te_tablet] Moderation %s: %s (%s, ID %s) deletes %s %s'):format(app, xPlayer.getName(), xPlayer.identifier, src, what, tostring(id)))
end

local function hasTablet(src)
    local count = tonumber(exports.te_bridge:getItemCount(src, Config.Item))
    return count ~= nil and count > 0
end

function Tablet.JobGrades(xPlayer)
    return TE.heldJobs(xPlayer.job, xPlayer.identifier)
end

local function appAllowed(app, xPlayer, grades)
    if app.enabled == false then return false end
    if app.resource and GetResourceState(app.resource) ~= 'started' then return false end
    if not app.jobs then return true end
    grades = grades or Tablet.JobGrades(xPlayer)
    for name, minGrade in pairs(app.jobs) do
        local grade = grades[name]
        if grade and grade >= minGrade then return true end
    end
    return false
end

-- For the resource of an app (te_apps): the tablet hides an app, only the server can refuse it. id = the id the app was
-- registered with, or the one of the built-in app it replaces.
exports('CanUseApp', function(src, id)
    src = tonumber(src)
    local xPlayer = src and TE.getPlayer(src)
    if not xPlayer or type(id) ~= 'string' then return false end
    local own = registered[id]
    local app = own and own.replaces and appById[own.replaces] or appById[id]
    if not app then return false end
    return appAllowed(app, xPlayer)
end)

local function visibleApps(xPlayer)
    local list = {}
    local grades = Tablet.JobGrades(xPlayer)
    for _, app in ipairs(catalog) do
        if appAllowed(app, xPlayer, grades) then
            list[#list + 1] = {
                id = app.id,
                name = app.name,
                icon = app.icon,
                type = app.type,
                url = app.type == 'web' and app.url or nil,
                title = app.title,
                color = app.color,
                resource = (app.type == 'frame' or app.launch) and app.resource or nil,
                page = app.type == 'frame' and app.page or nil,
                keep = app.type == 'frame' and app.keep or nil,
                launch = app.launch,
                info = app.info,
            }
        end
    end
    return list
end

local function oneOf(value, allowed, fallback)
    for _, option in ipairs(allowed) do
        if value == option then return value end
    end
    return fallback
end

local function clampStep(value, min, max, step, fallback)
    if type(value) ~= 'number' then return fallback end
    value = math.floor(value / step + 0.5) * step
    if value < min then return min end
    if value > max then return max end
    return value
end

local function truncate(text, max)
    local len = utf8.len(text)
    if not len then return nil end
    if len <= max then return text end
    return text:sub(1, utf8.offset(text, max + 1) - 1)
end

local function sanitizeEntries(entries, limit, seen, allowFolders)
    local out = {}
    if type(entries) ~= 'table' then return out end
    for _, entry in ipairs(entries) do
        if #out >= limit then break end
        if type(entry) == 'string' then
            if appById[entry] and not seen[entry] then
                seen[entry] = true
                out[#out + 1] = entry
            end
        elseif allowFolders and type(entry) == 'table' and entry.folder == true then
            local id = type(entry.id) == 'string' and entry.id:match('^f%d+$') and #entry.id <= 20 and entry.id
            local name = type(entry.name) == 'string' and truncate(entry.name, 24) or nil
            if not name or name == '' then name = TE.locale('folder_default') end
            local apps = sanitizeEntries(entry.apps, 16, seen, false)
            if id and not seen[id] and #apps > 0 then
                seen[id] = true
                out[#out + 1] = { folder = true, id = id, name = name, apps = apps }
            end
        end
    end
    return out
end

local function sanitize(input)
    if type(input) ~= 'table' then return nil end
    local set = type(input.set) == 'table' and input.set or {}
    local layout = type(input.layout) == 'table' and input.layout or {}
    local seen = {}
    local dock = sanitizeEntries(layout.dock, Config.DockMax, seen, true)
    local grid = sanitizeEntries(layout.grid, 64, seen, true)
    local hidden = sanitizeEntries(layout.hidden, 64, seen, false)
    return {
        set = {
            theme = oneOf(set.theme, { 'dark', 'light', 'auto' }, 'dark'),
            wall = wallpapers[wallpaperId(set.wall)] and wallpaperId(set.wall) or Config.Wallpapers[1],
            wallImage = type(set.wallImage) == 'string' and #set.wallImage <= 500 and set.wallImage:match('^https://[%w%.%-]+/[^%s"\'<>()]*$') and set.wallImage or nil,
            size = clampStep(set.size, 80, 120, 5, 100),
            bright = clampStep(set.bright, 40, 100, 1, 100),
            text = oneOf(set.text, { 'S', 'M', 'L' }, 'M'),
            textScale = clampStep(set.textScale, 80, 130, 5, set.text == 'S' and 90 or set.text == 'L' and 110 or 100),
            widgets = set.widgets ~= false,
            dockRecent = set.dockRecent ~= false,
            autolock = set.autolock ~= false,
            motion = set.motion == true,
            festive = set.festive ~= false,
            homeOnOpen = set.homeOnOpen == true,
            calm = set.calm == true,
            badges = set.badges ~= false,
        },
        layout = { grid = grid, dock = dock, hidden = hidden },
    }
end

local shown = {}

local function appKey(list)
    local ids = {}
    for i, app in ipairs(list) do ids[i] = app.id end
    return table.concat(ids, ',')
end

local function pushApps(src)
    if not shown[src] then return end
    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return end
    local list = visibleApps(xPlayer)
    local key = appKey(list)
    if key == shown[src] then return end
    shown[src] = key
    TriggerClientEvent('te_tablet:client:apps', src, list)
end

AddEventHandler('te_bridge:jobChanged', function(src)
    pushApps(tonumber(src))
end)

CreateThread(function()
    local ok = pcall(function()
        exports.te_bridge:registerUsableItem(Config.Item, function(src)
            TriggerClientEvent('te_tablet:client:open', src)
        end)
    end)
    if not ok then print('^3[te_tablet] the tablet item could not be made usable, open it with the key^0') end
end)

TE.callback.register('te_tablet:server:open', function(src)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return nil end
    if not hasTablet(src) then return { error = 'noitem' } end

    local stored = MySQL.scalar.await('SELECT `data` FROM `te_tablet_settings` WHERE `identifier` = ?', { xPlayer.identifier })
    local saved
    if stored then
        local ok, decoded = pcall(json.decode, stored)
        saved = ok and sanitize(decoded) or nil
    end

    local apps = visibleApps(xPlayer)
    shown[src] = appKey(apps)

    return {
        apps = apps,
        me = {
            key = tostring(GetHashKey(xPlayer.identifier)),
            name = xPlayer.getName(),
            job = xPlayer.job.label,
            grade = xPlayer.job.grade_label,
        },
        saved = saved,
        defaultDock = Config.DefaultDock,
        dockMax = Config.DockMax,
        wallpapers = Config.Wallpapers,
        photoHosts = Config.PhotoHosts,
        version = VERSION,
        season = Config.Season or nil,
        mod = (function()
            local out = {}
            for _, app in ipairs(MODERATED) do
                if Tablet.Moderator(src, app) then out[app] = true end
            end
            return out
        end)(),
    }
end)

-- The tiles of the home screen come from te_apps; an app without data has no entry and the tablet shows no tile.
local WIDGET_APPS = { 'email', 'lifeinvader' }

-- → { [app id] = data }, or nil when asked too often (the tablet keeps what it has)
TE.callback.register('te_tablet:server:widgets', function(src)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not hasTablet(src) then return nil end
    local now = GetGameTimer()
    if lastWidgets[src] and now - lastWidgets[src] < 1000 then return nil end
    lastWidgets[src] = now

    local ids, grades = {}, Tablet.JobGrades(xPlayer)
    for _, id in ipairs(WIDGET_APPS) do
        local app = appById[id]
        if app and app.resource == 'te_apps' and appAllowed(app, xPlayer, grades) then ids[#ids + 1] = id end
    end
    if #ids == 0 then return {} end
    local ok, data = pcall(function() return exports.te_apps:HomeWidgets(src, ids) end)
    return ok and type(data) == 'table' and data or {}
end)

TE.callback.register('te_tablet:server:save', function(src, input)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not hasTablet(src) then return false end

    local now = GetGameTimer()
    if lastSave[src] and now - lastSave[src] < 400 then return false end
    lastSave[src] = now

    local clean = sanitize(input)
    if not clean then return false end
    local data = json.encode(clean)
    if #data > 12000 then return false end

    MySQL.update.await(
        'INSERT INTO `te_tablet_settings` (`identifier`, `data`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `data` = VALUES(`data`)',
        { xPlayer.identifier, data }
    )
    return true
end)

TE.callback.register('te_tablet:server:rpc', function(src, app, op, args)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not hasTablet(src) then return { ok = false, reason = 'error' } end

    local now = GetGameTimer()
    local window = rpcWindow[src]
    if not window or now - window.start > 1000 then
        window = { start = now, count = 0 }
        rpcWindow[src] = window
    end
    window.count = window.count + 1
    if window.count > 8 then return { ok = false, reason = 'busy' } end

    local def = type(app) == 'string' and appById[app]
    local handlers = def and Tablet.Apps[app]
    local handler = handlers and type(op) == 'string' and handlers[op]
    if not handler or not appAllowed(def, xPlayer) then return { ok = false, reason = 'error' } end

    local ok, result = pcall(handler, src, xPlayer, type(args) == 'table' and args or {})
    if not ok then
        print(('[te_tablet] %s.%s: %s'):format(app, op, result))
        return { ok = false, reason = 'error' }
    end
    return result
end)

AddEventHandler('playerDropped', function()
    lastSave[source] = nil
    rpcWindow[source] = nil
    lastWidgets[source] = nil
    shown[source] = nil
end)

local function registerJobs(value)
    if type(value) ~= 'table' then return nil end
    local jobs, any = {}, false
    for job, grade in pairs(value) do
        if type(job) == 'string' and #job <= 50 and tonumber(grade) then
            jobs[job] = math.floor(tonumber(grade))
            any = true
        end
    end
    return any and jobs or nil
end

local function registerColor(value)
    if type(value) ~= 'table' or #value < 2 or #value > 3 then return nil end
    for _, entry in ipairs(value) do
        if type(entry) ~= 'string' or not entry:match('^#%x%x%x%x%x%x$') then return nil end
    end
    return { value[1], value[2], value[3] }
end

local INFO_FIELDS = { category = 24, summary = 60, publisher = 40, description = 400 }

local function registerInfo(def)
    local info = {}
    for key, max in pairs(INFO_FIELDS) do
        local value = def[key]
        if type(value) == 'string' and value ~= '' then info[key] = truncate(value, max) end
    end
    return next(info) and info or nil
end

exports('RegisterApp', function(def)
    local resource = GetInvokingResource()
    if not resource or resource == RESOURCE or type(def) ~= 'table' then return false, 'invalid' end

    local id = def.id
    if type(id) ~= 'string' or not id:match('^[%l%d_]+$') or #id < 2 or #id > 24 then return false, 'id' end
    local swap = resource == 'te_apps' and def.replaces == id
    for _, base in ipairs(Config.Apps) do
        if base.id == id and not swap then return false, 'taken' end
    end
    if registered[id] and registered[id].resource ~= resource then return false, 'taken' end

    local name = type(def.name) == 'string' and truncate(def.name, 24) or nil
    if not name or name == '' then return false, 'name' end

    local app = {
        id = id,
        resource = resource,
        name = name,
        title = type(def.title) == 'string' and truncate(def.title, 60) or nil,
        icon = type(def.icon) == 'string' and def.icon:match('^%l+$') and def.icon or 'globe',
        color = registerColor(def.color) or { '#5b8def', '#1f4fbf', '#ffffff' },
        jobs = registerJobs(def.jobs),
        info = registerInfo(def),
    }

    if def.type == 'frame' then
        local page = def.page
        if type(page) ~= 'string' or #page > 120 or page:find('%.%.') or not page:match('^[%w_%-][%w%._%-/]*%.html$') then return false, 'page' end
        app.type = 'frame'
        app.page = page
        app.keep = def.keep == true or nil
        if resource == 'te_apps' and type(def.replaces) == 'string' then app.replaces = def.replaces end
    elseif def.type == 'launch' then
        if type(def.launch) ~= 'string' or not def.launch:match('^[%a_][%w_]*$') or #def.launch > 60 then return false, 'launch' end
        app.type = 'launch'
        app.launch = def.launch
    elseif def.type == 'web' then
        app.type = 'web'
        app.url = webUrl(def.url)
        if not app.url then return false, 'url' end
    else
        return false, 'type'
    end

    registered[id] = app
    rebuild()
    return true
end)

exports('UnregisterApp', function(id)
    local app = type(id) == 'string' and registered[id]
    if not app or app.resource ~= GetInvokingResource() then return false end
    registered[id] = nil
    rebuild()
    return true
end)

AddEventHandler('onResourceStop', function(resource)
    local changed = false
    for id, app in pairs(registered) do
        if app.resource == resource then
            registered[id] = nil
            changed = true
        end
    end
    if changed then rebuild() end
end)

local propModel = GetHashKey(Config.Prop.model) & 0xFFFFFFFF

local function isProp(entity)
    return entity and entity ~= 0 and DoesEntityExist(entity) and GetEntityType(entity) == 3 and (GetEntityModel(entity) & 0xFFFFFFFF) == propModel
end

TE.callback.register('te_tablet:server:propGone', function(src, net)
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
    Wait(0)
    TriggerEvent('te_tablet:ready')
end)
