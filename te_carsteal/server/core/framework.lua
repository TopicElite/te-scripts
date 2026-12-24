-- Players, police on duty, money and messages, only through te_bridge.

FW = {}

local bridge = exports.te_bridge

function FW.GetPlayer(src)
    return src and TE.getPlayer(src) or nil
end

function FW.GetIdentifier(src)
    return src and bridge:getCharacterId(src) or nil
end

function FW.GetName(src)
    return src and bridge:getCharacterName(src) or nil
end

function FW.GetSource(identifier)
    return identifier and bridge:getSourceByCharacterId(identifier) or nil
end

--- Sources of all players with a loaded character.
function FW.GetPlayers()
    return TE.getPlayers()
end

function FW.GetJobName(src)
    local job = src and bridge:getJob(src)
    return job and job.name
end

--- Police officers on duty (te_bridge area `duty`: a duty script, else the duty flag of the job).
function FW.GetPolice()
    return bridge:getOnDutySources(Config.Police.jobs) or {}
end

--- Name of a character, nil when it is not online.
function FW.GetNameByIdentifier(identifier)
    local src = FW.GetSource(identifier)
    return src and FW.GetName(src) or nil
end

local accounts = { money = 'cash', cash = 'cash', bank = 'bank', black_money = 'black', black = 'black' }

function FW.AddMoney(src, account, amount, reason)
    local name = accounts[account]
    if not src or not name then return false end
    return bridge:addMoney(src, name, amount, reason) == true
end

local kinds = { info = 'info', success = 'success', error = 'error', warn = 'warning' }

--- Message to a player (te_bridge area `notify`).
function Notify(src, text, kind, title)
    if not src then return end
    TE.notify(src, text, kinds[kind] or 'info', title or L('title'))
end
