-- Voice of calls through te_bridge's voice area (setPhoneCall, setPhoneSpeaker, setPhoneMuted). Without a
-- voice script the calls ring and connect, but nobody hears anybody.
Voice = {}

local bridge = exports.te_bridge
local groups, memberOf, nextId = {}, {}, 0
local loud = {}

local function link(a, b, state, old)
    if a == b then return end
    bridge:setPhoneCall(a, b, state, old)
end

function Voice.Create(old)
    nextId = nextId + 1
    groups[nextId] = { members = {}, count = 0, old = old == true }
    return nextId
end

function Voice.Join(id, src)
    local g = groups[id]
    if not g or memberOf[src] or g.count >= Config.maxCall then return false end
    local hot = {}
    for other in pairs(g.members) do
        if loud[other] then hot[#hot + 1] = other end
    end
    if #hot > 0 then
        for i = 1, #hot do bridge:setPhoneSpeaker(hot[i], false) end
        Wait(700)
        if groups[id] ~= g or memberOf[src] or g.count >= Config.maxCall then return false end
    end
    for other in pairs(g.members) do link(other, src, true, g.old) end
    for i = 1, #hot do
        local other = hot[i]
        if g.members[other] and loud[other] then bridge:setPhoneSpeaker(other, true) end
    end
    g.members[src] = true
    g.count = g.count + 1
    memberOf[src] = id
    return true
end

function Voice.Leave(src)
    local id = memberOf[src]
    local g = id and groups[id]
    if not g then return false end
    g.members[src] = nil
    g.count = g.count - 1
    memberOf[src] = nil
    loud[src] = nil
    for other in pairs(g.members) do link(other, src, false, g.old) end
    Voice.Mute(src, false)
    Voice.Speaker(src, false)
    if g.count == 0 then groups[id] = nil end
    return true
end

function Voice.Hold(src, state)
    local id = memberOf[src]
    local g = id and groups[id]
    if not g then return false end
    for other in pairs(g.members) do link(other, src, not state, g.old) end
    return true
end

function Voice.Mute(src, state)
    bridge:setPhoneMuted(src, state == true)
end

function Voice.Speaker(src, state)
    loud[src] = state == true and memberOf[src] ~= nil or nil
    bridge:setPhoneSpeaker(src, state == true)
end

AddEventHandler('playerDropped', function()
    Voice.Leave(source)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for src in pairs(memberOf) do Voice.Leave(src) end
end)
