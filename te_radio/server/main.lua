-- Server side of te_radio: which ranges a player may use (by the group of their job), locked frequencies,
-- short-wave radio, radio profiles. The voice script is only reached through te_bridge (area voice).

local bridge = exports.te_bridge
local L = TE.locale

local MAX_NAME = 30
local MAX_PRESET_LABEL = 20
local MAX_PRESETS = 8
local ITEM_CHECK_MS = 5000

local grantedRanges = {}   -- [src] = { [key] = range }
local tempBlocks = {}      -- [frequency] = { group, owner }
local tuned = {}           -- [src] = { [channel] = frequency }: who has a channel, for the item check

-- Short-wave radio per group instead of per sender: on one frequency the voice script mixes several speakers.
--   shortwaveSessions[group] = { frequency, listeners = { [pid] = count } }
--   shortwaveSender[src]     = { group, listeners = { pid, … } }
-- `count` says how many running transmissions hold a listener: they leave with the last of them.
local shortwaveSessions = {}
local shortwaveSender = {}
local shortwaveFreqOfGroup = {}

do
    local names = {}
    for _, group in ipairs(Config.groups or {}) do names[#names + 1] = group.name end
    -- sorted, so a group keeps its frequency across restarts
    table.sort(names)

    local base = math.floor(tonumber(Config.shortwavePool.from) or 2000)
    local limit = math.floor(tonumber(Config.shortwavePool.to) or 2999)

    for i = 1, #names do
        local value = base + i
        if value > limit then
            print(('^3[te_radio] short-wave pool too small, no frequency for: %s^0'):format(names[i]))
        else
            shortwaveFreqOfGroup[names[i]] = ('%d.0'):format(value)
        end
    end
end

local function voiceReady()
    local ok, provider = pcall(function() return bridge:getIntegration('voice') end)
    return ok and provider ~= nil
end

local function notify(src, text, kind)
    TE.notify(src, text, kind or 'info', L('title'))
end

local function secureBaseRanges()
    bridge:setRadioRangeSecured(true, Config.securedRange.from, Config.securedRange.to)
    bridge:setRadioRangeSecured(true, Config.shortwavePool.from, Config.shortwavePool.to)
end

local function rangeKey(range)
    return ('%s|%s'):format(range.from, range.to)
end

local function revokeRanges(src)
    local ranges = grantedRanges[src]
    if not ranges then return end
    for _, range in pairs(ranges) do
        bridge:setRadioRangePermitted(src, false, range.from, range.to)
    end
    grantedRanges[src] = nil
end

local function jobOf(src)
    local job = bridge:getJob(src)
    return job and job.name or nil
end

local function groupOf(src)
    return Rules.groupOfJob(jobOf(src))
end

local function hasRadio(src)
    if not Config.requireItem then return true end
    return (tonumber(bridge:getItemCount(src, Config.itemName)) or 0) > 0
end

local function membersOfGroup(group)
    local result = {}
    if not group then return result end
    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        if pid and groupOf(pid) == group then result[#result + 1] = pid end
    end
    return result
end

local function desiredRanges(src)
    local desired = {}
    local groupName = groupOf(src)
    if not groupName then return desired end

    local group = Rules.group(groupName)
    for _, range in ipairs(group and group.frequencies or {}) do
        desired[rangeKey(range)] = range
    end

    for frequency, block in pairs(tempBlocks) do
        if block.group == groupName then
            local range = { from = frequency, to = frequency }
            desired[rangeKey(range)] = range
        end
    end

    -- The short-wave frequency belongs to the group for good. Granting it per transmission raced with the
    -- channel request of the client and the voice script refused the channel ("too well secured").
    local shortwave = Rules.canUseShortwave(groupName) and shortwaveFreqOfGroup[groupName]
    if shortwave then
        local range = { from = shortwave, to = shortwave }
        desired[rangeKey(range)] = range
    end

    return desired
end

local function inAny(frequency, ranges)
    for _, range in pairs(ranges) do
        if Rules.inRange(frequency, range) then return true end
    end
    return false
end

--- May the player be on this frequency? Open ones are for everybody, secured and locked ones for the group, or for whom
--- another script has let in through te_bridge (the team radio of a match). Not every voice script checks this itself.
local function mayUse(src, frequency)
    local secured = inAny(frequency, { Config.securedRange, Config.shortwavePool })
        or tempBlocks[Rules.frequency(frequency) or ''] ~= nil
    if not secured or inAny(frequency, desiredRanges(src)) then return true end

    local permitted = bridge:getRadioPermittedRanges(src)
    return type(permitted) == 'table' and inAny(frequency, permitted)
end

-- Only the difference: a blind revoke + grant takes the permit away for a moment and the voice script drops the
-- player from the secured frequency in that gap (the channel stays in the window, nothing arrives any more).
local function applyPermissions(src)
    local desired = desiredRanges(src)
    local current = grantedRanges[src] or {}

    for key, range in pairs(current) do
        if not desired[key] then
            bridge:setRadioRangePermitted(src, false, range.from, range.to)
            current[key] = nil
            -- a lifted lock leaves the frequency open to everybody, a lost job does not
            if not mayUse(src, range.from) then
                TriggerClientEvent('te_radio:leaveFrequency', src, range.from, range.to)
            end
        end
    end

    for key, range in pairs(desired) do
        if not current[key] then
            bridge:setRadioRangePermitted(src, true, range.from, range.to)
            current[key] = range
        end
    end

    grantedRanges[src] = current
end

-- A listener leaves the short-wave radio of the group once no running transmission holds them; otherwise the
-- end of one transmission would cut off another one still running.
local function releaseShortwaveListener(session, pid)
    local count = session.listeners[pid]
    if not count then return end
    count = count - 1
    if count > 0 then
        session.listeners[pid] = count
        return
    end
    session.listeners[pid] = nil
    TriggerClientEvent('te_radio:shortwave:leave', pid)
end

local function endShortwave(src, informSender)
    local entry = shortwaveSender[src]
    if not entry then return end
    shortwaveSender[src] = nil

    if informSender then TriggerClientEvent('te_radio:shortwave:transmit', src, false) end

    local session = shortwaveSessions[entry.group]
    if not session then return end

    for i = 1, #entry.listeners do releaseShortwaveListener(session, entry.listeners[i]) end

    -- every sender is their own listener: an empty list means nobody of the group sends any more
    if next(session.listeners) == nil then shortwaveSessions[entry.group] = nil end
end

-- Takes a player out of the short-wave radio completely (disconnect, death, forceLeave).
local function dropShortwaveListener(pid)
    for group, session in pairs(shortwaveSessions) do
        if session.listeners[pid] then
            session.listeners[pid] = nil
            if next(session.listeners) == nil then shortwaveSessions[group] = nil end
        end
    end
end

-- ---- profiles ----

local function identifierOf(src)
    return bridge:getCharacterId(src)
end

local function loadProfile(src)
    local identifier = identifierOf(src)
    if not identifier or not Schema.await() then return nil end
    return MySQL.single.await('SELECT radio_name, presets, animation FROM te_radio_profiles WHERE identifier = ? LIMIT 1',
        { identifier }) or {}
end

local function saveProfile(src, column, value)
    local identifier = identifierOf(src)
    if not identifier or not Schema.await() then return false end
    -- the column comes from this file only, never from a client
    MySQL.query.await(([[
        INSERT INTO te_radio_profiles (identifier, %s) VALUES (?, ?)
        ON DUPLICATE KEY UPDATE %s = VALUES(%s)
    ]]):format(column, column, column), { identifier, value })
    return true
end

-- The radio name is in the state bag `radioName` (other scripts may set it as well); the profile is the stored
-- one, the character name the fallback.
local function loadRadioName(src)
    local state = Player(src).state
    if state and state.radioName and state.radioName ~= '' then return end
    local profile = loadProfile(src)
    local name = profile and profile.radio_name
    if not name or name == '' then name = bridge:getCharacterName(src) end
    if name then Player(src).state:set('radioName', name, true) end
end

local function nameOf(src)
    local state = Player(src).state
    if state and state.radioName and state.radioName ~= '' then return state.radioName end
    return GetPlayerName(src) or ('ID %d'):format(src)
end

local function loadPresets(src)
    local profile = loadProfile(src)
    local raw = profile and profile.presets
    if not raw or raw == '' then return {} end
    local ok, decoded = pcall(json.decode, raw)
    if not ok or type(decoded) ~= 'table' then return {} end
    -- entries saved before frequencies had one form
    for _, preset in ipairs(decoded) do preset.frequency = Rules.frequency(preset.frequency) or preset.frequency end
    return decoded
end

local function loadAnimation(src)
    local profile = loadProfile(src)
    local id = profile and profile.animation
    if id and Rules.animation(id) then return id end
    return Config.defaultAnimation
end

-- ---- start, players ----

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    Wait(2000)
    if not voiceReady() then
        print('^3[te_radio] no voice script with a radio device (te_bridge area voice); the radio stays silent^0')
    end
    local ok, features = pcall(function() return bridge:getVoiceFeatures() end)
    if ok and type(features) == 'table' and features.provider then
        if features.secureRanges == false then
            print(('[te_radio] %s cannot lock frequencies: secured channels are only checked when joining through te_radio')
                :format(features.provider))
        end
        if features.channels and features.channels < 2 then
            print(('[te_radio] %s connects one radio channel at a time: only the selected channel is heard, no short-wave radio')
                :format(features.provider))
        end
    end
    secureBaseRanges()

    -- grantedRanges is empty after a restart, the permits in the short-wave pool are not: take them back from the
    -- real list. The secured range stays: every revoke makes the voice script check all channels of the player.
    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        for _, range in ipairs(pid and bridge:getRadioPermittedRanges(pid) or {}) do
            if Rules.inRange(range.from, Config.shortwavePool) then
                bridge:setRadioRangePermitted(pid, false, range.from, range.to)
            end
        end
    end

    shortwaveSessions = {}
    shortwaveSender = {}

    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        if pid then
            applyPermissions(pid)
            loadRadioName(pid)
            TriggerClientEvent('te_radio:leaveAll', pid)
        end
    end
end)

AddEventHandler('te_bridge:characterLoaded', function(src)
    applyPermissions(src)
    loadRadioName(src)
    -- the client asks for its animation before the character is chosen and only gets the default then
    TriggerClientEvent('te_radio:animationChanged', src, loadAnimation(src))
end)

AddEventHandler('te_bridge:jobChanged', function(src)
    applyPermissions(src)
end)

AddEventHandler('playerDropped', function()
    local src = source
    -- the voice script reports no end of talking when someone leaves while sending
    TriggerClientEvent('te_radio:speakerGone', -1, src)
    revokeRanges(src)
    endShortwave(src, false)
    dropShortwaveListener(src)
    tuned[src] = nil
    for _, block in pairs(tempBlocks) do
        if block.owner == src then block.owner = nil end
    end
end)

local function forceLeave(src)
    src = tonumber(src)
    if not src then return end
    TriggerClientEvent('te_radio:leaveAll', src)
    endShortwave(src, true)
    -- leaveAll clears the short-wave channel on the client already; the count has to follow
    dropShortwaveListener(src)
end

exports('forceLeave', forceLeave)

RegisterNetEvent('te_radio:forceLeave', function()
    forceLeave(source)
end)

-- Locks end with the resource: the voice script keeps them, and after a restart nobody would be left to lift them.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for frequency in pairs(tempBlocks) do
        bridge:setRadioRangeSecured(false, frequency, frequency)
        for src in pairs(grantedRanges) do bridge:setRadioRangePermitted(src, false, frequency, frequency) end
    end
end)

AddEventHandler('te_bridge:voice:radioFrequency', function(src, channel, frequency)
    src, channel = tonumber(src), tonumber(channel)
    if not src or not channel then return end
    if frequency ~= '0' and not mayUse(src, frequency) then
        return TriggerClientEvent('te_radio:leaveFrequency', src, frequency, frequency)
    end
    tuned[src] = tuned[src] or {}
    -- the end of talking can be missing when a frequency is left as well
    if frequency == '0' then
        tuned[src][channel] = nil
        if next(tuned[src]) == nil then tuned[src] = nil end
        TriggerClientEvent('te_radio:speakerGone', -1, src)
    else
        tuned[src][channel] = Rules.frequency(frequency) or frequency
    end
end)

-- Without the radio item no channel: whoever lost it leaves every channel.
CreateThread(function()
    while true do
        Wait(ITEM_CHECK_MS)
        if Config.requireItem then
            for src in pairs(tuned) do
                if GetPlayerPing(src) > 0 and not hasRadio(src) then
                    forceLeave(src)
                    tuned[src] = nil
                    notify(src, L('no_item_left'), 'error')
                end
            end
        end
    end
end)

-- Using the radio item, whatever the inventory: the framework runs the callback. ox_inventory does that only for an
-- entry without a client event of its own; with `client.event = 'te_radio:useItem'` it triggers the event itself and
-- never gets here, so the radio opens once either way.
CreateThread(function()
    local item = Config.itemName
    if type(item) ~= 'string' or item == '' then return end
    local taken = bridge:registerUsableItem(item, function(src)
        TriggerClientEvent('te_radio:useItem', src)
    end)
    if not taken then
        print(('^3[te_radio] the item %s could not be made usable, open the radio with /radiomenu^0'):format(item))
    end
end)

-- ---- callbacks ----

local lastWrite = {}   -- [src] = GetGameTimer() of the last change that goes to the database
AddEventHandler('playerDropped', function() lastWrite[source] = nil end)

--- A click takes longer than this; it only stops a flood of writes.
local function tooFast(src)
    local now = GetGameTimer()
    if lastWrite[src] and now - lastWrite[src] < 300 then return true end
    lastWrite[src] = now
    return false
end

--- Everybody outside the group leaves a frequency that has just been locked. te_bridge or the voice script takes them
--- out as well where it can (docs/bridge-api.md, voice); this also empties the slots that are not connected right now.
local function clearFrequency(group, frequency)
    for _, id in ipairs(GetPlayers()) do
        local pid = tonumber(id)
        if pid and groupOf(pid) ~= group then TriggerClientEvent('te_radio:leaveFrequency', pid, frequency, frequency) end
    end
end

TE.callback.register('hasRadio', function(src)
    return hasRadio(src)
end)

TE.callback.register('getRadioName', function(_, target)
    target = tonumber(target)
    if not target then return nil end
    return nameOf(target)
end)

TE.callback.register('mayUseFrequency', function(src, frequency)
    frequency = Rules.frequency(frequency)
    return frequency ~= nil and mayUse(src, frequency)
end)

TE.callback.register('blockFrequency', function(src, frequency)
    if not Config.tempBlock.enabled then return false, L('block_disabled') end
    if not voiceReady() then return false, L('voice_not_ready') end

    frequency = Rules.frequency(frequency)
    if not frequency then return false, L('frequency_invalid') end
    if Rules.inRange(frequency, Config.securedRange) or Rules.inRange(frequency, Config.shortwavePool) then
        return false, L('frequency_fixed')
    end
    if tempBlocks[frequency] then return false, L('frequency_already_blocked') end

    local group = groupOf(src)
    if not group then return false, L('no_faction') end
    if not Rules.mayBlock(jobOf(src)) then return false, L('not_allowed') end

    local count = 0
    for _, block in pairs(tempBlocks) do
        if block.group == group then count = count + 1 end
    end
    if count >= Config.tempBlock.maxPerGroup then
        return false, L('block_limit', Config.tempBlock.maxPerGroup)
    end

    tempBlocks[frequency] = { group = group, owner = src }

    -- the permits first: with the lock everybody without one is taken out of the frequency
    for _, pid in ipairs(membersOfGroup(group)) do applyPermissions(pid) end
    bridge:setRadioRangeSecured(true, frequency, frequency)
    clearFrequency(group, frequency)
    return true, frequency
end)

TE.callback.register('unblockFrequency', function(src, frequency)
    frequency = Rules.frequency(frequency)
    local block = frequency and tempBlocks[frequency]
    if not block then return false, L('frequency_not_blocked') end
    if block.group ~= groupOf(src) then return false, L('block_other_faction') end

    bridge:setRadioRangeSecured(false, frequency, frequency)
    tempBlocks[frequency] = nil

    -- without this the members would keep the single permit for good
    for _, pid in ipairs(membersOfGroup(block.group)) do applyPermissions(pid) end
    return true
end)

TE.callback.register('listBlocks', function(src)
    local group = groupOf(src)
    local result = {}
    for frequency, block in pairs(tempBlocks) do
        result[#result + 1] = { frequency = frequency, own = block.group == group }
    end
    return result
end)

TE.callback.register('getProfile', function(src)
    return { name = nameOf(src), presets = loadPresets(src) }
end)

TE.callback.register('setRadioName', function(src, name, permanent)
    if type(name) ~= 'string' then return false, L('name_invalid') end
    -- control characters and the colour codes of the game have no place in a name everybody sees
    name = name:gsub('[%c~<>]', ''):gsub('^%s*(.-)%s*$', '%1')
    if name == '' then return false, L('name_invalid') end
    if #name > MAX_NAME then return false, L('name_too_long', MAX_NAME) end

    if tooFast(src) then return false, L('too_fast') end

    Player(src).state:set('radioName', name, true)
    if not permanent then return true, L('name_set_temporary') end
    if not saveProfile(src, 'radio_name', name) then return false, L('player_not_found') end
    return true, L('name_saved')
end)

TE.callback.register('resetRadioName', function(src)
    local fallback = bridge:getCharacterName(src)
    if not fallback then return false end
    Player(src).state:set('radioName', fallback, true)
    saveProfile(src, 'radio_name', nil)
    return true, fallback
end)

TE.callback.register('savePreset', function(src, label, frequency)
    if type(label) ~= 'string' or type(frequency) ~= 'string' then return false, L('input_invalid') end
    label = label:gsub('^%s*(.-)%s*$', '%1')
    if label == '' then return false, L('preset_name_missing') end
    if #label > MAX_PRESET_LABEL then return false, L('preset_name_too_long', MAX_PRESET_LABEL) end
    frequency = Rules.frequency(frequency)
    if not frequency then return false, L('frequency_invalid') end
    if tooFast(src) then return false, L('too_fast') end

    local presets = loadPresets(src)
    for i = 1, #presets do
        if presets[i].frequency == frequency then
            presets[i].label = label
            if not saveProfile(src, 'presets', json.encode(presets)) then return false, L('player_not_found') end
            return true, presets
        end
    end

    if #presets >= MAX_PRESETS then return false, L('preset_limit', MAX_PRESETS) end
    presets[#presets + 1] = { label = label, frequency = frequency }
    if not saveProfile(src, 'presets', json.encode(presets)) then return false, L('player_not_found') end
    return true, presets
end)

TE.callback.register('deletePreset', function(src, frequency)
    if tooFast(src) then return false, L('too_fast') end
    frequency = Rules.frequency(frequency) or frequency

    local presets = loadPresets(src)
    for i = #presets, 1, -1 do
        if presets[i].frequency == frequency then table.remove(presets, i) end
    end
    if not saveProfile(src, 'presets', json.encode(presets)) then return false, L('player_not_found') end
    return true, presets
end)

TE.callback.register('getAnimation', function(src)
    return loadAnimation(src)
end)

local function setAnimation(src, id)
    id = tostring(id or '')
    if not Rules.animation(id) then return false, L('animation_unknown') end
    if tooFast(src) then return false, L('too_fast') end
    if not saveProfile(src, 'animation', id) then return false, L('player_not_found') end
    TriggerClientEvent('te_radio:animationChanged', src, id)
    return true, id
end

TE.callback.register('setAnimation', setAnimation)

-- For radial menus and other scripts: switch the radio animation of the calling player.
RegisterNetEvent('te_radio:setAnimationPreset', function(id)
    local src = source
    local ok = setAnimation(src, id)
    if ok then notify(src, L('animation_set'), 'success') end
end)

-- ---- short-wave radio ----

local function denyShortwave(src, key)
    TriggerClientEvent('te_radio:shortwave:denied', src, L(key))
end

RegisterNetEvent('te_radio:shortwave:start', function()
    local src = source
    if shortwaveSender[src] then return end

    if not voiceReady() then return denyShortwave(src, 'voice_not_ready') end

    local group = groupOf(src)
    if not group then return denyShortwave(src, 'shortwave_no_faction') end
    if not Rules.canUseShortwave(group) then return denyShortwave(src, 'shortwave_not_for_faction') end

    local frequency = shortwaveFreqOfGroup[group]
    if not frequency then return denyShortwave(src, 'shortwave_no_frequency') end
    if not hasRadio(src) then return denyShortwave(src, 'no_item') end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return denyShortwave(src, 'shortwave_failed') end

    -- the permit comes from applyPermissions and stays; here it is only decided who gets the transmission
    local origin = GetEntityCoords(ped)
    local listeners = {}
    local includesSender = false

    for _, pid in ipairs(membersOfGroup(group)) do
        local targetPed = GetPlayerPed(pid)
        -- no radio, no reception: the same rule as for the sender
        if targetPed and targetPed ~= 0 and hasRadio(pid) then
            if #(GetEntityCoords(targetPed) - origin) <= Config.shortwave.radius then
                listeners[#listeners + 1] = pid
                if pid == src then includesSender = true end
            end
        end
    end

    -- the sender has to be in the channel, else talking on the short-wave channel goes nowhere
    if not includesSender then listeners[#listeners + 1] = src end

    local session = shortwaveSessions[group]
    if not session then
        session = { frequency = frequency, listeners = {} }
        shortwaveSessions[group] = session
    end

    shortwaveSender[src] = { group = group, listeners = listeners }

    for i = 1, #listeners do
        local pid = listeners[i]
        local count = (session.listeners[pid] or 0) + 1
        session.listeners[pid] = count
        -- join only once: a second frequency change on the same channel resets it and cuts a running transmission
        if count == 1 then TriggerClientEvent('te_radio:shortwave:join', pid, frequency) end
    end

    TriggerClientEvent('te_radio:shortwave:transmit', src, true)
end)

RegisterNetEvent('te_radio:shortwave:stop', function()
    endShortwave(source, true)
end)
