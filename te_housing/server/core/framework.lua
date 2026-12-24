-- Framework access through te_bridge (character, job, money, duty, messages). No framework is called directly.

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

--- Server ids of all players with a loaded character.
function FW.GetPlayers()
    return bridge:getCharacterSources() or {}
end

--- The job in a fixed form. onDuty comes from the te_bridge area duty (a duty script, else the duty flag of the
--- framework job).
function FW.GetJob(src)
    local job = src and bridge:getJob(src)
    if not job then return nil end

    local onDuty = bridge:isOnDuty(src)
    if onDuty == nil then onDuty = job.onDuty end

    return {
        name       = job.name,
        label      = job.label,
        grade      = job.grade,
        gradeName  = job.gradeName,
        gradeLabel = job.gradeLabel,
        onDuty     = onDuty,
        isBoss     = job.boss == true,
    }
end

local function contains(list, value)
    for _, entry in ipairs(list or {}) do
        if entry == value then return true end
    end
    return false
end

function FW.HasJob(src, jobs, minGrade)
    local job = FW.GetJob(src)
    if not job then return false end

    if type(jobs) == 'string' then
        if job.name ~= jobs then return false end
    elseif not contains(jobs, job.name) then
        return false
    end

    if not minGrade then return true end
    return (job.grade or 0) >= minGrade
end

--- How many players of the given jobs are on duty (te_bridge area duty).
function FW.GetOnDutyCount(jobs)
    if type(jobs) == 'string' then jobs = { jobs } end
    local sources = bridge:getOnDutySources(jobs) or {}
    return #sources
end

local ACCOUNTS = { cash = 'cash', money = 'cash', bank = 'bank', black = 'black', black_money = 'black' }

function FW.GetMoney(src, account)
    local name = ACCOUNTS[account]
    local money = name and bridge:getMoney(src)
    return money and money[name] or nil
end

function FW.AddMoney(src, account, amount, reason)
    local name = ACCOUNTS[account]
    if not name then return false end
    return bridge:addMoney(src, name, amount, reason) == true
end

function FW.RemoveMoney(src, account, amount, reason)
    local name = ACCOUNTS[account]
    if not name then return false end
    local current = FW.GetMoney(src, account)
    if not current or current < amount then return false end
    return bridge:removeMoney(src, name, amount, reason) == true
end

-- Death and restraints are not kept on the server by every framework: the te_bridge area revive knows the down
-- state, restraint scripts set the usual state bags.
function FW.IsDead(src)
    if bridge:getDownState(src) ~= nil then return true end
    local state = Player(src).state
    return state.isDead == true or state.dead == true
end

function FW.IsRestrained(src)
    local state = Player(src).state
    return state.isHandcuffed == true or state.isCuffed == true
end

--- Name of a character that is not online right now: online through te_bridge, else from the own table of
--- names (server/core/names.lua) that te_housing fills whenever a character loads.
function FW.GetOfflineName(identifier)
    local src = FW.GetSource(identifier)
    if src then return FW.GetName(src) end
    return Names and Names.Get(identifier) or nil
end

-- Both server local: no client can report a login or a job change for someone else.
function FW.OnPlayerLoaded(cb)
    AddEventHandler('te_bridge:characterLoaded', function(src) cb(src) end)
end

function FW.OnJobChange(cb)
    AddEventHandler('te_bridge:jobChanged', function(src) cb(src, FW.GetJob(src)) end)
end

local KINDS = { info = 'info', success = 'success', error = 'error', warn = 'warning' }

--- Message to a player (te_bridge area notify). data.target is the server id.
function Notify(data)
    if not data or not data.target then return end
    bridge:notify(data.target, {
        title    = data.title,
        text     = data.description,
        kind     = KINDS[data.type] or 'info',
        duration = data.duration or 5000,
    })
end

-- The client asks for its own character id (client/core/framework.lua).
TE.callback.register('myIdentifier', function(src)
    return FW.GetIdentifier(src)
end)
