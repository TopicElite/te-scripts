local open = false
local typing = false
local prop, anim, shown
local made = {}
local run = 0
local watching = false
local disabled = {}
local MOUSE_DRIVE = { 66, 67, 68, 69, 70, 91, 92, 106, 114, 122, 135, 331 }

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
            TE.callback.await('propGone', entry.net)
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
    if anim then
        StopAnimTask(PlayerPedId(), anim.dict, anim.name, 3.0)
        anim = nil
    end
    clearProps()
end

local function startAnim(kind)
    local mine = run
    CreateThread(function()
        local car = IsPedInAnyVehicle(PlayerPedId(), false)
        local cfg = kind == 'call' and (car and Config.anim.callCar or Config.anim.call) or (car and Config.anim.car or Config.anim.foot)
        local ready = TE.requestAnimDict(cfg.dict, 3000)
        if mine ~= run then return end
        if ready then
            TaskPlayAnim(PlayerPedId(), cfg.dict, cfg.name, 3.0, 3.0, -1, Config.anim.flag, 0.0, false, false, false)
            RemoveAnimDict(cfg.dict)
            anim = cfg
        end
        local model = TE.requestModel(Config.prop.model, 3000)
        if mine ~= run or not model then return end
        local ped = PlayerPedId()
        local coords = GetEntityCoords(ped)
        local object = CreateObject(model, coords.x, coords.y, coords.z + 0.2, true, true, false)
        SetModelAsNoLongerNeeded(model)
        if not object or object == 0 then return end
        local entry = { object = object, model = GetEntityModel(object), net = NetworkGetEntityIsNetworked(object) and NetworkGetNetworkIdFromEntity(object) or nil }
        made[entry] = true
        prop = entry
        local p, r = Config.prop.pos, Config.prop.rot
        SetEntityCollision(object, false, false)
        AttachEntityToEntity(object, ped, GetPedBoneIndex(ped, Config.prop.bone), p.x, p.y, p.z, r.x, r.y, r.z, true, true, false, true, 1, true)
    end)
end

local function bars()
    return SignalBars(GetEntityCoords(PlayerPedId()))
end

local armed

local function holdWeapons(on)
    if on == (armed ~= nil) then return end
    if not on then
        if armed then LocalPlayer.state:set('canUseWeapons', true, false) end
        armed = nil
        return
    end
    armed = LocalPlayer.state.canUseWeapons ~= false
    LocalPlayer.state:set('canUseWeapons', false, false)
    CreateThread(function()
        local unarmed = joaat('WEAPON_UNARMED')
        while armed ~= nil do
            local ped = PlayerPedId()
            if GetSelectedPedWeapon(ped) ~= unarmed then SetCurrentPedWeapon(ped, unarmed, true) end
            DisablePlayerFiring(PlayerId(), true)
            DisableControlAction(0, 37, true)
            DisableControlAction(0, 140, true)
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)
            DisableControlAction(0, 257, true)
            DisableControlAction(0, 263, true)
            DisableControlAction(0, 264, true)
            Wait(0)
        end
    end)
end

local pose = false

function PhoneSelfiePose(on)
    local ped = PlayerPedId()
    local cfg = Config.anim.selfie
    if on and not pose then
        if not TE.requestAnimDict(cfg.dict, 3000) then return end
        pose = true
        TaskPlayAnim(ped, cfg.dict, cfg.enter, 4.0, 4.0, -1, Config.anim.flag, 0.0, false, false, false)
        local wait = math.floor(GetAnimDuration(cfg.dict, cfg.enter) * 1000)
        SetTimeout(math.max(200, wait - 60), function()
            if not pose then return end
            if TE.requestAnimDict(cfg.dict, 3000) then
                TaskPlayAnim(PlayerPedId(), cfg.dict, cfg.name, 8.0, 3.0, -1, Config.anim.flag, 0.0, false, false, false)
                RemoveAnimDict(cfg.dict)
            end
        end)
    elseif not on and pose then
        pose = false
        StopAnimTask(ped, cfg.dict, cfg.name, 3.0)
        StopAnimTask(ped, cfg.dict, cfg.enter, 3.0)
        if anim and TE.requestAnimDict(anim.dict, 3000) then
            TaskPlayAnim(ped, anim.dict, anim.name, 3.0, 3.0, -1, Config.anim.flag, 0.0, false, false, false)
            RemoveAnimDict(anim.dict)
        end
    end
end

function PhoneSelfieHold()
    if not pose then return end
    local cfg = Config.anim.selfie
    if TE.requestAnimDict(cfg.dict, 3000) then
        TaskPlayAnim(PlayerPedId(), cfg.dict, cfg.name, 8.0, 3.0, -1, Config.anim.flag, 0.0, false, false, false)
        RemoveAnimDict(cfg.dict)
    end
end

local function isDisabled()
    return next(disabled) ~= nil
end

local function usage()
    return open and 'text' or (PhoneCallActive and PhoneCallActive() and 'call') or nil
end

local function hidden(ped)
    return isDisabled() or IsEntityDead(ped) or IsPedCuffed(ped) or GetVehiclePedIsTryingToEnter(ped) ~= 0
end

function PhoneRefreshAnim()
    local want = usage()
    local ped = PlayerPedId()
    holdWeapons(want ~= nil)
    local key = want and not hidden(ped) and ('%s:%s:%d'):format(want, IsPedInAnyVehicle(ped, false) and 'car' or 'foot', ped) or nil
    if key ~= shown then
        stopAnim()
        shown = key
        if key then startAnim(want) end
    elseif prop then
        local object = find(prop)
        if not object or not IsEntityAttachedToEntity(object, ped) then clearProps() end
    end
    if not want or watching then return end
    watching = true
    CreateThread(function()
        while usage() do
            Wait(250)
            PhoneRefreshAnim()
        end
        watching = false
    end)
end

function PhoneProp()
    return prop and find(prop) or nil
end

function PhoneIsOpen()
    return open
end

local currentApp

local function setCurrentApp(id)
    if id == currentApp then return end
    currentApp = id
    TriggerEvent('te_phone:client:appChanged', id)
end

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
PhoneNui = TE.nui or {
    isReady = function() return true end,
    open = function(message, opts)
        SendNUIMessage(message)
        SetNuiFocus(true, true)
        if opts.keepInput then SetNuiFocusKeepInput(true) end
    end,
    send = function(message) SendNUIMessage(message) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}

local function closePhone()
    if not open then return end
    open = false
    setCurrentApp(nil)
    typing = false
    SetNuiFocusKeepInput(false)
    PhoneNui.close({ type = 'close' })
    PhoneRefreshAnim()
    CreateThread(function()
        local untilAt = GetGameTimer() + 250
        while not open and GetGameTimer() < untilAt do
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            if IsDisabledControlPressed(0, 199) or IsDisabledControlPressed(0, 200) then untilAt = GetGameTimer() + 200 end
            Wait(0)
        end
    end)
end

-- Look of the shared TE UI from te_bridge (accent, font, scale, currency); web/js/theme.js keeps the last one.
-- A te_bridge without the theme (older than the one that added it) leaves the window on the token defaults.
-- A state bag change handler runs before GlobalState holds the new value, so a change sends the value it was given.
local function sendTheme(theme)
    if theme then
        SendNUIMessage({ action = 'te:theme', theme = theme })
    elseif TE.sendUiTheme then
        TE.sendUiTheme()
    end
end

local function openPhone()
    if open then return closePhone() end
    if isDisabled() or IsNuiFocused() or IsPauseMenuActive() or IsEntityDead(PlayerPedId()) then return end
    local data = TE.callback.await('open')
    if not data or not data.ok then
        TE.notify(TE.locale('no_phone'), 'error')
        return
    end
    if open then return end
    open = true
    data.bars = bars()
    PhoneNui.open({ type = 'open', data = data }, { keepInput = true, onTimeout = closePhone })
    PhoneRefreshAnim()
    CreateThread(function()
        local nextSignal = GetGameTimer() + 5000
        local lastBars = data.bars
        local look = false
        while open do
            DisableControlAction(0, 19, true)
            if PhoneCameraOn then
                look = false
            else
                local wantLook = PhoneNui.isReady() and not typing and IsDisabledControlPressed(0, 19)
                if wantLook ~= look then
                    look = wantLook
                    SetNuiFocus(true, not look)
                end
            end
            if not PhoneCameraOn and not look and PhoneNui.isReady() then
                DisableControlAction(0, 1, true)
                DisableControlAction(0, 2, true)
            end
            DisableControlAction(0, 24, true)
            DisableControlAction(0, 25, true)
            DisableControlAction(0, 37, true)
            DisableControlAction(0, 140, true)
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            DisableControlAction(0, 257, true)
            DisableControlAction(0, 263, true)
            DisableControlAction(0, 264, true)
            for i = 1, #MOUSE_DRIVE do DisableControlAction(0, MOUSE_DRIVE[i], true) end
            if IsEntityDead(PlayerPedId()) or isDisabled() then closePhone() end
            if GetGameTimer() > nextSignal then
                nextSignal = GetGameTimer() + 5000
                -- the window keeps the last value: send only a change
                local now = bars()
                if now ~= lastBars then
                    lastBars = now
                    PhoneNui.send({ type = 'signal', bars = now })
                end
            end
            Wait(0)
        end
    end)
end

PhoneToggle = openPhone

TE.command('te_phone_open', { keymap = { description = TE.locale('key_open'), key = Config.key } }, openPhone)

RegisterNUICallback('close', function(_, cb)
    closePhone()
    cb(1)
end)

-- The page asks before it reports ready: it loads again when the language is another one (web/js/locales.js).
RegisterNUICallback('language', function(_, cb)
    cb({ locale = Config.locale })
end)

RegisterNUICallback('typing', function(data, cb)
    typing = data and data.state == true
    if open then SetNuiFocusKeepInput(not typing) end
    cb(1)
end)

RegisterNUICallback('rpc', function(data, cb)
    cb(TE.callback.await('rpc', data.op, data.args) or false)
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

RegisterNetEvent('te_phone:client:apps', function(list)
    if type(list) == 'table' then PhoneNui.send({ type = 'apps', apps = list }) end
end)

RegisterNetEvent('te_phone:client:notify', function(data)
    PhoneNui.send({ type = 'notify', data = data, bars = not open and bars() or nil })
end)

local function boot()
    local data = TE.callback.await('boot')
    if data then PhoneNui.send({ type = 'boot', data = data }) end
end

AddEventHandler('te_bridge:playerLoaded', function()
    Wait(3000)
    boot()
end)

CreateThread(function()
    -- After `restart te_bridge` this client may start te_phone first; TE.isLoaded() would read an empty state.
    TE.waitForBridge()
    if TE.onUiTheme then TE.onUiTheme(sendTheme) end
    Wait(2500)
    sendTheme()
    if TE.isLoaded() then boot() end
end)

exports('SendApp', function(id, payload)
    PhoneNui.send({ type = 'app', id = id, payload = payload })
end)

exports('IsOpen', function()
    return open
end)

RegisterNUICallback('appChanged', function(data, cb)
    cb(1)
    setCurrentApp(open and type(data) == 'table' and type(data.id) == 'string' and data.id or nil)
end)

exports('CurrentApp', function()
    return open and currentApp or nil
end)

exports('Close', closePhone)

RegisterNetEvent('te_phone:client:numberChanged', closePhone)

exports('SetDisabled', function(state, reason)
    disabled[reason or GetInvokingResource() or 'extern'] = state and true or nil
    if state then closePhone() end
end)

exports('IsDisabled', isDisabled)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if open then
        SetNuiFocus(false, false)
        SetNuiFocusKeepInput(false)
    end
    stopAnim()
    holdWeapons(false)
end)
