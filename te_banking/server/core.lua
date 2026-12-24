-- Small server helpers: log, messages to players, per-account locks, action cooldown and the database calls.

Bank = { ready = false }
local RESOURCE = GetCurrentResourceName()
local bridge = exports.te_bridge

Log = {}

--- One log entry through te_bridge (area log); warn and error also reach the console there.
function Log.event(event, level, actor, data)
    local ok = pcall(function() bridge:log(event, level, actor, data or {}, { category = "banking" }) end)
    if not ok and (level == "warn" or level == "error") then
        print(("^3[%s] %s %s^7"):format(RESOURCE, level, event))
    end
end

local warned = {}

--- A refused request that the bank window never sends by itself: one warn entry per player and event a minute.
function Log.suspicious(event, src, data)
    local key = tostring(src) .. ":" .. event
    local now = GetGameTimer()
    if warned[key] and now - warned[key] < 60000 then return end
    warned[key] = now
    Log.event(event, "warn", src, data)
end

AddEventHandler("playerDropped", function()
    local prefix = tostring(source) .. ":"
    for key in pairs(warned) do
        if key:sub(1, #prefix) == prefix then warned[key] = nil end
    end
end)

function Log.error(fmt, ...) print(("^1[%s] error:^7 " .. fmt):format(RESOURCE, ...)) end
function Log.warn(fmt, ...) print(("^3[%s] warn:^7 " .. fmt):format(RESOURCE, ...)) end
function Log.info(fmt, ...) print(("^2[%s]^7 " .. fmt):format(RESOURCE, ...)) end

--- An amount as players read it: currency sign and thousands separators.
function Bank.fmt(n)
    local s = tostring(math.floor(tonumber(n) or 0))
    local sign, digits = s:match("^(-?)(%d+)$")
    digits = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
    return sign .. (Config.currency or "$") .. digits
end

--- A message to a player; numbers among the arguments are amounts (ids are passed as strings).
function Bank.notify(src, key, kind, ...)
    if not src then return end
    local args = table.pack(...)
    for i = 1, args.n do
        if type(args[i]) == "number" then args[i] = Bank.fmt(args[i]) end
    end
    TE.notify(src, TE.locale(key, table.unpack(args, 1, args.n)), kind or "info", TE.locale("title"))
end

-- ---- database ----

Db = {}

function Db.query(sql, params) return MySQL.query.await(sql, params or {}) or {} end
function Db.single(sql, params) return MySQL.single.await(sql, params or {}) end
function Db.scalar(sql, params) return MySQL.scalar.await(sql, params or {}) end
function Db.insert(sql, params) return MySQL.insert.await(sql, params or {}) end
--- Rows changed by an UPDATE/DELETE, 0 on failure.
function Db.update(sql, params) return tonumber(MySQL.update.await(sql, params or {})) or 0 end

-- ---- locks ----
-- Every booking holds the lock of each account it touches, taken in the order of the account ids, so two bookings
-- on the same accounts never interleave between the balance check and the change (a DB wait yields).

local held = {}

function Bank.withLocks(ids, fn)
    local list, seen = {}, {}
    for _, id in ipairs(ids) do
        if id and not seen[id] then seen[id] = true list[#list + 1] = id end
    end
    table.sort(list, function(a, b) return tostring(a) < tostring(b) end)
    local deadline = GetGameTimer() + 10000
    for i, id in ipairs(list) do
        while held[id] do
            if GetGameTimer() > deadline then
                for j = 1, i - 1 do held[list[j]] = nil end
                return false, "busy"
            end
            Wait(10)
        end
        held[id] = true
    end
    local results = table.pack(pcall(fn))
    for _, id in ipairs(list) do held[id] = nil end
    if not results[1] then
        Log.error("booking failed: %s", tostring(results[2]))
        return false, "failed"
    end
    return table.unpack(results, 2, results.n)
end

-- ---- cooldown ----

local lastAction = {}

--- True when the player may act again; also starts the next cooldown.
function Bank.cooldown(src)
    local now = GetGameTimer()
    local wait = (tonumber(Config.actionCooldown) or 2) * 1000
    if lastAction[src] and now - lastAction[src] < wait then return false end
    lastAction[src] = now
    return true
end

AddEventHandler("playerDropped", function() lastAction[source] = nil end)

-- ---- players ----

function Bank.characterId(src)
    local ok, id = pcall(function() return bridge:getCharacterId(src) end)
    return ok and id or nil
end

function Bank.characterName(src)
    local ok, name = pcall(function() return bridge:getCharacterName(src) end)
    return ok and name or nil
end

function Bank.sourceOf(characterId)
    if not characterId then return nil end
    local ok, src = pcall(function() return bridge:getSourceByCharacterId(characterId) end)
    return ok and tonumber(src) or nil
end

function Bank.job(src)
    local ok, job = pcall(function() return bridge:getJob(src) end)
    return ok and type(job) == "table" and job or nil
end

--- Every job the character holds: the current one (with the boss flag) and the jobs of a multijob script.
function Bank.jobs(src)
    local list, seen = {}, {}
    local current = Bank.job(src)
    if current and current.name then
        local key = BankLogic.jobKey(current.name)
        seen[key] = true
        list[#list + 1] = { name = key, grade = tonumber(current.grade) or 0, boss = current.boss == true,
            label = current.label }
    end
    local id = Bank.characterId(src)
    local ok, jobs = pcall(function() return bridge:getMultijobs(id) end)
    if ok and type(jobs) == "table" then
        for _, j in ipairs(jobs) do
            local key = BankLogic.jobKey(j.job)
            if key and not seen[key] then
                seen[key] = true
                list[#list + 1] = { name = key, grade = tonumber(j.grade) or 0, boss = false }
            end
        end
    end
    return list
end

function Bank.money(src)
    local ok, money = pcall(function() return bridge:getMoney(src) end)
    return ok and type(money) == "table" and money or nil
end

function Bank.distance(a, b)
    local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Bank.coords(src)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end
