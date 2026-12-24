-- Players, jobs, duty and money through te_bridge (ESX, QBCore, Qbox).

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

--- Job in a fixed form; onDuty from te_bridge (area duty: a duty script or the framework flag).
function FW.GetJob(src)
    local job = src and bridge:getJob(src)
    if not job then return nil end
    return {
        name       = job.name,
        label      = job.label,
        grade      = tonumber(job.grade) or 0,
        gradeLabel = job.gradeLabel,
        onDuty     = bridge:isOnDuty(src) == true,
    }
end

--- Ranger rights (Config.Ranger.jobs) for the job of the player. perm nil = any grade.
function FW.IsRanger(src, perm)
    local job = FW.GetJob(src)
    local cfg = job and Config.Ranger.jobs[job.name]
    if not cfg then return false end
    if not perm then return true end

    local need = cfg.grades and cfg.grades[perm]
    return need ~= nil and need ~= false and job.grade >= need
end

--- Officers with ranger rights who get alerts. filter(jobCfg) picks the jobs.
function FW.GetRangers(filter)
    local jobs = {}
    for name, cfg in pairs(Config.Ranger.jobs) do
        if not filter or filter(cfg) then jobs[#jobs + 1] = name end
    end
    if #jobs == 0 then return {} end

    if Config.Ranger.requireDuty then return bridge:getOnDutySources(jobs) or {} end

    local wanted, out = {}, {}
    for _, name in ipairs(jobs) do wanted[name] = true end
    for _, src in ipairs(FW.GetPlayers()) do
        local job = bridge:getJob(src)
        if job and wanted[job.name] then out[#out + 1] = src end
    end
    return out
end

-- account: 'cash', 'bank' or 'black' (te_bridge names; the ESX names money/black_money work as well)
function FW.GetMoney(src, account)
    local money = src and bridge:getMoney(src)
    if not money then return 0 end
    local key = (account == 'money' and 'cash') or (account == 'black_money' and 'black') or account
    return tonumber(money[key]) or 0
end

function FW.AddMoney(src, account, amount, reason)
    return bridge:addMoney(src, account, amount, reason) == true
end

function FW.RemoveMoney(src, account, amount, reason)
    if FW.GetMoney(src, account) < amount then return false end
    return bridge:removeMoney(src, account, amount, reason) == true
end

--- Name of a character; offline characters have none here (nil).
function FW.GetNameByIdentifier(identifier)
    local src = FW.GetSource(identifier)
    return src and FW.GetName(src) or nil
end

local kinds = { info = 'info', success = 'success', error = 'error', warn = 'warning' }

--- Message to a player (te_bridge area notify). kind: 'info', 'success', 'warn', 'error'.
function Notify(src, text, kind, title)
    if not src then return end
    bridge:notify(src, { title = title, text = text, kind = kinds[kind] or 'info', duration = 5000 })
end
