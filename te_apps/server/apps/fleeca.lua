-- Fleeca (phone and tablet; replaces the tablet's own bank app), entirely through te_bridge (areas banking and billing). What the chosen banking
-- and billing scripts cannot do (PIN, history, account numbers, invoice lists) the app does not show: every
-- answer carries `features` from te_bridge's getBankingFeatures(). Standing orders, credit scores and
-- declining/recalling invoices have no te_bridge function and are always off.
-- Same server part as the bank app of te_tablet (server/apps/banking.lua); keep both alike.
local APP = 'fleeca'
local bridge = exports.te_bridge

local function text(value, length)
    return type(value) == 'string' and value ~= '' and value:sub(1, length or 100) or nil
end

local function features()
    local f = bridge:getBankingFeatures() or {}
    f.invoices = f.invoices or {}
    f.orders, f.score, f.decline, f.recall, f.allInvoices = false, false, false, false, false
    return f
end

-- the session stamp changes with the PIN state, so a new PIN ends the other logins
local function stamp(f)
    return f.pin and 'pin' or 'open'
end

local function session(xPlayer, token)
    return Sessions.Check(xPlayer.identifier, APP, token, stamp(features()))
end

local function personal(src)
    local list = bridge:getBankAccounts(src)
    return type(list) == 'table' and list[1] or nil
end

--- The account key the app works with: the account number, else the account id.
local function keyOf(account)
    return account.number or account.id or 'personal'
end

local function accountsOf(src)
    local out = {}
    for _, acc in ipairs(bridge:getBankAccounts(src) or {}) do
        out[#out + 1] = {
            iban = keyOf(acc), number = acc.number, type = acc.type or 'personal',
            label = acc.type == 'personal' and TE.locale('bank_account_personal') or acc.label, balance = acc.balance,
        }
    end
    return out
end

--- Server id of a transfer or invoice target: "#12" = server id 12, else an account number.
local function targetOf(value)
    value = text(value, 64)
    if not value then return nil end
    local id = value:match('^#%s*(%d+)$')
    if id then return tonumber(id) end
    return (value:gsub('%s', ''))
end

local function sourceOf(target)
    if type(target) == 'number' then return target end
    if type(target) == 'string' then return bridge:findBankAccount(target) end
    return nil
end

local function invoices(src, own, f)
    if not f.invoices.list then return {} end
    local out = {}
    for _, inv in ipairs(bridge:getInvoices(src) or {}) do
        out[#out + 1] = {
            id = inv.id, from = inv.society or inv.sender or '', to = own,
            fromName = inv.society or inv.sender or TE.locale('bank_invoice'), toName = TE.locale('bank_account_personal'),
            amount = inv.amount, reason = inv.label, status = inv.status or 'pending', created = inv.created,
            noDecline = true,
        }
    end
    return out
end

local function collect(src, xPlayer, f)
    local accounts = accountsOf(src)
    if #accounts == 0 then return nil end
    local own = accounts[1].iban
    local out = { accounts = accounts, transactions = {}, invoices = invoices(src, own, f), orders = {}, features = f }
    for _, tx in ipairs(f.transactions and bridge:getBankTransactions(src, 100) or {}) do
        local incoming = tx.direction == 'in'
        out.transactions[#out.transactions + 1] = {
            id = tx.id, from = incoming and (tx.counterpart or '') or own, to = incoming and own or (tx.counterpart or ''),
            amount = tx.amount, type = incoming and 'deposit' or 'withdraw', reason = tx.reason,
            time = tx.time and tx.time * 1000 or nil,
        }
    end
    out.name = xPlayer.getName()
    return out
end

local WHY_CODES = { funds = true, offline = true, self = true, amount = true, duty = true, busy = true }
local function why(code)
    return WHY_CODES[code] and TE.locale('bank_why_' .. code) or nil
end

local actions = {
    transfer = function(src, a)
        local target = targetOf(a.to)
        if not target then return { ok = false, reason = 'offline', message = why('offline') } end
        local done, code = bridge:bankTransfer(src, target, tonumber(a.amount), text(a.reason))
        if done then return { ok = true } end
        return { ok = false, reason = code or 'error', message = why(code) }
    end,
    payInvoice = function(src, a)
        if not features().invoices.pay then return { ok = false, reason = 'unsupported' } end
        return { ok = bridge:payInvoice(src, tonumber(a.id) or a.id) == true }
    end,
    sendInvoice = function(src, a, xPlayer)
        if not features().invoices.create then return { ok = false, reason = 'unsupported' } end
        local to = sourceOf(targetOf(a.to))
        if not to or to == src then return { ok = false, reason = 'offline', message = why('offline') } end
        local society
        local from = text(a.from, 64)
        if from and from:sub(1, 4) == 'job:' then
            local job = xPlayer.getJob and xPlayer.getJob() or xPlayer.job
            society = from:sub(5)
            if not job or job.name ~= society then return { ok = false, reason = 'error' } end
            -- in the name of the company only while working (te_bridge area duty; without duty everybody counts)
            if bridge:isOnDuty(src) ~= true then return { ok = false, reason = 'duty', message = why('duty') } end
        end
        local id = bridge:createInvoice({ target = to, sender = src, society = society, label = text(a.reason, 80), amount = tonumber(a.amount) })
        return { ok = id ~= false and id ~= nil }
    end,
}

--- Accounts a player may send invoices from: the private one and the business account of the current job.
local function invoiceAccounts(src, xPlayer)
    local list = {}
    local acc = personal(src)
    if acc then list[1] = { iban = keyOf(acc), label = TE.locale('bank_account_personal'), type = 'personal' } end
    local job = xPlayer.getJob and xPlayer.getJob() or xPlayer.job
    if job and job.name and job.name ~= 'unemployed' then
        list[#list + 1] = { iban = 'job:' .. job.name, label = job.label or job.name, type = 'job' }
    end
    return list
end

local function openInvoices(src, f)
    local out = { count = 0, total = 0, byIban = {}, overdue = 0, features = f }
    if not f.invoices.list then return out end
    local acc = personal(src)
    for _, inv in ipairs(bridge:getInvoices(src) or {}) do
        if (inv.status or 'pending') == 'pending' then
            out.count = out.count + 1
            out.total = out.total + (tonumber(inv.amount) or 0)
        end
    end
    if acc then out.byIban[keyOf(acc)] = out.count end
    return out
end

local function newSession(xPlayer, own, f)
    return Sessions.Create(xPlayer.identifier, APP, own, stamp(f), 2)
end

local handlers = {
    login = function(src, xPlayer, a)
        local f = features()
        local acc = personal(src)
        if not acc then return { ok = false, reason = 'noaccount' } end
        if f.pin then
            local status = bridge:checkBankPin(src, text(a.pin, 8) or '')
            if status ~= 'ok' then return { ok = false, reason = status or 'error' } end
        end
        return { ok = true, iban = keyOf(acc), token = newSession(xPlayer, keyOf(acc), f) }
    end,

    setPin = function(src, xPlayer, a)
        local f = features()
        local acc = personal(src)
        if not acc then return { ok = false, reason = 'noaccount' } end
        if not f.pin then return { ok = false, reason = 'unsupported' } end
        local status = bridge:checkBankPin(src, text(a.pin, 8) or '')
        if status ~= 'default' then return { ok = false, reason = status == 'ok' and 'wrong' or (status or 'error') } end
        if not bridge:setBankPin(src, text(a.newPin, 8) or '') then return { ok = false, reason = 'format' } end
        return { ok = true, iban = keyOf(acc), token = newSession(xPlayer, keyOf(acc), f) }
    end,

    data = function(src, xPlayer, a)
        if not session(xPlayer, a.token) then return { ok = false, reason = 'session' } end
        local data = collect(src, xPlayer, features())
        if not data then return { ok = false, reason = 'error' } end
        return { ok = true, data = data }
    end,

    open = function(src, xPlayer, a)
        local f = features()
        local data = openInvoices(src, f)
        if not (a.token and session(xPlayer, a.token)) then
            return { ok = true, data = { count = data.count, features = f } }
        end
        return { ok = true, data = data }
    end,

    invoices = function(src, xPlayer, a)
        if not session(xPlayer, a.token) then return { ok = false, reason = 'session' } end
        local f = features()
        local accounts = invoiceAccounts(src, xPlayer)
        local own = accounts[1] and accounts[1].iban
        return { ok = true, data = { accounts = accounts, received = invoices(src, own, f), sent = {}, days = 30, all = false } }
    end,

    invoicesAll = function() return { ok = false, reason = 'denied' } end,
    score = function() return { ok = false, reason = 'unknown' } end,

    nearby = function(src, xPlayer, a)
        if not session(xPlayer, a.token) then return { ok = false, reason = 'session' } end
        local list = {}
        local ped = GetPlayerPed(src)
        if type(a.ids) ~= 'table' or not ped or ped == 0 then return { ok = true, data = list } end
        local here = GetEntityCoords(ped)
        for i = 1, math.min(#a.ids, 16) do
            local id = tonumber(a.ids[i])
            local name = id and id ~= src and bridge:getCharacterName(id) or nil
            local other = name and GetPlayerPed(id) or 0
            if name and other ~= 0 then
                local dist = #(here - GetEntityCoords(other))
                if dist <= Config.Bank.selectDistance then
                    list[#list + 1] = { id = id, name = name, iban = bridge:getBankAccountNumber(id) or ('#' .. id), distance = math.floor(dist * 10 + 0.5) / 10 }
                end
            end
        end
        table.sort(list, function(x, y) return x.distance < y.distance end)
        return { ok = true, data = list }
    end,

    action = function(src, xPlayer, a)
        if not session(xPlayer, a.token) then return { ok = false, reason = 'session' } end
        local handler = actions[a.name]
        if not handler or type(a.args) ~= 'table' then return { ok = false, reason = 'unsupported' } end
        if not Social.Rate(src, 'bank:action', 1000) then return { ok = false, reason = 'busy', message = why('busy') } end
        return handler(src, a.args, xPlayer)
    end,

    changePin = function(src, xPlayer, a)
        local own = session(xPlayer, a.token)
        if not own then return { ok = false, reason = 'session' } end
        local f = features()
        if not f.pin then return { ok = false, reason = 'unsupported' } end
        local status = bridge:checkBankPin(src, text(a.pin, 8) or '')
        if status ~= 'ok' then return { ok = false, reason = status or 'error' } end
        if not bridge:setBankPin(src, text(a.newPin, 8) or '') then return { ok = false, reason = 'format' } end
        Sessions.DropAll(xPlayer.identifier, APP)
        return { ok = true, token = newSession(xPlayer, own, f) }
    end,

    logout = function(src, xPlayer, a)
        Sessions.Drop(xPlayer.identifier, APP, a.token)
        return { ok = true }
    end,
}

handlers.session = function(src, xPlayer)
    local row = Sessions.Latest(xPlayer.identifier, APP)
    if not row or row.stamp ~= stamp(features()) then return { ok = false } end
    return { ok = true, token = row.token, iban = row.account }
end

Apps.Add({
    id = 'fleeca', replaces = 'bank', name = 'Fleeca', icon = 'bank', tabletIcon = 'bank', color = { '#27b266', '#0d6b3a', '#ffffff' },
    category = 'finance', summary = TE.locale('app_summary_fleeca'), bar = '#0c5f35',
}, handlers)
