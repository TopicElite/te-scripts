local call
local ringing = {}
local nearLoop = false
local booth

local function rpc(op, args)
    return TE.callback.await('rpc', op, args)
end

-- What the voice script can do in calls (te_bridge getVoiceFeatures), sent with every call update. An older te_bridge without
-- the export counts as "everything", as before. The window can hide speaker and mute when they are false.
local function callVoice()
    local ok, features = pcall(function() return exports.te_bridge:getVoiceFeatures() end)
    if not ok or type(features) ~= 'table' then return { speaker = true, mute = true, talking = true } end
    return {
        speaker = features.phoneSpeaker == true,
        mute = features.phoneMute == true,
        talking = features.talking == true,
    }
end

function PhoneCallActive()
    return call ~= nil and (call.state == 'active' or call.state == 'calling') and not call.booth
end

local function talkLoop(id)
    CreateThread(function()
        local last = ''
        while call and call.id == id and call.state == 'active' do
            if PhoneIsOpen() or booth then
                local ids = {}
                for i = 1, #call.members do
                    local key = call.members[i].key
                    local talking = exports.te_bridge:isPlayerTalking(key)
                    if talking then ids[#ids + 1] = key end
                end
                local sig = table.concat(ids, ',')
                if sig ~= last then
                    last = sig
                    SendNUIMessage({ type = 'talk', ids = ids })
                end
            end
            Wait(300)
        end
    end)
end

RegisterNetEvent('te_phone:client:call', function(snap)
    local before = call
    call = not snap.ended and snap or nil
    PhoneNui.send({ type = 'call', call = snap, voice = call and callVoice() or nil })
    local ringNow = call ~= nil and call.state == 'ringing' and not call.quiet
    if not (ringNow and type(LocalPlayer.state.tePhoneRing) == 'string') then LocalPlayer.state:set('tePhoneRing', ringNow, true) end
    if call and call.state == 'active' and not (before and before.id == call.id and before.state == 'active') then talkLoop(call.id) end
    PhoneRefreshAnim()
end)

-- Keys only (TE.keybind): the names are never translated, a player's binding stays.
TE.keybind('te_phone_answer', {
    description = TE.locale('key_answer'),
    key = Config.call.answerKey,
    press = function()
        if call and call.state == 'ringing' then rpc('answer') end
    end,
})

TE.keybind('te_phone_hangup', {
    description = TE.locale('key_hangup'),
    key = Config.call.hangupKey,
    press = function()
        if call and not call.booth and not PhoneCameraOn then rpc('hangup') end
    end,
})

RegisterNetEvent('te_phone:client:message', function(data)
    PhoneNui.send({ type = 'message', data = data })
end)

RegisterNetEvent('te_phone:client:service', function(data)
    PhoneNui.send({ type = 'service', data = data })
end)

RegisterNUICallback('position', function(_, cb)
    local ped = PlayerPedId()
    local pos = GetEntityCoords(ped)
    cb({ x = pos.x, y = pos.y, h = GetEntityHeading(ped) })
end)

RegisterNUICallback('waypoint', function(data, cb)
    local x, y = tonumber(data.x), tonumber(data.y)
    if x and y then SetNewWaypoint(x + 0.0, y + 0.0) end
    cb(1)
end)

exports('Call', function(number)
    if not PhoneIsOpen() then PhoneToggle() end
    PhoneNui.send({ type = 'dial', number = tostring(number or '') })
end)

exports('IsInCall', function()
    return call ~= nil
end)

local function nearRing()
    if nearLoop then return end
    nearLoop = true
    CreateThread(function()
        local last, lastTone = -1.0, nil
        while next(ringing) do
            local pos = GetEntityCoords(PlayerPedId())
            local best, tone = 0.0, 'default'
            for player, name in pairs(ringing) do
                if not NetworkIsPlayerActive(player) then
                    ringing[player] = nil
                else
                    local ped = GetPlayerPed(player)
                    if ped ~= 0 then
                        local volume = 1.0 - #(pos - GetEntityCoords(ped)) / Config.call.ringRange
                        if volume > best then best, tone = volume, type(name) == 'string' and name or 'default' end
                    end
                end
            end
            if math.abs(best - last) > 0.05 or tone ~= lastTone then
                last, lastTone = best, tone
                PhoneNui.send({ type = 'ringNear', volume = best, name = tone })
            end
            Wait(400)
        end
        PhoneNui.send({ type = 'ringNear', volume = 0.0 })
        nearLoop = false
    end)
end

AddStateBagChangeHandler('tePhoneRing', nil, function(bagName, _, value)
    local player = GetPlayerFromStateBagName(bagName)
    if not player or player == 0 or player == PlayerId() then return end
    ringing[player] = value and (type(value) == 'string' and value or true) or nil
    if value then nearRing() end
end)

RegisterNUICallback('ringName', function(data, cb)
    local name = type(data) == 'table' and data.name
    if call and call.state == 'ringing' and not call.quiet and type(name) == 'string' and #name <= 24 and name:match('^[%w_]+$') then
        LocalPlayer.state:set('tePhoneRing', name, true)
    end
    cb(1)
end)

local lastNote = 0
RegisterNUICallback('noteNear', function(data, cb)
    local name = type(data) == 'table' and data.name
    local now = GetGameTimer()
    if type(name) == 'string' and #name <= 24 and name:match('^[%w_]+$') and now - lastNote > 1200 then
        lastNote = now
        LocalPlayer.state:set('tePhoneNote', { t = name, n = now }, true)
    end
    cb(1)
end)

AddStateBagChangeHandler('tePhoneNote', nil, function(bagName, _, value)
    if type(value) ~= 'table' or type(value.t) ~= 'string' then return end
    local player = GetPlayerFromStateBagName(bagName)
    if not player or player == 0 or player == PlayerId() then return end
    local ped = GetPlayerPed(player)
    if ped == 0 then return end
    local volume = 1.0 - #(GetEntityCoords(PlayerPedId()) - GetEntityCoords(ped)) / Config.call.ringRange
    if volume > 0.02 then SendNUIMessage({ type = 'noteNear', name = value.t, volume = volume }) end
end)

local function closeBooth()
    if not booth then return end
    booth = nil
    PhoneNui.close({ type = 'booth', open = false })
    if call and call.booth then TE.callback.await('booth', 'hangup') end
end

local function openBooth(entity)
    if booth or PhoneIsOpen() or IsNuiFocused() or call then return end
    booth = GetEntityCoords(entity)
    local price = TE.callback.await('booth', 'price')
    if not booth then return end
    PhoneNui.open({ type = 'booth', open = true, price = price }, { onTimeout = closeBooth })
    CreateThread(function()
        while booth do
            if #(GetEntityCoords(PlayerPedId()) - booth) > 3.0 or IsEntityDead(PlayerPedId()) then closeBooth() end
            Wait(500)
        end
    end)
end

RegisterNUICallback('booth', function(data, cb)
    if data.op == 'close' then
        closeBooth()
        return cb(1)
    end
    cb(TE.callback.await('booth', data.op, data.args) or false)
end)

-- phone booths through te_bridge's target area (any target script, else help text + E)
CreateThread(function()
    if not Config.booth.enabled then return end
    -- After `restart te_bridge` this client may start te_phone before te_bridge (addTargetModels).
    TE.waitForBridge()
    exports.te_bridge:addTargetModels('booth', Config.booth.models, {
        {
            name = 'te_phone_booth',
            icon = 'fa-solid fa-phone',
            label = TE.locale('booth_call'),
            distance = 1.6,
            onSelect = function(entity) openBooth(type(entity) == 'table' and entity.entity or entity) end,
        },
    })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    LocalPlayer.state:set('tePhoneRing', false, true)
    if booth then SetNuiFocus(false, false) end
end)
