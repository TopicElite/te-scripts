Db = {}

local VEHICLE_COLUMNS = 'plate, owner, mileage, wear, service_log, inspection_until, inspection_fake, vin'

local function decodeJson(value, fallback)
    if type(value) ~= 'string' or value == '' then return fallback end
    local ok, decoded = pcall(json.decode, value)
    return ok and decoded or fallback
end

local function encodeJson(value)
    local ok, encoded = pcall(json.encode, value or {})
    return ok and encoded or '{}'
end

-- DATETIME columns hold a wall clock in the DATABASE time zone (what NOW() and
-- CURRENT_TIMESTAMP write), while os.date and oxmysql's Date conversion use the
-- FXServer's zone. Both often differ (a MariaDB container runs in UTC), so every
-- written stamp goes through Db.stamp and every read one through Db.toEpoch.
local dbOffset

local function localOffset(epoch)
    return os.time(os.date('*t', epoch)) - os.time(os.date('!*t', epoch))
end

local function databaseOffset()
    if dbOffset then return dbOffset end

    local ok, value = pcall(MySQL.scalar.await, 'SELECT TIMESTAMPDIFF(SECOND, UTC_TIMESTAMP(), NOW())')
    if ok and tonumber(value) then
        dbOffset = tonumber(value)
        return dbOffset
    end

    return localOffset(os.time())
end

--- A Unix time as DATETIME text in the database time zone.
function Db.stamp(epoch)
    return os.date('!%Y-%m-%d %H:%M:%S', math.floor(epoch or os.time()) + databaseOffset())
end

--- A DATETIME value as oxmysql returns it (text or a millisecond number) as Unix seconds (UTC).
function Db.toEpoch(value)
    local clock
    local offset = databaseOffset()

    if type(value) == 'number' then
        -- oxmysql read the wall clock as FXServer local time; take the clock back out.
        if value > 1e11 then value = value / 1000 end
        clock = os.date('*t', math.floor(value))
    elseif type(value) == 'string' then
        local year, month, day, hour, minute, second = value:match('(%d+)-(%d+)-(%d+)[ T](%d+):(%d+):(%d+)')
        if not year then return nil end
        clock = { year = tonumber(year), month = tonumber(month), day = tonumber(day),
            hour = tonumber(hour), min = tonumber(minute), sec = tonumber(second) }
        -- ISO text with Z is already UTC.
        if value:find('Z$') then offset = 0 end
    else
        return nil
    end

    clock.isdst = nil
    local asLocal = os.time(clock)
    return asLocal + localOffset(asLocal) - offset
end

function Db.vehicle(plate)
    local row = MySQL.single.await(
        VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE plate = ?'):format(VEHICLE_COLUMNS)), { plate })
    if not row then return nil end

    row.wear = decodeJson(row.wear, {})
    row.service_log = decodeJson(row.service_log, {})
    return row
end

function Db.storedProps(plate)
    local row = MySQL.single.await(VehicleDb.sql('SELECT {props} AS vehicle FROM {vehicles} WHERE plate = ?'), { plate })
    if not row then return nil end
    return decodeJson(row.vehicle, nil)
end

--- Also removes the underglow from the stored props.
---
--- 'TuningStore.remove' only clears the te_tuner columns on removal. The
--- light also depends on 'neonEnabled' in the vehicle row, and the garage
--- re-applies it from there when the car is taken out. Where the two
--- diverged, the removal in the catalog had no effect: it deleted an empty
--- tuning entry, reported success, and the light stayed on.
---
--- The colour ('neonColor') deliberately stays: without lit tubes it has no
--- effect, and a later install should give the same colour as before.
---
--- Returns whether anything really changed.
function Db.clearStoredNeon(plate)
    local props = Db.storedProps(plate)
    if type(props) ~= 'table' then return false end

    local neon = props.neonEnabled
    if type(neon) ~= 'table' then return false end

    -- '0' counts like 'false': the database stores "on" for the switches as
    -- a number, not a boolean.
    local lit = false
    for index = 1, 4 do
        if neon[index] ~= false and neon[index] ~= 0 and neon[index] ~= nil then
            lit = true
        end
    end
    if not lit then return false end

    props.neonEnabled = { false, false, false, false }

    MySQL.update.await(VehicleDb.sql('UPDATE {vehicles} SET {props} = ? WHERE plate = ?'),
        { encodeJson(props), plate })

    return true
end

function Db.mileage(plate)
    local row = MySQL.single.await(VehicleDb.sql('SELECT mileage FROM {vehicles} WHERE plate = ?'), { plate })
    return row and row.mileage or 0
end

function Db.addMileage(plate, meters)
    if meters <= 0 then return false end

    local affected = MySQL.update.await(
        VehicleDb.sql('UPDATE {vehicles} SET mileage = mileage + ? WHERE plate = ?'), { meters, plate })

    return (affected or 0) > 0
end

function Db.setMileage(plate, meters)
    MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET mileage = ? WHERE plate = ?'), { math.max(0, meters), plate })
end

function Db.saveWear(plate, wear)
    MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET wear = ? WHERE plate = ?'), { encodeJson(wear), plate })
end

function Db.appendServiceLog(plate, entry)
    local row = MySQL.single.await(VehicleDb.sql('SELECT service_log FROM {vehicles} WHERE plate = ?'), { plate })
    if not row then return false end

    local entries = decodeJson(row.service_log, {})
    table.insert(entries, 1, entry)

    while #entries > Config.ServiceBookEntries do
        table.remove(entries)
    end

    MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET service_log = ? WHERE plate = ?'), { encodeJson(entries), plate })
    return true
end

--- Records the sticker. Returns whether a row was hit.
---
--- With no return value and no await, a vehicle missing from the vehicle
--- table would hit nothing and the caller would still report "sticker valid
--- until ..." - forged and paid, but stored nowhere.
function Db.setInspection(plate, validUntil, forged)
    local affected = MySQL.update.await(
        VehicleDb.sql('UPDATE {vehicles} SET inspection_until = ?, inspection_fake = ? WHERE plate = ?'),
        { validUntil, forged and 1 or 0, plate })

    return (affected or 0) > 0
end

--- Is the vehicle in the vehicle table?
---
--- The question before every service that writes there (VIN, odometer,
--- sticker, scrapping). A world vehicle or an admin spawn has no row, and
--- each of these services would have nothing to act on.
function Db.isRegistered(plate)
    if type(plate) ~= 'string' or plate == '' then return false end

    local row = MySQL.single.await(VehicleDb.sql('SELECT 1 AS ok FROM {vehicles} WHERE plate = ?'), { plate })
    return row ~= nil
end

-- There is no undo for this. The vehicle disappears from every garage of
-- every character the moment the row is gone.
function Db.deleteVehicle(plate)
    local affected = MySQL.update.await(VehicleDb.sql('DELETE FROM {vehicles} WHERE plate = ?'), { plate })
    return (affected or 0) > 0
end

--- Moves a vehicle into another garage.
---
--- Needed at the end of custody: the car is then in the WORKSHOP GARAGE,
--- which the customer cannot access - that access protection is what makes
--- custody meaningful in the first place. Without this step his vehicle
--- would be unreachable after the reclaim.
---
--- 'garage_id' belongs to te_garage. We write it ourselves anyway because
--- te_garage offers no export for it - and an export for this one case would
--- be more coupling than a column.
---
--- Only 'garage_id' and 'stored' are needed; there is no 'in_garage' column
--- (an UPDATE on a missing column would throw and the vehicle would never
--- leave the workshop garage at the end of custody).
--- Only a vehicle PARKED in 'fromGarage' moves: what the workshop releases is
--- what really stands in its garage, never an impounded or a driven car.
function Db.moveToGarage(plate, garageId, fromGarage)
    if type(plate) ~= 'string' or type(garageId) ~= 'string' or type(fromGarage) ~= 'string' then
        return false
    end

    -- Normalise FIRST, THEN check - and not in the middle of the parameter list.
    --
    -- '{ garageId, nil }' is a table of LENGTH 1 in Lua: the query has two
    -- placeholders and gets one value, and oxmysql throws. Without a 'pcall'
    -- around it that takes the caller down.
    local key = Const.Plate(plate)
    if not key then return false end

    local affected = MySQL.update.await(
        VehicleDb.sql('UPDATE {vehicles} SET garage_id = ?, {stored} = 1 WHERE plate = ? AND garage_id = ? AND {stored} = 1'),
        { garageId, key, fromGarage })

    return (affected or 0) > 0
end

--- Which garage a vehicle calls home - and whether it is held there.
---
--- Needed before rebooking to the workshop garage: only whoever looked
--- beforehand knows where it should go back to afterwards.
---
--- The second return value means "is NOT in the world" and thus covers both
--- cases in which te_garage holds the vehicle:
---
---   0  in the world, tracked there   -> false
---   1  parked in 'garage_id'         -> true
---   2  impounded                     -> true
---
--- Comparing only with 1 would treat an IMPOUNDED vehicle as "standing
--- outside", and 'Custody.claim' would write the workshop garage into its row.
--- te_garage deliberately leaves 'garage_id' untouched on impound (it is the
--- home garage the vehicle returns to after release) - the car would end up
--- at the workshop after release instead of with the customer.
---
--- @return string|nil garageId, boolean held
function Db.garageOf(plate)
    -- A plate of only spaces gets past a plain check and becomes nil
    -- afterwards - see 'Db.moveToGarage'.
    local key = Const.Plate(plate)
    if not key then return nil, false end

    local row = MySQL.single.await(
        VehicleDb.sql('SELECT garage_id, {stored} AS stored FROM {vehicles} WHERE plate = ?'),
        { key })

    if not row then return nil, false end

    local garage = type(row.garage_id) == 'string' and row.garage_id ~= '' and row.garage_id or nil
    return garage, (tonumber(row.stored) or 0) ~= 0
end

--- ASSIGNS a vehicle to another garage without touching the parked state.
---
--- THAT IS THE WHOLE TRICK, and it consists of NOT touching 'stored'.
---
--- 'stored' belongs to te_garage and means more there than it seems:
---
---   0  the vehicle is IN THE WORLD and tracked there (ActiveVehicles)
---   1  parked in the garage from 'garage_id'
---   2  impounded
---
--- Writing 'stored = 0' without a vehicle really existing makes it
--- unreachable: 'te_garage:spawnRequest' only spawns from 'stored = 1', and
--- there is nothing in the world either. That is exactly why only the
--- assignment is rewritten here.
---
--- That is enough, because te_garage does the rest itself: on start it sets
--- every vehicle that counts as "in the world" but has no entity back to
--- parked - 'UPDATE ... SET stored = 1 WHERE stored = 0 AND garage_id IS NOT
--- NULL'. After a restart the vehicle is therefore in the garage entered
--- HERE. Writing the workshop garage there puts it at the workshop and not
--- with the customer - without te_mechanic ever producing a state te_garage
--- considers an error.
function Db.rebookGarage(plate, garageId)
    if type(plate) ~= 'string' or type(garageId) ~= 'string' then return false end

    -- See 'Db.moveToGarage'.
    local key = Const.Plate(plate)
    if not key then return false end

    local affected = MySQL.update.await(
        VehicleDb.sql('UPDATE {vehicles} SET garage_id = ? WHERE plate = ?'),
        { garageId, key })

    return (affected or 0) > 0
end

--- The stored vehicles of an owner in a specific garage.
---
--- Needed for the workshop garage: what is there does not need an order -
--- parking goes through te_garage, and whether an order exists is only
--- decided afterwards.
function Db.vehiclesInGarage(garageId, owner)
    if type(garageId) ~= 'string' or type(owner) ~= 'string' then return {} end

    local rows = MySQL.query.await(
        VehicleDb.sql('SELECT plate FROM {vehicles} WHERE garage_id = ? AND owner = ? AND {stored} = 1'),
        { garageId, owner })

    return rows or {}
end

function Db.setVin(plate, vin)
    MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET vin = ? WHERE plate = ?'), { vin, plate })
end

-- ── Discounts ───────────────────────────────────────────────────────────

function Db.discounts(workshop)
    return MySQL.query.await(
        'SELECT * FROM te_mechanic_discounts WHERE workshop = ? ORDER BY kind, target, scope',
        { workshop }) or {}
end

--- Create or overwrite.
---
--- 'ON DUPLICATE KEY' instead of read-then-write: the unique key is
--- (workshop, kind, target, scope), and two mechanics entering the same
--- contract at the same time should not leave two rows.
function Db.setDiscount(workshop, kind, target, scope, percent, note, author)
    return MySQL.update.await([[
        INSERT INTO te_mechanic_discounts (workshop, kind, target, scope, percent, note, created_by)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE percent = VALUES(percent), note = VALUES(note)
    ]], { workshop, kind, target, scope, percent, note, author })
end

function Db.removeDiscount(workshop, id)
    return MySQL.update.await(
        'DELETE FROM te_mechanic_discounts WHERE id = ? AND workshop = ?',
        { id, workshop }) or 0
end

--- Makes an order row from the database usable.
---
--- Two things at once, because they belong together and every query needs
--- both:
---
--- 1. 'steps' is JSON and must be decoded.
--- 2. The TINYINT(1) columns come back as a number OR a boolean depending on
---    the driver version. The code compares with 1 everywhere
---    ('order.custody == 1'), and with 'true' that is false - silently. A
---    custody order loaded as 'custody = true' after a restart would make
---    'Custody.finish' bail out in its first line, and the car would stay in
---    the workshop garage forever while the maintenance loop reported it as
---    expired every minute.
local FLAGS = { 'custody', 'rush', 'pickup', 'key_consent' }

local function hydrate(row)
    if not row then return nil end

    row.steps = decodeJson(row.steps, {})
    -- Unix seconds for the NUI, which shows them in the player's zone.
    row.createdAt = Db.toEpoch(row.created_at)

    for _, column in ipairs(FLAGS) do
        local value = row[column]

        if value ~= nil then
            row[column] = (value == true or value == 1) and 1 or 0
        end
    end

    return row
end

function Db.orderById(id)
    local row = MySQL.single.await('SELECT * FROM te_mechanic_orders WHERE id = ?', { id })
    if not row then return nil end
    return hydrate(row)
end

--- Placeholders for an IN list, plus the values in the right order.
---
--- 'IN (?)' with a Lua table does NOT work: oxmysql inserts the table as one
--- value, not as a list. The query then finds nothing, and since it throws
--- no error it looks like "no orders".
local function placeholders(values)
    local marks = {}
    for index = 1, #values do marks[index] = '?' end
    return table.concat(marks, ', ')
end

--- The discounts that may apply to THIS customer at THIS workshop.
---
--- 'jobs' is a LIST, not a single job: the server runs multijob. A customer
--- can be with the police and a faction at the same time, and which job he
--- currently wears is not a property of the contract - using only the active
--- one makes the discount depend on what the customer happens to wear.
---
--- And a second job: for a company vehicle the job that owns the VEHICLE
--- counts - not the one the driver currently has. Whoever brings the patrol
--- car to the workshop does not have to be a police officer.
---
--- One query instead of three; which entry applies in the end is decided by
--- 'Billing.discountFor' based on the scope.
function Db.discountsFor(workshop, identifier, jobs, fleetJob)
    local targets, seen = {}, {}

    for _, name in ipairs(type(jobs) == 'table' and jobs or { jobs }) do
        if type(name) == 'string' and name ~= '' and not seen[name] then
            seen[name] = true
            targets[#targets + 1] = name
        end
    end

    if type(fleetJob) == 'string' and fleetJob ~= '' and not seen[fleetJob] then
        targets[#targets + 1] = fleetJob
    end

    -- Without a job a placeholder remains that no row matches:
    -- 'IN ()' would be a syntax error.
    if #targets == 0 then targets[1] = '\0' end

    local params = { workshop, identifier or '\0' }
    for _, name in ipairs(targets) do params[#params + 1] = name end

    return MySQL.query.await(([[
        SELECT * FROM te_mechanic_discounts
        WHERE workshop = ?
          AND ((kind = 'player' AND target = ?) OR (kind = 'job' AND target IN (%s)))
    ]]):format(placeholders(targets)), params) or {}
end


--- Does this column exist? Asked once, remembered afterwards.
---
--- 'nickname' comes from te_garage and is a column added later there. A
--- query on it would fail every time on a server without it - in a place
--- that is only about a label.
local columnCache = {}

function Db.hasColumn(tableName, column)
    local key = ('%s.%s'):format(tableName, column)
    if columnCache[key] ~= nil then return columnCache[key] end

    local row = MySQL.single.await([[
        SELECT 1 AS present FROM information_schema.columns
        WHERE table_schema = DATABASE() AND table_name = ? AND column_name = ?
    ]], { tableName, column })

    columnCache[key] = row ~= nil
    return columnCache[key]
end

--- How the garage labels a vehicle: the custom name, otherwise the model
--- hash, which only the client can turn into a label.
function Db.vehicleNames(plates)
    if type(plates) ~= 'table' or #plates == 0 then return {} end

    local withNickname = Db.hasColumn(VehicleDb.schema().table, 'nickname')

    local rows = MySQL.query.await(VehicleDb.sql(([[
        SELECT plate, {props} AS vehicle%s FROM {vehicles} WHERE plate IN (%s)
    ]]):format(withNickname and ', nickname' or '', placeholders(plates))), plates)

    local names = {}

    for _, row in ipairs(rows or {}) do
        local props = decodeJson(row.vehicle, {})

        -- Key first, then write: a row without a plate gives nil, and
        -- 't[nil] = ...' would be a runtime error.
        local key = Const.Plate(tostring(row.plate or ''))

        if key then
            names[key] = {
                nickname = row.nickname,
                model = type(props) == 'table' and props.model or nil,
            }
        end
    end

    return names
end

--- The orders of a workshop in one of the given states.
---
--- An order in CUSTODY always comes along, whatever its state. A billed
--- order is normally done - but as long as its vehicle is still in the
--- workshop garage it is not: without it nobody knows after a restart whom
--- the car belongs to and that it was released for pickup.
function Db.ordersByWorkshop(workshop, states)
    local params = { workshop }
    for _, state in ipairs(states or {}) do params[#params + 1] = state end

    local rows = MySQL.query.await(([[
        SELECT * FROM te_mechanic_orders
        WHERE workshop = ? AND (state IN (%s) OR custody = 1)
        ORDER BY created_at ASC
    ]]):format(placeholders(states or {})), params)

    for _, row in ipairs(rows or {}) do
        hydrate(row)
    end
    return rows or {}
end

function Db.ordersByCustomer(customer)
    local rows = MySQL.query.await(
        'SELECT * FROM te_mechanic_orders WHERE customer = ? ORDER BY created_at DESC LIMIT 50', { customer })
    for _, row in ipairs(rows or {}) do
        hydrate(row)
    end
    return rows or {}
end

function Db.activeOrderForPlate(plate)
    local closed = { Const.OrderState.BILLED, Const.OrderState.CANCELLED }

    local row = MySQL.single.await(([[
        SELECT * FROM te_mechanic_orders
        WHERE plate = ? AND state NOT IN (%s)
        ORDER BY id DESC LIMIT 1
    ]]):format(placeholders(closed)), { plate, closed[1], closed[2] })

    if not row then return nil end
    return hydrate(row)
end

function Db.insertOrder(order)
    return MySQL.insert.await([[
        INSERT INTO te_mechanic_orders (workshop, plate, customer, type, state, steps, price, rush)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    ]], { order.workshop, order.plate, order.customer, order.type, order.state,
          encodeJson(order.steps), order.price or 0, order.rush and 1 or 0 })
end

--- How many billed orders this customer already had at this workshop.
--- Basis for the regular customer discount.
function Db.billedOrderCount(customer, workshop)
    local count = MySQL.scalar.await([[
        SELECT COUNT(*) FROM te_mechanic_orders
        WHERE customer = ? AND workshop = ? AND state = ?
    ]], { customer, workshop, Const.OrderState.BILLED })

    return count or 0
end

--- The job of a player, even while offline.
---
--- The invoice often comes later than the order. Asking only the online
--- state would deny a logged-out employee his discount.
function Db.jobOf(identifier)
    local xPlayer = TE.getPlayerByIdentifier(identifier)
    if xPlayer and xPlayer.job then return xPlayer.job.name end

    local ok, job = pcall(MySQL.scalar.await,
        'SELECT job FROM users WHERE identifier = ?', { identifier })

    return ok and job or nil
end

--- The name behind an identifier.
---
--- Needed so that NO identifier ends up in a UI: 'char1:8a3f...' means
--- nothing to anyone and belongs to the player, not the workshop. Offline
--- the table answers the question, online the framework.
function Db.playerName(identifier)
    if type(identifier) ~= 'string' then return nil end

    local xPlayer = TE.getPlayerByIdentifier(identifier)
    if xPlayer then return xPlayer.getName() end

    local ok, row = pcall(MySQL.single.await,
        'SELECT firstname, lastname FROM users WHERE identifier = ?', { identifier })

    if not ok or not row then return nil end

    local name = ('%s %s'):format(row.firstname or '', row.lastname or '')
    name = name:match('^%s*(.-)%s*$')

    return name ~= '' and name or nil
end

--- Changes fields of an order.
---
--- 'false' as a value means NULL. A real nil cannot be in the call: it would
--- make the key vanish in the table constructor, 'pairs' never sees it, and
--- the column would stay unchanged (e.g. resetting 'mechanic' and
--- 'custody_since' would silently fail).
function Db.updateOrder(id, fields)
    local sets, params = {}, {}

    for column, value in pairs(fields) do
        if value == false then
            sets[#sets + 1] = column .. ' = NULL'
        else
            sets[#sets + 1] = column .. ' = ?'
            params[#params + 1] = (column == 'steps') and encodeJson(value) or value
        end
    end
    if #sets == 0 then return end

    params[#params + 1] = id
    MySQL.update(('UPDATE te_mechanic_orders SET %s WHERE id = ?'):format(table.concat(sets, ', ')), params)
end

--- The most recently billed orders of a workshop, within a time window. See
--- Repository.byWorkshop.
---
--- Only 'billed', not 'cancelled' too: the tablet shows cancelled orders
--- nowhere, so they would be rows nobody ever sees.
function Db.recentlyBilled(workshop, withinHours, limit)
    local rows = MySQL.query.await([[
        SELECT * FROM te_mechanic_orders
        WHERE workshop = ? AND state = ? AND custody = 0
          AND updated_at > DATE_SUB(NOW(), INTERVAL ? HOUR)
        ORDER BY updated_at DESC
        LIMIT ?
    ]], { workshop, Const.OrderState.BILLED, withinHours, limit })

    for _, row in ipairs(rows or {}) do
        hydrate(row)
    end
    return rows or {}
end

--- The most recently billed order for a plate, within a time window. See
--- Repository.deliverableForPlate.
function Db.billedForPlate(plate, workshop, withinHours)
    local row = MySQL.single.await([[
        SELECT * FROM te_mechanic_orders
        WHERE plate = ? AND workshop = ? AND state = ? AND custody = 0
          AND updated_at > DATE_SUB(NOW(), INTERVAL ? HOUR)
        ORDER BY updated_at DESC
        LIMIT 1
    ]], { plate, workshop, Const.OrderState.BILLED, withinHours })

    if row then hydrate(row) end
    return row
end

--- Billed orders whose workshop still keeps the key of the car (server/workshop/keys.lua).
function Db.ordersInKeyGrace()
    local rows = MySQL.query.await([[
        SELECT * FROM te_mechanic_orders
        WHERE state = ? AND custody = 0 AND key_until > NOW()
    ]], { Const.OrderState.BILLED })
    for _, row in ipairs(rows or {}) do
        hydrate(row)
    end
    return rows or {}
end

function Db.expiredCustody(limitHours)
    local rows = MySQL.query.await([[
        SELECT * FROM te_mechanic_orders
        WHERE custody = 1 AND custody_since < DATE_SUB(NOW(), INTERVAL ? HOUR)
    ]], { limitHours })
    for _, row in ipairs(rows or {}) do
        hydrate(row)
    end
    return rows or {}
end

--- The ids of running orders nobody has touched for 'minutes' minutes
--- (Lifecycle.leftOverOrders, reminder about abandoned orders).
---
--- Through 'updated_at' from the DATABASE and not from memory: in memory the
--- timestamp is only right as long as the order was not changed since start
--- - every change only updates it in the table ('ON UPDATE
--- CURRENT_TIMESTAMP').
function Db.staleOrderIds(states, minutes)
    if type(states) ~= 'table' or #states == 0 then return {} end

    local params = {}
    for index, state in ipairs(states) do params[index] = state end
    params[#params + 1] = minutes

    local rows = MySQL.query.await(([[
        SELECT id FROM te_mechanic_orders
        WHERE state IN (%s) AND updated_at < DATE_SUB(NOW(), INTERVAL ? MINUTE)
        ORDER BY id ASC
    ]]):format(placeholders(states)), params)

    local ids = {}
    for _, row in ipairs(rows or {}) do ids[#ids + 1] = row.id end
    return ids
end

function Db.cleanupOrders(retentionDays)
    if retentionDays <= 0 then return 0 end

    local closed = { Const.OrderState.BILLED, Const.OrderState.CANCELLED }

    -- 'custody = 0' is required, not cosmetic: a billed order released for
    -- pickup stays on 'billed' and waits - sometimes for days, because the
    -- customer does not play. Without this condition the cleanup removes it,
    -- and its vehicle stays in the workshop garage without an order: the
    -- customer cannot get to it, and nobody knows why it is there.
    return MySQL.update.await(([[
        DELETE FROM te_mechanic_orders
        WHERE state IN (%s) AND custody = 0 AND updated_at < DATE_SUB(NOW(), INTERVAL ? DAY)
    ]]):format(placeholders(closed)), { closed[1], closed[2], retentionDays }) or 0
end
