-- Writes to the catalogue as revisions, shared by the game menu and the console. Every write is one transaction:
-- the row of te_economy_revision (its primary key makes two writers on the same revision fail instead of mixing),
-- the changed prices and multipliers, their old and new values in te_economy_change, then te_economy_state. Other
-- writers (the panel) use the same tables; te_economy picks their revision up with its poll.

local ITEM_COLUMNS = 'SELECT `key`, category, label, base_value, unit, min_value, max_value, resource FROM '

local function Opt(value)
    return value ~= nil and 1 or 0, value ~= nil and value or 0
end

local function Number(value)
    if value == nil then return nil end
    return tonumber(value)
end

local function Bounds(row)
    return { unit = row.unit, min = Number(row.min_value), max = Number(row.max_value) }
end

--- Reads what a change needs and checks it. Returns { kind, key, old, new, write = { query… } } or nil + reason.
local function Prepare(change, revision, trusted)
    if change.kind == 'price' then
        if not EconomyKeys.valid(change.key) then return nil, 'key_invalid' end
        local item = MySQL.single.await(ITEM_COLUMNS .. 'te_economy_item WHERE `key` = ?', { change.key })
        local seed = MySQL.single.await(ITEM_COLUMNS .. 'te_economy_seed WHERE `key` = ?', { change.key })
        local old = item and Number(item.base_value) or nil
        if change.value == nil then
            if not item then return nil, 'no_own_price' end
            if not seed and not trusted then return nil, 'no_seed' end
            return { kind = 'price', key = change.key, old = old, new = nil, queries = {
                { query = 'DELETE FROM te_economy_item WHERE `key` = ?', values = { change.key } },
                { query = 'UPDATE te_economy_seed SET adopted = 0 WHERE `key` = ?', values = { change.key } },
            } }
        end
        local meta = item or seed
        if not meta then return nil, 'no_seed' end
        local value, why, min, max = EconomyRules.value(change.value, trusted and {} or Bounds(seed or item))
        if not value then return nil, why, min, max end
        local hasMin, min0 = Opt(Number(meta.min_value))
        local hasMax, max0 = Opt(Number(meta.max_value))
        return { kind = 'price', key = change.key, old = old, new = value, queries = {
            { query = TeEconomy.CATEGORY_ENSURE, values = { meta.category, meta.category } },
            { query = 'INSERT INTO te_economy_item (`key`, category, label, base_value, unit, min_value, max_value,'
                .. ' resource, revision) VALUES (?, ?, ?, ?, ?, IF(?, ?, NULL), IF(?, ?, NULL), ?, ?)'
                .. ' ON DUPLICATE KEY UPDATE base_value = VALUES(base_value), revision = VALUES(revision)',
              values = { change.key, meta.category, meta.label, value, meta.unit, hasMin, min0, hasMax, max0,
                  meta.resource, revision } },
        } }
    elseif change.kind == 'multiplier' then
        if not EconomyKeys.validCategory(change.key) then return nil, 'key_invalid' end
        local row = MySQL.single.await('SELECT multiplier, min_multiplier, max_multiplier FROM te_economy_category'
            .. ' WHERE `key` = ?', { change.key })
        if not row and not trusted then return nil, 'unknown_category' end
        local value, why, min, max = EconomyRules.multiplier(change.value, row and
            { min = row.min_multiplier, max = row.max_multiplier } or nil)
        if not value then return nil, why, min, max end
        return { kind = 'multiplier', key = change.key, old = row and Number(row.multiplier) or nil, new = value, queries = {
            { query = TeEconomy.CATEGORY_ENSURE, values = { change.key, change.key } },
            { query = 'UPDATE te_economy_category SET multiplier = ?, revision = ? WHERE `key` = ?',
              values = { value, revision, change.key } },
        } }
    end
    return nil, 'kind_invalid'
end

--- Did a revision after `base` touch one of these values? base nil = the caller did not see a state (console).
local function ChangedSince(base, changes)
    base = math.tointeger(tonumber(base))
    if not base then return false end
    for _, change in ipairs(changes) do
        if MySQL.scalar.await('SELECT 1 FROM te_economy_change WHERE kind = ? AND `key` = ? AND revision > ? LIMIT 1',
            { change.kind, tostring(change.key), base }) then
            return true
        end
    end
    return false
end

--- Applies changes { { kind = 'price'|'multiplier', key, value (nil = price back to its seed) } } as one revision.
--- author: free text for te_economy_revision.applied_by (EconomyRules.author). Returns the new revision and the
--- applied changes, or nil + reason (+ min, max of a value out of range). opts.base: the revision the admin saw; one
--- of these values changed since then = 'conflict', other values may have.
function TeEconomy.Apply(changes, author, comment, opts)
    opts = opts or {}
    local text, why = EconomyRules.comment(comment)
    if not text then return nil, why end
    if type(changes) ~= 'table' or #changes == 0 then return nil, 'nothing_changed' end
    local current = tonumber(MySQL.scalar.await('SELECT revision FROM te_economy_state WHERE id = 1')) or 0
    if ChangedSince(opts.base, changes) then return nil, 'conflict' end
    local revision = current + 1
    local prepared = {}
    local hasRollback, rollbackOf = Opt(opts.rollbackOf)
    -- Same order and lock as every other writer (panel included): the lock serialises writers, and the primary key
    -- of te_economy_revision refuses the number when another writer committed it between our read and the lock.
    local queries = { { query = 'SELECT revision FROM te_economy_state WHERE id = 1 FOR UPDATE', values = {} } }
    for _, change in ipairs(changes) do
        local p, reason, min, max = Prepare(change, revision, opts.trusted)
        if not p then return nil, reason, min, max end
        if not EconomyRules.same(p.old, p.new) then
            prepared[#prepared + 1] = p
            for _, q in ipairs(p.queries) do queries[#queries + 1] = q end
        end
    end
    if #prepared == 0 then return nil, 'nothing_changed' end
    queries[#queries + 1] = { query = 'INSERT INTO te_economy_revision (revision, applied_at, applied_by, comment, rollback_of)'
        .. ' VALUES (?, UTC_TIMESTAMP(), ?, ?, IF(?, ?, NULL))',
        values = { revision, EconomyRules.author(author), text, hasRollback, rollbackOf } }
    for _, p in ipairs(prepared) do
        local hasOld, old = Opt(p.old)
        local hasNew, new = Opt(p.new)
        queries[#queries + 1] = { query = 'INSERT INTO te_economy_change (revision, kind, `key`, old_value, new_value)'
            .. ' VALUES (?, ?, ?, IF(?, ?, NULL), IF(?, ?, NULL))',
            values = { revision, p.kind, p.key, hasOld, old, hasNew, new } }
    end
    queries[#queries + 1] = { query = 'UPDATE te_economy_state SET revision = ?, applied_at = UTC_TIMESTAMP(),'
        .. ' applied_by = ?, comment = ? WHERE id = 1',
        values = { revision, EconomyRules.author(author), TeEconomy.Cut(text, 255) } }
    local ok, result = pcall(MySQL.transaction.await, queries)
    if not ok or result ~= true then return nil, 'conflict' end
    TeEconomy.Load()
    local applied = {}
    for _, p in ipairs(prepared) do applied[#applied + 1] = { kind = p.kind, key = p.key, old = p.old, new = p.new } end
    return revision, applied
end

--- A new revision that restores every value changed after `target` (0 = before the first recorded change).
--- base as in Apply; a rollback takes back every later revision, so any newer one is a conflict.
function TeEconomy.Rollback(target, author, comment, base)
    target = math.tointeger(tonumber(target))
    if not target or target < 0 then return nil, 'revision_unknown' end
    local current = tonumber(MySQL.scalar.await('SELECT revision FROM te_economy_state WHERE id = 1')) or 0
    base = math.tointeger(tonumber(base))
    if base and current > base then return nil, 'conflict' end
    if target >= current then return nil, 'revision_unknown' end
    if target > 0 and not MySQL.scalar.await('SELECT 1 FROM te_economy_revision WHERE revision = ?', { target }) then
        return nil, 'revision_unknown'
    end
    local rows = MySQL.query.await('SELECT id, revision, kind, `key`, old_value, new_value FROM te_economy_change'
        .. ' WHERE revision > ?', { target }) or {}
    local plan = EconomyRules.rollbackPlan(rows, target)
    local changes = {}
    for _, step in ipairs(plan) do
        if step.kind == 'price' and step.value == nil then
            if MySQL.scalar.await('SELECT 1 FROM te_economy_item WHERE `key` = ?', { step.key }) then
                changes[#changes + 1] = step
            end
        else
            changes[#changes + 1] = step
        end
    end
    return TeEconomy.Apply(changes, author, comment, { rollbackOf = target, trusted = true })
end

--- Everything the menu shows: entries (own prices and seeds), categories, the latest revisions.
function TeEconomy.MenuData()
    -- Read before the values: a change in between then makes the next save a conflict instead of passing unseen.
    local revision = tonumber(MySQL.scalar.await('SELECT revision FROM te_economy_state WHERE id = 1')) or 0
    local categories = {}
    for _, row in ipairs(MySQL.query.await('SELECT `key`, label, multiplier, min_multiplier, max_multiplier'
        .. ' FROM te_economy_category ORDER BY `key`') or {}) do
        categories[#categories + 1] = { key = row.key, label = row.label, multiplier = Number(row.multiplier),
            min = Number(row.min_multiplier), max = Number(row.max_multiplier) }
    end
    local byKey, entries = {}, {}
    local function add(row, own)
        local entry = byKey[row.key]
        if not entry then
            entry = { key = row.key, category = row.category, label = row.label, unit = row.unit,
                resource = row.resource, min = Number(row.min_value), max = Number(row.max_value) }
            byKey[row.key] = entry
            entries[#entries + 1] = entry
        end
        if own then
            entry.value = Number(row.base_value)
            entry.own = true
            entry.category, entry.label, entry.unit = row.category, row.label, row.unit
        else
            entry.seed = Number(row.base_value)
            if not entry.own then entry.value = entry.seed end
            entry.min, entry.max = Number(row.min_value), Number(row.max_value)
        end
    end
    for _, row in ipairs(MySQL.query.await(ITEM_COLUMNS .. 'te_economy_seed') or {}) do add(row, false) end
    for _, row in ipairs(MySQL.query.await(ITEM_COLUMNS .. 'te_economy_item') or {}) do add(row, true) end
    for _, entry in ipairs(entries) do
        if TeEconomy.UNITS[entry.unit] ~= nil and entry.value then
            entry.price = TeEconomy.Effective({ category = entry.category, base = entry.value, unit = entry.unit,
                min = entry.min, max = entry.max })
        end
    end
    table.sort(entries, function(a, b) return a.key < b.key end)
    local revisions = MySQL.query.await("SELECT revision, comment, applied_by AS author,"
        .. " DATE_FORMAT(applied_at, '%Y-%m-%dT%H:%i:%sZ') AS at, rollback_of FROM te_economy_revision ORDER BY revision DESC LIMIT ?",
        { EconomyRules.REVISIONS_SHOWN }) or {}
    return { revision = revision, entries = entries, categories = categories, revisions = revisions }
end

--- The changes of one revision.
function TeEconomy.RevisionChanges(revision)
    revision = math.tointeger(tonumber(revision))
    if not revision then return {} end
    local out = {}
    for _, row in ipairs(MySQL.query.await('SELECT kind, `key`, old_value, new_value FROM te_economy_change'
        .. ' WHERE revision = ? ORDER BY id', { revision }) or {}) do
        out[#out + 1] = { kind = row.kind, key = row.key, old = Number(row.old_value), new = Number(row.new_value) }
    end
    return out
end
