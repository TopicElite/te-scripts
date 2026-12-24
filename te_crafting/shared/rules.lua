-- Pure rules of te_crafting: catalog checks, access, order requests, limits and the queue clock. No natives and
-- no exports, so the Lua tests run it outside of FiveM. The server feeds it with what te_bridge reports.

CraftRules = {}

local ID_PATTERN = "^[%w_%-%.:]+$"
local MAX_RUNS = 1000
local MAX_SECONDS = 7 * 24 * 3600

local function isId(value)
    return type(value) == "string" and #value > 0 and #value <= 64 and value:match(ID_PATTERN) ~= nil
end
CraftRules.isId = isId

local function int(value)
    local n = tonumber(value)
    if not n or n ~= n or n == math.huge or n == -math.huge then return nil end
    if n ~= math.floor(n) then return nil end
    return n
end

local function text(value, fallback)
    if type(value) ~= "string" then return fallback end
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    if value == "" then return fallback end
    return value:sub(1, 100)
end

local function sortedKeys(map)
    local keys = {}
    for key in pairs(map) do keys[#keys + 1] = key end
    table.sort(keys)
    return keys
end

--- Job rule from { 'chef' } or { chef = 2 } into { [job] = minimum grade }; nil when none is given.
function CraftRules.jobMap(value)
    if type(value) ~= "table" then return nil end
    local map, any = {}, false
    for key, grade in pairs(value) do
        if type(key) == "number" and isId(grade) then
            map[grade], any = map[grade] or 0, true
        elseif isId(key) then
            map[key], any = math.max(0, int(grade) or 0), true
        end
    end
    return any and map or nil
end

local function idList(value)
    local list, seen = {}, {}
    if type(value) ~= "table" then return list end
    for _, id in ipairs(value) do
        if isId(id) and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    return list
end

local function point(value)
    if type(value) ~= "table" then return nil end
    local x, y, z = tonumber(value.x or value[1]), tonumber(value.y or value[2]), tonumber(value.z or value[3])
    if not (x and y and z) then return nil end
    return { x = x, y = y, z = z }
end

local function cleanIngredients(list, where, problems)
    local out = {}
    if type(list) ~= "table" then return out end
    for i, entry in ipairs(list) do
        local item, count = type(entry) == "table" and entry.item, type(entry) == "table" and int(entry.count)
        if not isId(item) then
            problems[#problems + 1] = ("%s: ingredient %d has no valid item"):format(where, i)
        elseif not count or count < 0 then
            problems[#problems + 1] = ("%s: ingredient %s needs a whole count of 0 or more"):format(where, item)
        else
            out[#out + 1] = { item = item, count = count }
        end
    end
    return out
end

local function cleanVariant(raw, base, where, problems)
    local count = int(raw.count or base.count)
    local duration = int(raw.duration or base.duration)
    local item = raw.item or base.item
    if not isId(item) then
        problems[#problems + 1] = where .. ": no valid result item"
        return nil
    end
    if not count or count < 1 then
        problems[#problems + 1] = where .. ": count must be a whole number of 1 or more"
        return nil
    end
    if not duration or duration < 0 or duration > MAX_SECONDS then
        problems[#problems + 1] = where .. ": duration must be whole seconds between 0 and one week"
        return nil
    end
    return { id = raw.id, label = text(raw.label, base.label), item = item, count = count, duration = duration }
end

--- An image of a recipe or category: an item name (its inventory picture) or an https address; nil otherwise.
local function imageRef(value)
    if type(value) ~= "string" or value == "" or #value > 300 then return nil end
    if value:find("^https://") or isId(value) then return value end
    return nil
end

local function cleanRecipe(id, raw, categories, problems)
    local where = "recipe " .. id
    if type(raw) ~= "table" then
        problems[#problems + 1] = where .. ": not a table"
        return nil
    end
    if not categories[raw.category] then
        problems[#problems + 1] = ("%s: unknown category %s"):format(where, tostring(raw.category))
        return nil
    end
    local min, max = int(raw.min or 1), int(raw.max or raw.min or 1)
    if not min or not max or min < 1 or max < min or max > MAX_RUNS then
        problems[#problems + 1] = where .. ": min/max must be whole numbers with 1 <= min <= max"
        return nil
    end
    local chance = tonumber(raw.chance or 100)
    if not chance or chance <= 0 or chance > 100 then
        problems[#problems + 1] = where .. ": chance must be above 0 and at most 100"
        return nil
    end
    local base = { label = text(raw.label, nil), item = raw.item, count = raw.count or 1, duration = raw.duration }
    local variants = {}
    if type(raw.variants) == "table" and #raw.variants > 0 then
        local seen = {}
        for i, v in ipairs(raw.variants) do
            if type(v) ~= "table" then
                problems[#problems + 1] = ("%s: variant %d is not a table"):format(where, i)
            else
                local vid = v.id ~= nil and v.id or tostring(i)
                if not isId(vid) or seen[vid] then
                    problems[#problems + 1] = ("%s: variant %d needs a unique id"):format(where, i)
                else
                    seen[vid] = true
                    local copy = {}
                    for k, value in pairs(v) do copy[k] = value end
                    copy.id = vid
                    variants[#variants + 1] = cleanVariant(copy, base, ("%s variant %s"):format(where, vid), problems)
                end
            end
        end
    else
        local single = {}
        for k, value in pairs(base) do single[k] = value end
        single.id = "default"
        variants[1] = cleanVariant(single, base, where, problems)
    end
    if #variants == 0 then return nil end
    local ingredients = cleanIngredients(raw.ingredients, where, problems)
    local refund = raw.refundOnFail
    return {
        id = id,
        label = base.label,
        category = raw.category,
        min = min,
        max = max,
        chance = chance,
        refundOnFail = type(refund) == "boolean" and refund or nil,
        image = imageRef(raw.image),
        metadata = type(raw.metadata) == "table" and raw.metadata or nil,
        ingredients = ingredients,
        variants = variants,
    }
end

CraftRules.TIME_MODES = { range = true, offline = true, always = true }

--- A ground marker of a workbench: nil when off, else { type, colour = { r, g, b, a }, size, distance }.
local function cleanMarker(raw)
    if raw == true then raw = {} end
    if type(raw) ~= "table" then return nil end
    local c = type(raw.colour or raw.color) == "table" and (raw.colour or raw.color) or {}
    local function byte(v, default) return math.max(0, math.min(255, int(v) or default)) end
    return {
        type = math.max(0, math.min(43, int(raw.type) or 25)),
        colour = { byte(c[1] or c.r, 120), byte(c[2] or c.g, 160), byte(c[3] or c.b, 220), byte(c[4] or c.a, 140) },
        size = math.max(0.2, math.min(5.0, tonumber(raw.size) or 1.2)),
        distance = math.max(2.0, math.min(50.0, tonumber(raw.distance) or 12.0)),
    }
end

local function cleanBench(id, raw, categories, recipes, problems)
    local where = "workbench " .. id
    if type(raw) ~= "table" then
        problems[#problems + 1] = where .. ": not a table"
        return nil
    end
    local coords = point(raw.coords)
    if not coords then
        problems[#problems + 1] = where .. ": coords need x, y and z"
        return nil
    end
    local cats, only, extra = {}, nil, {}
    for _, cat in ipairs(idList(raw.categories)) do
        if categories[cat] then cats[#cats + 1] = cat
        else problems[#problems + 1] = ("%s: unknown category %s"):format(where, cat) end
    end
    if raw.recipes ~= nil then
        problems[#problems + 1] = where .. ": recipes is ambiguous, use onlyRecipes (a choice within the categories) " ..
            "or extraRecipes (recipes outside them)"
    end
    if raw.onlyRecipes ~= nil then
        only = {}
        for _, recipe in ipairs(idList(raw.onlyRecipes)) do
            if recipes[recipe] then only[#only + 1] = recipe
            else problems[#problems + 1] = ("%s: unknown recipe %s"):format(where, recipe) end
        end
    end
    for _, recipe in ipairs(idList(raw.extraRecipes)) do
        if recipes[recipe] then extra[#extra + 1] = recipe
        else problems[#problems + 1] = ("%s: unknown recipe %s"):format(where, recipe) end
    end
    local time = raw.time
    if time ~= nil and not CraftRules.TIME_MODES[time] then
        problems[#problems + 1] = where .. ": time must be range, offline or always"
        time = nil
    end
    if time == nil then time = raw.background == true and "always" or "range" end
    local collect = raw.collect
    if collect ~= nil and collect ~= "here" and collect ~= "anywhere" then
        problems[#problems + 1] = where .. ": collect must be here or anywhere"
        collect = nil
    end
    local blip = nil
    if raw.blip == true then blip = {}
    elseif type(raw.blip) == "table" then
        blip = { sprite = int(raw.blip.sprite), colour = int(raw.blip.colour or raw.blip.color), scale = tonumber(raw.blip.scale) }
    end
    return {
        id = id,
        label = text(raw.label, id),
        coords = coords,
        heading = tonumber(raw.heading) or 0.0,
        model = isId(raw.model) and raw.model or nil,
        blip = blip,
        categories = cats,
        onlyRecipes = only,
        extraRecipes = extra,
        jobs = CraftRules.jobMap(raw.jobs),
        blockedJobs = idList(raw.blockedJobs),
        noCrime = raw.noCrime == true,
        noState = raw.noState == true,
        tool = isId(raw.tool) and raw.tool or nil,
        time = time,
        background = time == "always",
        collect = collect,
        marker = cleanMarker(raw.marker),
    }
end

--- Checks a catalog { limits, categories, recipes, workbenches } and returns the usable part plus a list of
--- problems (one line each). Entries with a problem are left out, the rest stays usable.
function CraftRules.cleanCatalog(raw)
    local problems = {}
    raw = type(raw) == "table" and raw or {}
    local catalog = { categories = {}, recipes = {}, workbenches = {}, limits = {} }

    local limits = type(raw.limits) == "table" and raw.limits or {}
    catalog.limits.active = math.max(1, int(limits.active) or 5)
    catalog.limits.total = math.max(catalog.limits.active, int(limits.total) or 10)

    for _, id in ipairs(sortedKeys(type(raw.categories) == "table" and raw.categories or {})) do
        local c = raw.categories[id]
        if not isId(id) or type(c) ~= "table" then
            problems[#problems + 1] = "category " .. tostring(id) .. ": invalid id or not a table"
        else
            catalog.categories[id] = { id = id, label = text(c.label, id), image = text(c.image, nil), jobs = CraftRules.jobMap(c.jobs) }
        end
    end
    for _, id in ipairs(sortedKeys(type(raw.recipes) == "table" and raw.recipes or {})) do
        if not isId(id) then
            problems[#problems + 1] = "recipe " .. tostring(id) .. ": invalid id"
        else
            catalog.recipes[id] = cleanRecipe(id, raw.recipes[id], catalog.categories, problems)
        end
    end
    for _, id in ipairs(sortedKeys(type(raw.workbenches) == "table" and raw.workbenches or {})) do
        if not isId(id) then
            problems[#problems + 1] = "workbench " .. tostring(id) .. ": invalid id"
        else
            catalog.workbenches[id] = cleanBench(id, raw.workbenches[id], catalog.categories, catalog.recipes, problems)
        end
    end
    return catalog, problems
end

--- What changed for an operator coming from a script where these did nothing: recipes with a chance below 100 and
--- categories that require jobs. One line each, for the console and the panel.
function CraftRules.notices(catalog)
    local out = {}
    for _, id in ipairs(sortedKeys(catalog.recipes or {})) do
        local r = catalog.recipes[id]
        if r and (tonumber(r.chance) or 100) < 100 then
            out[#out + 1] = ("recipe %s succeeds per run with %d%% only"):format(id, r.chance)
        end
    end
    for _, id in ipairs(sortedKeys(catalog.categories or {})) do
        local c = catalog.categories[id]
        if c and c.jobs and next(c.jobs) then
            local jobs = sortedKeys(c.jobs)
            out[#out + 1] = ("category %s is limited to the jobs %s"):format(id, table.concat(jobs, ", "))
        end
    end
    return out
end

--- True when the catalog has nothing to craft at (no workbench).
function CraftRules.isEmpty(raw)
    return type(raw) ~= "table" or type(raw.workbenches) ~= "table" or next(raw.workbenches) == nil
end

-- ---- access ----

--- who = { jobs = { { name, grade } } (main job first, then multijobs), types = { [job] = "state" | "crime" | … } }.
--- Returns true or false and a reason: job, blocked, crime, state.
function CraftRules.jobsAllowed(rule, who)
    if not rule then return true end
    for _, job in ipairs(who.jobs or {}) do
        local min = rule[job.name]
        if min and (tonumber(job.grade) or 0) >= min then return true end
    end
    return false
end

function CraftRules.benchAccess(bench, who)
    local jobs = who.jobs or {}
    local types = who.types or {}
    for _, job in ipairs(jobs) do
        for _, blocked in ipairs(bench.blockedJobs or {}) do
            if job.name == blocked then return false, "blocked" end
        end
        if bench.noCrime and types[job.name] == "crime" then return false, "crime" end
        if bench.noState and types[job.name] == "state" then return false, "state" end
    end
    if not CraftRules.jobsAllowed(bench.jobs, who) then return false, "job" end
    return true
end

--- Ids of the recipes a workbench offers, sorted by category and id: the recipes of its categories (only those of
--- onlyRecipes when it has that list), plus extraRecipes from anywhere.
function CraftRules.benchRecipes(catalog, bench)
    local wanted, list = {}, {}
    local cats, only = {}, nil
    for _, cat in ipairs(bench.categories or {}) do cats[cat] = true end
    if bench.onlyRecipes then
        only = {}
        for _, id in ipairs(bench.onlyRecipes) do only[id] = true end
    end
    for id, recipe in pairs(catalog.recipes) do
        if cats[recipe.category] and (not only or only[id]) then wanted[id] = true end
    end
    for _, id in ipairs(bench.extraRecipes or {}) do
        if catalog.recipes[id] then wanted[id] = true end
    end
    for id in pairs(wanted) do list[#list + 1] = id end
    table.sort(list, function(a, b)
        local ca, cb = catalog.recipes[a].category, catalog.recipes[b].category
        if ca ~= cb then return ca < cb end
        return a < b
    end)
    return list
end

--- The recipes of a workbench the player may use: category job rules applied.
function CraftRules.usableRecipes(catalog, bench, who)
    local out = {}
    for _, id in ipairs(CraftRules.benchRecipes(catalog, bench)) do
        local category = catalog.categories[catalog.recipes[id].category]
        if CraftRules.jobsAllowed(category and category.jobs, who) then out[#out + 1] = id end
    end
    return out
end

-- ---- requests ----

local function findVariant(recipe, variantId)
    if variantId == nil and #recipe.variants == 1 then return recipe.variants[1] end
    for _, v in ipairs(recipe.variants) do
        if v.id == variantId then return v end
    end
    return nil
end
CraftRules.findVariant = findVariant

--- Checks what a client asks for. Returns a plan { recipe, variant, runs, consume = { [item] = n }, tools = { item },
--- item, count (all runs), seconds (all runs) } or nil and a reason: bench, recipe, variant, runs.
function CraftRules.plan(catalog, benchId, recipeId, variantId, runs, who)
    local bench = isId(benchId) and catalog.workbenches[benchId]
    if not bench then return nil, "bench" end
    if not isId(recipeId) or not catalog.recipes[recipeId] then return nil, "recipe" end
    local offered = false
    for _, id in ipairs(CraftRules.usableRecipes(catalog, bench, who or {})) do
        if id == recipeId then offered = true break end
    end
    if not offered then return nil, "recipe" end
    local recipe = catalog.recipes[recipeId]
    local variant = findVariant(recipe, variantId)
    if not variant then return nil, "variant" end
    runs = int(runs)
    if not runs or runs < recipe.min or runs > recipe.max then return nil, "runs" end

    local consume, tools, seenTool = {}, {}, {}
    for _, ing in ipairs(recipe.ingredients) do
        if ing.count == 0 then
            if not seenTool[ing.item] then seenTool[ing.item] = true tools[#tools + 1] = ing.item end
        else
            consume[ing.item] = (consume[ing.item] or 0) + ing.count * runs
        end
    end
    if bench.tool and not seenTool[bench.tool] then tools[#tools + 1] = bench.tool end
    return {
        bench = bench, recipe = recipe, variant = variant, runs = runs,
        consume = consume, tools = tools,
        item = variant.item, count = variant.count * runs, perRun = variant.count,
        seconds = variant.duration * runs, secondsPerRun = variant.duration,
    }
end

--- Items the player lacks for a plan: { { item, need, have } }, empty when everything is there.
function CraftRules.missing(plan, have)
    local list = {}
    for _, item in ipairs(sortedKeys(plan.consume)) do
        local need, got = plan.consume[item], tonumber(have[item]) or 0
        if got < need then list[#list + 1] = { item = item, need = need, have = got } end
    end
    for _, item in ipairs(plan.tools) do
        local got = tonumber(have[item]) or 0
        if got < 1 and not plan.consume[item] then list[#list + 1] = { item = item, need = 1, have = got } end
    end
    return list
end

--- How many runs of a recipe the items in `have` are enough for (capped at the recipe's max); 0 when a tool is missing.
function CraftRules.maxRuns(recipe, have, benchTool)
    local best = recipe.max
    if benchTool and (tonumber(have[benchTool]) or 0) < 1 then return 0 end
    local per = {}
    for _, ing in ipairs(recipe.ingredients) do
        if ing.count == 0 then
            if (tonumber(have[ing.item]) or 0) < 1 then return 0 end
        else
            per[ing.item] = (per[ing.item] or 0) + ing.count
        end
    end
    for item, count in pairs(per) do
        best = math.min(best, math.floor((tonumber(have[item]) or 0) / count))
    end
    return math.max(0, best)
end

--- Ingredients of `runs` runs of an order: { [item] = count }.
function CraftRules.refund(order, runs)
    local back = {}
    runs = math.max(0, math.min(runs, order.runs))
    for item, count in pairs(order.data.consumed or {}) do
        local pieces = math.floor(count / order.runs) * runs
        if pieces > 0 then back[item] = pieces end
    end
    return back
end

--- Runs of an order whose result the owner does not have yet (a run counts as handed out from its first piece on).
function CraftRules.openRuns(order)
    return math.max(0, order.runs - math.ceil((order.collected or 0) / order.perRun))
end

--- Checks the order limits for one more order: true or false and full_active / full_total.
function CraftRules.withinLimits(orders, limits)
    local active, total = 0, 0
    for _, order in ipairs(orders) do
        total = total + 1
        if order.status ~= "done" then active = active + 1 end
    end
    if active >= limits.active then return false, "full_active" end
    if total >= limits.total then return false, "full_total" end
    return true
end

--- Successful runs out of `runs` with `chance` percent each; random() returns 0 <= x < 1.
function CraftRules.roll(runs, chance, random)
    if chance >= 100 then return runs end
    local ok = 0
    for _ = 1, runs do
        if random() * 100 < chance then ok = ok + 1 end
    end
    return ok
end

-- ---- queue clock ----
-- An order: { id, status = waiting | running | done, remaining (seconds left when the clock last stopped or
-- started), startedAt (epoch seconds while the clock runs, nil while paused), background }.

function CraftRules.left(order, now)
    if order.status == "done" then return 0 end
    if order.startedAt then return math.max(0, order.remaining - (now - order.startedAt)) end
    return order.remaining
end

local function head(orders)
    local waiting = nil
    for _, order in ipairs(orders) do
        if order.status == "running" then return order end
        if order.status == "waiting" and not waiting then waiting = order end
    end
    return waiting
end
CraftRules.head = head

--- Moves the queue to `now`: starts, pauses, resumes and finishes orders. may(order) says whether the clock of an
--- order may run (its workbench runs in the background or the player stands within range). finish(order) is called
--- for each order that ends (it sets the result). Returns the set of changed orders and the finished ones in order.
--- A finished order hands its end time to the next one, so a background queue catches up after downtime.
function CraftRules.advance(orders, now, may, finish)
    local changed, finished = {}, {}
    local handover = nil
    for _ = 1, #orders + 1 do
        local order = head(orders)
        if not order then break end
        if order.status == "waiting" then
            order.status, order.startedAt = "running", nil
            changed[order] = true
        end
        local allowed = may(order)
        if not order.startedAt then
            if not allowed then break end
            order.startedAt = handover or now
            changed[order] = true
        end
        local left = order.remaining - (now - order.startedAt)
        if left <= 0 then
            handover = order.startedAt + order.remaining
            order.status, order.remaining, order.startedAt = "done", 0, nil
            finish(order)
            changed[order] = true
            finished[#finished + 1] = order
        else
            if not allowed then
                order.remaining, order.startedAt = left, nil
                changed[order] = true
            end
            break
        end
    end
    return changed, finished
end
