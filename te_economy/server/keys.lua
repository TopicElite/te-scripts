-- Keys of te_economy and how the keys of te_bridge's area "prices" map onto them. Pure functions (no natives), so
-- the tests load this file on its own.
--
-- te_economy keys are "category.name": the category carries the multiplier. Callers of te_bridge ask with
-- "<resource>:<name>" (te_banking:card) or a plain item name (water). Both get a category of their own, so an
-- operator can scale them as a whole:
--   te_banking:sharedAccount  -> te_banking.shared_account   (category te_banking)
--   water                     -> items.water                 (category items)
--   shop.general.water        -> shop.general.water          (already a te_economy key, category shop)
-- camelCase turns into snake_case because te_economy keys are lower case; anything else outside [A-Za-z0-9_]
-- has no mapping, so such a key simply has no catalogue price and the caller keeps its own.

EconomyKeys = {}

EconomyKeys.ITEMS = 'items'
EconomyKeys.KEY_PATTERN = '^[a-z0-9_]+%.[a-z0-9_%.]*[a-z0-9_]$'
EconomyKeys.CATEGORY_PATTERN = '^[a-z0-9_]+$'
EconomyKeys.KEY_MAX = 128
EconomyKeys.CATEGORY_MAX = 48

--- A key te_economy accepts: "category.name[.more]", lower case, no empty part.
function EconomyKeys.valid(key)
    return type(key) == 'string' and #key <= EconomyKeys.KEY_MAX and key:match(EconomyKeys.KEY_PATTERN) ~= nil
        and not key:find('..', 1, true)
end

--- A category te_economy accepts.
function EconomyKeys.validCategory(category)
    return type(category) == 'string' and #category <= EconomyKeys.CATEGORY_MAX
        and category:match(EconomyKeys.CATEGORY_PATTERN) ~= nil
end

local function snake(text)
    return (text:gsub('(%l)(%u)', '%1_%2'):gsub('(%d)(%u)', '%1_%2'):lower())
end

--- te_economy key and category for a key of te_bridge's area "prices"; nil when it has none.
function EconomyKeys.foreign(key)
    if type(key) ~= 'string' or key == '' or #key > EconomyKeys.KEY_MAX then return nil end
    if EconomyKeys.valid(key) then
        return key, key:match('^([^%.]+)')
    end
    local resource, name = key:match('^([%w_]+):([%w_]+)$')
    local category
    if resource then
        category = snake(resource)
    elseif key:match('^[%w_]+$') then
        category, name = EconomyKeys.ITEMS, key
    else
        return nil
    end
    local mapped = category .. '.' .. snake(name)
    if not EconomyKeys.validCategory(category) or not EconomyKeys.valid(mapped) then return nil end
    return mapped, category
end

--- Seed entries of te_bridge ({ key, price, label }) as te_economy seeds; entries without a mapping are left out.
function EconomyKeys.foreignSeeds(list)
    local out = {}
    if type(list) ~= 'table' then return out end
    for _, e in ipairs(list) do
        local key, category = EconomyKeys.foreign(type(e) == 'table' and e.key or nil)
        local value = key and tonumber(e.price)
        if value and value >= 0 then
            out[#out + 1] = { key = key, category = category, label = type(e.label) == 'string' and e.label or e.key,
                value = value, unit = 'usd', min = 0 }
        end
    end
    return out
end

--- The distinct categories of a list of seeds, sorted.
function EconomyKeys.categories(entries)
    local seen, out = {}, {}
    for _, e in ipairs(entries or {}) do
        if EconomyKeys.validCategory(e.category) and not seen[e.category] then
            seen[e.category] = true
            out[#out + 1] = e.category
        end
    end
    table.sort(out)
    return out
end
