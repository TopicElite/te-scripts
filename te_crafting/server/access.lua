-- Who a player is for the workbench rules: main job, multijobs, the gang (QBCore/Qbox) and the type of each, all
-- through te_bridge. A gang counts as a criminal group unless jobTypes.jobs names it otherwise.
-- Asked when a window opens and when an order starts, never in a loop.

Access = {}

local TYPE_TTL = 600
local typeCache, typeCachedAt = {}, 0
local itemCache, itemCachedAt = nil, 0
local ITEM_TTL = 600

local function stateTypes()
    local map = {}
    local cfg = type(Config.jobTypes) == 'table' and Config.jobTypes or {}
    for _, kind in ipairs({ 'state', 'crime' }) do
        for _, name in ipairs(type(cfg[kind]) == 'table' and cfg[kind] or {}) do
            map[tostring(name):lower()] = kind
        end
    end
    return map, type(cfg.jobs) == 'table' and cfg.jobs or {}
end

--- [job] = "state" | "crime" | the framework's own type. The job list of the framework changes rarely and has no
--- event, so it is kept for TYPE_TTL seconds.
local function jobTypes()
    if os.time() - typeCachedAt < TYPE_TTL then return typeCache end
    local kinds, own = stateTypes()
    local map = {}
    local ok, jobs = pcall(function() return exports.te_bridge:getJobs() end)
    for _, job in ipairs(ok and type(jobs) == 'table' and jobs or {}) do
        if type(job.name) == 'string' and job.type ~= nil then
            local raw = tostring(job.type):lower()
            map[job.name] = kinds[raw] or raw
        end
    end
    for name, kind in pairs(own) do map[name] = kind end
    typeCache, typeCachedAt = map, os.time()
    return map
end

--- { jobs = { { name, grade } }, types } of a player, nil without a loaded character.
function Access.who(src)
    local ok, characterId = pcall(function() return exports.te_bridge:getCharacterId(src) end)
    if not ok or not characterId then return nil end
    local jobs = {}
    local okJob, job = pcall(function() return exports.te_bridge:getJob(src) end)
    if okJob and type(job) == 'table' and type(job.name) == 'string' then
        jobs[1] = { name = job.name, grade = tonumber(job.grade) or 0 }
    end
    local okMulti, multi = pcall(function() return exports.te_bridge:getMultijobs(characterId) end)
    if okMulti and type(multi) == 'table' then
        for _, entry in ipairs(multi) do
            local name = type(entry) == 'table' and (entry.job or entry.name)
            if type(name) == 'string' and (not jobs[1] or jobs[1].name ~= name) then
                jobs[#jobs + 1] = { name = name, grade = tonumber(entry.grade) or 0 }
            end
        end
    end
    local types = jobTypes()
    local okGang, gang = pcall(function() return exports.te_bridge:getGang(src) end)
    if okGang and type(gang) == 'table' and type(gang.name) == 'string' then
        jobs[#jobs + 1] = { name = gang.name, grade = tonumber(gang.grade) or 0, gang = true }
        if types[gang.name] == nil then
            local copy = {}
            for name, kind in pairs(types) do copy[name] = kind end
            copy[gang.name] = 'crime'
            types = copy
        end
    end
    return { character = tostring(characterId), jobs = jobs, types = types }
end

--- [item] = count the player carries; one inventory read instead of one export call per ingredient.
function Access.carried(src, items)
    local have = {}
    local ok, inventory = pcall(function() return exports.te_bridge:getInventory(src) end)
    if ok and type(inventory) == 'table' then
        for _, slot in pairs(inventory) do
            if type(slot) == 'table' and type(slot.name) == 'string' then
                have[slot.name] = (have[slot.name] or 0) + (tonumber(slot.count) or 0)
            end
        end
        return have
    end
    for item in pairs(items or {}) do
        local okCount, count = pcall(function() return exports.te_bridge:getItemCount(src, item) end)
        have[item] = okCount and tonumber(count) or 0
    end
    return have
end

--- Label and picture of an item from the inventory's catalog (kept for ITEM_TTL seconds; the catalog has no event).
function Access.itemInfo(name)
    if not itemCache or os.time() - itemCachedAt >= ITEM_TTL then
        local ok, items = pcall(function() return exports.te_bridge:getItems() end)
        itemCache, itemCachedAt = ok and type(items) == 'table' and items or {}, os.time()
    end
    local info = itemCache[name] or itemCache[tostring(name):lower()]   -- QBCore: every name in lower case
    if type(info) ~= 'table' then return { label = name } end
    return { label = info.label or name, image = info.image }
end

--- Distance of a player to a point, nil when the player has no ped.
function Access.distance(src, point)
    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil end
    local pos = GetEntityCoords(ped)
    local dx, dy, dz = pos.x - point.x, pos.y - point.y, pos.z - point.z
    return math.sqrt(dx * dx + dy * dy + dz * dz)
end
