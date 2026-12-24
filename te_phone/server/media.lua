-- Photos, videos and voice memos go straight from the game to a media host; the server only hands out a
-- one-time upload address. Built in: Fivemanage (presigned URLs), asked through te_bridge (target "fivemanage"
-- of its setting `external`). te_bridge reads the API key from a server ConVar, it never reaches the clients:
--   set te_phone_media_key "<key>"  (FIVEMANAGE_MEDIA_API_KEY works as well).
local HOSTS = Config.media.hosts or {}
local MAX_PHOTOS = tonumber(Config.media.maxPhotos) or 2000
local asked = {}

local function presigned(kind)
    local p = promise.new()
    exports.te_bridge:externalRequest('fivemanage', { path = 'api/v3/file/presigned-url?fileType=' .. kind }, function(status, body)
        local ok, data = pcall(json.decode, body or '')
        local inner = ok and type(data) == 'table' and (type(data.data) == 'table' and data.data or data) or {}
        local url = inner.presignedUrl or inner.url
        p:resolve(status == 200 and type(url) == 'string' and url:match('^https://') and url or nil)
    end)
    return Citizen.Await(p)
end

function MediaHosted(link, exts)
    if type(link) ~= 'string' or #link > 500 then return false end
    local host, path = link:match('^https://([%w%.%-]+)(/[^%s"\'<>()\\]*)$')
    if not host then return false end
    host = host:lower()
    local known = false
    for _, allowed in ipairs(HOSTS) do
        if host == allowed or host:sub(-(#allowed + 1)) == '.' .. allowed then
            known = true
            break
        end
    end
    if not known then return false end
    local ext = ((path:match('^[^?#]*') or ''):match('%.(%w+)$') or ''):lower()
    return exts == nil or exts[ext] == true
end

--- Pictures a player may send to others: on a host of the setting, or one of the own photos (an import can hold
--- other hosts). Everybody who sees a picture contacts its host.
function MediaPictures(number, list, max)
    local out, check = {}, {}
    if type(list) ~= 'table' then return out end
    for i = 1, math.min(#list, max) do
        local link = list[i]
        if type(link) == 'string' and #link <= 300 and link:match('^https://[%w%-%.]+/[%w%-%._~/%%]+$') then
            out[#out + 1] = link
            if not MediaHosted(link) then check[#check + 1] = link end
        end
    end
    if #check == 0 then return out end
    local own = {}
    for _, row in ipairs(MySQL.query.await('SELECT DISTINCT link FROM te_phone_photos WHERE phone_number = ? AND is_video = 0 AND link IN (?)', { number, check }) or {}) do
        own[row.link] = true
    end
    local allowed = {}
    for i = 1, #out do
        if MediaHosted(out[i]) or own[out[i]] then allowed[#allowed + 1] = out[i] end
    end
    return allowed
end

Ops = Ops or {}

function Ops.photoList(src)
    local row = Devices.Of(src)
    if not row then return {} end
    return MySQL.query.await('SELECT id, link FROM te_phone_photos WHERE phone_number = ? AND is_video = 0 ORDER BY id DESC LIMIT 60', { row.number }) or {}
end

TE.callback.register('mediaUrl', function(src, kind)
    if not Devices.Of(src) then return nil end
    local now = GetGameTimer()
    if (asked[src] or 0) + 900 > now then return nil end
    asked[src] = now
    return presigned((kind == 'audio' or kind == 'video') and kind or 'image')
end)

TE.callback.register('photoSave', function(src, link, selfie, video)
    local row = Devices.Of(src)
    video = video == true
    if not row or not MediaHosted(link, video and { webm = true, mp4 = true } or { jpg = true, jpeg = true, png = true, webp = true }) then return false end
    if (MySQL.scalar.await('SELECT COUNT(*) FROM te_phone_photos WHERE phone_number = ?', { row.number }) or 0) >= MAX_PHOTOS then return false end
    return MySQL.insert.await('INSERT INTO te_phone_photos (phone_number, link, is_video, metadata) VALUES (?, ?, ?, ?)', { row.number, link, video and 1 or 0, selfie == true and 'selfie' or 'photo' }) or false
end)

AddEventHandler('playerDropped', function()
    asked[source] = nil
end)
