-- The personal queue of each character: one order runs at a time, the rest wait, finished ones wait for pickup.
-- The server keeps the clock (CraftRules.advance) and checks the distance to the workbench itself; the client only
-- shows what it is sent. Orders live in the database (Store), so they survive a reconnect and a restart.

Queue = {}

local TICK_MS = 1000
local byCharacter = {}   -- [characterId] = { orders = { … }, src = number | nil }
local characterOf = {}   -- [src] = characterId
local locks = {}         -- [characterId] = true while a request of this character runs
local loading = {}       -- [characterId] = true while its orders are read from the database

local function now() return os.time() end

--- Orders of a workbench with time = 'offline' keep running when the owner logs out within range.
local function runsOffline(order)
    return order.data and order.data.time == 'offline'
end

--- May the clock of this order run right now? Background workbenches always, others while the owner stands within
--- range.work of the workbench the order was started at (its point is stored with the order).
local function mayRun(entry)
    return function(order)
        if order.background then return true end
        if not entry.src then return false end
        local point = order.data and order.data.coords
        if type(point) ~= 'table' then return false end
        local distance = Access.distance(entry.src, point)
        -- a player who is leaving may have no ped any more: keep the last state instead of pausing at the bench
        if distance == nil and runsOffline(order) then return order.startedAt ~= nil end
        return distance ~= nil and distance <= Config.range.work
    end
end

local function finish(order)
    local ok = CraftRules.roll(order.runs, order.chance, math.random)
    order.produced = ok * order.perRun
    order.failed = order.runs - ok
    Log.info('CraftFinished', order.character, {
        message = ('order %d finished: %d x %s'):format(order.id, order.produced, order.item),
        order = order.id, item = order.item, produced = order.produced, failedRuns = order.failed,
    })
    if order.failed > 0 then
        Log.info('CraftRunsFailed', order.character, {
            message = ('order %d: %d of %d runs failed'):format(order.id, order.failed, order.runs),
            order = order.id, recipe = order.recipe, failedRuns = order.failed, runs = order.runs,
        })
    end
end

--- What the client of the owner gets: every open order with the clock as of `now`.
function Queue.state(characterId)
    local entry = byCharacter[characterId]
    local list = {}
    local t = now()
    for _, order in ipairs(entry and entry.orders or {}) do
        list[#list + 1] = {
            id = order.id,
            bench = order.bench,
            benchLabel = order.data.benchLabel,
            recipe = order.recipe,
            label = order.data.label,
            image = order.data.image,
            collectAnywhere = order.data.collect == 'anywhere' or nil,
            item = order.item,
            runs = order.runs,
            total = order.seconds,
            remaining = CraftRules.left(order, t),
            status = order.status,
            paused = order.status == 'running' and order.startedAt == nil,
            amount = order.status == 'done' and ((order.produced or 0) - order.collected) or order.perRun * order.runs,
            failed = order.failed,
        }
    end
    local limits = Catalog.get().limits
    return { orders = list, limits = { active = limits.active, total = limits.total } }
end

function Queue.push(characterId)
    local entry = byCharacter[characterId]
    if entry and entry.src then
        TriggerClientEvent('te_crafting:queue', entry.src, Queue.state(characterId))
    end
end

local function changedList(changed)
    local list = {}
    for order in pairs(changed) do list[#list + 1] = order end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

--- Moves the clock of one character and stores and sends what changed.
function Queue.advance(characterId)
    local entry = byCharacter[characterId]
    if not entry then return end
    local changed, finished = CraftRules.advance(entry.orders, now(), mayRun(entry), finish)
    local list = changedList(changed)
    if #list == 0 then return end
    Store.save(list)
    Queue.push(characterId)
    if entry.src and #finished > 0 then
        for _, order in ipairs(finished) do
            TE.notify(entry.src, TE.locale('notify.finished', order.data.label or order.item, order.data.benchLabel or order.bench), 'success')
        end
    end
end

function Queue.orders(characterId)
    local entry = byCharacter[characterId]
    return entry and entry.orders or nil
end

function Queue.characterOf(src) return characterOf[src] end

--- Is `characterId` still the character this player has loaded? Unknown counts as yes.
function Queue.isCurrent(src, characterId)
    if not GetPlayerName(src) then return false end
    local ok, current = pcall(function() return exports.te_bridge:getCharacterId(src) end)
    return not ok or current == nil or tostring(current) == characterId
end

--- A character came online: load its orders, let background orders catch up, send the state.
function Queue.attach(src, characterId)
    if not Store.ready or not characterId then return end
    characterId = tostring(characterId)
    local previous = characterOf[src]
    if previous and previous ~= characterId then Queue.detach(src) end
    -- One load at a time: a second one would replace the queue with an older copy of the same orders.
    while loading[characterId] do Wait(50) end
    local entry = byCharacter[characterId]
    if not entry then
        loading[characterId] = true
        local ok, orders = pcall(Store.load, characterId)
        loading[characterId] = nil
        if not ok then
            return Log.error('OrderLoad', characterId, { message = 'orders could not be read: ' .. tostring(orders) })
        end
        if not Queue.isCurrent(src, characterId) then return end
        -- Without background a running clock cannot have kept running while the character was away (crash or
        -- restart before the pause was stored): it continues from the time stored at its last start.
        for _, order in ipairs(orders) do
            if order.status == 'running' and order.startedAt and not order.background and not runsOffline(order) then
                order.startedAt = nil
            end
        end
        entry = { orders = orders }
        byCharacter[characterId] = entry
    end
    entry.src = src
    characterOf[src] = characterId
    Queue.advance(characterId)
    Queue.push(characterId)
end

--- A character went offline or switched: stop the clock of orders that need presence, keep the rest.
function Queue.detach(src)
    local characterId = characterOf[src]
    if not characterId then return end
    characterOf[src] = nil
    local entry = byCharacter[characterId]
    if not entry then return end
    Queue.advance(characterId)
    if entry.src ~= src then return end   -- back already while the clock was stored
    entry.src = nil
    local paused = {}
    local t = now()
    for _, order in ipairs(entry.orders) do
        if order.status == 'running' and order.startedAt and not order.background and not runsOffline(order) then
            order.remaining, order.startedAt = CraftRules.left(order, t), nil
            paused[#paused + 1] = order
        end
    end
    Store.save(paused)
    if byCharacter[characterId] == entry and not entry.src then byCharacter[characterId] = nil end
end

--- The copy in memory differs from the database: read it again. Only inside Queue.locked.
function Queue.reload(characterId)
    local entry = byCharacter[characterId]
    if not entry then return end
    entry.orders = Store.load(characterId)
    Queue.push(characterId)
end

--- Runs fn while no other request of this character runs; false when one does (double click, two events at once).
function Queue.locked(characterId, fn)
    if locks[characterId] then return false, 'busy' end
    locks[characterId] = true
    local result = table.pack(pcall(fn))
    locks[characterId] = nil
    if not result[1] then
        Log.error('RequestFailed', characterId, { message = tostring(result[2]) })
        return false, 'failed'
    end
    return table.unpack(result, 2, result.n)
end

--- Adds a stored order to the loaded queue and starts it when nothing runs.
function Queue.add(characterId, order)
    local entry = byCharacter[characterId]
    if not entry then return end
    for _, known in ipairs(entry.orders) do
        if known.id == order.id then return Queue.push(characterId) end   -- read by a load in between
    end
    entry.orders[#entry.orders + 1] = order
    Queue.advance(characterId)
    Queue.push(characterId)
end

function Queue.remove(characterId, orderId)
    local entry = byCharacter[characterId]
    if not entry then return end
    for i, order in ipairs(entry.orders) do
        if order.id == orderId then
            table.remove(entry.orders, i)
            break
        end
    end
    Queue.advance(characterId)
    Queue.push(characterId)
end

--- Online characters whose queue has an order that is not done: only these need the clock.
local function busy()
    local list = {}
    for characterId, entry in pairs(byCharacter) do
        if entry.src then
            local head = CraftRules.head(entry.orders)
            if head then list[#list + 1] = characterId end
        end
    end
    return list
end

CreateThread(function()
    while true do
        Wait(TICK_MS)
        for _, characterId in ipairs(busy()) do
            if not locks[characterId] then Queue.advance(characterId) end
        end
    end
end)
