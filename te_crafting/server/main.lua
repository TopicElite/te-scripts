-- Requests of the window: open a workbench, start an order, collect one. The client only names what it wants;
-- workbench, distance, access, recipe, variant, runs, limits and items are checked here on every request.

local function benchList(catalog)
    local list = {}
    for _, bench in pairs(catalog.workbenches) do
        list[#list + 1] = {
            id = bench.id, label = bench.label, coords = bench.coords, heading = bench.heading,
            model = bench.model, blip = bench.blip, marker = bench.marker,
        }
    end
    table.sort(list, function(a, b) return a.id < b.id end)
    return list
end

local function itemView(name)
    local info = Access.itemInfo(name)
    return info.label, info.image
end

--- Checks workbench, distance and access. Returns bench, who or nil and a reason.
local function reach(src, benchId)
    if not Store.ready then return nil, 'unavailable' end
    local bench = CraftRules.isId(benchId) and Catalog.get().workbenches[benchId]
    if not bench then
        Log.suspicious(src, 'unknown workbench', { workbench = tostring(benchId) })
        return nil, 'bench'
    end
    local distance = Access.distance(src, bench.coords)
    if not distance or distance > Config.range.open then return nil, 'far' end
    local who = Access.who(src)
    if not who then return nil, 'no_character' end
    local allowed, why = CraftRules.benchAccess(bench, who)
    if not allowed then return nil, why end
    return bench, who
end

--- A picture reference of the catalogue (an https address or an item name) as an address the window can load.
local function pictureOf(ref)
    if not ref then return nil end
    if ref:find('^https://') then return ref end
    local _, image = itemView(ref)
    return image
end

local function recipeView(catalog, recipe, have, bench)
    local variants = {}
    for _, v in ipairs(recipe.variants) do
        local label, image = itemView(v.item)
        variants[#variants + 1] = {
            id = v.id, label = v.label or recipe.label or label, item = v.item, image = image, count = v.count,
            duration = v.duration,
        }
    end
    local ingredients = {}
    for _, ing in ipairs(recipe.ingredients) do
        local label, image = itemView(ing.item)
        ingredients[#ingredients + 1] = {
            item = ing.item, label = label, image = image, count = ing.count, tool = ing.count == 0,
            have = tonumber(have[ing.item]) or 0,
        }
    end
    if bench.tool then
        local label, image = itemView(bench.tool)
        ingredients[#ingredients + 1] = { item = bench.tool, label = label, image = image, count = 0, tool = true,
            have = tonumber(have[bench.tool]) or 0 }
    end
    local first = variants[1]
    return {
        id = recipe.id,
        category = recipe.category,
        label = recipe.label or first.label,
        -- the recipe's own picture, then its category's, then the result's
        image = pictureOf(recipe.image) or pictureOf(catalog.categories[recipe.category]
            and catalog.categories[recipe.category].image) or first.image,
        min = recipe.min,
        max = recipe.max,
        chance = recipe.chance,
        variants = variants,
        ingredients = ingredients,
        maxRuns = CraftRules.maxRuns(recipe, have, bench.tool),
    }
end

--- Everything the window shows for one workbench.
local function view(src, bench, who)
    local catalog = Catalog.get()
    local ids = CraftRules.usableRecipes(catalog, bench, who)
    if #ids == 0 then return nil end
    local have = Access.carried(src)
    local recipes, categories, seen = {}, {}, {}
    for _, id in ipairs(ids) do
        local recipe = catalog.recipes[id]
        recipes[#recipes + 1] = recipeView(catalog, recipe, have, bench)
        if not seen[recipe.category] then
            seen[recipe.category] = true
            local category = catalog.categories[recipe.category]
            categories[#categories + 1] = { id = category.id, label = category.label, image = pictureOf(category.image) }
        end
    end
    return {
        bench = { id = bench.id, label = bench.label, background = bench.background, time = bench.time },
        categories = categories,
        recipes = recipes,
        queue = Queue.state(who.character),
    }
end

local function ensureQueue(src, who)
    if not Queue.orders(who.character) then Queue.attach(src, who.character) end
    return Queue.orders(who.character)
end

TE.callback.register('open', function(src, benchId)
    local bench, who = reach(src, benchId)
    if not bench then return false, who end
    ensureQueue(src, who)
    local data = view(src, bench, who)
    if not data then return false, 'empty' end
    return true, data
end)

local function giveBack(src, items, characterId)
    for item, count in pairs(items) do
        local ok, added = pcall(function() return exports.te_bridge:addItem(src, item, count) end)
        if not ok or added == false then
            Log.error('RefundFailed', characterId, { message = ('%d x %s could not be returned'):format(count, item),
                item = item, count = count })
        end
    end
end

TE.callback.register('craft', function(src, benchId, recipeId, variantId, runs)
    local bench, who = reach(src, benchId)
    if not bench then return false, who end
    local catalog = Catalog.get()
    local plan, why = CraftRules.plan(catalog, bench.id, recipeId, variantId, runs, who)
    if not plan then
        Log.suspicious(src, why, { workbench = bench.id, recipe = tostring(recipeId), variant = tostring(variantId),
            runs = tostring(runs) })
        return false, why
    end
    if not ensureQueue(src, who) then return false, 'unavailable' end

    return Queue.locked(who.character, function()
        local orders = Queue.orders(who.character)
        if not orders then return false, 'unavailable' end
        local fits, full = CraftRules.withinLimits(orders, catalog.limits)
        if not fits then return false, full end

        local needed = {}
        for item in pairs(plan.consume) do needed[item] = true end
        for _, item in ipairs(plan.tools) do needed[item] = true end
        local missing = CraftRules.missing(plan, Access.carried(src, needed))
        if #missing > 0 then return false, 'missing' end

        local taken = {}
        for item, count in pairs(plan.consume) do
            local ok, removed = pcall(function() return exports.te_bridge:removeItem(src, item, count) end)
            if not ok or not removed then
                giveBack(src, taken, who.character)
                return false, 'missing'
            end
            taken[item] = count
        end

        local label = plan.variant.label or plan.recipe.label or itemView(plan.item)
        local _, image = itemView(plan.item)
        local refund = plan.recipe.refundOnFail
        if refund == nil then refund = Config.refundOnFail == true end
        local order = {
            character = who.character,
            bench = bench.id,
            recipe = plan.recipe.id,
            variant = plan.variant.id,
            item = plan.item,
            perRun = plan.perRun,
            runs = plan.runs,
            seconds = plan.seconds,
            chance = plan.recipe.chance,
            background = bench.background,
            status = 'waiting',
            remaining = plan.seconds,
            failed = 0,
            collected = 0,
            data = {
                label = label, image = image, benchLabel = bench.label, coords = bench.coords,
                category = plan.recipe.category, consumed = taken, refundOnFail = refund,
                metadata = plan.recipe.metadata, time = bench.time,
                collect = bench.collect or Config.collect,
            },
        }
        if not Store.insert(order) then
            giveBack(src, taken, who.character)
            return false, 'failed'
        end
        local wasIdle = CraftRules.head(orders) == nil
        Queue.add(who.character, order)
        Log.info('CraftStarted', src, {
            message = ('%s started %d x %s at %s'):format(who.character, plan.count, plan.item, bench.id),
            character = who.character, workbench = bench.id, workbenchLabel = bench.label, recipe = plan.recipe.id,
            category = plan.recipe.category, variant = plan.variant.id, item = plan.item, count = plan.count,
            runs = plan.runs, secondsPerRun = plan.secondsPerRun, seconds = plan.seconds, consumed = taken,
            order = order.id,
        })
        TE.notify(src, TE.locale(wasIdle and 'notify.started' or 'notify.queued', label), 'success')
        return true
    end)
end)

--- The largest amount up to `amount` the player can carry (binary search over canCarryItem).
local function carryable(src, item, amount)
    local function can(n)
        local ok, yes = pcall(function() return exports.te_bridge:canCarryItem(src, item, n) end)
        return ok and yes == true
    end
    if can(amount) then return amount end
    local low, high = 0, amount - 1
    while low < high do
        local mid = math.floor((low + high + 1) / 2)
        if can(mid) then low = mid else high = mid - 1 end
    end
    return low
end

--- Where a finished order can be picked up: at its own workbench, or, when its workbench allows it, at the workbench
--- the player has open, as long as the player may use that one.
local function collectableHere(src, order, benchId)
    local distance = Access.distance(src, order.data.coords)
    if distance and distance <= Config.range.open then return true end
    if order.data.collect ~= 'anywhere' or not benchId then return false end
    return reach(src, benchId) ~= nil
end

TE.callback.register('collect', function(src, orderId, benchId)
    orderId = tonumber(orderId)
    local characterId = Queue.characterOf(src)
    local orders = characterId and Queue.orders(characterId)
    if not orders or not orderId or not Queue.isCurrent(src, characterId) then return false, 'no_character' end
    local function find()
        for _, o in ipairs(Queue.orders(characterId) or {}) do
            if o.id == orderId then return o end
        end
    end
    local order = find()
    if not order then
        Log.suspicious(src, 'collect of an unknown order', { order = tostring(orderId) })
        return false, 'order'
    end
    if order.status ~= 'done' then return false, 'not_done' end
    if not collectableHere(src, order, benchId) then return false, 'far_collect' end

    return Queue.locked(characterId, function()
        -- the checks above may have waited: the order can be collected, cancelled or loaded again since
        order = find()
        if not order or order.status ~= 'done' then return false, 'order' end
        local left = (order.produced or 0) - order.collected
        local given = 0
        if left > 0 then
            given = carryable(src, order.item, left)
            if given == 0 then return false, 'full' end
            -- booked first, so a second request or an older copy of the queue finds nothing to hand out
            if not Store.claim(order, given) then
                Queue.reload(characterId)
                return false, 'order'
            end
            local ok, added = pcall(function() return exports.te_bridge:addItem(src, order.item, given, order.data.metadata) end)
            if not ok or not added then
                Store.unclaim(order, given)
                return false, 'full'
            end
            order.collected = order.collected + given
        end
        Log.info('CraftCollected', src, {
            message = ('%s collected %d x %s'):format(characterId, given, order.item),
            character = characterId, item = order.item, count = given, order = order.id,
        })
        if order.collected >= (order.produced or 0) then
            if Store.delete(order) and order.failed > 0 and order.data.refundOnFail then
                giveBack(src, CraftRules.refund(order, order.failed), characterId)
            end
            Queue.remove(characterId, order.id)
        else
            Queue.push(characterId)
        end
        if given > 0 and given < left then
            TE.notify(src, TE.locale('notify.partial', given, left), 'warning')
        elseif given > 0 then
            TE.notify(src, TE.locale('notify.collected', given, order.data.label or order.item), 'success')
        else
            TE.notify(src, TE.locale('notify.all_failed'), 'error')
        end
        return true
    end)
end)

TE.callback.register('benches', function()
    return benchList(Catalog.get())
end)

TE.callback.register('queue', function(src)
    local characterId = Queue.characterOf(src)
    if not characterId then return nil end
    return Queue.state(characterId)
end)

Catalog.onChange(function(catalog)
    TriggerClientEvent('te_crafting:benches', -1, benchList(catalog))
end)

AddEventHandler('te_bridge:characterLoaded', function(src, character)
    Queue.attach(src, character and character.id)
end)
AddEventHandler('te_bridge:characterUnloaded', function(src) Queue.detach(src) end)
AddEventHandler('playerDropped', function() Queue.detach(source) end)

CreateThread(function()
    math.randomseed(os.time())
    if not Store.setup() then return end
    Catalog.reload()
    local ok, sources = pcall(function() return exports.te_bridge:getCharacterSources() end)
    for _, src in ipairs(ok and sources or {}) do
        local okId, characterId = pcall(function() return exports.te_bridge:getCharacterId(src) end)
        if okId and characterId then Queue.attach(src, characterId) end
    end
end)
