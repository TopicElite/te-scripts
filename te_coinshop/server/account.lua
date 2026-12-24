-- Coin balance per character (te_coinshop_accounts) and every change in the ledger (te_coinshop_ledger).

Account = {}

--- A whole number of coins from anything; nil for text, NaN and infinity.
local function whole(amount)
    amount = tonumber(amount)
    return amount and math.tointeger(math.floor(amount)) or nil
end

function Account.Balance(identifier)
    return MySQL.scalar.await('SELECT `coins` FROM `te_coinshop_accounts` WHERE `identifier` = ?', { identifier }) or 0
end

local function notifyBalance(identifier, balance)
    local src = Bridge.SourceOf(identifier)
    if src then
        TriggerClientEvent('te_coinshop:balance', src, balance)
    end
end

local function ledger(identifier, delta, balance, reason, ref, actor)
    MySQL.insert.await(
        'INSERT INTO `te_coinshop_ledger` (`identifier`, `delta`, `balance`, `reason`, `ref`, `actor`) VALUES (?, ?, ?, ?, ?, ?)',
        { identifier, delta, balance, reason, ref and tostring(ref):sub(1, 120) or nil, actor and tostring(actor):sub(1, 120) or nil }
    )
    -- The ledger table is the record; the log script gets a copy instead of the console.
    pcall(function()
        exports.te_bridge:log('CoinsBooked', 'info', nil, {
            message = ('%s %+d -> %d (%s%s%s)'):format(identifier, delta, balance, reason,
                ref and (' ' .. tostring(ref)) or '', actor and (', ' .. tostring(actor)) or ''),
            identifier = identifier, delta = delta, balance = balance, reason = reason,
        })
    end)
end

function Account.Add(identifier, amount, reason, ref, actor)
    amount = whole(amount) or 0
    if amount <= 0 or type(identifier) ~= 'string' or identifier == '' then return false end
    MySQL.update.await(
        'INSERT INTO `te_coinshop_accounts` (`identifier`, `coins`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `coins` = `coins` + VALUES(`coins`)',
        { identifier, amount }
    )
    local balance = Account.Balance(identifier)
    ledger(identifier, amount, balance, reason, ref, actor)
    notifyBalance(identifier, balance)
    return true, balance
end

function Account.Remove(identifier, amount, reason, ref, actor)
    amount = whole(amount) or 0
    if amount <= 0 or type(identifier) ~= 'string' or identifier == '' then return false end
    local changed = MySQL.update.await(
        'UPDATE `te_coinshop_accounts` SET `coins` = `coins` - ? WHERE `identifier` = ? AND `coins` >= ?',
        { amount, identifier, amount }
    )
    if changed ~= 1 then return false end
    local balance = Account.Balance(identifier)
    ledger(identifier, -amount, balance, reason, ref, actor)
    notifyBalance(identifier, balance)
    return true, balance
end

function Account.Set(identifier, amount, reason, actor, ref)
    amount = whole(amount) or -1
    if amount < 0 or type(identifier) ~= 'string' or identifier == '' then return false end
    local before = Account.Balance(identifier)
    MySQL.update.await(
        'INSERT INTO `te_coinshop_accounts` (`identifier`, `coins`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `coins` = VALUES(`coins`)',
        { identifier, amount }
    )
    ledger(identifier, amount - before, amount, reason, ref, actor)
    notifyBalance(identifier, amount)
    return true, amount
end

function Account.History(identifier, limit)
    return MySQL.query.await(
        'SELECT `delta`, `balance`, `reason`, `ref`, UNIX_TIMESTAMP(`created_at`) AS `at` FROM `te_coinshop_ledger` WHERE `identifier` = ? ORDER BY `id` DESC LIMIT ?',
        { identifier, limit or 30 }
    ) or {}
end

exports('GetCoins', function(identifier) return Account.Balance(identifier) end)
exports('AddCoins', function(identifier, amount, reason, ref)
    return Account.Add(identifier, amount, reason or 'export', ref, GetInvokingResource())
end)
exports('RemoveCoins', function(identifier, amount, reason, ref)
    return Account.Remove(identifier, amount, reason or 'export', ref, GetInvokingResource())
end)
