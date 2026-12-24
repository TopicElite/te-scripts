local isOpen = false
local opening = false
local prop = nil
local shown = nil
local made = {}
local run = 0
local animActive = false
local apps = {}

-- export of te_mechanic (order board and tuner of the workshop app), only while it runs; returns like pcall
local function mechanic(name, ...)
    if GetResourceState('te_mechanic') ~= 'started' then return false, 'not started' end
    local res = exports.te_mechanic
    local args = table.pack(...)
    return pcall(function() return res[name](res, table.unpack(args, 1, args.n)) end)
end

local function notify(text)
    TE.notify(text, 'error', 'Tablet')
end

local function phoneOpen()
    if GetResourceState('te_phone') ~= 'started' then return false end
    local ok, open = pcall(function()
        return exports.te_phone:IsOpen()
    end)
    return ok and open == true
end

local function setPhoneDisabled(state)
    if GetResourceState('te_phone') ~= 'started' then return end
    pcall(function()
        exports.te_phone:SetDisabled(state, 'te_tablet')
    end)
end

local function find(entry)
    local object = entry.object
    if not DoesEntityExist(object) and entry.net and NetworkDoesEntityExistWithNetworkId(entry.net) then
        object = NetworkGetEntityFromNetworkId(entry.net)
    end
    if not DoesEntityExist(object) or GetEntityModel(object) ~= entry.model then return nil end
    local holder = GetEntityAttachedTo(object)
    if holder ~= 0 and holder ~= PlayerPedId() and IsEntityAPed(holder) and IsPedAPlayer(holder) then return nil end
    return object
end

local function drop(entry)
    local object = find(entry)
    if object then
        if not NetworkGetEntityIsNetworked(object) or NetworkHasControlOfEntity(object) then
            SetEntityAsMissionEntity(object, true, true)
            DetachEntity(object, false, false)
            DeleteEntity(object)
        end
        if find(entry) then return false end
    end
    made[entry] = nil
    return true
end

local function dispose(entry)
    if entry.busy or drop(entry) then return end
    entry.busy = true
    CreateThread(function()
        for _ = 1, 10 do
            local object = find(entry)
            if object then NetworkRequestControlOfEntity(object) end
            Wait(100)
            if drop(entry) then return end
        end
        if entry.net then
            TE.callback.await('te_tablet:server:propGone', entry.net)
            Wait(500)
        end
        entry.busy = nil
        drop(entry)
    end)
end

local function clearProps()
    prop = nil
    for entry in pairs(made) do dispose(entry) end
end

local function stopAnim()
    run = run + 1
    shown = nil
    if animActive then
        StopAnimTask(PlayerPedId(), Config.Anim.dict, Config.Anim.name, 3.0)
        animActive = false
    end
    clearProps()
end

local function playAnim(mine)
    local anim = Config.Anim
    local ready = pcall(TE.requestAnimDict, anim.dict, 3000)
    if mine ~= run or not ready then return end
    TaskPlayAnim(PlayerPedId(), anim.dict, anim.name, 3.0, 3.0, -1, anim.flag, 0.0, false, false, false)
    RemoveAnimDict(anim.dict)
    animActive = true
end

local function startAnim()
    local mine = run
    CreateThread(function()
        playAnim(mine)
        if mine ~= run then return end
        local cfg = Config.Prop
        local ok, model = pcall(TE.requestModel, cfg.model, 3000)
        if mine ~= run or not ok or not model then return end
        local ped = PlayerPedId()
        local coords = GetEntityCoords(ped)
        local object = CreateObject(model, coords.x, coords.y, coords.z + 0.2, true, true, false)
        SetModelAsNoLongerNeeded(model)
        if not object or object == 0 then return end
        local entry = { object = object, model = GetEntityModel(object), net = NetworkGetEntityIsNetworked(object) and NetworkGetNetworkIdFromEntity(object) or nil }
        made[entry] = true
        prop = entry
        SetEntityCollision(object, false, false)
        AttachEntityToEntity(object, ped, GetPedBoneIndex(ped, cfg.bone),
            cfg.pos.x, cfg.pos.y, cfg.pos.z, cfg.rot.x, cfg.rot.y, cfg.rot.z,
            true, true, false, true, 1, true)
    end)
end

local function refreshAnim()
    local ped = PlayerPedId()
    local key = isOpen and GetVehiclePedIsTryingToEnter(ped) == 0 and ('%s:%d'):format(IsPedInAnyVehicle(ped, false) and 'car' or 'foot', ped) or nil
    if key ~= shown then
        stopAnim()
        shown = key
        if key then startAnim() end
        return
    end
    if not key then return end
    local object = prop and find(prop)
    if prop and (not object or not IsEntityAttachedToEntity(object, ped)) then clearProps() end
    if animActive and not IsEntityPlayingAnim(ped, Config.Anim.dict, Config.Anim.name, 3) and not IsPedInAnyVehicle(ped, false) then
        playAnim(run)
    end
end

local function blocked()
    local ped = PlayerPedId()
    if IsEntityDead(ped) or IsPedFatallyInjured(ped) then return TE.locale('blocked_busy') end
    if IsPedCuffed(ped) then return TE.locale('blocked_cuffed') end
    if IsPedSwimming(ped) or IsPedFalling(ped) or IsPedRagdoll(ped) then return TE.locale('blocked_busy') end
    if phoneOpen() then return TE.locale('blocked_phone') end
    return nil
end

local boardActive = false
local boardMessage = nil

local function leaveBoard()
    if not boardActive then return end
    boardActive = false
    mechanic('BoardClose')
end

local frameApp = nil

local function leaveFrame(id)
    if not frameApp or (id and id ~= frameApp) then return end
    local left = frameApp
    frameApp = nil
    TriggerEvent('te_tablet:appClosed', left)
end

local function closeTablet(fromNui)
    if not isOpen then return end
    leaveBoard()
    leaveFrame()
    isOpen = false
    TE.nui.close(not fromNui and { type = 'close' } or nil)
    refreshAnim()
    setPhoneDisabled(false)
end

local KEY_BUTTONS = {
    [170] = 'F1', [171] = 'F2', [172] = 'F3', [173] = 'F4', [174] = 'F5', [175] = 'F6',
    [176] = 'F7', [177] = 'F8', [178] = 'F9', [179] = 'F10', [180] = 'F11', [181] = 'F12',
}

local function tabletKey()
    local raw = GetControlInstructionalButton(2, joaat('te_tablet_open') | 0x80000000, true)
    if type(raw) == 'string' then
        if raw:sub(1, 2) == 't_' then return raw:sub(3) end
        local fkey = KEY_BUTTONS[tonumber(raw:sub(3)) or -1]
        if fkey then return fkey end
    end
    return Config.Key
end

local function openTablet(start, quiet)
    if isOpen or opening then return end
    if type(start) ~= 'table' then start, quiet = nil, false end

    local reason = blocked()
    if reason then
        if not quiet then notify(reason) end
        return
    end

    opening = true
    local data = TE.callback.await('te_tablet:server:open')
    opening = false

    if not data or data.error == 'noitem' then
        if not quiet then notify(TE.locale(data and 'no_item' or 'no_answer')) end
        return
    end
    data.start = start

    apps = {}
    for _, app in ipairs(data.apps) do
        apps[app.id] = app
    end

    local direct = start and apps[start.app]
    if direct and direct.type == 'launch' and direct.resource and direct.launch then
        return pcall(function() exports[direct.resource][direct.launch]() end)
    end

    isOpen = true
    setPhoneDisabled(true)
    refreshAnim()
    data.key = tabletKey()
    TE.nui.open({ type = 'open', data = data }, { onTimeout = closeTablet })

    CreateThread(function()
        while isOpen do
            local ped = PlayerPedId()
            if IsEntityDead(ped) or IsPedCuffed(ped) or IsPedSwimming(ped) or IsPedRagdoll(ped) then
                closeTablet(false)
                break
            end
            refreshAnim()
            Wait(250)
        end
    end)
end

RegisterNetEvent('te_tablet:client:open', openTablet)

RegisterNetEvent('te_tablet:client:apps', function(list)
    if not isOpen or type(list) ~= 'table' then return end
    apps = {}
    for _, app in ipairs(list) do
        apps[app.id] = app
    end
    TE.nui.send({ type = 'apps', apps = list })
end)

TE.command('te_tablet_open', { keymap = { description = TE.locale('key_open'), key = Config.Key } }, function() openTablet() end)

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

local texts = nil
RegisterNUICallback('locale', function(_, cb)
    texts = texts or uiTexts()
    cb({ lang = Config.Locale or 'en', texts = texts, theme = TE.uiTheme() })
end)

-- The tablet page passes the theme on to the app frames inside it.
TE.onUiTheme(function(theme) SendNUIMessage({ action = 'te:theme', theme = theme }) end)

RegisterNUICallback('close', function(_, cb)
    closeTablet(true)
    cb({})
end)

RegisterNUICallback('save', function(data, cb)
    local ok = TE.callback.await('te_tablet:server:save', data)
    cb({ ok = ok == true })
end)

RegisterNUICallback('rpc', function(data, cb)
    if not isOpen or type(data) ~= 'table' then return cb({ ok = false, reason = 'error' }) end
    local result = TE.callback.await('te_tablet:server:rpc', data.app, data.op, data.args)
    cb(type(result) == 'table' and result or { ok = false, reason = 'error' })
end)

RegisterNUICallback('widgets', function(_, cb)
    local data = isOpen and TE.callback.await('te_tablet:server:widgets') or nil
    cb({ ok = type(data) == 'table', data = data })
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

RegisterNUICallback('waypoint', function(data, cb)
    local x, y = tonumber(data and data.x), tonumber(data and data.y)
    if not isOpen or not x or not y then return cb({ ok = false }) end
    SetNewWaypoint(x + 0.0, y + 0.0)
    cb({ ok = true })
end)

RegisterNUICallback('vehicleLabels', function(data, cb)
    local labels = {}
    if type(data) == 'table' and type(data.models) == 'table' then
        for i = 1, math.min(#data.models, 250) do
            local model = data.models[i]
            if type(model) == 'string' and model ~= '' then
                -- a number is the model hash: some frameworks store nothing else
                local hash = model:match('^%-?%d+$') and math.tointeger(tonumber(model))
                local display = GetDisplayNameFromVehicleModel(hash or joaat(model))
                local label = display and GetLabelText(display)
                if label and label ~= 'NULL' and label ~= '' then
                    labels[model] = label
                elseif hash and display and display ~= '' and display ~= 'CARNOTFOUND' and display ~= 'NULL' then
                    labels[model] = display
                end
            end
        end
    end
    cb(labels)
end)

local embeds = {
    workshop = { resource = 'te_mechanic', page = 'html/index.html' },
}

RegisterNUICallback('embedPage', function(data, cb)
    local embed = isOpen and type(data) == 'table' and apps[data.id] and embeds[data.id]
    if not embed or GetResourceState(embed.resource) ~= 'started' then return cb({ ok = false }) end
    local html = LoadResourceFile(embed.resource, embed.page)
    cb({ ok = html ~= nil, html = html })
end)

local function toEmbed(id, payload)
    if isOpen and apps[id] then
        TE.nui.send({ type = 'embed', app = id, data = payload })
    end
end

RegisterNUICallback('mechBoard', function(_, cb)
    if not isOpen or not apps.workshop then return cb({ ok = false }) end
    local ok, payload = mechanic('BoardOpen')
    if not ok or type(payload) ~= 'table' then return cb({ ok = false }) end
    boardActive = true
    local extra = boardMessage
    boardMessage = nil
    cb({ ok = true, data = payload, extra = extra })
end)

RegisterNUICallback('mechTuner', function(_, cb)
    if not isOpen or not apps.workshop or GetResourceState('te_mechanic') ~= 'started' then return cb({ ok = false }) end
    local ok, data = mechanic('TunerVehicle')
    cb({ ok = ok and type(data) == 'table', data = ok and data or nil })
end)

RegisterNUICallback('mechTunerEdit', function(data, cb)
    if not isOpen or not apps.workshop or type(data) ~= 'table' or type(data.mode) ~= 'string' then return cb({ ok = false }) end
    closeTablet(false)
    Wait(150)
    local ok, done, why = mechanic('OpenTunerEditor', data.mode)
    cb({ ok = ok and done == true, reason = ok and why or nil })
end)

RegisterNUICallback('mechTunerNeon', function(data, cb)
    if not isOpen or not apps.workshop or type(data) ~= 'table' or type(data.color) ~= 'table' then return cb({ ok = false }) end
    local color = { r = tonumber(data.color.r), g = tonumber(data.color.g), b = tonumber(data.color.b) }
    local ok, done, why = mechanic('SetTunerNeonColor', color)
    cb({ ok = ok and done == true, reason = ok and why or nil })
end)

RegisterNUICallback('mechTunerNearby', function(_, cb)
    if not isOpen or not apps.workshop then return cb({ ok = false }) end
    local ok, list = mechanic('TunerNearby')
    cb({ ok = ok and type(list) == 'table', players = ok and list or {} })
end)

RegisterNUICallback('mechTunerOffer', function(data, cb)
    if not isOpen or not apps.workshop or type(data) ~= 'table' or type(data.services) ~= 'table' then return cb({ ok = false }) end
    local services = {}
    for i = 1, math.min(#data.services, 4) do
        if type(data.services[i]) == 'string' then services[#services + 1] = data.services[i] end
    end
    local ok, done, why = mechanic('TunerOffer', services, tonumber(data.target))
    cb({ ok = ok and done == true, reason = ok and why or nil })
end)

RegisterNUICallback('mechTunerInstall', function(data, cb)
    if not isOpen or not apps.workshop or type(data) ~= 'table' then return cb({ ok = false }) end
    local orderId, index = tonumber(data.orderId), tonumber(data.index)
    if not orderId or not index then return cb({ ok = false }) end
    closeTablet(false)
    Wait(150)
    local ok, done, why = mechanic('TunerInstall', orderId, index)
    cb({ ok = ok and done == true, reason = ok and why or nil })
end)

RegisterNUICallback('mechLeave', function(_, cb)
    leaveBoard()
    cb({ ok = true })
end)

AddEventHandler('te_mechanic:board', function(message)
    if boardActive then toEmbed('workshop', message) end
end)

-- A te_mechanic order changed state (billed, cancelled): the open workshop app reloads its list.
AddEventHandler('te_mechanic:orderChanged', function()
    if isOpen and apps.workshop then TE.nui.send({ type = 'ping', app = 'workshop' }) end
end)

AddEventHandler('te_mechanic:tunerDone', function()
    if isOpen then return end
    openTablet({ app = 'workshop', tuning = true }, true)
end)

AddEventHandler('te_mechanic:boardClosed', function()
    boardActive = false
    closeTablet(false)
end)

RegisterNUICallback('appShown', function(data, cb)
    local app = isOpen and type(data) == 'table' and apps[data.id]
    if app and app.type == 'frame' then
        if frameApp ~= app.id then leaveFrame() end
        frameApp = app.id
    end
    cb({})
end)

RegisterNUICallback('appLeft', function(data, cb)
    leaveFrame(type(data) == 'table' and data.id or nil)
    cb({})
end)

exports('SendApp', function(id, payload)
    local app = type(id) == 'string' and apps[id]
    if not isOpen or not app or app.type ~= 'frame' or app.resource ~= GetInvokingResource() then return false end
    TE.nui.send({ type = 'embed', app = id, data = payload })
    return true
end)

exports('IsOpen', function()
    return isOpen
end)

exports('Close', function()
    if not isOpen then return false end
    closeTablet(false)
    return true
end)

exports('OpenApp', function(id)
    if type(id) ~= 'string' then return false end
    local opened = false
    if not isOpen then
        if openTablet({ app = id }, true) == true then return true end
        opened = isOpen
    end
    if not isOpen then return false end
    if not apps[id] then
        if opened then closeTablet(false) end
        return false
    end
    TE.nui.send({ type = 'goApp', app = id })
    return true
end)

exports('OpenWorkshop', function(message)
    boardMessage = type(message) == 'table' and message or nil
    if not isOpen then openTablet({ app = 'workshop', board = true }, true) end
    if not isOpen or not apps.workshop then
        boardMessage = nil
        return false
    end
    TE.nui.send({ type = 'board' })
    return true
end)

RegisterNUICallback('launch', function(data, cb)
    local app = isOpen and type(data) == 'table' and apps[data.id]
    if not app or app.type ~= 'launch' or not app.resource or not app.launch then return cb({ ok = false }) end
    cb({ ok = true })
    closeTablet(false)
    Wait(150)
    exports[app.resource][app.launch]()
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if isOpen then
        SetNuiFocus(false, false)
        setPhoneDisabled(false)
    end
    stopAnim()
end)
