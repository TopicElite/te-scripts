-- Live streams of the camera: whether they are possible and what players may send each other to connect. The picture
-- goes from player to player (WebRTC), so without a relay both sides learn the other one's IP address. Pure Lua, tested in
-- src/test/lua/te_phone_guards_test.lua.

PhoneLiveRules = {}

local MAX_CANDIDATE, MAX_SDP = 1000, 20000

--- setting = live of the config, turn = addresses of the relay. → 'relay' | 'direct' | nil (no live streams)
function PhoneLiveRules.mode(setting, turn)
    setting = type(setting) == 'table' and setting or {}
    if setting.enabled == false then return nil end
    if type(turn) == 'table' and #turn > 0 then return 'relay' end
    return setting.direct == true and 'direct' or nil
end

--- Relay addresses from a ConVar, separated by spaces or commas; only turn: and turns:.
function PhoneLiveRules.turn(text)
    local out = {}
    for url in tostring(text or ''):gmatch('[^%s,]+') do
        if url:match('^turns?:[%w%.%-%[%]:]+') then out[#out + 1] = url end
    end
    return out
end

local function relayCandidate(text)
    if not (' ' .. text .. ' '):lower():find(' typ relay ', 1, true) then return nil end
    -- the related address of a relay candidate is the player's own one
    return (text:gsub('raddr%s+%S+', 'raddr 0.0.0.0'):gsub('rport%s+%S+', 'rport 0'))
end

local function relayDescription(text)
    local out = {}
    for line in text:gmatch('[^\r\n]+') do
        if line:match('^a=candidate:') then
            line = relayCandidate(line)
        elseif line:match('^c=') then
            line = 'c=IN IP4 0.0.0.0'
        elseif line:match('^a=rtcp:') then
            line = 'a=rtcp:9 IN IP4 0.0.0.0'
        end
        if line then out[#out + 1] = line end
    end
    return table.concat(out, '\r\n') .. '\r\n'
end

--- What of a message to the other side is passed on: { sdp = { type, sdp } } or { ice = { candidate, … } }; nil = nothing.
--- In relay mode addresses of the players themselves are taken out, whatever the sender's page did.
function PhoneLiveRules.signal(mode, data)
    if not mode or type(data) ~= 'table' then return nil end
    if type(data.sdp) == 'table' then
        local kind, text = data.sdp.type, data.sdp.sdp
        if (kind ~= 'offer' and kind ~= 'answer') or type(text) ~= 'string' or #text > MAX_SDP then return nil end
        return { sdp = { type = kind, sdp = mode == 'relay' and relayDescription(text) or text } }
    end
    if type(data.ice) ~= 'table' then return nil end
    local ice = data.ice
    local text = ice.candidate
    if type(text) ~= 'string' or #text > MAX_CANDIDATE then return nil end
    -- an empty candidate says that there are no more
    if text ~= '' and mode == 'relay' then text = relayCandidate(text) end
    if not text then return nil end
    return { ice = {
        candidate = text,
        sdpMid = type(ice.sdpMid) == 'string' and ice.sdpMid:sub(1, 32) or nil,
        sdpMLineIndex = math.tointeger(tonumber(ice.sdpMLineIndex)),
        usernameFragment = type(ice.usernameFragment) == 'string' and ice.usernameFragment:sub(1, 256) or nil,
    } }
end
