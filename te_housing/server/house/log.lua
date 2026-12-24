-- Log of a house: who went in, what came out of the stash, who got a key.
-- Only the owner may read it. main.lua creates the table together with
-- the rest of the schema.
--
-- Writing never blocks. Housing.Log is called in event handlers and in the
-- inventory hook of ox, and none of them should wait for the database.

local RES = GetCurrentResourceName()

-- Order of the filter in the UI.
local KINDS = {
    'enter', 'stash_in', 'stash_out', 'key_give', 'key_remove', 'upkeep_water',
    'upkeep_plant', 'upkeep_fix', 'upkeep_craftsman', 'upkeep_power', 'upkeep_auto',
    'robbery', 'alarm',
}

-- The filter has one row per topic; these entries are filed under another one.
local FILED_AS = {
    upkeep_auto_on  = 'upkeep_auto',
    upkeep_auto_off = 'upkeep_auto',
    -- entries from the time before the new house upkeep
    plant        = 'upkeep_water',
    repair       = 'upkeep_fix',
    power_order  = 'upkeep_power',
    power_refill = 'upkeep_power',
    power_sub    = 'upkeep_auto',
    power_unsub  = 'upkeep_auto',
}

-- src:houseId:item -> open stash entry. Whoever stores ten stacks one by one gets
-- one row instead of ten; it is only written once nothing was added for a minute.
local pending = {}
local STASH_GAP = 60000

-- A deleted house gets no more rows, not even from a stash entry
-- that was still open in the minute before.
local function insert(houseId, kind, name, data, now)
    if not Houses[houseId] then return end

    DB.Async([[
        INSERT INTO `te_housing_log` (`house_id`, `created_at`, `kind`, `name`, `data`)
        VALUES (@house, @now, @kind, @name, @data)
    ]], {
        ['@house'] = houseId,
        ['@now']   = now,
        ['@kind']  = kind,
        ['@name']  = name,
        ['@data']  = data,
    })
end

--- actor is a server id or nil. It is resolved right away, the player may be
--- gone a second later.
function Housing.Log(houseId, kind, actor, data)
    insert(houseId, kind, actor and FW.GetName(actor) or nil, data and json.encode(data) or nil, os.time())
end

local function describe(kind, name, data)
    local L = Lang.log
    name = name or L.someone

    if kind == 'enter' then
        return (L['enter_' .. tostring(data.role)] or L.enter_owner):format(name)
    elseif kind == 'stash_in' or kind == 'stash_out' then
        return L[kind]:format(name, math.floor(tonumber(data.count) or 0), tostring(data.item or '?'))
    elseif kind == 'prop_staff' then
        local text = L['prop_staff_' .. tostring(data.action)]
        if text then return text:format(name, tostring(data.item or '?')) end
    elseif kind == 'key_give' or kind == 'key_remove' then
        return L[kind]:format(name, tostring(data.target or L.someone))
    elseif kind == 'robbery' then
        local stage = tonumber(data.alarm)
        if stage and stage > 0 then return L.robbery_stage:format(math.floor(stage)) end
        return L.robbery
    elseif kind == 'alarm' then
        return L['alarm_' .. tostring(data.reason)] or L.alarm
    end

    local text = L[kind]
    return type(text) == 'string' and text:format(name) or kind
end

TE.callback.register('log:list', function(src, houseId)
    houseId = houseId and tostring(houseId)
    local house = houseId and Houses[houseId]
    if not house then
        Notify({ target = src, description = Lang.common.no_house, type = 'error' })
        return { success = false }
    end

    -- Deliberately not Housing.Perm: not even a key with 'management' reads along
    -- here, the log shows what the other key holders do.
    if house.owner ~= FW.GetIdentifier(src) then
        Notify({ target = src, description = Lang.log.owner_only, type = 'error' })
        return { success = false }
    end

    -- The log of a house outlasts moving out. What happened before the contract of the current
    -- resident does not belong in their menu. Houses without contract_start date from the time
    -- when moving out still deleted the log, there everything is theirs.
    local since = os.time() - Config.Log.days * 86400
    if house.contract_start and house.contract_start > since then
        since = house.contract_start
    end

    local rows = DB.Query(([[
        SELECT `created_at`, `kind`, `name`, `data` FROM `te_housing_log`
        WHERE `house_id` = @house AND `created_at` >= @since
        ORDER BY `created_at` DESC, `id` DESC
        LIMIT %d
    ]]):format(math.floor(Config.Log.limit)), {
        ['@house'] = houseId,
        ['@since'] = since,
    })

    local entries = {}
    for _, row in ipairs(rows) do
        entries[#entries + 1] = {
            time = tonumber(row.created_at),
            kind = FILED_AS[row.kind] or row.kind,
            name = row.name,
            text = describe(row.kind, row.name, Housing.Decode(row.data) or {}),
        }
    end

    local kinds = {}
    for _, kind in ipairs(KINDS) do
        kinds[#kinds + 1] = { kind = kind, label = Lang.log.kinds[kind] }
    end

    return { success = true, entries = entries, kinds = kinds, days = Config.Log.days }
end)

local function stashHouse(inventory)
    local prefix = Config.Warehouse.stashPrefix
    if type(inventory) ~= 'string' or inventory:sub(1, #prefix) ~= prefix then return nil end

    local houseId = inventory:sub(#prefix + 1)
    return Houses[houseId] and houseId or nil
end

local function flush(key)
    local entry = pending[key]
    pending[key] = nil

    -- In and out again: nothing changed in the stash.
    if entry.count == 0 then return end

    insert(entry.houseId, entry.count > 0 and 'stash_in' or 'stash_out', entry.name,
        json.encode({ item = entry.label, count = math.abs(entry.count) }), entry.at)
end

--- count is positive going in and negative going out. The name is captured on the first move,
--- by the time it is written the player may be gone already.
local function logMove(houseId, src, slot, count)
    if not houseId or type(slot) ~= 'table' then return end

    local key = ('%d:%s:%s'):format(src, houseId, slot.name)
    local entry = pending[key]

    if not entry then
        entry = { houseId = houseId, src = src, name = FW.GetName(src), label = slot.label or slot.name, count = 0, seq = 0 }
        pending[key] = entry
    end

    entry.count = entry.count + count
    entry.at = os.time()
    entry.seq = entry.seq + 1

    local seq = entry.seq
    SetTimeout(STASH_GAP, function()
        if pending[key] == entry and entry.seq == seq then flush(key) end
    end)
end

-- ox calls the hook before the move. Whatever still fails afterwards (weight,
-- container) is in the log anyway - ox has no hook after the move.
-- Never return false, that cancels the move.
--
-- With 'swap' two whole stacks change sides, then each one's own amount
-- counts and not payload.count.
local function onSwap(payload)
    if payload.fromInventory == payload.toInventory then return end

    local from = stashHouse(payload.fromInventory)
    local to = stashHouse(payload.toInventory)
    if not from and not to then return end

    local src = payload.source
    local item = payload.fromSlot
    local count = payload.action == 'swap' and item.count or payload.count

    logMove(to, src, item, count)
    logMove(from, src, item, -count)

    if payload.action == 'swap' and type(payload.toSlot) == 'table' then
        logMove(from, src, payload.toSlot, payload.toSlot.count)
        logMove(to, src, payload.toSlot, -payload.toSlot.count)
    end
end

-- Item hook of the inventory (te_bridge, only inventories with hooks): every move in or out of a house stash.
-- The filter is checked here, a hook of te_bridge sees every swap.
local prefix = '^' .. Config.Warehouse.stashPrefix:gsub('%p', '%%%0')

local function filtered(payload)
    if type(payload) ~= 'table' then return end
    local from, to = tostring(payload.fromInventory or ''), tostring(payload.toInventory or '')
    if from:find(prefix) or to:find(prefix) then onSwap(payload) end
end

local function registerHook()
    exports.te_bridge:registerInventoryHook('swapItems', filtered)
end

registerHook()

-- a restart of the inventory takes the hook with it, housing keeps running
AddEventHandler('onResourceStart', function(resource)
    if resource == exports.te_bridge:getInventorySystem() then registerHook() end
end)

AddEventHandler('playerDropped', function()
    for key, entry in pairs(pending) do
        if entry.src == source then flush(key) end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    for key in pairs(pending) do
        flush(key)
    end
end)

CreateThread(function()
    while not HousingReady do Wait(500) end

    while true do
        local removed = DB.Update('DELETE FROM `te_housing_log` WHERE `created_at` < @before', {
            ['@before'] = os.time() - Config.Log.days * 86400,
        })

        if removed > 0 then
            Log.Debug(RES, 'removed %d log entries older than %d days', removed, Config.Log.days)
        end

        Wait(86400 * 1000)
    end
end)
