local streams, watching, said, signals = {}, {}, {}, {}
local MAX_VIEWERS = 15
local SIGNALS_PER_SECOND = 200

-- The relay (TURN server) comes from ConVars: its password does not belong into a file every client downloads.
local turn = PhoneLiveRules.turn(GetConvar('te_phone_turn_urls', ''))
local mode = PhoneLiveRules.mode(Config.live, turn)
-- the camera of the clients offers the mode only when it works
GlobalState:set('tePhoneLive', mode ~= nil, true)

local function connection()
    if mode == 'relay' then
        return {
            iceTransportPolicy = 'relay',
            iceServers = { { urls = turn, username = GetConvar('te_phone_turn_user', ''), credential = GetConvar('te_phone_turn_password', '') } },
        }
    end
    return { iceServers = { { urls = { 'stun:stun.l.google.com:19302' } } } }
end

function LiveAvailable()
    return mode ~= nil
end

exports('LiveAvailable', LiveAvailable)

local function push(target, data)
    TriggerClientEvent('te_phone:client:live', target, data)
end

local function nameOf(src)
    if GetResourceState('te_apps') == 'started' then
        local ok, account = pcall(function() return exports.te_apps:ActiveAccount(src, 'instapic') end)
        if ok and type(account) == 'string' and account ~= '' then return '@' .. account end
    end
    local xPlayer = TE.getPlayer(src)
    return xPlayer and xPlayer.getName() or TE.locale('unknown')
end

local function clean(text, max)
    if type(text) ~= 'string' then return '' end
    text = text:gsub('[%c<>]', ''):gsub('^%s+', ''):gsub('%s+$', '')
    return text:sub(1, max)
end

local function all(id, data)
    local stream = streams[id]
    if not stream then return end
    push(id, data)
    for viewer in pairs(stream.viewers) do push(viewer, data) end
end

local function stop(src)
    local stream = streams[src]
    if not stream then return end
    streams[src] = nil
    for viewer in pairs(stream.viewers) do
        watching[viewer] = nil
        push(viewer, { type = 'ended', id = src })
    end
end

local function leave(src)
    local id = watching[src]
    watching[src] = nil
    local stream = id and streams[id]
    if not stream or not stream.viewers[src] then return end
    stream.viewers[src] = nil
    stream.count = stream.count - 1
    push(id, { type = 'left', viewer = src, count = stream.count })
    for viewer in pairs(stream.viewers) do push(viewer, { type = 'count', count = stream.count }) end
end

local function list()
    local out = {}
    for id, stream in pairs(streams) do
        out[#out + 1] = { id = id, name = stream.name, title = stream.title, count = stream.count }
    end
    table.sort(out, function(a, b) return a.count > b.count end)
    return out
end

exports('LiveList', list)

function Ops.liveList()
    return list()
end

function Ops.liveStart(src, args)
    if not mode then return { ok = false, why = 'off' } end
    if not streams[src] then
        leave(src)
        streams[src] = { name = nameOf(src), title = clean(args.title, 60), viewers = {}, count = 0 }
    end
    return { ok = true, name = streams[src].name, connection = connection() }
end

function Ops.liveStop(src)
    stop(src)
    return true
end

function Ops.liveJoin(src, args)
    local id = math.floor(tonumber(args.id) or 0)
    local stream = streams[id]
    if not stream or id == src then return { ok = false, why = 'gone' } end
    local answer = { ok = true, name = stream.name, title = stream.title, connection = connection() }
    if stream.viewers[src] then
        answer.count = stream.count
        return answer
    end
    if stream.count >= MAX_VIEWERS then return { ok = false, why = 'full' } end
    leave(src)
    stream.viewers[src] = true
    stream.count = stream.count + 1
    watching[src] = id
    push(id, { type = 'viewer', viewer = src, count = stream.count })
    for viewer in pairs(stream.viewers) do
        if viewer ~= src then push(viewer, { type = 'count', count = stream.count }) end
    end
    answer.count = stream.count
    return answer
end

function Ops.liveLeave(src)
    leave(src)
    return true
end

function Ops.liveSignal(src, args)
    local to = math.floor(tonumber(args.to) or 0)
    local paired = (streams[src] and streams[src].viewers[to]) or (watching[src] == to and streams[to] ~= nil)
    if not paired then return false end
    local now = GetGameTimer()
    local state = signals[src]
    if not state or now - state.at > 1000 then
        state = { at = now, count = 0 }
        signals[src] = state
    end
    state.count = state.count + 1
    local data = state.count <= SIGNALS_PER_SECOND and PhoneLiveRules.signal(mode, args.data) or nil
    if not data then return false end
    push(to, { type = 'signal', from = src, data = data })
    return true
end

local function mine(src)
    return streams[src] and src or watching[src]
end

function Ops.liveSay(src, args)
    local id = mine(src)
    local text = clean(args.text, 120)
    if not id or not streams[id] or text == '' then return false end
    local now = GetGameTimer()
    if (said[src] or 0) + 1000 > now then return false end
    said[src] = now
    all(id, { type = 'say', who = nameOf(src), text = text })
    return true
end

function Ops.liveHeart(src)
    local id = mine(src)
    if not id or not streams[id] then return false end
    local now = GetGameTimer()
    if (said[src] or 0) + 400 > now then return false end
    said[src] = now
    all(id, { type = 'heart' })
    return true
end

AddEventHandler('playerDropped', function()
    local src = source
    stop(src)
    leave(src)
    said[src] = nil
    signals[src] = nil
end)
