-- Creator codes: a new player redeems a streamer's code once and both get the rewards of the creator's tier.
-- Codes and rewards are managed in the TE Admin Panel (Twitch -> Creator codes), which writes te_creatorcode_codes
-- and te_creatorcode_rewards directly; both are read fresh at every redemption, no reload needed.
-- Framework, inventory, vehicles, messages: only through te_bridge. Money amounts: te_economy. Coins: te_coinshop.

local function bridge(name, ...)
    local ok, a, b = pcall(function(...) return exports.te_bridge[name](exports.te_bridge, ...) end, ...)
    if not ok then return nil end
    return a, b
end

local function notify(src, title, message, kind, duration)
    bridge('notify', src, { title = title, text = message, kind = kind, duration = duration or 5000 })
end

--- Waits for a te_bridge export that answers through a callback; nil after 10 seconds.
local function awaitBridge(name, ...)
    local p, done = promise.new(), false
    local function finish(result)
        if done then return end
        done = true
        p:resolve(result)
    end
    local args = table.pack(...)
    args[args.n + 1] = function(...) finish(table.pack(...)) end
    local ok = pcall(function() exports.te_bridge[name](exports.te_bridge, table.unpack(args, 1, args.n + 1)) end)
    if not ok then return nil end
    SetTimeout(10000, function() finish({ n = 0 }) end)
    local result = Citizen.Await(p)
    return table.unpack(result, 1, result.n)
end

-------------------------------------------------------------
-- Money: economy catalogue (te_economy)
-------------------------------------------------------------
local function rewardKey(tier, who)
    return ('event.creatorcode.tier%d_%s'):format(tier, who)
end

local function buildSeeds()
    local seeds = {}
    for tier, tierConfig in pairs(Config.tiers or {}) do
        for _, who in ipairs({ 'player', 'creator' }) do
            local money = tierConfig[who] and tierConfig[who].money
            if money and money.enabled then
                seeds[#seeds + 1] = {
                    key = rewardKey(tonumber(tier), who), category = 'event',
                    label = ('Creator code tier %d: money for the %s'):format(tonumber(tier), who == 'player' and 'player' or 'creator'),
                    value = tonumber(money.amount) or 0, unit = 'usd', min = 0,
                }
            end
        end
    end
    return seeds
end

local function seedEconomy()
    if GetResourceState('te_economy') ~= 'started' then return end
    local ok, err = pcall(function() return exports.te_economy:Seed(GetCurrentResourceName(), buildSeeds()) end)
    if not ok then print(('[te_creatorcode] seeding te_economy failed: %s'):format(err)) end
end

CreateThread(seedEconomy)

AddEventHandler('onResourceStart', function(resource)
    if resource == 'te_economy' then seedEconomy() end
end)

--- Amount of a tier: from te_economy while it runs (nil when the key is missing there: then nothing is
--- redeemed), else the config amount.
local function moneyAmount(tier, who, money)
    if GetResourceState('te_economy') ~= 'started' then
        return math.max(0, math.floor(tonumber(money.amount) or 0))
    end
    local ok, value = pcall(function() return exports.te_economy:Price(rewardKey(tier, who)) end)
    value = ok and tonumber(value) or nil
    if not value then return nil end
    return math.max(0, math.floor(value))
end

-------------------------------------------------------------
-- Rewards of a tier: money from the catalogue, the rest from te_creatorcode_rewards
-------------------------------------------------------------
local VALID_KIND = { item = true, vehicle = true, coins = true }

--- { player = { money?, items = {}, vehicles = {}, coins = 0 }, creator = { … } } or nil, reason
--- ('tier' = unknown tier, 'economy' = an amount is missing: then nothing is redeemed).
local function loadTier(tier)
    local tierConfig = Config.tiers and Config.tiers[tier]
    if not tierConfig then return nil, 'tier' end

    local resolved = {}
    for _, who in ipairs({ 'player', 'creator' }) do
        local part = { items = {}, vehicles = {}, coins = 0 }
        local money = tierConfig[who] and tierConfig[who].money
        if money and money.enabled then
            local amount = moneyAmount(tier, who, money)
            if not amount then return nil, 'economy' end
            part.money = { account = money.account or 'bank', amount = amount }
        end
        resolved[who] = part
    end

    local rows = MySQL.query.await(
        'SELECT recipient, kind, name, amount FROM te_creatorcode_rewards WHERE tier = ? ORDER BY sort, id',
        { tier }
    ) or {}
    for _, row in ipairs(rows) do
        local part = resolved[row.recipient]
        local amount = math.floor(tonumber(row.amount) or 0)
        if part and VALID_KIND[row.kind] and amount > 0 then
            if row.kind == 'item' and row.name and row.name ~= '' then
                part.items[#part.items + 1] = { name = row.name, count = amount }
            elseif row.kind == 'vehicle' and row.name and row.name ~= '' then
                for _ = 1, math.min(amount, 5) do part.vehicles[#part.vehicles + 1] = row.name end
            elseif row.kind == 'coins' then
                part.coins = part.coins + amount
            end
        end
    end
    return resolved
end

local function formatMoney(amount) return TE.money(amount, Config.locale) end

--- What the player reads instead of the item name.
local function itemLabel(name)
    local label = bridge('getItemLabel', name)
    if type(label) == 'string' and label ~= '' then return label end
    local item = (bridge('getItems') or {})[name]
    return type(item) == 'table' and item.label or name
end

local function summarize(part)
    local parts = {}
    if part.money and part.money.amount > 0 then parts[#parts + 1] = formatMoney(part.money.amount) end
    for _, item in ipairs(part.items) do parts[#parts + 1] = ('%dx %s'):format(item.count, itemLabel(item.name)) end
    for _, model in ipairs(part.vehicles) do parts[#parts + 1] = L('car', model) end
    if part.coins > 0 then parts[#parts + 1] = L('coins', part.coins) end
    return #parts > 0 and table.concat(parts, ', ') or L('reward')
end

local function summarizePendingRewards(results)
    local money, coins = 0, 0
    local items, vehicles = {}, {}

    for _, reward in pairs(results) do
        if reward.reward_type == 'money' then
            money = money + (tonumber(reward.reward_amount) or 0)
        elseif reward.reward_type == 'coins' then
            coins = coins + (tonumber(reward.reward_amount) or 0)
        elseif reward.reward_type == 'item' and reward.reward_item then
            items[reward.reward_item] = (items[reward.reward_item] or 0) + (tonumber(reward.reward_count) or 0)
        elseif reward.reward_type == 'vehicle' and reward.reward_item then
            vehicles[#vehicles + 1] = reward.reward_item
        end
    end

    local parts = {}
    if money > 0 then parts[#parts + 1] = formatMoney(money) end
    if coins > 0 then parts[#parts + 1] = L('coins', coins) end
    for name, count in pairs(items) do parts[#parts + 1] = ('%dx %s'):format(count, itemLabel(name)) end
    for _, model in ipairs(vehicles) do parts[#parts + 1] = L('car', model) end

    return #parts > 0 and table.concat(parts, ', ') or L('reward')
end

-------------------------------------------------------------
-- Helpers
-------------------------------------------------------------
local function normalizeCode(name)
    return string.lower(string.gsub(tostring(name or ''), '^%s*(.-)%s*$', '%1'))
end

local function sanitizeDiscordId(raw)
    local id = tostring(raw or ''):gsub('%s+', '')
    if id:sub(1, 8):lower() == 'discord:' then
        id = id:sub(9)
    end
    if not id:match('^%d+$') then
        return nil
    end
    return id
end

--- Whose redemption this is besides the character's: the player's license, nil with redeemPer = "character" or
--- without a license (a local test server), then only the character counts.
local function accountOf(src)
    if Config.redeemPer == 'character' then return nil end
    return GetPlayerIdentifierByType(tostring(src), 'license')
end

local function getDiscordIdentifier(playerId)
    return GetPlayerIdentifierByType(playerId, 'discord')
end

local function findOnlineByDiscord(creatorDiscord)
    for _, playerId in ipairs(bridge('getCharacterSources') or {}) do
        local pid = tonumber(playerId)
        if getDiscordIdentifier(pid) == creatorDiscord then
            return pid
        end
    end
    return nil
end

local function formatPlaytime(minutes)
    minutes = math.max(0, math.floor(tonumber(minutes) or 0))
    return L('playtime', math.floor(minutes / 60), minutes % 60)
end

local playtimeWarned = false

--- allowed, minutes (nil = unknown), maxHours
local function canRedeemByPlaytime(src)
    local maxHours = tonumber(Config.maxPlaytimeHours) or 0
    if maxHours <= 0 then return true, nil, maxHours end
    local minutes = tonumber(bridge('getPlaytime', src))
    if not minutes then
        if not playtimeWarned then
            playtimeWarned = true
            print('^3[te_creatorcode] the framework reports no play time, maxPlaytimeHours cannot be checked^0')
        end
        return true, nil, maxHours
    end
    return minutes / 60 < maxHours, minutes, maxHours
end

local function hasCompletedImmigration(src)
    if not Config.requireImmigration then return true end
    return bridge('isImmigrationDone', src) == true
end

-------------------------------------------------------------
-- Paying out
-------------------------------------------------------------
local PLATE_CHARS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789'

local function randomPlate()
    local s = ''
    for _ = 1, 8 do
        local r = math.random(#PLATE_CHARS)
        s = s .. PLATE_CHARS:sub(r, r)
    end
    return s
end

local function uniquePlate()
    for _ = 1, 50 do
        local plate = randomPlate()
        if awaitBridge('isPlateTaken', plate) == false then return plate end
    end
    return nil
end

--- Config.garage or, without it, a public garage of the garage script (te_bridge pickGarage): most garage scripts
--- only show a vehicle in the garage stored with it. nil when neither names one.
local function deliveryGarage()
    local ok, garage = pcall(function() return exports.te_bridge:pickGarage('car', Config.garage) end)
    return ok and type(garage) == 'table' and garage.name or nil
end

--- Vehicle parked in the delivery garage for the loaded character of src.
local function giveVehicle(src, model)
    if type(model) ~= 'string' or model == '' then return false end
    for _ = 1, 3 do
        local plate = uniquePlate()
        if not plate then break end
        local ok, err = awaitBridge('addOwnedVehicle', src, {
            plate = plate,
            props = { model = joaat(model), plate = plate },
            model = model,
            type = 'car',
            garage = deliveryGarage(),
        })
        if ok then return true, plate end
        if ok == nil then
            -- no answer in time: it may still arrive, so it counts as given instead of being paid a second time
            print(('[te_creatorcode] vehicle %s (%s) for %s: no answer from the database, check whether it arrived'):format(model, plate, tostring(src)))
            return true, plate
        end
        print(('[te_creatorcode] vehicle %s for %s could not be added: %s'):format(model, tostring(src), tostring(err)))
    end
    return false
end

--- Coins through te_coinshop; false when it does not run (the creator's coins then stay pending).
local function giveCoins(identifier, amount, ref)
    amount = math.floor(tonumber(amount) or 0)
    if amount <= 0 then return false end
    if GetResourceState('te_coinshop') ~= 'started' then
        print('[te_creatorcode] te_coinshop is not running, coins stay pending.')
        return false
    end
    local ok, res = pcall(function() return exports.te_coinshop:AddCoins(identifier, amount, 'creatorcode', ref) end)
    if not ok or not res then
        print(('[te_creatorcode] te_coinshop:AddCoins failed: %s'):format(tostring(res)))
        return false
    end
    return true
end

local function savePendingReward(creatorDiscord, rtype, amount, item, count)
    MySQL.insert(
        'INSERT INTO te_creatorcode_pending (creator_discord, reward_type, reward_amount, reward_item, reward_count) VALUES (?, ?, ?, ?, ?)',
        { creatorDiscord, rtype, amount or 0, item or nil, count or 0 }
    )
end

--- Every part of the reward the player did not get stays pending under his Discord account and is tried again at the next
--- login; without one only support can help, so the console names it.
--- @return table given, boolean open
local function givePlayerRewards(src, identifier, part, code)
    local discord = getDiscordIdentifier(src)
    local given, open = { items = {}, vehicles = {}, coins = 0 }, false

    local function missed(rtype, amount, name, count, lost)
        open = true
        print(('^3[te_creatorcode] %s could not give %s to %s (code %s)%s^0'):format(rtype,
            name and ('%s x%d'):format(name, count) or tostring(amount), tostring(identifier), code,
            discord and ', it stays pending until the next login' or ''))
        if discord then
            savePendingReward(discord, rtype, amount, name, count)
        else
            notify(src, L('title'), lost, 'error', 8000)
        end
    end

    if part.money and part.money.amount > 0 then
        if bridge('addMoney', src, part.money.account, part.money.amount, L('booking')) == true then
            given.money = part.money
        else
            missed('money', part.money.amount, nil, 0, L('money_failed'))
        end
    end
    for _, item in ipairs(part.items) do
        if bridge('addItem', src, item.name, item.count) == true then
            given.items[#given.items + 1] = item
        else
            missed('item', 0, item.name, item.count, L('item_failed', item.count, itemLabel(item.name)))
        end
    end
    for _, model in ipairs(part.vehicles) do
        if giveVehicle(src, model) then
            given.vehicles[#given.vehicles + 1] = model
        else
            missed('vehicle', 0, model, 1, L('vehicle_failed', model))
        end
    end
    if part.coins > 0 then
        if giveCoins(identifier, part.coins, 'creatorcode:' .. code) then
            given.coins = part.coins
        else
            missed('coins', part.coins, nil, 0, L('coins_failed'))
        end
    end
    if open and discord then notify(src, L('title'), L('rest_pending'), 'warning', 8000) end
    return given, open
end

local function hasAny(part)
    return part.money ~= nil or #part.items > 0 or #part.vehicles > 0 or part.coins > 0
end

local function queueCreatorRewards(creatorDiscord, part, redeemInfo)
    local onlineId = findOnlineByDiscord(creatorDiscord)
    local onlineIdentifier = onlineId and bridge('getCharacterId', onlineId) or nil
    if not onlineIdentifier then onlineId = nil end
    local ref = 'creatorcode:' .. tostring(redeemInfo and redeemInfo.code or '')
    local given = { items = {}, vehicles = {}, coins = 0 }

    if part.money and part.money.amount > 0 then
        if onlineId and bridge('addMoney', onlineId, part.money.account, part.money.amount, L('booking')) == true then
            given.money = part.money
        else
            savePendingReward(creatorDiscord, 'money', part.money.amount)
        end
    end

    for _, item in ipairs(part.items) do
        if onlineId and bridge('addItem', onlineId, item.name, item.count) == true then
            given.items[#given.items + 1] = item
        else
            savePendingReward(creatorDiscord, 'item', 0, item.name, item.count)
        end
    end

    for _, model in ipairs(part.vehicles) do
        if onlineId and giveVehicle(onlineId, model) then
            given.vehicles[#given.vehicles + 1] = model
        else
            savePendingReward(creatorDiscord, 'vehicle', 0, model, 1)
        end
    end

    if part.coins > 0 then
        if onlineIdentifier and giveCoins(onlineIdentifier, part.coins, ref) then
            given.coins = part.coins
        else
            savePendingReward(creatorDiscord, 'coins', part.coins)
        end
    end

    if onlineId then
        local twitch = redeemInfo and redeemInfo.twitch_name or L('your_code')
        local count = redeemInfo and redeemInfo.redeem_count or 0
        if hasAny(given) then
            notify(onlineId, L('title_reward'), L('creator_reward', twitch, summarize(given)), 'success', 7000)
        end
        if count > 0 then
            notify(onlineId, L('title_stats'), L('creator_count', count), 'info', 5000)
        end
    end
end

-------------------------------------------------------------
-- Player: redeem a Twitch name
-------------------------------------------------------------
local busy = {}

RegisterNetEvent('te_creatorcode:redeem', function(inputCode)
    local src = source
    if busy[src] then return end
    local identifier = bridge('getCharacterId', src)
    if not identifier then return end

    local code = normalizeCode(inputCode)

    if code == '' or #code > 50 then
        return notify(src, L('title'), L('invalid'), 'error')
    end

    if not hasCompletedImmigration(src) then
        return notify(src, L('title'), L('need_immigration'), 'error', 7000)
    end

    local allowed, minutes, maxHours = canRedeemByPlaytime(src)
    if not allowed then
        return notify(src, L('title'), L('playtime_over', maxHours, formatPlaytime(minutes)), 'error', 8000)
    end

    busy[src] = true
    local ok, err = pcall(function()
        if MySQL.scalar.await('SELECT 1 FROM te_creatorcode_redemptions WHERE identifier = ? LIMIT 1', { identifier }) then
            return notify(src, L('title'), L('already'), 'error')
        end
        local account = accountOf(src)
        if account and MySQL.scalar.await('SELECT 1 FROM te_creatorcode_redemptions WHERE account = ? LIMIT 1', { account }) then
            return notify(src, L('title'), L('already_account'), 'error')
        end

        local codeData = MySQL.single.await('SELECT * FROM te_creatorcode_codes WHERE code = ?', { code })
        if not codeData then
            return notify(src, L('title'), L('invalid'), 'error')
        end

        local playerDiscord = getDiscordIdentifier(src)
        if playerDiscord and codeData.creator_discord and playerDiscord == codeData.creator_discord then
            return notify(src, L('title'), L('own_code'), 'error')
        end

        local tier = tonumber(codeData.tier)
        local rewards, why = loadTier(tier)
        if not rewards then
            if why == 'tier' then
                return notify(src, L('title'), L('tier_invalid'), 'error')
            end
            return notify(src, L('title'), L('unavailable'), 'error', 7000)
        end

        local twitchName = codeData.twitch_name or codeData.code
        local newCount = (tonumber(codeData.redeem_count) or 0) + 1

        -- Record the redemption first, then pay: a second attempt fails at the SELECT above, even when a
        -- payout breaks off halfway.
        MySQL.insert.await('INSERT INTO te_creatorcode_redemptions (identifier, code, account) VALUES (?, ?, ?)', { identifier, code, account })
        MySQL.update.await('UPDATE te_creatorcode_codes SET redeem_count = redeem_count + 1 WHERE code = ?', { code })

        -- Player reward right away (the creator need not be online)
        local given, open = givePlayerRewards(src, identifier, rewards.player, code)

        -- Creator reward: right away when online, else pending until the next login
        queueCreatorRewards(codeData.creator_discord, rewards.creator, {
            code = code,
            twitch_name = twitchName,
            redeem_count = newCount,
        })

        if hasAny(given) or not open then
            notify(src, L('title'), L('redeemed', twitchName, tier, summarize(given)), 'success', 8000)
        else
            notify(src, L('title'), L('redeemed_open', twitchName, tier), 'info', 8000)
        end
        pcall(function()
            exports.te_bridge:log('CreatorCodeRedeemed', 'info', src, { code = code, tier = tier, creator = codeData.creator_discord })
        end)
    end)
    busy[src] = nil
    if not ok then
        print(('[te_creatorcode] redeeming failed (%s): %s'):format(identifier, tostring(err)))
        notify(src, L('title'), L('failed'), 'error', 7000)
    end
end)

AddEventHandler('playerDropped', function()
    busy[source] = nil
end)

-------------------------------------------------------------
-- Payout and statistics at login (Discord match)
-------------------------------------------------------------
AddEventHandler('te_bridge:characterLoaded', function(playerId, character)
    local creatorDiscord = getDiscordIdentifier(playerId)
    if not creatorDiscord then return end
    local identifier = character and character.id or bridge('getCharacterId', playerId)

    MySQL.query(
        'SELECT * FROM te_creatorcode_pending WHERE creator_discord = ? AND claimed = 0',
        { creatorDiscord },
        function(results)
            if not results or #results == 0 then return end

            local claimedRows = {}

            for _, reward in pairs(results) do
                -- Mark as paid first: only who really flips the row pays out, two logins in a row never pay twice.
                local mine = MySQL.update.await('UPDATE te_creatorcode_pending SET claimed = 1 WHERE id = ? AND claimed = 0', { reward.id }) == 1
                if mine then
                    local paid
                    if reward.reward_type == 'money' then
                        paid = bridge('addMoney', playerId, 'bank', reward.reward_amount, L('booking')) == true
                    elseif reward.reward_type == 'item' then
                        paid = bridge('addItem', playerId, reward.reward_item, reward.reward_count) == true
                    elseif reward.reward_type == 'vehicle' then
                        paid = giveVehicle(playerId, reward.reward_item)
                    elseif reward.reward_type == 'coins' then
                        paid = identifier and giveCoins(identifier, reward.reward_amount, 'creatorcode:pending:' .. tostring(reward.id)) or false
                    else
                        paid = true
                    end

                    if paid then
                        claimedRows[#claimedRows + 1] = reward
                    else
                        MySQL.update.await('UPDATE te_creatorcode_pending SET claimed = 0 WHERE id = ?', { reward.id })
                        print(('[te_creatorcode] reward id=%s (%s) could not be paid, it stays pending.'):format(
                            tostring(reward.id), tostring(reward.reward_type)))
                    end
                end
            end

            if #claimedRows > 0 then
                notify(playerId, L('title_reward'), L('pending_paid', summarizePendingRewards(claimedRows)), 'success', 8000)
            end
        end
    )

    MySQL.single(
        'SELECT redeem_count, twitch_name, code FROM te_creatorcode_codes WHERE creator_discord = ?',
        { creatorDiscord },
        function(result)
            if result then
                notify(playerId, L('title_stats'), L('stats', result.twitch_name or result.code, result.redeem_count), 'info')
            end
        end
    )
end)

-------------------------------------------------------------
-- /creatorstats
-------------------------------------------------------------
TE.command('creatorstats', {
    localized = L('command.creatorstats'), key = 'command.creatorstats', text = L,
}, function(source)
    if source == 0 then return end
    local creatorDiscord = getDiscordIdentifier(source)
    if not creatorDiscord then
        return notify(source, L('title'), L('no_discord'), 'error')
    end

    MySQL.single(
        'SELECT code, twitch_name, redeem_count, tier FROM te_creatorcode_codes WHERE creator_discord = ?',
        { creatorDiscord },
        function(result)
            if not result then
                return notify(source, L('title'), L('no_code'), 'error')
            end
            notify(source, L('title_stats'), L('stats_tier', result.twitch_name or result.code, result.tier, result.redeem_count), 'info')
        end
    )
end)

-------------------------------------------------------------
-- Export GetCreatorStats(discordOrId): "discord:ID", a bare Discord id or a server id (number)
-------------------------------------------------------------
exports('GetCreatorStats', function(discordOrId)
    local creatorDiscord = discordOrId

    if type(discordOrId) == 'number' then
        creatorDiscord = getDiscordIdentifier(discordOrId)
    elseif type(discordOrId) == 'string' then
        if discordOrId:sub(1, 8) ~= 'discord:' then
            local sanitized = sanitizeDiscordId(discordOrId)
            creatorDiscord = sanitized and ('discord:' .. sanitized) or discordOrId
        end
    end

    if not creatorDiscord then return 0 end

    local result = MySQL.single.await(
        'SELECT redeem_count FROM te_creatorcode_codes WHERE creator_discord = ?',
        { creatorDiscord }
    )
    return result and result.redeem_count or 0
end)
