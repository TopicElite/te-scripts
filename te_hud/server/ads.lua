local PREFIX = 'ads:'

local function key(src)
    local license = GetPlayerIdentifierByType(src, 'license')
    return license and (PREFIX .. license) or nil
end

local function getPref(src)
    local k = key(tonumber(src))
    if not k then return true, false end
    local raw = GetResourceKvpInt(k)
    if raw == 0 then return true, false end
    return raw == 1, true
end

local function setPref(src, on, push)
    src = tonumber(src)
    local k = src and key(src)
    if not k then return false end
    on = on ~= false
    SetResourceKvpInt(k, on and 1 or 2)
    if push then TriggerClientEvent('te_hud:adsPref', src, on) end
    return true
end

local busy = {}

RegisterNetEvent('te_hud:server:adsPref', function(on)
    local src = source
    if on == nil then
        TriggerClientEvent('te_hud:adsPref', src, (getPref(src)))
        return
    end
    if type(on) ~= 'boolean' then return end
    local now = GetGameTimer()
    if busy[src] and now - busy[src] < 1000 then return end
    busy[src] = now
    setPref(src, on, true)
end)

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)

local function clip(value, max)
    value = tostring(value or '')
    local len = utf8.len(value)
    if not len then return value:sub(1, max) end
    if len > max then value = value:sub(1, utf8.offset(value, max + 1) - 1) end
    return value
end

exports('GetAdsPref', getPref)
exports('SetAdsPref', function(src, on) return setPref(src, on, true) end)
exports('AdAll', function(data)
    if type(data) ~= 'table' then return false end
    local text = clip(data.text, 500)
    if text == '' then return false end
    TriggerClientEvent('te_hud:ad', -1, {
        from = clip(data.from, 60),
        title = clip(data.title, 60),
        text = text,
        logo = clip(data.logo, 500),
        round = data.round == true,
        bg = clip(data.bg, 20),
        titleColor = clip(data.titleColor, 20),
        labelColor = clip(data.labelColor, 20),
    })
    return true
end)
