-- Team tools: look at and cancel the orders of a character, optionally with the ingredients back. As console/ACE
-- commands and as exports for other resources (a staff menu, the panel through te_staff).

local function ordersOf(characterId)
    local loaded = Queue.orders(characterId)
    if loaded then return loaded, true end
    return Store.load(characterId), false
end

local function summary(order)
    return {
        id = order.id, workbench = order.bench, recipe = order.recipe, variant = order.variant, item = order.item,
        runs = order.runs, status = order.status, remaining = CraftRules.left(order, os.time()),
        produced = order.produced, collected = order.collected, failed = order.failed,
        consumed = order.data.consumed,
    }
end

--- The open orders of a character (online or not): { { id, workbench, recipe, item, runs, status, remaining … } }.
local function GetOrders(characterId)
    if not Store.ready or characterId == nil then return {} end
    local list = {}
    for _, order in ipairs(ordersOf(tostring(characterId))) do list[#list + 1] = summary(order) end
    return list
end

--- Cancels an order. refund = true gives the ingredients of the runs back whose result was not collected yet, which
--- needs the owner online.
--- Returns true or { error = reason }: order, offline, failed.
local function CancelOrder(orderId, refund, actor)
    orderId = tonumber(orderId)
    if not Store.ready or not orderId then return { error = 'order' } end
    local order = Store.loadOne(orderId)
    if not order then return { error = 'order' } end
    local src = nil
    local okSrc, found = pcall(function() return exports.te_bridge:getSourceByCharacterId(order.character) end)
    if okSrc then src = tonumber(found) end
    if refund and not src then return { error = 'offline' } end

    local run = function()
        -- read again: the owner may have collected since, and what was handed out is not refunded
        order = Store.loadOne(orderId)
        if not order or not Store.delete(order) then return false end
        if refund then
            for item, count in pairs(CraftRules.refund(order, CraftRules.openRuns(order))) do
                pcall(function() return exports.te_bridge:addItem(src, item, count) end)
            end
        end
        return true
    end
    local character = order.character
    local done
    if Queue.orders(character) then
        done = Queue.locked(character, run)
        if done then Queue.remove(character, orderId) end
    else
        done = run()
    end
    if not done then return { error = 'failed' } end

    Log.info('CraftCancelled', order.character, {
        message = ('order %d of %s cancelled by %s%s'):format(order.id, order.character, tostring(actor or 'console'),
            refund and ' with refund' or ''),
        order = order.id, recipe = order.recipe, item = order.item, refund = refund == true,
        consumed = order.data.consumed, by = actor,
    }, { team = { category = 'crafting', target = order.character, actor = actor } })
    if src then TE.notify(src, TE.locale('notify.cancelled', order.data.label or order.item), 'warning') end
    return true
end

exports('GetOrders', GetOrders)
exports('CancelOrder', CancelOrder)

local function reply(src, line)
    if src == 0 then print(line) else TriggerClientEvent('te_crafting:adminLine', src, line) end
end

local function actorOf(src)
    if src == 0 then return 'console' end
    local ok, name = pcall(function() return exports.te_bridge:getCharacterName(src) end)
    return ('%s (%d)'):format(ok and name or GetPlayerName(src) or '?', src)
end

--- A server id of an online player or a character id.
local function characterFrom(arg)
    local id = tonumber(arg)
    if id and GetPlayerName(id) then
        local ok, characterId = pcall(function() return exports.te_bridge:getCharacterId(id) end)
        return ok and characterId or nil
    end
    return arg
end

TE.command('crafting_orders', { restricted = true }, function(src, args)
    local characterId = args[1] and characterFrom(args[1])
    if not characterId then return reply(src, TE.locale('admin.usage_orders')) end
    local list = GetOrders(characterId)
    if #list == 0 then return reply(src, TE.locale('admin.none', tostring(characterId))) end
    for _, o in ipairs(list) do
        reply(src, TE.locale('admin.line', o.id, o.status, o.runs, o.item, o.workbench, o.remaining))
    end
end)

TE.command('crafting_cancel', { restricted = true }, function(src, args)
    local refund = args[2] == 'refund' or args[2] == '1' or args[2] == 'true'
    local result = CancelOrder(args[1], refund, actorOf(src))
    if result == true then
        reply(src, TE.locale('admin.cancelled', tostring(args[1])))
    else
        reply(src, TE.locale('admin.error.' .. tostring(result.error)))
    end
end)
