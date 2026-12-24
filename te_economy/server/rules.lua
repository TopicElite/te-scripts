-- Rules of every write to the catalogue (game menu, console): what a value, a comment and an author may be, which
-- values a rollback restores and how often a player may write. Pure functions (no natives), so the tests load this
-- file on its own. The server applies them; the menu only shows what the server allows.

EconomyRules = {}

EconomyRules.COMMENT_MIN = 3
EconomyRules.COMMENT_MAX = 255
EconomyRules.AUTHOR_MAX = 64
EconomyRules.VALUE_MAX = 999999999999
EconomyRules.MULTIPLIER = { min = 0.1, max = 5 }
EconomyRules.REVISIONS_SHOWN = 50

local function finite(value)
    value = tonumber(value)
    if not value or value ~= value or value == math.huge or value == -math.huge then return nil end
    return value
end

local function round(value, decimals)
    local factor = 10 ^ decimals
    local r = math.floor(value * factor + 0.5) / factor
    return math.tointeger(r) or r
end

--- The comment trimmed, or nil + reason.
function EconomyRules.comment(text)
    if type(text) ~= 'string' then return nil, 'comment_missing' end
    text = text:gsub('[%c]', ' '):match('^%s*(.-)%s*$')
    if utf8.len(text) == nil then return nil, 'comment_invalid' end
    if utf8.len(text) < EconomyRules.COMMENT_MIN then return nil, 'comment_missing' end
    if utf8.len(text) > EconomyRules.COMMENT_MAX then return nil, 'comment_too_long' end
    return text
end

--- Author column: "<origin>:<name>", cut to the column.
function EconomyRules.author(origin, name)
    local text = tostring(origin)
    if name ~= nil and tostring(name) ~= '' then text = text .. ':' .. tostring(name):gsub('%c', '') end
    text = text:sub(1, EconomyRules.AUTHOR_MAX)
    while #text > 0 and not utf8.len(text) do text = text:sub(1, -2) end
    return text
end

--- A base value for an entry { unit, min, max }: rounded to cents, inside min/max of the seed and ≥ 0 for money.
--- Returns the value or nil + reason (+ min, max).
function EconomyRules.value(raw, entry)
    local value = finite(raw)
    if not value then return nil, 'value_invalid' end
    entry = entry or {}
    value = round(value, 2)
    local min, max = tonumber(entry.min), tonumber(entry.max)
    if entry.unit == 'usd' or entry.unit == 'usd_km' or entry.unit == 'usd_h' then min = math.max(min or 0, 0) end
    if math.abs(value) > EconomyRules.VALUE_MAX then return nil, 'value_range', min, max end
    if (min and value < min) or (max and value > max) then return nil, 'value_range', min, max end
    return value
end

--- A multiplier for a category row { min, max } (defaults of te_economy_category), three decimals.
function EconomyRules.multiplier(raw, row)
    local value = finite(raw)
    if not value then return nil, 'value_invalid' end
    value = round(value, 3)
    row = row or {}
    local min = tonumber(row.min) or EconomyRules.MULTIPLIER.min
    local max = tonumber(row.max) or EconomyRules.MULTIPLIER.max
    if value <= 0 or value < min or value > max then return nil, 'value_range', min, max end
    return value
end

--- Same value in the sense of the DECIMAL columns (nil = no row).
function EconomyRules.same(a, b)
    if a == nil or b == nil then return a == nil and b == nil end
    return math.abs(tonumber(a) - tonumber(b)) < 0.0005
end

--- What a rollback to `target` writes: for every key changed after it, the value it had then.
--- changes = rows { revision, kind, key, old_value, new_value } of revisions after target, in any order.
--- Returns a sorted list { kind, key, value } (value nil = no own price), only where the current value differs.
function EconomyRules.rollbackPlan(changes, target)
    target = tonumber(target)
    local rows = {}
    for _, row in ipairs(changes or {}) do
        if tonumber(row.revision) and tonumber(row.revision) > target then rows[#rows + 1] = row end
    end
    table.sort(rows, function(a, b)
        if tonumber(a.revision) ~= tonumber(b.revision) then return tonumber(a.revision) < tonumber(b.revision) end
        return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end)
    local first, last, order = {}, {}, {}
    for _, row in ipairs(rows) do
        local id = row.kind .. '|' .. row.key
        if not first[id] then
            first[id] = row
            order[#order + 1] = id
        end
        last[id] = row
    end
    local plan = {}
    for _, id in ipairs(order) do
        local before, now = first[id].old_value, last[id].new_value
        if not EconomyRules.same(before, now) then
            plan[#plan + 1] = { kind = first[id].kind, key = first[id].key,
                value = before ~= nil and tonumber(before) or nil }
        end
    end
    table.sort(plan, function(a, b)
        if a.kind ~= b.kind then return a.kind < b.kind end
        return a.key < b.key
    end)
    return plan
end

--- A limiter per caller: at most `max` calls within `window` ms and at least `gap` ms between two.
--- limiter.allow(id, now) → true, or false + ms to wait.
function EconomyRules.limiter(opts)
    local gap, window, max = opts.gap or 0, opts.window or 60000, opts.max or 30
    local calls = {}
    local self = {}
    function self.allow(id, now)
        local list = calls[id] or {}
        local kept = {}
        for _, at in ipairs(list) do if now - at < window then kept[#kept + 1] = at end end
        local latest = kept[#kept]
        if latest and now - latest < gap then
            calls[id] = kept
            return false, gap - (now - latest)
        end
        if #kept >= max then
            calls[id] = kept
            return false, window - (now - kept[1])
        end
        kept[#kept + 1] = now
        calls[id] = kept
        return true
    end
    function self.forget(id) calls[id] = nil end
    return self
end
