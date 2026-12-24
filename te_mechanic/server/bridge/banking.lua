-- Money of the workshops and their customers, only through te_bridge: the business account of the job
-- (area `society`) and the money of the customer (framework money exports). No invoices of a banking
-- script: a finished order is charged to the customer while he is online (bank, else cash) and
-- credited to the business account of the workshop; offline the mechanic takes cash.

Banking = {}

local RESOURCE = 'te_bridge'

-- Reasons are kept short for the log.
local REASON_LIMIT = 100

function Banking.isAvailable()
    return Safe.IsAvailable(RESOURCE)
end

--- Balance of the business account of a workshop job; 0 when unknown.
function Banking.workshopBalance(workshop)
    return tonumber(Safe.Export(RESOURCE, 'getSocietyMoney', workshop)) or 0
end

--- Credits the business account could not take right now (no banking script running, say). Kept in a
--- resource KVP so they survive a restart and are booked later (Banking.flushPending).
local PENDING_KVP = 'te_mechanic:banking:pending'

local pending = (function()
    local raw = GetResourceKvpString(PENDING_KVP)
    if not raw or raw == '' then return {} end

    local ok, decoded = pcall(json.decode, raw)
    return (ok and type(decoded) == 'table') and decoded or {}
end)()

local function savePending()
    SetResourceKvp(PENDING_KVP, json.encode(pending))
end

local function book(workshop, amount, reason)
    return Safe.Export(RESOURCE, 'addSocietyMoney', workshop, amount, reason) == true
end

--- 'reason' is the text of the statement (Banking.reason), with the order number where there is one.
function Banking.addToWorkshop(workshop, amount, reason)
    if amount <= 0 then return true end
    if book(workshop, amount, reason) then return true end

    pending[#pending + 1] = { workshop = workshop, amount = amount, reason = reason, at = os.time() }
    savePending()
    Log.warn('credit of %d for %s kept for later - the business account does not take it right now (%d open)',
        amount, tostring(workshop), #pending)
    return false
end

--- Books what is still open. Returns how many credits went through. Called from the maintenance loop
--- (server/core/maintenance.lua); costs nothing while nothing is open.
function Banking.flushPending()
    if #pending == 0 or not Banking.isAvailable() then return 0 end

    local rest, booked = {}, 0
    for _, entry in ipairs(pending) do
        if book(entry.workshop, entry.amount, entry.reason) then
            booked = booked + 1
            Log.debug('credit of %d for %s booked (kept since %s)', entry.amount, tostring(entry.workshop),
                TE.date(entry.at or os.time()))
        else
            rest[#rest + 1] = entry
        end
    end

    pending = rest
    savePending()
    return booked
end

--- How many credits are waiting. For the log and admin tools.
function Banking.pendingCount()
    return #pending
end

--- Takes money from the business account. false when the account lacks it or nothing runs.
function Banking.takeFromWorkshop(workshop, amount, reason)
    if amount <= 0 then return true end
    return Safe.Export(RESOURCE, 'removeSocietyMoney', workshop, amount, reason) == true
end

--- Server id of the customer while his character is online, else nil.
function Banking.customerSource(identifier)
    local src = Safe.Export(RESOURCE, 'getSourceByCharacterId', identifier)
    return tonumber(src)
end

--- Charges an online customer: from the bank account, else from his cash (framework money through
--- te_bridge). → true and the account used ('bank' | 'cash'), or false when neither covered it.
function Banking.chargeCustomer(src, amount, reason)
    if amount <= 0 then return true, nil end
    amount = math.floor(amount)
    for _, account in ipairs({ 'bank', 'cash' }) do
        if Safe.Export(RESOURCE, 'removeMoney', src, account, amount, reason) == true then return true, account end
    end
    return false
end

--- Takes the amount from the customer's bank account only. false when it does not cover it.
function Banking.takeFromBank(src, amount, reason)
    if amount <= 0 then return true end
    return Safe.Export(RESOURCE, 'removeMoney', src, 'bank', math.floor(amount), reason) == true
end

-- Refunds of customers who were offline. Kept in a resource KVP like the credits above, paid when the
-- character is loaded again.
local REFUND_KVP = 'te_mechanic:banking:refunds'

local refunds = (function()
    local raw = GetResourceKvpString(REFUND_KVP)
    if not raw or raw == '' then return {} end

    local ok, decoded = pcall(json.decode, raw)
    return (ok and type(decoded) == 'table') and decoded or {}
end)()

local function payRefund(identifier, amount, reason)
    local src = Banking.customerSource(identifier)
    if not src or Safe.Export(RESOURCE, 'addMoney', src, 'bank', amount, reason) ~= true then return nil end
    return src
end

--- Gives a customer money back, on his bank account. Offline (or refused right now) it is paid later.
---
--- @return boolean paid now
function Banking.refundCustomer(identifier, amount, reason, plate)
    amount = math.floor(amount)
    if amount <= 0 or type(identifier) ~= 'string' then return true end
    if payRefund(identifier, amount, reason) then return true end

    refunds[#refunds + 1] = { customer = identifier, amount = amount, reason = reason, plate = plate }
    SetResourceKvp(REFUND_KVP, json.encode(refunds))
    Log.debug('refund of %d for %s kept for later', amount, identifier)
    return false
end

--- Pays the refunds that are still open and possible now. Returns how many.
function Banking.flushRefunds()
    if #refunds == 0 or not Banking.isAvailable() then return 0 end

    -- Taken out first: paying can yield, and a second call must not find the same entry.
    local open = refunds
    refunds = {}

    local paid = 0
    for _, entry in ipairs(open) do
        local src = payRefund(entry.customer, entry.amount, entry.reason)
        if src then
            paid = paid + 1
            -- He was away when it happened; a booking alone does not say that his order is gone.
            TriggerClientEvent('te_mechanic:notify', src, 'inform', 'quote.deposit_refunded_away',
                Money(entry.amount), tostring(entry.plate or '?'))
        else
            refunds[#refunds + 1] = entry
        end
    end

    if paid > 0 then SetResourceKvp(REFUND_KVP, json.encode(refunds)) end
    return paid
end

-- Not into the loading screen: the message that comes with the money would be gone before anybody reads it.
local REFUND_DELAY_MS = 30000

AddEventHandler('te_bridge:characterLoaded', function()
    if #refunds == 0 then return end
    SetTimeout(REFUND_DELAY_MS, Banking.flushRefunds)
end)

function Banking.trimReason(reason)
    if type(reason) ~= 'string' then return '' end
    return reason:sub(1, REASON_LIMIT)
end

--- The text of a booking on both statements, from the locale ('banking.reason.*'), e.g.
--- "Airfield Garage · Order #12 · Repair".
function Banking.reason(key, ...)
    return Banking.trimReason(L('banking.reason.' .. key, ...))
end

--- Payment states of billed orders. Orders are charged at once, so every billed order is paid.
function Banking.invoiceStates()
    return {}
end
