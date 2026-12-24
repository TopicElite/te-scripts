Address = {}

local TAG = 'te_housing:address'
local BATCH = 25
local TIMEOUT = 20000
local MAX_PART = 60
local MAX_STREET = 120
local MAX_POSTAL = 10

local known = {}
local queue = {}
local queued = {}
local failed = {}
local silent = {}
local job
local tokens = 0

local function validEnter(entry)
    local enter = entry and entry.enter
    return type(enter) == 'table' and tonumber(enter.x) and tonumber(enter.y) and tonumber(enter.z) and enter or nil
end

-- Postal codes from a JSON list [{ code, x, y }] of another resource (Config.Postals, e.g. new-postalList.json of a
-- nearest-postal resource), loaded once.
local postalList = nil

local function loadPostals()
    if postalList then return postalList end
    postalList = {}
    local source = Config.Postals or {}
    if (source.resource or '') == '' then return postalList end
    local raw = LoadResourceFile(source.resource, source.file or 'new-postalList.json')
    local ok, list = pcall(json.decode, raw or '')
    if not ok or type(list) ~= 'table' then return postalList end
    for _, entry in ipairs(list) do
        if tonumber(entry.x) and tonumber(entry.y) and entry.code then
            postalList[#postalList + 1] = { x = tonumber(entry.x), y = tonumber(entry.y), code = tostring(entry.code) }
        end
    end
    return postalList
end

local function postalAt(enter)
    local list = loadPostals()
    local x, y = tonumber(enter.x), tonumber(enter.y)
    local best, bestCode = nil, nil
    for i = 1, #list do
        local dx, dy = list[i].x - x, list[i].y - y
        local d = dx * dx + dy * dy
        if not best or d < best then best, bestCode = d, list[i].code end
    end
    if not bestCode or bestCode == '' or #bestCode > MAX_POSTAL then return nil end
    return bestCode
end

local function write(houseId, column, value)
    local entry = known[houseId] or {}
    known[houseId] = entry

    if entry[column] == value then return false end

    local affected = DB.Update(('UPDATE `te_housing_all_houses` SET `%s` = @value WHERE `house_id` = @house_id'):format(column), {
        ['@value'] = value,
        ['@house_id'] = houseId,
    })

    if affected > 0 then
        entry[column] = value
        return true
    end

    return false
end

local function updatePostal(houseId)
    local enter = validEnter(AllHouses[houseId])
    if not enter then return false end

    local postal = postalAt(enter)
    if not postal then return false end

    return write(houseId, 'postal', postal)
end

local function enqueue(houseId, front)
    if queued[houseId] then return end
    queued[houseId] = true

    if front then
        table.insert(queue, 1, houseId)
    else
        queue[#queue + 1] = houseId
    end
end

local function pickPlayer(prefer)
    if prefer and not silent[prefer] and FW.GetIdentifier(prefer) then return prefer end

    for _, src in ipairs(FW.GetPlayers()) do
        if not silent[src] and FW.GetIdentifier(src) then return src end
    end

    return nil
end

local function nextBatch()
    local list = {}

    while #queue > 0 and #list < BATCH do
        local houseId = table.remove(queue, 1)
        queued[houseId] = nil

        local enter = not failed[houseId] and validEnter(AllHouses[houseId])
        if enter then
            list[#list + 1] = { id = houseId, x = enter.x + 0.0, y = enter.y + 0.0, z = enter.z + 0.0 }
        end
    end

    return list
end

local function requeue(ids)
    for houseId in pairs(ids) do enqueue(houseId, true) end
end

local function dispatch(prefer)
    if job or not HousingReady or #queue == 0 then return end

    local src = pickPlayer(prefer)
    if not src then return end

    local list = nextBatch()
    if #list == 0 then return end

    tokens = tokens + 1
    local token = tokens
    local ids = {}
    for _, point in ipairs(list) do ids[point.id] = true end

    job = { src = src, token = token, ids = ids }
    TriggerClientEvent('te_housing:address:resolve', src, token, list)

    SetTimeout(TIMEOUT, function()
        if not job or job.token ~= token then return end

        job = nil
        silent[src] = true
        requeue(ids)
        Log.Debug(TAG, 'player %s did not answer the street lookup, %d house(s) queued again', src, #list)
        dispatch()
    end)
end

local function clean(value)
    if type(value) ~= 'string' then return nil end

    value = value:gsub('%c', ''):gsub('^%s+', ''):gsub('%s+$', '')
    if value == '' or #value > MAX_PART then return nil end
    return value
end

RegisterNetEvent('te_housing:address:resolved', function(token, results)
    local src = source
    if not job or job.src ~= src or job.token ~= token then return end
    if type(results) ~= 'table' then results = {} end

    local ids = job.ids
    job = nil

    local saved = 0

    for houseId in pairs(ids) do
        local pair = results[houseId]
        local street = type(pair) == 'table' and clean(pair[1]) or nil
        local cross = type(pair) == 'table' and clean(pair[2]) or nil

        if street and AllHouses[houseId] then
            if cross and cross ~= street then street = street .. ' / ' .. cross end
            if #street > MAX_STREET then street = street:sub(1, MAX_STREET) end

            if write(houseId, 'street', street) then saved = saved + 1 end
        else
            failed[houseId] = true
        end
    end

    if saved > 0 then
        Log.Debug(TAG, 'stored the street of %d house(s), %d still open', saved, #queue)
    end

    dispatch(src)
end)

function Address.Refresh(houseId, src)
    houseId = tostring(houseId)
    if not AllHouses[houseId] then return end

    CreateThread(function()
        updatePostal(houseId)

        failed[houseId] = nil
        if src then silent[src] = nil end
        enqueue(houseId, true)
        dispatch(src)
    end)
end

function Address.Offer(src)
    silent[src] = nil
    dispatch(src)
end

function Address.Start()
    for _, row in ipairs(DB.Query('SELECT `house_id`, `street`, `postal` FROM `te_housing_all_houses`')) do
        known[tostring(row.house_id)] = { street = row.street, postal = row.postal }
    end

    local postals, missing = 0, 0

    for houseId in pairs(AllHouses) do
        if updatePostal(houseId) then postals = postals + 1 end

        local entry = known[houseId]
        if not entry or not entry.street or entry.street == '' then
            enqueue(houseId)
            missing = missing + 1
        end
    end

    if postals > 0 then
        Log.Debug(TAG, 'set the postal code of %d house(s)', postals)
    end

    if #loadPostals() == 0 then
        Log.Info(TAG, 'no postal code list (Config.Postals), postal codes stay empty')
    end

    if missing > 0 then
        Log.Debug(TAG, '%d house(s) without a street, they are filled in by the next player online', missing)
    end

    dispatch()
end

AddEventHandler('playerDropped', function()
    local src = source
    silent[src] = nil

    if job and job.src == src then
        local ids = job.ids
        job = nil
        requeue(ids)
        dispatch()
    end
end)
