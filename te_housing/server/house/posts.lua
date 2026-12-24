-- Mailbox. Anyone may leave a note or a document, a warrant only the authorities -
-- and nobody at their own house.

local POST_TYPES = { note = true, warrant = true, document = true }
local MAX_MESSAGE = 1000
local MAX_TITLE = 120
-- One row and one page hold the whole mailbox.
local MAX_POSTS = 50

local function trim(value, limit)
    if type(value) ~= 'string' then return nil end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    if value == '' then return nil end
    return value:sub(1, limit)
end

--- Only web addresses: the window opens the link on the computer of the resident.
local function webLink(value)
    local link = trim(value, 512)
    return link and link:match('^https?://[^%s"\'<>]+$')
end

-- The mail of a house, for its residents.
TE.callback.register('posts:list', function(src, houseId)
    if type(houseId) ~= 'string' or not Housing.HasAccess(houseId, FW.GetIdentifier(src)) then return {} end
    return Houses[houseId].posts
end)

RegisterNetEvent('te_housing:post:create', function(houseId, postType, data)
    local src = source
    if type(houseId) ~= 'string' or type(data) ~= 'table' then return end
    if not Security.Cooldown('te_housing:post', 3000, src) then return end

    if not POST_TYPES[postType] then
        return Notify({ target = src, description = Lang.posts.invalid_type, type = 'error' })
    end

    local message = trim(data.message, MAX_MESSAGE)
    if not message then
        return Notify({ target = src, description = Lang.posts.invalid_body, type = 'error' })
    end

    if postType == 'warrant' then
        local job = FW.GetJob(src)
        if not job or not Util.contains(Config.AuthorityJobs, job.name) then
            return Notify({ target = src, description = Lang.posts.no_warrant, type = 'error' })
        end
    end

    local house = Houses[houseId]
    if not Housing.Exists(houseId) or not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if not Housing.NearHouse(src, houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    if house.owner == FW.GetIdentifier(src) then
        return Notify({ target = src, description = Lang.posts.own_mailbox, type = 'error' })
    end

    if #house.posts >= MAX_POSTS then
        return Notify({ target = src, description = Lang.posts.full, type = 'error' })
    end

    local sender = FW.GetName(src) or Lang.common.unknown
    local post = {
        id      = math.random(100000, 999999),
        type    = postType,
        titel   = trim(data.titel, MAX_TITLE),
        sender  = sender,
        message = message,
        link    = webLink(data.link) or Config.DefaultImageLink,
        date    = Housing.Today(),
    }

    local posts = house.posts
    posts[#posts + 1] = post

    if not Housing.Set(houseId, 'posts', json.encode(posts)) then
        posts[#posts] = nil
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Housing.Sync()
    Notify({ target = src, description = Lang.posts.created:format(houseId), type = 'info' })

    Audit.Log('PostCreated', src, houseId,
        'Kind', postType,
        'Sender', sender,
        'Title', post.titel,
        'Text', message,
        'Link', post.link ~= '' and post.link or nil)
end)

RegisterNetEvent('te_housing:post:delete', function(houseId, postId)
    local src = source
    if type(houseId) ~= 'string' then return end

    local house = Houses[houseId]
    if not house then
        return Notify({ target = src, description = Lang.common.no_house, type = 'error' })
    end

    if house.owner ~= FW.GetIdentifier(src) then
        return Notify({ target = src, description = Lang.posts.not_owner, type = 'error' })
    end

    local kept, found = {}, false
    for _, post in ipairs(house.posts) do
        if tostring(post.id) == tostring(postId) then
            found = true
        else
            kept[#kept + 1] = post
        end
    end

    if not found then return end

    if not Housing.Set(houseId, 'posts', json.encode(kept)) then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    house.posts = kept
    Housing.Sync()

    Notify({ target = src, description = Lang.posts.deleted, type = 'success' })

    Audit.Log('PostDeleted', src, houseId, 'Entry', postId)
end)
