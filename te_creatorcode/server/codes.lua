-- Codes without the panel: restricted commands creatorcode_add, creatorcode_remove, creatorcode_list (console and
-- ACE command.<english name>). They write te_creatorcode_codes with the same rules as the panel, so codes made here
-- show up there and the other way round. CreatorCodes.parseAdd is pure Lua, tested in
-- src/test/lua/te_creatorcode_codes_test.lua.

CreatorCodes = {}

CreatorCodes.TIERS = { min = 1, max = 3 }

--- What a player types is trimmed and lowercased before the lookup, so a code is stored that way.
function CreatorCodes.normalize(code)
    return (tostring(code or ''):gsub('^%s*(.-)%s*$', '%1')):lower()
end

--- "123", "discord:123" or "<@123>" → the bare Discord id, nil when it is none.
function CreatorCodes.discordId(raw)
    local id = tostring(raw or ''):gsub('%s+', ''):gsub('^<@!?(%d+)>$', '%1')
    if id:sub(1, 8):lower() == 'discord:' then id = id:sub(9) end
    if not id:match('^%d+$') or #id < 5 or #id > 25 then return nil end
    return id
end

--- Arguments of creatorcode_add → { code, twitch, discordId, tier } or nil and the locale key of the problem.
function CreatorCodes.parseAdd(args)
    args = args or {}
    if #args < 4 then return nil, 'cmd_usage_add' end
    local code = CreatorCodes.normalize(args[1])
    if not code:match('^[a-z0-9_]+$') or #code < 2 or #code > 50 then return nil, 'cmd_bad_code' end
    local twitch = tostring(args[2]):match('^%s*(.-)%s*$')
    if twitch == '' or #twitch > 100 then return nil, 'cmd_bad_twitch' end
    local discordId = CreatorCodes.discordId(args[3])
    if not discordId then return nil, 'cmd_bad_discord' end
    local tier = tonumber(args[4])
    if not tier or tier ~= math.floor(tier) or tier < CreatorCodes.TIERS.min or tier > CreatorCodes.TIERS.max then
        return nil, 'cmd_bad_tier'
    end
    return { code = code, twitch = twitch, discordId = discordId, tier = math.floor(tier) }
end

-- The tests load only the part above, outside of FXServer.
if not IsDuplicityVersion then return end

local function reply(src, key, ...)
    local text = L(key, ...)
    if src == 0 then
        print('[te_creatorcode] ' .. text)
    else
        TriggerClientEvent('chat:addMessage', src, { args = { L('title'), text } })
    end
end

local function log(event, src, data)
    pcall(function() exports.te_bridge:log(event, 'info', src ~= 0 and src or nil, data) end)
end

TE.command('creatorcode_add', {
    localized = L('command.creatorcode_add'), key = 'command.creatorcode_add', text = L, restricted = true,
}, function(src, args)
    local entry, problem = CreatorCodes.parseAdd(args)
    if not entry then
        if problem == 'cmd_usage_add' or problem == 'cmd_bad_tier' then
            return reply(src, problem, TE.commandName('creatorcode_add'), CreatorCodes.TIERS.max)
        end
        return reply(src, problem)
    end
    local creatorDiscord = 'discord:' .. entry.discordId
    local clash = MySQL.single.await(
        'SELECT code, discord_id FROM te_creatorcode_codes WHERE code = ? OR discord_id = ? OR creator_discord = ? LIMIT 1',
        { entry.code, entry.discordId, creatorDiscord })
    if clash then
        if clash.discord_id == entry.discordId then return reply(src, 'cmd_has_code', clash.code) end
        return reply(src, 'cmd_code_taken', entry.code)
    end
    MySQL.insert.await(
        'INSERT INTO te_creatorcode_codes (code, twitch_name, discord_id, creator_discord, tier) VALUES (?, ?, ?, ?, ?)',
        { entry.code, entry.twitch, entry.discordId, creatorDiscord, entry.tier })
    reply(src, 'cmd_added', entry.code, entry.tier, entry.discordId)
    log('CreatorCodeCreated', src, { code = entry.code, tier = entry.tier, creator = creatorDiscord })
end)

-- Only the code goes: redemptions stay (a player who redeemed it cannot redeem another one) and pending rewards
-- are still paid at the creator's next login.
TE.command('creatorcode_remove', {
    localized = L('command.creatorcode_remove'), key = 'command.creatorcode_remove', text = L, restricted = true,
}, function(src, args)
    local code = CreatorCodes.normalize(args[1])
    if code == '' then return reply(src, 'cmd_usage_remove', TE.commandName('creatorcode_remove')) end
    local removed = MySQL.update.await('DELETE FROM te_creatorcode_codes WHERE code = ?', { code }) or 0
    if removed == 0 then return reply(src, 'cmd_not_found', code) end
    reply(src, 'cmd_removed', code)
    log('CreatorCodeDeleted', src, { code = code })
end)

TE.command('creatorcode_list', {
    localized = L('command.creatorcode_list'), key = 'command.creatorcode_list', text = L, restricted = true,
}, function(src)
    local rows = MySQL.query.await(
        'SELECT code, twitch_name, discord_id, tier, redeem_count FROM te_creatorcode_codes ORDER BY code') or {}
    if #rows == 0 then return reply(src, 'cmd_list_empty') end
    reply(src, 'cmd_list_head', #rows)
    for _, r in ipairs(rows) do
        reply(src, 'cmd_list_row', r.code, r.twitch_name or '', r.tier or 0, r.discord_id or '', r.redeem_count or 0)
    end
end)
