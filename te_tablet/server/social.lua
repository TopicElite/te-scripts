-- Small helpers of the tablet's own apps (rate limit, known picture hosts). The social networks are in te_apps.
Social = {}

local rates = {}

function Social.Rate(src, key, ms)
    local now = GetGameTimer()
    local mine = rates[src]
    if not mine then
        mine = {}
        rates[src] = mine
    end
    if mine[key] and now - mine[key] < ms then return false end
    mine[key] = now
    return true
end

function Social.Hosted(link, video)
    if type(link) ~= 'string' or #link > 500 then return false end
    local host, path = link:match('^https://([%w%.%-]+)(/[^%s"\'<>()\\]*)$')
    if not host then return false end
    host = host:lower()
    local known = false
    for _, allowed in ipairs(Config.PhotoHosts) do
        if host == allowed or host:sub(-(#allowed + 1)) == '.' .. allowed then
            known = true
            break
        end
    end
    if not known then return false end
    local ext = ((path:match('^[^?#]*') or ''):match('%.(%w+)$') or ''):lower()
    if video then return ext == 'mp4' or ext == 'webm' end
    return ext == 'png' or ext == 'jpg' or ext == 'jpeg' or ext == 'webp' or ext == 'gif'
end

AddEventHandler('playerDropped', function()
    rates[source] = nil
end)
