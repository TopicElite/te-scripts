-- Cooldowns and distance checks for the events a client triggers.

Security = {}

-- key:src -> GetGameTimer() from which the next call goes through again
local cooldowns = {}

-- key:src -> list of the timestamps in the current window
local windows = {}

--- true when the call goes through. The cooldown starts with this call.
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

local busy = {}

--- Runs fn unless something else already runs under the same key; returns whether it ran. Between the check and the
--- write lie waits (account, database), so two requests in the same moment would otherwise both pay for one step.
function Security.Exclusive(key, fn)
    if busy[key] then return false end

    busy[key] = true
    local ok, err = pcall(fn)
    busy[key] = nil

    if not ok then error(err, 0) end
    return true
end

--- The same for everything bought or changed on one house; tells the player when it is taken.
function Security.OnHouse(src, houseId, fn)
    if Security.Exclusive('house:' .. tostring(houseId), fn) then return true end

    Notify({ target = src, description = Lang.common.house_busy, type = 'error' })
    return false
end

--- Is the player at most max metres away from coords? The position comes from
--- the server, not from the call.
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
