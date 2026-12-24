Apps = { list = {}, byId = {}, handlers = {} }

local window = {}

-- Export of another resource, only while it runs. Returns ok, result like pcall.
function Optional(resource, name, ...)
    if GetResourceState(resource) ~= 'started' then return false, 'not started' end
    local res = exports[resource]
    local args = table.pack(...)
    return pcall(function() return res[name](res, table.unpack(args, 1, args.n)) end)
end


function Apps.Add(def, handlers)
    Apps.list[#Apps.list + 1] = def
    Apps.byId[def.id] = def
    Apps.handlers[def.id] = handlers or {}
end

local function started(resource)
    return GetResourceState(resource) == 'started'
end

local function announce()
    for i = 1, #Apps.list do
        local def = Apps.list[i]
        local page = ('web/apps/%s/index.html'):format(def.id)
        if def.tablet ~= false and started('te_tablet') then
            pcall(function()
                exports.te_tablet:RegisterApp({
                    id = def.id, name = def.name, icon = def.tabletIcon or 'globe', color = def.color, type = 'frame', page = page,
                    jobs = def.jobs, category = def.category, summary = def.summary, publisher = Config.Publisher, replaces = def.replaces,
                })
            end)
        end
        if def.phone ~= false and started('te_phone') then
            pcall(function()
                exports.te_phone:RegisterApp({ id = def.id, name = def.name, icon = def.icon, color = def.color, page = page, jobs = def.jobs, summary = def.summary, bar = def.bar })
            end)
        end
    end
end

AddEventHandler('te_tablet:ready', announce)
AddEventHandler('te_phone:ready', announce)
AddEventHandler('onResourceStart', function(resource)
    if resource == 'te_tablet' or resource == 'te_phone' then SetTimeout(1500, announce) end
end)
CreateThread(function()
    Wait(1500)
    announce()
end)

function Apps.HasDevice(src)
    for _, item in pairs(Config.Items) do
        if (tonumber(exports.te_bridge:getItemCount(src, item)) or 0) > 0 then return true end
    end
    return false
end

-- Parts every app uses: start data of the page and the picker with the player's own photos.
local SHARED = { kit = true, ['gallery.list'] = true }

--- Whether the player may open the app on a device in the inventory: te_phone and te_tablet decide (their lists of
--- apps, jobs, switched off), an older version without that question counts as yes.
function Apps.Allowed(src, id, op)
    if SHARED[id] or SHARED[id .. '.' .. tostring(op)] then return true end
    local def = Apps.byId[id]
    if not def then return false end
    for device, resource in pairs({ phone = 'te_phone', tablet = 'te_tablet' }) do
        if def[device] ~= false and started(resource) and (tonumber(exports.te_bridge:getItemCount(src, Config.Items[device])) or 0) > 0 then
            local known, may = Optional(resource, 'CanUseApp', src, id)
            if not known or may == true then return true end
        end
    end
    return false
end

function Apps.Push(target, app, payload)
    local def = Apps.byId[app]
    TriggerClientEvent('te_apps:client:event', target, app, def and def.replaces or app, payload)
end

TE.callback.register('te_apps:server:rpc', function(src, app, op, args)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or not Apps.HasDevice(src) then return { ok = false, why = 'error' } end

    local now = GetGameTimer()
    local state = window[src]
    if not state or now - state.start > 1000 then
        state = { start = now, count = 0 }
        window[src] = state
    end
    state.count = state.count + 1
    if state.count > 10 then return { ok = false, why = 'wait' } end

    local handlers = type(app) == 'string' and Apps.handlers[app]
    local handler = handlers and type(op) == 'string' and handlers[op]
    if not handler then return { ok = false, why = 'error' } end
    if not Apps.Allowed(src, app, op) then return { ok = false, why = 'denied' } end

    local ok, result = pcall(handler, src, xPlayer, type(args) == 'table' and args or {})
    if not ok then
        print(('[te_apps] %s.%s: %s'):format(app, op, result))
        return { ok = false, why = 'error' }
    end
    return result
end)

-- What the home screen of the tablet shows of an app without opening it.
local HOME = {
    email = function(src, xPlayer)
        local news = Apps.handlers.email.news(src, xPlayer, {}).data
        return { logged = news.logged, unread = news.unread, items = news.latest or {} }
    end,
    lifeinvader = function(src, xPlayer)
        local post = Apps.handlers.lifeinvader.latest(src, xPlayer, {}).data
        return { post = post and { display = post.account.display, verified = post.account.verified, text = post.text, ts = post.ts } or nil }
    end,
}

--- { [app id] = data } for the apps asked for; te_tablet asks only for apps the player may open. An app that fails is
--- missing in the answer.
exports('HomeWidgets', function(src, ids)
    local xPlayer = TE.getPlayer(tonumber(src))
    local out = {}
    if not xPlayer or type(ids) ~= 'table' then return out end
    for _, id in ipairs(ids) do
        if HOME[id] and Apps.handlers[id] then
            local ok, data = pcall(HOME[id], src, xPlayer)
            if ok then out[id] = data else print(('[te_apps] home screen, %s: %s'):format(id, data)) end
        end
    end
    return out
end)

AddEventHandler('playerDropped', function()
    window[source] = nil
end)
