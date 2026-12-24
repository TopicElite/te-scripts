-- Money. Rent, deposit and upgrades go over the account of the character (Config.Account, default bank) through
-- te_bridge; the real estate office has its business account in the te_bridge area society (the account of the
-- agent job). Offline characters cannot be charged: the framework only books for players who are online.

Money = {}

local bridge = exports.te_bridge

--- Takes a server id or a character id and returns the server id when the character is online.
local function toSource(target)
    if type(target) == 'number' then
        return FW.GetIdentifier(target) and target or nil
    end
    if type(target) == 'string' then
        return FW.GetSource(target)
    end
    return nil
end

function Money.Balance(target)
    local src = toSource(target)
    if not src then return 0 end
    return FW.GetMoney(src, Config.Account) or 0
end

--- The player pays exactly what they confirmed: false, with a message, when the price is another one by now (or none
--- was confirmed). seen comes from the client and only ever stops a booking.
function Money.Agreed(src, price, seen)
    if math.tointeger(tonumber(seen)) == price then return true end

    Notify({ target = src, description = Lang.common.price_changed, type = 'error' })
    return false
end

--- Account state for the log when a payment failed.
function Money.Breakdown(target)
    local src = toSource(target)
    return { live = src and (FW.GetMoney(src, Config.Account) or 0) or nil }
end

function Money.Remove(target, amount, reason)
    if not amount or amount <= 0 then return true end
    local src = toSource(target)
    if not src then return false end
    return FW.RemoveMoney(src, Config.Account, amount, reason)
end

function Money.Add(target, amount, reason)
    if not amount or amount <= 0 then return true end
    local src = toSource(target)
    if not src then return false end
    return FW.AddMoney(src, Config.Account, amount, reason)
end

--- Business account of the real estate office (te_bridge area society). reason is the text on its statement.
function Money.AddJob(job, amount, reason)
    if not amount or amount <= 0 then return true end
    if not job then return false end

    if bridge:addSocietyMoney(job, amount, reason) ~= true then
        Log.Warn('te_housing', '%d$ for %s were not booked (no business account script in the te_bridge area society)',
            amount, job)
        return false
    end
    return true
end

function Money.RemoveJob(job, amount, reason)
    if not amount or amount <= 0 then return true end
    if not job then return false end

    if bridge:removeSocietyMoney(job, amount, reason) ~= true then
        Log.Debug('te_housing', '%s could not pay %d$, the business account does not cover it', job, amount)
        return false
    end
    return true
end

local function hasSociety()
    local provider = bridge:getIntegration('society')
    return provider ~= nil
end

--- Pays a player from the business account (deposits). The account is charged first, the player only gets the
--- money when that worked; when the credit fails the amount goes back to the account. Without a business account
--- script the player is paid directly.
function Money.PayFromJob(job, target, amount, reason)
    if not hasSociety() then
        return Money.Add(target, amount, reason)
    end

    if not Money.RemoveJob(job, amount, reason) then return false end
    if Money.Add(target, amount, reason) then return true end

    Money.AddJob(job, amount, reason)
    return false
end
