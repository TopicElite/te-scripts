-- Players, jobs and money through te_bridge (ESX, QBCore, Qbox). Duty comes from the te_bridge area duty.

FW = {}

local bridge = exports.te_bridge

function FW.GetIdentifier(src)
    return src and bridge:getCharacterId(src) or nil
end

function FW.GetName(src)
    return src and bridge:getCharacterName(src) or nil
end

function FW.GetSource(identifier)
    return identifier and bridge:getSourceByCharacterId(identifier) or nil
end

--- Server ids of every player with a loaded character.
function FW.GetPlayers()
    return bridge:getCharacterSources() or {}
end

function FW.GetJobName(src)
    local job = src and bridge:getJob(src)
    return job and job.name
end

--- Players on duty whose job is in jobs.
function FW.OnDuty(jobs)
    return bridge:getOnDutySources(jobs) or {}
end

function FW.GetPolice()
    return FW.OnDuty(Config.Dispatch.jobs)
end

--- Name of a character, also when it is not online (last known name from this resource's tables is not
--- kept; offline characters show their id).
function FW.GetNameByIdentifier(identifier)
    local src = FW.GetSource(identifier)
    if src then return FW.GetName(src) end
    return nil
end

-- account: 'cash', 'bank' or 'black' (te_bridge names; the ESX names money/black_money work as well)
function FW.GetMoney(src, account)
    local money = src and bridge:getMoney(src)
    if not money then return 0 end
    local key = (account == 'money' and 'cash') or (account == 'black_money' and 'black') or account
    return tonumber(money[key]) or 0
end

function FW.RemoveMoney(src, account, amount, reason)
    if FW.GetMoney(src, account) < amount then return false end
    local ok = bridge:removeMoney(src, account, amount, reason)
    return ok == true
end

function FW.AddMoney(src, account, amount, reason)
    local ok = bridge:addMoney(src, account, amount, reason)
    return ok == true
end

local kinds = { info = 'info', success = 'success', error = 'error', warn = 'warning' }

--- Message to a player (te_bridge area notify).
function Notify(src, text, kind, title)
    if not src then return end
    bridge:notify(src, { title = title or TE.locale('title'), text = text, kind = kinds[kind] or 'info', duration = 6000 })
end
