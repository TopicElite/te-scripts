-- Client side of te_radio: the radio window, channels 1..Config.channels, short-wave radio, animation while
-- talking. The voice script is only reached through te_bridge (area voice, radio device).

local bridge = exports.te_bridge

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(message) SendNUIMessage(message) SetNuiFocus(true, true) end,
    send = function(message) SendNUIMessage(message) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}

local L = TE.locale

local SHORTWAVE = Config.shortwaveChannel
local CHANNELS = Config.channels

local activeSlot = 1
local frequencies = {}
local volumes = {}
local mutedChannels = {}
local nameCache = {}
local shortwaveFreq = nil
local shortwaveSending = false
local shortwaveGuard = 0
local transmitToken = 0
local shortwaveEnabled = true
local talkingChannel = nil

-- declared ahead: the radioTalking handler above pushState has to update the display at once
local pushState

local KVP_AUDIO = 'te_radio_audio'
local KVP_POWER = 'te_radio_power'
local audioApplied = false
local radioAnimPreset = Config.defaultAnimation
local radioProp = nil
local radioAnimPlaying = nil
local animToken = 0
local animWanted = false
local radioPowered = GetResourceKvpString(KVP_POWER) ~= 'off'
local deadZone = false
local heldFrequencies, heldShortwave = nil, nil

local function voiceReady()
    local ok, provider = pcall(function() return bridge:getIntegration('voice') end)
    return ok and provider ~= nil
end

local function notify(text, kind)
    TE.notify(text, kind or 'info', L('title'))
end

-- What the voice script can do (te_bridge getVoiceFeatures), read once and again when the voice script changes.
-- false = an older te_bridge without the export: everything counts as possible, as before.
local voiceFeatures = nil

local function voiceFeature(name)
    if voiceFeatures == nil then
        local ok, features = pcall(function() return bridge:getVoiceFeatures() end)
        voiceFeatures = ok and type(features) == 'table' and features or false
    end
    if not voiceFeatures then return true end
    return voiceFeatures[name]
end

AddEventHandler('te_bridge:voice:ready', function() voiceFeatures = nil end)
AddEventHandler('onClientResourceStart', function() voiceFeatures = nil end)

-- short-wave needs a second channel next to the selected one and talking by script
local function shortwaveSupported()
    local channels = voiceFeature('channels')
    return voiceFeature('radioTalk') ~= false and (channels == true or channels == nil or channels >= 2)
end

local function voiceSupport()
    local channels = voiceFeature('channels')
    return {
        channels = type(channels) == 'number' and channels or nil,
        channelMute = voiceFeature('channelMute') ~= false,
        volume = voiceFeature('volume') == true and 'channel' or (voiceFeature('volume') or false),
        shortwave = shortwaveSupported(),
    }
end

local function audioSlots()
    local slots = {}
    for slot = 1, CHANNELS do slots[#slots + 1] = slot end
    slots[#slots + 1] = SHORTWAVE
    return slots
end

local function saveAudioSettings()
    local data = { volumes = {}, muted = {} }
    for _, slot in ipairs(audioSlots()) do
        data.volumes[tostring(slot)] = volumes[slot] or 1.0
        data.muted[tostring(slot)] = mutedChannels[slot] == true
    end
    SetResourceKvp(KVP_AUDIO, json.encode(data))
end

-- Applied at start: the voice script starts every channel at 100 % otherwise.
local function applyAudioSettings()
    local raw = GetResourceKvpString(KVP_AUDIO)
    if not raw then return end

    local ok, data = pcall(json.decode, raw)
    if not ok or type(data) ~= 'table' then return end

    audioApplied = true

    for _, slot in ipairs(audioSlots()) do
        local key = tostring(slot)
        local volume = tonumber(data.volumes and data.volumes[key])
        if volume then
            volume = math.max(0.0, math.min(1.0, volume))
            volumes[slot] = volume
            bridge:setRadioChannelVolume(slot, volume)
        end
        local muted = data.muted and data.muted[key] == true
        mutedChannels[slot] = muted
        bridge:setRadioChannelMuted(slot, muted)
    end
end

-- ---- animation ----

local function currentPreset()
    return Rules.animation(radioAnimPreset) or Rules.animation(Config.defaultAnimation)
end

local function animationLabel(preset)
    local key = 'animation_' .. tostring(preset.label)
    local text = L(key)
    return text ~= key and text or tostring(preset.label)
end

local function removeRadioProp()
    if radioProp and DoesEntityExist(radioProp) then DeleteEntity(radioProp) end
    radioProp = nil
end

local function attachRadioProp()
    if radioProp and DoesEntityExist(radioProp) then return end

    local cfg = Config.prop
    local model = joaat(cfg.model)
    if not TE.requestModel(model, 2000) then return end

    local ped = PlayerPedId()
    radioProp = CreateObject(model, 0.0, 0.0, 0.0, true, true, false)
    SetEntityAsMissionEntity(radioProp, true, true)
    AttachEntityToEntity(radioProp, ped, GetPedBoneIndex(ped, cfg.bone),
        cfg.position[1], cfg.position[2], cfg.position[3],
        cfg.rotation[1], cfg.rotation[2], cfg.rotation[3],
        true, true, false, true, 1, true)
    SetModelAsNoLongerNeeded(model)
end

local function stopRadioAnimation()
    -- cancels a start still waiting for the animation dictionary, it would start after the end of talking
    animWanted = false
    animToken = animToken + 1

    if radioAnimPlaying then
        local ped = PlayerPedId()
        StopAnimTask(ped, radioAnimPlaying.dict, radioAnimPlaying.anim, 4.0)
        -- with the upper body flag the animation runs as a secondary task; StopAnimTask alone does not end it
        ClearPedSecondaryTask(ped)
        RemoveAnimDict(radioAnimPlaying.dict)
        radioAnimPlaying = nil
    end

    removeRadioProp()
end

local function startRadioAnimation()
    local preset = currentPreset()
    if not preset or not preset.dict then return end

    animWanted = true
    animToken = animToken + 1
    local token = animToken

    if not HasAnimDictLoaded(preset.dict) then
        RequestAnimDict(preset.dict)
        local deadline = GetGameTimer() + 2000
        while not HasAnimDictLoaded(preset.dict) and GetGameTimer() < deadline do
            Wait(10)
            if animToken ~= token or not animWanted then return end
        end
    end

    if animToken ~= token or not animWanted then return end
    if not HasAnimDictLoaded(preset.dict) then return end

    TaskPlayAnim(PlayerPedId(), preset.dict, preset.anim, 3.0, -4.0, -1, preset.flag or 49, 0, false, false, false)
    radioAnimPlaying = { dict = preset.dict, anim = preset.anim }

    if preset.prop then
        attachRadioProp()
        -- attachRadioProp waits for the model; talking may have ended meanwhile
        if animToken ~= token or not animWanted then stopRadioAnimation() end
    end
end

-- The voice script plays no animation of its own here, so every player can have another preset.
AddEventHandler('te_bridge:voice:radioTalking', function(talking, channel)
    talkingChannel = talking and (tonumber(channel) or activeSlot) or nil
    if talking then startRadioAnimation() else stopRadioAnimation() end
    pushState()
end)

RegisterNetEvent('te_radio:animationChanged', function(id)
    if Rules.animation(id) then radioAnimPreset = id end
end)

-- ---- state for the window ----

function pushState()
    local channels = {}
    for slot = 1, CHANNELS do
        channels[#channels + 1] = {
            slot = slot,
            frequency = frequencies[slot],
            color = Rules.colour(slot),
            active = slot == activeSlot,
            volume = volumes[slot] or 1.0,
            muted = mutedChannels[slot] == true,
            talking = slot == talkingChannel and frequencies[slot] ~= nil,
        }
    end

    nui.send({
        action = 'setChannels',
        data = {
            channels = channels,
            powered = radioPowered,
            shortwave = {
                frequency = shortwaveFreq,
                color = Config.shortwaveColour,
                -- not shortwaveSending: the display lights up once the voice script confirmed talking
                sending = talkingChannel == SHORTWAVE,
                enabled = shortwaveEnabled ~= false,
            },
            -- what the voice script can do; the window may grey out what is false
            voice = voiceSupport(),
        },
    })
end

local function resolveName(serverId)
    if nameCache[serverId] then return nameCache[serverId] end

    local player = GetPlayerFromServerId(serverId)
    if player and player ~= -1 then
        local state = Player(serverId).state
        if state and state.radioName then
            nameCache[serverId] = state.radioName
            return state.radioName
        end
    end

    local name = TE.callback.await('getRadioName', serverId)
    nameCache[serverId] = name or ('ID %d'):format(serverId)
    return nameCache[serverId]
end

local function hasRadioItem()
    if not Config.requireItem then return true end
    return TE.callback.await('hasRadio') == true
end

local function setSlotFrequency(slot, frequency)
    if not voiceReady() then
        notify(L('voice_not_ready'), 'error')
        return
    end

    frequency = tostring(frequency or '0')

    if not radioPowered and frequency ~= '0' then
        notify(L('device_off'), 'error')
        return
    end

    if deadZone then
        if frequency ~= '0' then
            notify(L('dead_zone'), 'error')
        elseif heldFrequencies then
            heldFrequencies[slot] = nil
        end
        return
    end

    bridge:setRadioEnabled(true)
    bridge:setRadioChannelFrequency(slot, frequency)
end

-- ---- focus ----

local deviceOpen = false
local layoutMode = false
local focusHeld = false

-- These two are the only places that take or give the focus. Only the own focus is handled; other NUIs stay untouched.
local function openWindow(message)
    focusHeld = true
    nui.open(message, {
        onTimeout = function()
            focusHeld, deviceOpen, layoutMode = false, false, false
        end,
    })
end

local function releaseFocus()
    if not focusHeld then return end
    focusHeld = false
    nui.close()
end

local function closeDeviceExternal()
    SendNUIMessage({ action = 'closeDevice' })
    SendNUIMessage({ action = 'clearSpeakers' })
    local wasOpen = deviceOpen
    deviceOpen = false
    -- in the layout mode that one keeps the focus, else the mouse would stay caught
    if wasOpen and not layoutMode then releaseFocus() end
end

-- Only channels with a frequency: the voice script reports every call, a blind run over all slots would bring
-- one message per empty channel.
local function leaveAllChannels()
    if not voiceReady() then return 0 end
    local left = 0
    for slot = 1, CHANNELS do
        if frequencies[slot] then
            bridge:setRadioChannelFrequency(slot, '0')
            left = left + 1
        end
    end
    if shortwaveFreq then
        bridge:setRadioChannelFrequency(SHORTWAVE, '0')
        left = left + 1
    end
    return left
end

exports('leaveAllChannels', leaveAllChannels)

RegisterNetEvent('te_radio:leaveAll', function()
    leaveAllChannels()
    closeDeviceExternal()
end)

RegisterNetEvent('te_radio:speakerGone', function(serverId)
    nameCache[serverId] = nil
    SendNUIMessage({ action = 'clearPlayerSpeaker', data = serverId })
end)

-- Death leaves every channel (the server would keep the short-wave session of the dead player open otherwise).
CreateThread(function()
    local wasDead = false
    while true do
        Wait(1000)
        local dead = IsPedDeadOrDying(PlayerPedId(), true)
        if dead and not wasDead then
            leaveAllChannels()
            closeDeviceExternal()
            TriggerServerEvent('te_radio:shortwave:stop')
        end
        wasDead = dead
    end
end)

local function setActiveSlot(slot)
    if slot < 1 or slot > CHANNELS then return end
    activeSlot = slot
    if voiceReady() then bridge:selectRadioChannel(slot) end
    pushState()
end

-- The arrow keys only switch between channels with a frequency, so the channel to talk in is never empty.
local function cycleSlot(step)
    local occupied = 0
    for slot = 1, CHANNELS do
        if frequencies[slot] then occupied = occupied + 1 end
    end
    if occupied == 0 then return end
    if occupied == 1 and frequencies[activeSlot] then return end

    local slot = activeSlot
    for _ = 1, CHANNELS do
        slot = slot + step
        if slot < 1 then slot = CHANNELS end
        if slot > CHANNELS then slot = 1 end
        if frequencies[slot] then
            setActiveSlot(slot)
            return
        end
    end
end

-- ---- events of the voice script ----

AddEventHandler('te_bridge:voice:radioFrequency', function(channel, frequency)
    -- leaving brings no "receiving ended"; without this the last speaker would stay in the display
    SendNUIMessage({ action = 'clearChannelSpeakers', data = channel })

    if channel == SHORTWAVE then
        shortwaveFreq = (frequency ~= '0') and frequency or nil
        -- without a frequency on the short-wave channel there is nothing to send
        if shortwaveFreq == nil and shortwaveSending then
            shortwaveSending = false
            shortwaveGuard = 0
        end
        pushState()
        return
    end

    if channel < 1 or channel > CHANNELS then return end

    frequencies[channel] = (frequency ~= '0') and frequency or nil

    -- the voice script creates the channel settings with the frequency; a volume set before does not hold
    if frequencies[channel] then
        if volumes[channel] then bridge:setRadioChannelVolume(channel, volumes[channel]) end
        if mutedChannels[channel] then bridge:setRadioChannelMuted(channel, true) end
    end

    pushState()
end)

AddEventHandler('te_bridge:voice:radioVolume', function(channel, volume)
    if not channel then return end
    volumes[channel] = tonumber(volume) or 1.0
    pushState()
end)

AddEventHandler('te_bridge:voice:radioMuted', function(channel, muted)
    if not channel then return end
    mutedChannels[channel] = muted == true
    pushState()
end)

AddEventHandler('te_bridge:voice:radioChannel', function(channel)
    if channel >= 1 and channel <= CHANNELS then
        activeSlot = channel
        pushState()
    end
end)

AddEventHandler('te_bridge:voice:radioReceiving', function(receiving, channel, playerId)
    if not playerId or not channel then return end

    CreateThread(function()
        local name = resolveName(playerId)
        local color = Rules.colour(channel)
        if not color then return end

        SendNUIMessage({
            action = 'setSpeaker',
            data = {
                id = playerId,
                name = name,
                color = color,
                channel = channel,
                label = (channel == SHORTWAVE) and L('shortwave_short') or tostring(channel),
                talking = receiving == true,
            },
        })
    end)
end)

AddEventHandler('te_bridge:voice:plugin', function(state)
    local linked = state == 'IN_INGAME_CHANNEL'
    nui.send({ action = 'setLink', data = linked })

    if linked and not audioApplied then
        -- switch the radio on first: volume and mute do nothing while it is off. At the start of the
        -- resource the plugin was not connected yet.
        bridge:setRadioEnabled(radioPowered and not deadZone)
        applyAudioSettings()
        pushState()
    end
end)

-- ---- short-wave radio ----

RegisterNetEvent('te_radio:shortwave:join', function(frequency)
    if not voiceReady() then return end
    -- off is off: an incoming short-wave transmission must not switch the radio on behind the player's back
    if not radioPowered then return end
    if deadZone then
        heldShortwave = tostring(frequency)
        return
    end
    bridge:setRadioEnabled(true)
    bridge:setRadioChannelFrequency(SHORTWAVE, tostring(frequency))
end)

RegisterNetEvent('te_radio:shortwave:leave', function()
    if not voiceReady() then return end
    if deadZone then
        heldShortwave = nil
        return
    end
    bridge:setRadioChannelFrequency(SHORTWAVE, '0')
end)

local function stopShortwave()
    shortwaveGuard = 0
    transmitToken = transmitToken + 1

    if shortwaveSending then
        shortwaveSending = false
        if voiceReady() then bridge:setRadioTalking(false, SHORTWAVE) end
        pushState()
    end

    TriggerServerEvent('te_radio:shortwave:stop')
end

RegisterNetEvent('te_radio:shortwave:transmit', function(state)
    if not voiceReady() then return end

    -- every call cancels the one before, so a waiting run below cannot overtake a later end of sending
    transmitToken = transmitToken + 1
    local token = transmitToken

    if state ~= true then
        shortwaveGuard = 0
        -- no clearChannelSpeakers: the group shares one frequency, it would remove another sender still talking.
        -- Leaving the channel clears the display (radioFrequency).
        shortwaveSending = false
        bridge:setRadioTalking(false, SHORTWAVE)
        pushState()
        return
    end

    if deadZone then
        notify(L('dead_zone'), 'error')
        TriggerServerEvent('te_radio:shortwave:stop')
        return
    end

    if not shortwaveSupported() then
        notify(L('shortwave_unsupported'), 'error')
        TriggerServerEvent('te_radio:shortwave:stop')
        return
    end

    -- wait for the frequency first: it is set through the server, talking stops while the channel is still "0"
    local deadline = GetGameTimer() + 1500
    while shortwaveFreq == nil and GetGameTimer() < deadline do
        Wait(0)
        if transmitToken ~= token then return end
    end
    if transmitToken ~= token then return end

    if shortwaveFreq == nil then
        notify(L('shortwave_failed'), 'error')
        TriggerServerEvent('te_radio:shortwave:stop')
        return
    end

    shortwaveSending = true
    bridge:setRadioEnabled(true)
    bridge:setRadioTalking(true, SHORTWAVE)
    pushState()

    -- emergency stop only from here on: before there is nothing to end
    local guardToken = GetGameTimer()
    shortwaveGuard = guardToken

    CreateThread(function()
        Wait(Config.shortwave.maxDuration or 30000)
        if shortwaveGuard == guardToken and shortwaveSending then
            stopShortwave()
            notify(L('shortwave_auto_stopped'), 'info')
        end
    end)
end)

RegisterNetEvent('te_radio:shortwave:denied', function(reason)
    shortwaveGuard = 0
    shortwaveSending = false
    notify(reason or L('shortwave_failed'), 'error')
    pushState()
end)

local function toggleShortwave()
    shortwaveEnabled = not shortwaveEnabled
    if not shortwaveEnabled then stopShortwave() end
    pushState()
end

-- Key only (TE.keybind): the name is never translated, a player's binding stays.
TE.keybind('+teRadioShortwave', {
    description = L('key_shortwave'),
    key = Config.shortwave.key,
    press = function()
        if not shortwaveEnabled or not radioPowered then return end
        if IsPauseMenuActive() then return end
        if shortwaveSending or not hasRadioItem() then return end
        TriggerServerEvent('te_radio:shortwave:start')
    end,
    release = function() stopShortwave() end,
})

TE.command('shortwave', function()
    toggleShortwave()
    notify(shortwaveEnabled and L('shortwave_on') or L('shortwave_off'), shortwaveEnabled and 'success' or 'info')
end)

RegisterNUICallback('toggleShortwave', function(_, cb)
    toggleShortwave()
    cb({ enabled = shortwaveEnabled })
end)

local function keysBlocked()
    return IsPauseMenuActive() or IsWarningMessageActive() or deviceOpen
end

TE.keybind('teRadioNext', {
    description = L('key_next'),
    key = Config.keys.nextChannel,
    press = function()
        if keysBlocked() then return end
        cycleSlot(1)
    end,
})

TE.keybind('teRadioPrev', {
    description = L('key_prev'),
    key = Config.keys.prevChannel,
    press = function()
        if keysBlocked() then return end
        cycleSlot(-1)
    end,
})

-- ---- commands ----

local function joinOrLeave(slot, frequency, select)
    if not frequency or frequency == '' or tonumber(frequency) == 0 then
        setSlotFrequency(slot, '0')
        notify(L('channel_left', slot), 'success')
        return
    end
    frequency = Rules.frequency(frequency)
    if not frequency then
        notify(L('frequency_invalid'), 'error')
        return
    end
    if not hasRadioItem() then
        notify(L('no_item'), 'error')
        return
    end
    if not TE.callback.await('mayUseFrequency', frequency) then
        notify(L('frequency_not_allowed', frequency), 'error')
        return
    end
    setSlotFrequency(slot, frequency)
    if select then setActiveSlot(slot) end
    notify(L('channel_set', slot, frequency), 'success')
end

TE.command('radio', function(_, args)
    local slot = tonumber(args[1])
    local frequency = args[2]

    if not slot then
        local input = bridge:inputDialog(L('dialog_set_channel'), {
            { type = 'number', label = L('field_channel'), min = 1, max = CHANNELS, default = activeSlot, required = true },
            { type = 'input', label = L('field_frequency_leave') },
        })
        if not input then return end
        slot = tonumber(input[1])
        frequency = input[2] and tostring(input[2]) or nil
    end

    if not slot or slot < 1 or slot > CHANNELS then
        notify(L('channel_invalid'), 'error')
        return
    end

    joinOrLeave(slot, frequency, false)
end)

local function blockFrequency(frequency)
    local ok, err = TE.callback.await('blockFrequency', frequency)
    if ok then
        -- on success the second value is the frequency as it was locked
        notify(L('frequency_blocked', err or frequency), 'success')
    else
        notify(err or L('block_failed'), 'error')
    end
end

local function listBlocks()
    local blocks = TE.callback.await('listBlocks')
    if not blocks or #blocks == 0 then
        notify(L('no_blocks'), 'info')
        return
    end
    local lines = {}
    for i = 1, #blocks do
        lines[#lines + 1] = blocks[i].own and L('block_own', blocks[i].frequency) or blocks[i].frequency
    end
    notify(table.concat(lines, '\n'), 'info')
end

-- legacy: older keys of Config.commands (block, unblock, blocks, layout, device, focus); the key is the English name now
TE.command('radioblock', { legacy = Config.commands.block }, function(_, args)
    local frequency = args[1]
    if not frequency then
        local input = bridge:inputDialog(L('dialog_block'), {
            { type = 'input', label = L('field_frequency'), required = true },
        })
        if not input then return end
        frequency = tostring(input[1])
    end
    blockFrequency(frequency)
end)

TE.command('radiounblock', { legacy = Config.commands.unblock }, function(_, args)
    local frequency = args[1]
    if not frequency then
        notify(L('unblock_usage', TE.commandName('radiounblock')), 'error')
        return
    end
    local ok, err = TE.callback.await('unblockFrequency', frequency)
    if ok then
        notify(L('frequency_unblocked', frequency), 'success')
    else
        notify(err or L('unblock_failed'), 'error')
    end
end)

TE.command('radiolist', { legacy = Config.commands.blocks }, listBlocks)

-- The player has a frequency in a slot they may not use (any more): locked by another group, or the job is gone.
RegisterNetEvent('te_radio:leaveFrequency', function(from, to)
    local range = { from = from, to = to }
    if not voiceReady() then return end
    for slot = 1, CHANNELS do
        if frequencies[slot] and Rules.inRange(frequencies[slot], range) then
            local frequency = frequencies[slot]
            bridge:setRadioChannelFrequency(slot, '0')
            notify(L('frequency_removed', frequency), 'error')
        end
        -- kept for the way out of a dead zone
        if heldFrequencies and Rules.inRange(heldFrequencies[slot], range) then heldFrequencies[slot] = nil end
    end
end)

-- ---- layout mode ----

local function openLayout()
    if layoutMode then return end
    -- the device counts as closed; the layout mode goes on with the focus
    deviceOpen = false
    layoutMode = true
    openWindow({ action = 'setLayoutMode', data = true })
    notify(L('layout_hint'), 'info')
end

TE.command('radioui', { legacy = Config.commands.layout }, openLayout)

RegisterNUICallback('openLayout', function(_, cb)
    openLayout()
    cb({})
end)

RegisterNUICallback('layoutDone', function(_, cb)
    layoutMode = false
    releaseFocus()
    cb({})
end)

AddStateBagChangeHandler('radioName', nil, function(bagName, _, value)
    local serverId = tonumber(bagName:match('player:(%d+)'))
    if serverId and value then nameCache[serverId] = value end
end)

local function sendTexts()
    nui.send({ action = 'setLanguage', data = Config.locale })
end

-- Theme of the shared UI (accent, font, corners …): the overlays show without the device, so it goes out at start
-- and on every change. Guarded because older te_bridge versions have no theme yet; the window then keeps the defaults.
local function sendTheme()
    if TE.sendUiTheme then TE.sendUiTheme() end
end

if TE.onUiTheme then TE.onUiTheme(sendTheme) end

AddEventHandler('onClientResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    -- second net: if the stop handler did not get through, the voice script still holds the old channels
    frequencies = {}
    shortwaveFreq = nil
    shortwaveSending = false

    sendTexts()
    sendTheme()
    SendNUIMessage({ action = 'clearSpeakers' })
    pushState()

    CreateThread(function()
        -- After `restart te_bridge` this client may start te_radio before te_bridge (voice exports).
        TE.waitForBridge()
        if voiceReady() then
            leaveAllChannels()
            bridge:selectRadioChannel(activeSlot)
            bridge:setRadioEnabled(radioPowered and not deadZone)
            applyAudioSettings()
        end
    end)

    CreateThread(function()
        local preset = TE.callback.await('getAnimation')
        if preset and Rules.animation(preset) then radioAnimPreset = preset end
    end)
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    stopRadioAnimation()
    -- still in the stop handler: afterwards the own exports are gone and the voice script would keep the channels
    leaveAllChannels()
    releaseFocus()
end)

-- ---- device ----

local opening = false   -- the item check asks the server; a second use meanwhile must not open the window again

local function openDevice()
    if deviceOpen or opening then return end

    opening = true
    local allowed = hasRadioItem()
    opening = false
    if not allowed then
        notify(L('no_item'), 'error')
        return
    end

    deviceOpen = true

    if voiceReady() then
        for slot = 1, CHANNELS do
            -- 0 while the voice script does not know the channel yet; that must not overwrite the stored value
            local volume = bridge:getRadioChannelVolume(slot)
            if type(volume) == 'number' and volume > 0 then volumes[slot] = volume end
            if bridge:isRadioChannelMuted(slot) == true then mutedChannels[slot] = true end
        end
    end

    pushState()
    openWindow({ action = 'openDevice' })
end

-- The radio item: from the server (te_bridge registerUsableItem) or straight from an ox_inventory entry with
-- `client = { event = 'te_radio:useItem' }`.
RegisterNetEvent('te_radio:useItem', openDevice)

RegisterNetEvent('te_radio:openSettings', function()
    openDevice()
    nui.send({ action = 'openPage', data = 'settings' })
end)

TE.command('radiomenu', { legacy = Config.commands.device }, openDevice)

RegisterNUICallback('closeDevice', function(_, cb)
    deviceOpen = false
    releaseFocus()
    cb({})
end)

RegisterNUICallback('setFrequency', function(data, cb)
    local slot = tonumber(data and data.slot)
    local frequency = tostring(data and data.frequency or '0')
    if slot and slot >= 1 and slot <= CHANNELS then
        joinOrLeave(slot, frequency, true)
    end
    cb({})
end)

RegisterNUICallback('blockFrequency', function(data, cb)
    local frequency = tostring(data and data.frequency or '')
    if tonumber(frequency) == nil then
        notify(L('frequency_invalid'), 'error')
    else
        blockFrequency(frequency)
    end
    cb({})
end)

RegisterNUICallback('listBlocks', function(_, cb)
    listBlocks()
    cb({})
end)

RegisterNUICallback('setVolume', function(data, cb)
    local slot = tonumber(data and data.slot)
    local volume = tonumber(data and data.volume)
    if slot and volume and voiceReady() then
        volume = math.max(0.0, math.min(1.0, volume))
        if voiceFeature('volume') == false then
            notify(L('voice_no_volume'), 'error')
            cb({})
            return
        end
        volumes[slot] = volume
        -- one volume for the whole radio: every slot shows it
        if voiceFeature('volume') == 'global' then
            for _, other in ipairs(audioSlots()) do volumes[other] = volume end
        end
        bridge:setRadioChannelVolume(slot, volume)
        saveAudioSettings()
        pushState()
    end
    cb({})
end)

RegisterNUICallback('toggleMute', function(data, cb)
    local slot = tonumber(data and data.slot)
    if slot and voiceReady() then
        if voiceFeature('channelMute') == false then
            notify(L('voice_no_channel_mute'), 'error')
            cb({})
            return
        end
        local state = not (mutedChannels[slot] == true)
        mutedChannels[slot] = state
        bridge:setRadioChannelMuted(slot, state)
        saveAudioSettings()
        pushState()
    end
    cb({})
end)

RegisterNUICallback('powerOff', function(_, cb)
    radioPowered = not radioPowered
    SetResourceKvp(KVP_POWER, radioPowered and 'on' or 'off')

    if radioPowered then
        if not deadZone then bridge:setRadioEnabled(true) end
        notify(L('device_switched_on'), 'success')
    else
        leaveAllChannels()
        bridge:setRadioEnabled(false)
        notify(L('device_switched_off'), 'info')
    end

    pushState()
    cb({ powered = radioPowered })
end)

local function pushProfile()
    local profile = TE.callback.await('getProfile')
    SendNUIMessage({ action = 'setProfile', data = profile or { name = '', presets = {} } })
end

RegisterNUICallback('getProfile', function(_, cb)
    pushProfile()
    cb({})
end)

RegisterNUICallback('selectChannel', function(data, cb)
    local slot = tonumber(data and data.slot)
    if slot and slot >= 1 and slot <= CHANNELS and frequencies[slot] then setActiveSlot(slot) end
    cb({})
end)

RegisterNUICallback('setRadioName', function(data, cb)
    local ok, message = TE.callback.await('setRadioName', data and data.name, data and data.permanent == true)
    notify(message or (ok and L('name_saved') or L('failed')), ok and 'success' or 'error')
    if ok then pushProfile() end
    cb({})
end)

RegisterNUICallback('resetRadioName', function(_, cb)
    local ok, name = TE.callback.await('resetRadioName')
    if ok then
        notify(L('name_reset', tostring(name)), 'success')
        pushProfile()
    else
        notify(L('failed'), 'error')
    end
    cb({})
end)

RegisterNUICallback('savePreset', function(data, cb)
    local ok, result = TE.callback.await('savePreset', data and data.label, tostring(data and data.frequency or ''))
    if ok then
        notify(L('preset_saved'), 'success')
        pushProfile()
    else
        notify(result or L('failed'), 'error')
    end
    cb({})
end)

RegisterNUICallback('deletePreset', function(data, cb)
    local ok, message = TE.callback.await('deletePreset', tostring(data and data.frequency or ''))
    if ok then
        notify(L('preset_deleted'), 'success')
        pushProfile()
    else
        notify(message or L('failed'), 'error')
    end
    cb({})
end)

-- Catches every path that leaves the focus behind: without the device or the layout mode no focus.
CreateThread(function()
    while true do
        Wait(1000)
        if focusHeld and not deviceOpen and not layoutMode then releaseFocus() end
    end
end)

TE.command('radiofocus', { legacy = Config.commands.focus }, function()
    deviceOpen = false
    layoutMode = false
    SendNUIMessage({ action = 'closeDevice' })
    SendNUIMessage({ action = 'setLayoutMode', data = false })
    releaseFocus()
    notify(L('focus_freed'), 'success')
end)

RegisterNUICallback('getAnimations', function(_, cb)
    local list = {}
    for _, preset in ipairs(Config.animations or {}) do
        list[#list + 1] = { id = preset.id, label = animationLabel(preset), active = preset.id == radioAnimPreset }
    end
    SendNUIMessage({ action = 'setAnimations', data = { presets = list } })
    cb({})
end)

RegisterNUICallback('setAnimation', function(data, cb)
    local id = tostring(data and data.preset or '')
    local ok, result = TE.callback.await('setAnimation', id)
    if ok then
        radioAnimPreset = id
        notify(L('animation_set'), 'success')
    else
        notify(result or L('failed'), 'error')
    end
    cb({})
end)

-- ---- dead zones ----
-- Another script sets the state bag `radioDeadZone` of the player (a tunnel, a bunker): no reception there.

local function setDeadZone(state)
    if state == deadZone then return end
    deadZone = state
    if not voiceReady() then return end

    if deadZone then
        heldFrequencies = {}
        for slot = 1, CHANNELS do heldFrequencies[slot] = frequencies[slot] end
        heldShortwave = shortwaveFreq
        if shortwaveSending then stopShortwave() end
        leaveAllChannels()
        bridge:setRadioEnabled(false)
        notify(L('dead_zone'), 'info')
    else
        bridge:setRadioEnabled(radioPowered)
        if radioPowered then
            for slot, frequency in pairs(heldFrequencies or {}) do bridge:setRadioChannelFrequency(slot, frequency) end
            if heldShortwave then bridge:setRadioChannelFrequency(SHORTWAVE, heldShortwave) end
        end
        heldFrequencies, heldShortwave = nil, nil
    end

    pushState()
end

AddStateBagChangeHandler('radioDeadZone', ('player:%d'):format(GetPlayerServerId(PlayerId())), function(_, _, value)
    setDeadZone(value == true)
end)

CreateThread(function()
    Wait(2000)
    TE.waitForBridge()
    if LocalPlayer.state.radioDeadZone == true then setDeadZone(true) end
end)
