--- Voice display through te_bridge (area voice): events te_bridge:voice:*, start values from getVoiceState.
--- Purely event driven, no tick. `range` counts from 1.

local bridge = exports.te_bridge

local voice = {
    plugin       = 'NOT_CONNECTED',
    range        = 1,
    ranges       = 1,
    meters       = 0,
    talking      = false,
    muted        = false,
    radio        = false,
    radioTalking = false,
    megaphone    = false,
    -- which fields the voice script feeds (te_bridge getVoiceFeatures); the UI can hide the others
    -- plugin: only a voice script with a client plugin (TeamSpeak) reports a connection the player can fix
    supports     = { talking = true, micMuted = true, megaphone = true, range = true, radio = true, plugin = false },
}

--- Without an answer (te_bridge not up yet) the defaults stay; the plugin card stays hidden until it answers.
local function readSupport()
    local ok, features = pcall(function() return bridge:getVoiceFeatures() end)
    if not ok or type(features) ~= 'table' then return end
    local events = type(features.events) == 'table' and features.events or {}
    voice.supports = {
        talking   = events.talking == true,
        micMuted  = events.micMuted == true,
        megaphone = events.megaphone == true,
        range     = events.range == true,
        radio     = features.radioDevice == true or features.teamRadio == true,
        plugin    = features.pluginState == true,
    }
end

-- Radio: frequency per channel; the one of the active channel shows. Leaving is frequency "0".
local frequencies   = {}
local activeChannel = 1
local radioEnabled  = true

local function push()
    local frequency = radioEnabled and frequencies[activeChannel]
    if frequency and frequency ~= '0' and frequency ~= '' then
        voice.radio = frequency
    else
        voice.radio = false
    end

    -- a new table every time (see Hud.set)
    local copy = {}
    for k, v in pairs(voice) do copy[k] = v end
    local supports = {}
    for k, v in pairs(voice.supports) do supports[k] = v end
    copy.supports = supports
    Hud.set('voice', copy)
end

push()

--- Start values. The voice script does not have to run when te_hud starts; the events fill the state as soon as
--- it is there.
local function readAll()
    readSupport()
    local state = bridge:getVoiceState()
    if type(state) ~= 'table' then return end

    voice.plugin    = state.plugin or 'NOT_CONNECTED'
    voice.meters    = state.meters or 0
    voice.range     = state.range or 1
    voice.ranges    = state.ranges or 1
    voice.muted     = state.muted == true
    voice.megaphone = state.megaphone == true
    radioEnabled    = state.radioEnabled == true
    activeChannel   = state.activeChannel or 1
    frequencies[activeChannel] = tostring(state.frequency or '0')
    push()
end

Hud.module({
    id    = 'voice',
    keys  = { 'voice' },
    start = readAll,
})

AddEventHandler('te_bridge:voice:ready', readAll)

AddEventHandler('te_bridge:voice:plugin', function(state)
    voice.plugin = type(state) == 'string' and state or 'NOT_CONNECTED'
    push()
end)

AddEventHandler('te_bridge:voice:range', function(meters, index)
    voice.meters = tonumber(meters) or 0
    voice.range  = tonumber(index) or 1
    if voice.range > voice.ranges then voice.ranges = voice.range end
    push()
end)

AddEventHandler('te_bridge:voice:talking', function(talking)
    voice.talking = talking == true
    push()
end)

AddEventHandler('te_bridge:voice:micMuted', function(muted)
    voice.muted = muted == true
    push()
end)

AddEventHandler('te_bridge:voice:megaphone', function(active)
    voice.megaphone = active == true
    push()
end)

AddEventHandler('te_bridge:voice:radioEnabled', function(enabled)
    radioEnabled = enabled == true
    if not radioEnabled then voice.radioTalking = false end
    push()
end)

AddEventHandler('te_bridge:voice:radioChannel', function(channel)
    activeChannel = tonumber(channel) or 1
    push()
end)

AddEventHandler('te_bridge:voice:radioFrequency', function(channel, frequency)
    frequencies[tonumber(channel) or 1] = tostring(frequency or '0')
    push()
end)

AddEventHandler('te_bridge:voice:radioTalking', function(talking)
    voice.radioTalking = talking == true
    push()
end)

-- te_bridge restarted (and with it the voice provider): reset, the events build the state up again.
AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= 'te_bridge' then return end
    voice.plugin, voice.talking, voice.radioTalking, voice.megaphone = 'NOT_CONNECTED', false, false, false
    frequencies = {}
    push()
end)
