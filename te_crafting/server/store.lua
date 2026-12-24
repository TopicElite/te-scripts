-- Orders in the database (table te_crafting_orders, sql/te_crafting.sql). Reads happen when a character loads,
-- writes only when an order changes state (start, pause, finish, collect), never on a timer.

Store = { ready = false }

local SQL_FILE = 'sql/te_crafting.sql'

--- The statements of the SQL file without comment lines.
function Store.statements(source)
    local list = {}
    local body = {}
    for line in (source or ''):gmatch('[^\n]+') do
        if not line:match('^%s*%-%-') then body[#body + 1] = line end
    end
    for statement in table.concat(body, '\n'):gmatch('[^;]+') do
        if statement:match('%S') then list[#list + 1] = statement end
    end
    return list
end

function Store.setup()
    local schema = TESchema.new()
    local ok = schema:runStatements(Store.statements(LoadResourceFile(GetCurrentResourceName(), SQL_FILE)))
    Store.ready = ok and schema.ok
    return Store.ready
end

local function decode(raw)
    local ok, value = pcall(json.decode, raw or '')
    return ok and type(value) == 'table' and value or {}
end

local function fromRow(row)
    return {
        id = tonumber(row.id),
        character = row.character_id,
        bench = row.workbench,
        recipe = row.recipe,
        variant = row.variant,
        item = row.item,
        perRun = tonumber(row.per_run),
        runs = tonumber(row.runs),
        seconds = tonumber(row.seconds),
        chance = tonumber(row.chance) or 100,
        background = tonumber(row.background) == 1 or row.background == true,
        status = row.status,
        remaining = tonumber(row.remaining) or 0,
        startedAt = tonumber(row.started_at),
        produced = tonumber(row.produced),
        failed = tonumber(row.failed) or 0,
        collected = tonumber(row.collected) or 0,
        data = decode(row.data),
    }
end

function Store.load(characterId)
    local rows = MySQL.query.await('SELECT * FROM te_crafting_orders WHERE character_id = ? ORDER BY id', { characterId })
    local orders = {}
    for _, row in ipairs(rows or {}) do orders[#orders + 1] = fromRow(row) end
    return orders
end

function Store.loadOne(id)
    local rows = MySQL.query.await('SELECT * FROM te_crafting_orders WHERE id = ?', { id })
    return rows and rows[1] and fromRow(rows[1]) or nil
end

--- Inserts an order and sets its id; false when the database refused it.
function Store.insert(order)
    local ok, id = pcall(MySQL.insert.await, [[INSERT INTO te_crafting_orders
        (character_id, workbench, recipe, variant, item, per_run, runs, seconds, chance, background, status, remaining,
         started_at, data) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)]], {
        order.character, order.bench, order.recipe, order.variant, order.item, order.perRun, order.runs, order.seconds,
        order.chance, order.background and 1 or 0, order.status, order.remaining, order.startedAt, json.encode(order.data),
    })
    if not ok or not tonumber(id) then
        Log.error('OrderInsert', nil, { message = 'order could not be stored: ' .. tostring(id) })
        return false
    end
    order.id = tonumber(id)
    return true
end

--- Writes the clock and result fields of the given orders, one statement each, all in one transaction. A finished
--- row is final, so an older copy cannot roll it again; collected is only written by Store.claim.
function Store.save(orders)
    local queries = {}
    for _, order in ipairs(orders) do
        queries[#queries + 1] = {
            query = [[UPDATE te_crafting_orders SET status = ?, remaining = ?, started_at = ?, produced = ?, failed = ?
                WHERE id = ? AND status <> 'done']],
            values = { order.status, math.floor(order.remaining + 0.5), order.startedAt, order.produced, order.failed,
                order.id },
        }
    end
    if #queries == 0 then return true end
    local ok, result = pcall(MySQL.transaction.await, queries)
    if not ok or not result then
        Log.error('OrderSave', nil, { message = 'orders could not be saved: ' .. tostring(result) })
        return false
    end
    return true
end

local function changed(event, sql, values)
    local ok, rows = pcall(MySQL.update.await, sql, values)
    if not ok then Log.error(event, nil, { message = tostring(rows) }) end
    return ok and tonumber(rows) == 1
end

--- Books `count` pieces as collected; true only when the row still stood at `order.collected`
--- and holds that many. The row decides who may
--- hand out an order: the copy in memory can be older than it.
function Store.claim(order, count)
    return changed('OrderCollect', [[UPDATE te_crafting_orders SET collected = collected + ?
        WHERE id = ? AND collected = ? AND status = 'done' AND produced >= ?]],
        { count, order.id, order.collected, order.collected + count })
end

--- Takes a claim back when the pieces could not be handed out.
function Store.unclaim(order, count)
    return changed('OrderCollect', 'UPDATE te_crafting_orders SET collected = collected - ? WHERE id = ? AND collected >= ?',
        { count, order.id, count })
end

--- Deletes an order; true for the one call that really removed the row as `order` describes it.
function Store.delete(order)
    return changed('OrderDelete', 'DELETE FROM te_crafting_orders WHERE id = ? AND collected = ?', { order.id, order.collected })
end
