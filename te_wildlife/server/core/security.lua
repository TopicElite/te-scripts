-- Locks and distance checks for the events a client triggers.

Security = {}

-- key:src -> GetGameTimer() from which the next call goes through again
local cooldowns = {}

-- key:src -> list of the times in the running window
local windows = {}

--- true when the call goes through. The lock starts with this call.
function Security.Cooldown(key, ms, src)
    local id = ('%s:%s'):format(key, src or 0)
    local now = GetGameTimer()

    if (cooldowns[id] or 0) > now then return false end

    cooldowns[id] = now + ms
    return true
end

--- At most count calls per windowMs.
function Security.RateLimit(key, count, windowMs, src)
    local id = ('%s:%s'):format(key, src or 0)
    local now = GetGameTimer()
    local kept = {}

    for _, at in ipairs(windows[id] or {}) do
        if now - at < windowMs then kept[#kept + 1] = at end
    end

    if #kept >= count then
        windows[id] = kept
        return false
    end

    kept[#kept + 1] = now
    windows[id] = kept
    return true
end

--- Does the player stand at most max metres away from coords? The position comes
--- from the server, not from the call.
function Security.DistanceCheck(src, coords, max)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return false end

    return #(GetEntityCoords(ped) - vec3(coords.x, coords.y, coords.z)) <= (max or 10.0)
end

AddEventHandler('playerDropped', function()
    local suffix = ':' .. source

    for id in pairs(cooldowns) do
        if id:sub(-#suffix) == suffix then cooldowns[id] = nil end
    end

    for id in pairs(windows) do
        if id:sub(-#suffix) == suffix then windows[id] = nil end
    end
end)
