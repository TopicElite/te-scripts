local APP = 'contacts'

local function clip(value, max)
    if type(value) ~= 'string' then return '' end
    value = value:gsub('^%s+', ''):gsub('%s+$', '')
    local len = utf8.len(value)
    if not len then return '' end
    if len <= max then return value end
    return value:sub(1, utf8.offset(value, max + 1) - 1)
end

local function cleanNumber(value)
    if type(value) ~= 'string' then return nil end
    local digits = value:gsub('[^%d]', '')
    if #digits < 3 or #digits > 15 then return nil end
    return digits
end

local function isImage(value)
    return type(value) == 'string' and #value <= 500 and value:match('^https://[%w%.%-]+/') ~= nil
end

local function ownNumber(identifier)
    if GetResourceState('te_phone') ~= 'started' then return nil end
    local ok, number = pcall(function() return exports.te_phone:GetNumber(identifier) end)
    if ok and number and number ~= '' then return number end
    return nil
end

Tablet.PhoneNumber = ownNumber

Tablet.Apps[APP] = {
    list = function(src, xPlayer)
        local own = ownNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        local rows = MySQL.query.await(
            'SELECT `number`, `firstname`, `lastname`, `email`, `address`, `favourite`, `avatar` FROM `te_phone_contacts` WHERE `owner_number` = ? ORDER BY `lastname`, `firstname` LIMIT 500',
            { own }) or {}
        local list = {}
        for i, row in ipairs(rows) do
            list[i] = {
                number = row.number,
                firstname = row.firstname or '',
                lastname = row.lastname or '',
                email = row.email or '',
                address = row.address or '',
                favourite = row.favourite == true or row.favourite == 1,
                image = isImage(row.avatar) and row.avatar or '',
            }
        end
        return { ok = true, data = { own = own, contacts = list } }
    end,

    save = function(src, xPlayer, a)
        local own = ownNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end

        local number = cleanNumber(a.number)
        if not number then return { ok = false, reason = 'number' } end
        local firstname, lastname = clip(a.firstname, 50), clip(a.lastname, 50)
        if firstname == '' and lastname == '' then return { ok = false, reason = 'name' } end
        local email = clip(a.email, 50)
        if email ~= '' and not email:match('^[%w%._%-]+@[%w%.%-]+%.%a+$') then return { ok = false, reason = 'email' } end
        local address = clip(a.address, 50)
        local favourite = a.favourite == true and 1 or 0

        local original = cleanNumber(a.original)
        local image = isImage(a.image) and a.image or nil
        if image then
            local current = MySQL.scalar.await(
                'SELECT `avatar` FROM `te_phone_contacts` WHERE `number` = ? AND `owner_number` = ?', { original or number, own })
            if image ~= current then
                local mine = Social.Hosted(image) or MySQL.scalar.await(
                    'SELECT 1 FROM `te_phone_photos` WHERE `phone_number` = ? AND `link` = ? AND `is_video` = 0 LIMIT 1', { own, image })
                if not mine then return { ok = false, reason = 'image' } end
            end
        end

        if original and original ~= number then
            local taken = MySQL.scalar.await(
                'SELECT 1 FROM `te_phone_contacts` WHERE `number` = ? AND `owner_number` = ?', { number, own })
            if taken then return { ok = false, reason = 'exists' } end
            MySQL.update.await(
                'UPDATE `te_phone_contacts` SET `number` = ?, `firstname` = ?, `lastname` = ?, `email` = ?, `address` = ?, `favourite` = ?, `avatar` = ? WHERE `number` = ? AND `owner_number` = ?',
                { number, firstname, lastname ~= '' and lastname or nil, email ~= '' and email or nil, address ~= '' and address or nil, favourite, image, original, own })
        else
            MySQL.update.await(
                'INSERT INTO `te_phone_contacts` (`number`, `firstname`, `lastname`, `email`, `address`, `favourite`, `avatar`, `owner_number`) VALUES (?, ?, ?, ?, ?, ?, ?, ?) ON DUPLICATE KEY UPDATE `firstname` = VALUES(`firstname`), `lastname` = VALUES(`lastname`), `email` = VALUES(`email`), `address` = VALUES(`address`), `favourite` = VALUES(`favourite`), `avatar` = VALUES(`avatar`)',
                { number, firstname, lastname ~= '' and lastname or nil, email ~= '' and email or nil, address ~= '' and address or nil, favourite, image, own })
        end
        return { ok = true, number = number }
    end,

    photos = function(src, xPlayer)
        local own = ownNumber(xPlayer.identifier)
        if not own then return { ok = false, reason = 'nophone' } end
        local rows = MySQL.query.await(
            'SELECT `link` FROM `te_phone_photos` WHERE `phone_number` = ? AND `is_video` = 0 ORDER BY `id` DESC LIMIT 60', { own }) or {}
        local list = {}
        for _, row in ipairs(rows) do
            if isImage(row.link) then list[#list + 1] = row.link end
        end
        return { ok = true, data = list }
    end,

    remove = function(src, xPlayer, a)
        local own = ownNumber(xPlayer.identifier)
        local number = cleanNumber(a.number)
        if not own or not number then return { ok = false, reason = 'error' } end
        MySQL.update.await('DELETE FROM `te_phone_contacts` WHERE `number` = ? AND `owner_number` = ?', { number, own })
        return { ok = true }
    end,
}
