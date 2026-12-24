-- Redeeming codes: vouchers from te_coinshop_codes and Tebex transaction ids (looked up at Tebex with the
-- secret key from a convar, credited once per id). Wrong codes in a row lock the player out for a while.

Redeem = {}

local function tebexPrefix()
    return (Config.tebex.prefix or 'tbx-'):lower()
end

function Redeem.IsTebex(code)
    local prefix = tebexPrefix()
    return type(code) == 'string' and prefix ~= '' and code:lower():sub(1, #prefix) == prefix
end

local lastTry = {}
local failures = {}   -- [account]; kept over a reconnect, or it would lift the lock

local function epochOf(iso)
    if type(iso) ~= 'string' then return nil end
    local y, mo, d, h, mi, s, sign, oh, om = iso:match('^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)([%+%-]?)(%d*):?(%d*)')
    if not y then return nil end
    local t = os.time({ year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi), sec = tonumber(s), isdst = false })
    local utcOffset = os.time(os.date('!*t', 0)) - os.time(os.date('*t', 0))
    t = t - utcOffset
    if sign ~= '' and oh ~= '' then
        local off = (tonumber(oh) * 3600) + ((tonumber(om) or 0) * 60)
        t = sign == '+' and t - off or t + off
    end
    return t
end

local function normalize(raw)
    if type(raw) ~= 'string' then return nil end
    local code = raw:gsub('^%s+', ''):gsub('%s+$', '')
    if #code < 4 or #code > 60 or not code:match('^[%w%-_]+$') then return nil end
    return code
end

local function locked(account)
    local f = failures[account]
    if not f then return false end
    if f.until_ and os.time() < f.until_ then return true end
    if f.until_ and os.time() >= f.until_ then failures[account] = nil end
    return false
end

local function fail(account)
    local f = failures[account] or { count = 0 }
    f.count = f.count + 1
    if f.count >= Config.redeem.maxAttempts then
        f.until_ = os.time() + Config.redeem.lockMinutes * 60
        f.count = 0
    end
    failures[account] = f
end

function Redeem.Booked(code)
    local booked = MySQL.scalar.await("SELECT COUNT(*) FROM `te_coinshop_ledger` WHERE `reason` = 'tebex' AND `ref` = ?", { code }) or 0
    local released = MySQL.scalar.await('SELECT COUNT(*) FROM `te_coinshop_releases` WHERE `code` = ?', { code }) or 0
    return booked > released
end

local function claim(code, identifier, coins, source, uniqueKey)
    if source == 'tebex' and Redeem.Booked(code) then return false, 'used' end
    local ok, err = pcall(MySQL.insert.await,
        'INSERT INTO `te_coinshop_redeemed` (`code`, `identifier`, `coins`, `source`, `unique_key`) VALUES (?, ?, ?, ?, ?)',
        { code, identifier, coins, source, uniqueKey })
    if ok then return true end
    if tostring(err):lower():find('duplicate') then return false, 'used' end
    print(('[te_coinshop] redeeming failed (%s): %s'):format(code, tostring(err)))
    return false, 'error'
end

-- Asked through te_bridge (target "tebex" of its setting `external`, which also holds the secret key):
-- only te_bridge sends HTTP requests.
local function tebexPayment(code)
    local p = promise.new()
    exports.te_bridge:externalRequest('tebex', { method = 'GET', path = 'payments/' .. code }, function(status, body, err)
        p:resolve({ status = status, body = body, err = err })
    end)
    local res = Citizen.Await(p)
    if res.err and res.err:find('^convar not set') then return nil, 'nosecret' end
    if res.status == 404 then return nil, 'notfound' end
    if res.status ~= 200 or not res.body then
        print(('[te_coinshop] Tebex answered %s for %s'):format(tostring(res.status), code))
        return nil, 'tebex'
    end
    local ok, data = pcall(json.decode, res.body)
    if not ok or type(data) ~= 'table' then return nil, 'tebex' end
    return data
end

local function packageCoins(packages)
    local map = {}
    for _, row in ipairs(MySQL.query.await('SELECT `id`, `coins` FROM `te_coinshop_packages` WHERE `enabled` = 1') or {}) do
        map[tostring(row.id)] = tonumber(row.coins) or 0
    end
    local total, names = 0, {}
    for _, p in ipairs(packages or {}) do
        local per = map[tostring(p.id)]
        if per and per > 0 then
            local qty = math.max(1, tonumber(p.quantity) or 1)
            total = total + per * qty
            names[#names + 1] = ('%dx %s'):format(qty, tostring(p.name))
        end
    end
    return total, names
end

local function redeemStored(player, row)
    local identifier = player.identifier
    local code = row.code
    local isTebex = Redeem.IsTebex(code)
    -- One voucher per player, not per character: a code with many uses is meant for many players. A character that
    -- redeemed it before keys were kept per account has a key with the character id.
    local uniqueKey = isTebex and ('tbx:' .. code:lower()) or ('code:' .. code:lower() .. ':' .. player.account)
    if not isTebex and MySQL.scalar.await('SELECT 1 FROM `te_coinshop_redeemed` WHERE `unique_key` = ?',
        { 'code:' .. code:lower() .. ':' .. identifier }) then
        return { ok = false, error = 'used' }
    end

    local took = MySQL.update.await(
        'UPDATE `te_coinshop_codes` SET `uses` = `uses` - 1 WHERE `code` = ? AND `uses` > 0 AND (`expires_at` IS NULL OR `expires_at` > NOW())',
        { code })
    if took ~= 1 then return { ok = false, error = 'used' } end

    local claimed, why = claim(code, identifier, row.coins, isTebex and 'tebex' or 'code', uniqueKey)
    if not claimed then
        MySQL.update.await('UPDATE `te_coinshop_codes` SET `uses` = `uses` + 1 WHERE `code` = ?', { code })
        return { ok = false, error = why }
    end

    local _, balance = Account.Add(identifier, row.coins, isTebex and 'tebex' or 'code', code, player.name)
    LogEvent('CodeRedeemed', 'info', player.src, { code = code, coins = row.coins, balance = balance })
    return { ok = true, coins = row.coins, balance = balance }
end

local function redeemTebex(player, code)
    local identifier = player.identifier
    local key = 'tbx:' .. code:lower()
    if MySQL.scalar.await('SELECT 1 FROM `te_coinshop_redeemed` WHERE `unique_key` = ?', { key }) then
        return { ok = false, error = 'used' }
    end

    local data, err = tebexPayment(code)
    if not data then return { ok = false, error = err } end

    if tostring(data.status) ~= 'Complete' then
        return { ok = false, error = 'status' }
    end

    local since = epochOf(DB.Meta('tebex_since'))
    local paid = epochOf(data.date)
    if since and paid and paid < since then
        return { ok = false, error = 'old' }
    end

    local coins, names = packageCoins(data.packages)
    if coins <= 0 then return { ok = false, error = 'nocoins' } end

    local claimed, why = claim(code, identifier, coins, 'tebex', key)
    if not claimed then return { ok = false, error = why } end

    local _, balance = Account.Add(identifier, coins, 'tebex', code, player.name)
    LogEvent('TebexRedeemed', 'info', player.src, {
        code = code, packages = table.concat(names, ', '), coins = coins, balance = balance,
    })
    return { ok = true, coins = coins, balance = balance }
end

function Redeem.Run(src, raw)
    local identifier = Bridge.CharacterId(src)
    if not identifier then return { ok = false, error = 'error' } end
    local account = Bridge.AccountId(src, identifier)
    local player = { src = src, identifier = identifier, account = account, name = Bridge.CharacterName(src) }
    if locked(account) then return { ok = false, error = 'locked' } end

    local now = os.time()
    if lastTry[src] and now - lastTry[src] < Config.redeem.cooldown then
        return { ok = false, error = 'cooldown' }
    end
    lastTry[src] = now

    local code = normalize(raw)
    if not code then
        fail(account)
        return { ok = false, error = 'invalid' }
    end

    local row = MySQL.single.await('SELECT `code`, `coins` FROM `te_coinshop_codes` WHERE `code` = ?', { code })
    local result
    if row then
        result = redeemStored(player, row)
    elseif Redeem.IsTebex(code) then
        if now - (lastTry['tbx' .. src] or 0) < Config.tebex.cooldown then
            return { ok = false, error = 'cooldown' }
        end
        lastTry['tbx' .. src] = now
        result = redeemTebex(player, code)
    else
        result = { ok = false, error = 'notfound' }
    end

    if not result.ok and (result.error == 'notfound' or result.error == 'invalid') then fail(account) end
    if result.ok then failures[account] = nil end
    return result
end

function Redeem.CreateCode(code, coins, uses, note, actor, expiresAt)
    coins = math.floor(tonumber(coins) or 0)
    uses = math.max(1, math.floor(tonumber(uses) or 1))
    if coins <= 0 then return false end
    if not code or code == '' or code == 'auto' then
        local chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
        local parts = {}
        for i = 1, 3 do
            local s = ''
            for _ = 1, 4 do
                local r = math.random(#chars)
                s = s .. chars:sub(r, r)
            end
            parts[i] = s
        end
        code = (Config.redeem.codePrefix or 'TE') .. '-' .. table.concat(parts, '-')
    end
    code = normalize(code)
    if not code then return false end
    local ok = pcall(MySQL.insert.await,
        'INSERT INTO `te_coinshop_codes` (`code`, `coins`, `uses`, `note`, `created_by`, `expires_at`) VALUES (?, ?, ?, ?, ?, ?)',
        { code, coins, uses, note, actor, expiresAt })
    if not ok then return false end
    LogEvent('CodeCreated', 'info', nil, { code = code, coins = coins, uses = uses, note = note, by = actor })
    return code
end

AddEventHandler('playerDropped', function()
    local src = source
    lastTry[src] = nil
    lastTry['tbx' .. src] = nil
end)
