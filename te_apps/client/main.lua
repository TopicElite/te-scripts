-- UI texts: the ui_* keys of the configured language over the English ones, so a missing translation still reads.
local function uiTexts()
    local function read(lang)
        local raw = LoadResourceFile(GetCurrentResourceName(), ('locales/%s.json'):format(lang))
        local ok, data = pcall(json.decode, raw or '')
        return ok and type(data) == 'table' and data or {}
    end
    local out = {}
    for _, lang in ipairs({ 'en', Config.Locale or 'en' }) do
        for key, value in pairs(read(lang)) do
            if key:sub(1, 3) == 'ui_' then out[key] = value end
        end
    end
    return out
end

-- Every app page asks once when it loads; the host (phone, tablet) forwards later theme changes as te:theme.
local texts = nil
RegisterNUICallback('locale', function(_, cb)
    texts = texts or uiTexts()
    cb({ lang = Config.Locale or 'en', texts = texts, theme = TE.uiTheme() })
end)

RegisterNUICallback('rpc', function(data, cb)
    cb(TE.callback.await('te_apps:server:rpc', data.app, data.op, data.args) or { ok = false, why = 'error' })
end)

RegisterNUICallback('waypoint', function(data, cb)
    local x, y = tonumber(data.x), tonumber(data.y)
    if x and y then SetNewWaypoint(x + 0.0, y + 0.0) end
    cb(1)
end)

RegisterNUICallback('call', function(data, cb)
    local number = tostring(data.number or ''):gsub('[^%d]', '')
    if number ~= '' and GetResourceState('te_phone') == 'started' then
        if GetResourceState('te_tablet') == 'started' then pcall(function() exports.te_tablet:Close() end) end
        exports.te_phone:Call(number)
    end
    cb(1)
end)

RegisterNUICallback('vehicleLabels', function(data, cb)
    local labels = {}
    if type(data.models) == 'table' then
        for i = 1, math.min(#data.models, 250) do
            local model = data.models[i]
            if type(model) == 'string' and model ~= '' then
                local label = GetLabelText(GetDisplayNameFromVehicleModel(joaat(model)))
                if label and label ~= 'NULL' and label ~= '' then labels[model] = label end
            end
        end
    end
    cb(labels)
end)

RegisterNUICallback('nearby', function(_, cb)
    local me, here, list = PlayerId(), GetEntityCoords(PlayerPedId()), {}
    for _, player in ipairs(GetActivePlayers()) do
        if player ~= me then
            local ped = GetPlayerPed(player)
            if ped ~= 0 and DoesEntityExist(ped) and #(here - GetEntityCoords(ped)) <= 8.0 then
                list[#list + 1] = GetPlayerServerId(player)
            end
        end
    end
    cb(list)
end)

RegisterNUICallback('zoneLabels', function(_, cb)
    local labels = {}
    if GetResourceState('te_gangwar') == 'started' then
        pcall(function()
            for _, zone in ipairs(exports.te_gangwar:GetZones() or {}) do
                if zone.id then labels[tostring(zone.id)] = tostring(zone.name or zone.id) end
            end
        end)
    end
    cb(labels)
end)

local function push(app, tabletApp, payload)
    local message = { app = app, data = payload }
    if GetResourceState('te_phone') == 'started' then pcall(function() exports.te_phone:SendApp(app, message) end) end
    if GetResourceState('te_tablet') == 'started' then pcall(function() exports.te_tablet:SendApp(tabletApp or app, message) end) end
end

RegisterNetEvent('te_apps:client:event', push)
