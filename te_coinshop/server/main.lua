-- Opening the shop, the calls of the shop window (TE.callback) and the admin commands.

local function isAdmin(src)
    if src == 0 then return true end
    -- TE.aceAllowed answers a boolean (IsPlayerAceAllowed may answer 0, which passes a plain truth test)
    return TE.aceAllowed(src, Config.adminAce)
end

local function actorName(src)
    if src == 0 then return L('console') end
    return ('%s (%d)'):format(GetPlayerName(src) or '?', src)
end

local function reply(src, msg)
    if src == 0 then
        print('[te_coinshop] ' .. msg)
    else
        TriggerClientEvent('chat:addMessage', src, { args = { L('chat_author'), msg } })
    end
end

--- Server id (of a loaded character) or a character id → character id, label.
local function resolveTarget(arg)
    if not arg then return nil end
    local id = tonumber(arg)
    if id then
        local identifier = Bridge.CharacterId(id)
        return identifier, identifier and (Bridge.CharacterName(id) or GetPlayerName(id))
    end
    if ValidCharacterId(arg) then return arg, arg end
    return nil
end

local function canUse(src)
    if not Live.open and not isAdmin(src) then return false, 'closed' end
    return true
end

--- Label of the delivery garage per vehicle type in the catalogue (the window shows it before the purchase).
local function garageLabels()
    local labels = {}
    for _, item in ipairs(Catalog.items) do
        local vtype = item.vtype or 'car'
        if labels[vtype] == nil then
            local garage = Bridge.DeliveryGarage(vtype)
            labels[vtype] = garage and garage.label or ''
        end
    end
    return labels
end

-- Calls of the shop window (client/main.lua), over TE.callback of te_bridge; each checks that the shop is ready
-- and open for the player.
local function guarded(name, fn)
    TE.callback.register(name, function(src, ...)
        if not DB.Ready then return { ok = false, error = 'error' } end
        local allowed, why = canUse(src)
        if not allowed then return { ok = false, error = why } end
        return fn(src, ...)
    end)
end

guarded('open', function(src)
    local identifier = Bridge.CharacterId(src)
    if not identifier then return { ok = false, error = 'error' } end
    return {
        ok = true,
        balance = Account.Balance(identifier),
        catalog = Catalog.Payload(),
        storeUrl = Config.storeUrl,
        garages = garageLabels(),
        testdrive = Config.testDrive.enabled and Config.testDrive.seconds or 0,
        locale = Config.locale,
        brand = Config.brand,
        tebexPrefix = Config.tebex.prefix,
    }
end)

guarded('history', function(src)
    local identifier = Bridge.CharacterId(src)
    return { ok = true, list = identifier and Account.History(identifier, 40) or {} }
end)

guarded('redeem', function(src, code)
    return Redeem.Run(src, code)
end)

guarded('buy', function(src, id)
    return Purchase.Run(src, id)
end)

guarded('testdrive', function(src, id)
    return TestDrive.Start(src, id)
end)

local function openFor(src)
    if src == 0 then return end
    local allowed, why = canUse(src)
    if not allowed then
        if why == 'closed' then Bridge.Notify(src, L('shop_closed'), 'error') end
        return
    end
    TriggerClientEvent('te_coinshop:open', src)
end

-- English name coinshop; the language name comes from command.coinshop, the operator's from Config.commands.
TE.command('coinshop', { localized = L('command.coinshop'), key = 'command.coinshop', text = L }, function(src) openFor(src) end)

RegisterNetEvent('te_coinshop:request', function()
    openFor(source)
end)

local function amountCommand(names, fn)
    local handler = function(src, args, raw)
        if not isAdmin(src) then return end
        local name = raw and raw:match('^/?(%S+)') or names[1]   -- the spelling that was typed
        local identifier, label = resolveTarget(args[1])
        local amount = tonumber(args[2])
        if not identifier or not amount then
            return reply(src, L('usage_amount', name))
        end
        local ok, balance = fn(identifier, amount, actorName(src))
        if not ok then return reply(src, L('amount_failed')) end
        reply(src, L('balance_now', label, balance))
        LogEvent('CoinsChanged', 'info', src, {
            command = name, amount = amount, balance = balance,
            target = { name = label, identifier = identifier }, by = actorName(src),
        })
    end
    -- givecoins/removecoins have no command.* text, so they stay one spelling
    for _, name in ipairs(names) do
        local key = 'command.' .. name
        TE.command(name, { localized = L(key), key = key, text = L }, handler)
    end
end

amountCommand({ 'coinshop_give', 'givecoins' }, function(identifier, amount, actor) return Account.Add(identifier, amount, 'admin', nil, actor) end)
amountCommand({ 'coinshop_remove', 'removecoins' }, function(identifier, amount, actor) return Account.Remove(identifier, amount, 'admin', nil, actor) end)
amountCommand({ 'coinshop_set' }, function(identifier, amount, actor) return Account.Set(identifier, amount, 'admin', actor) end)

TE.command('coinshop_coins', { localized = L('command.coinshop_coins'), key = 'command.coinshop_coins', text = L }, function(src, args)
    if not isAdmin(src) then return end
    local identifier, label = resolveTarget(args[1])
    if not identifier then return reply(src, L('usage_coins', TE.commandName('coinshop_coins'))) end
    reply(src, L('balance_is', label, Account.Balance(identifier)))
end)

TE.command('coinshop_code', { localized = L('command.coinshop_code'), key = 'command.coinshop_code', text = L }, function(src, args)
    if not isAdmin(src) then return end
    local coins, uses = tonumber(args[1]), tonumber(args[2]) or 1
    if not coins then return reply(src, L('usage_code', TE.commandName('coinshop_code'))) end
    local code = Redeem.CreateCode(args[3], coins, uses, nil, actorName(src))
    if not code then return reply(src, L('code_failed')) end
    reply(src, L('code_created', code, coins, uses))
end)

-- Console only: lets a Tebex transaction id be redeemed once more (refund dispute, wrong character …).
TE.command('coinshop_release', {
    localized = L('command.coinshop_release'), key = 'command.coinshop_release', text = L, restricted = true,
}, function(src, args)
    if src ~= 0 then return end
    local code = args[1]
    local reason = table.concat(args, ' ', 2)
    if not code or not Redeem.IsTebex(code) or reason == '' then
        return print(('[te_coinshop] usage: coinshop_release <%s…id> <reason>'):format(Config.tebex.prefix))
    end
    local booked = MySQL.scalar.await("SELECT COUNT(*) FROM `te_coinshop_ledger` WHERE `reason` = 'tebex' AND `ref` = ?", { code }) or 0
    local removed = MySQL.update.await('DELETE FROM `te_coinshop_redeemed` WHERE `code` = ?', { code }) or 0
    if booked == 0 and removed == 0 then
        return print(('[te_coinshop] %s was never redeemed, nothing to release.'):format(code))
    end
    if not Redeem.Booked(code) and removed == 0 then
        return print(('[te_coinshop] %s is already released.'):format(code))
    end
    MySQL.insert.await('INSERT INTO `te_coinshop_releases` (`code`, `reason`, `actor`) VALUES (?, ?, ?)', { code, reason:sub(1, 120), 'console' })
    print(('[te_coinshop] %s released (%s). Credited %dx so far, can be redeemed once more now.'):format(code, reason, booked))
    LogEvent('TebexCodeReleased', 'info', nil, { code = code, reason = reason, booked = booked })
end)

exports('Reload', function() Catalog.Load() end)
