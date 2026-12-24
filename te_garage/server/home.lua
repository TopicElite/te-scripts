-- Where a stored vehicle can be taken out.
--
-- On a server that ran another garage script before, every vehicle has garage_id NULL: te_garage adds the column
-- itself, and foreign scripts that keep running (a vehicle shop, a coin shop) write only the framework's own column
-- (QBCore/Qbox `garage`, ESX `parking`) or nothing at all. The answer is computed when reading instead of by a
-- migration, because those scripts keep writing the old column while te_garage runs; an UPDATE at start would only
-- cover the rows that existed then.
--
-- Order: a garage_id that names a garage wins; then the framework column (through ExistingVehicles.legacyGarages,
-- or as a te_garage id itself); otherwise the vehicle has no home. A homeless private vehicle is offered at the
-- default garage of its type if one is set, else at every public garage of its type; a homeless fleet vehicle at
-- the job garages of its faction; an ESX society vehicle (`job` column set) nowhere, it has to become fleet first.
-- House and custody garages never get homeless vehicles: they belong to someone.
-- Plain Lua without natives: src/test/lua/garage_home_test.lua.

GarageHome = {}

local function text(v)
    return type(v) == 'string' and v ~= '' and v or nil
end

--- The garage type a vehicle belongs to: ESX stores 'vehicle' (or nothing) for cars.
function GarageHome.typeOf(vehType)
    if vehType == nil or vehType == '' or vehType == 'vehicle' then return 'car' end
    return vehType
end

--- Does a vehicle of this type fit into a garage of that type?
function GarageHome.typeMatches(vehType, garageType)
    if vehType == garageType then return true end
    return garageType == 'car' and GarageHome.typeOf(vehType) == 'car'
end

local function jobOf(owner)
    return type(owner) == 'string' and owner:match('^job:(.+)$') or nil
end

--- The garage id the vehicle lives in, or nil when it has none.
--- @param row table vehicle row with garage_id and legacy_garage (see GarageHome.legacySelect)
--- @param get function garage id -> definition or nil (Garage.Get)
--- @param legacy table|nil old garage name -> te_garage id (ExistingVehicles.legacyGarages)
function GarageHome.of(row, get, legacy)
    local id = text(row.garage_id)
    if id and get(id) then return id end

    -- The old column only points to public garages: the old script's job or gang garage holds a citizen's own
    -- car (QBCore has no fleet rows), which a te_garage job garage would never list. A garage of the wrong type
    -- would hold the vehicle where it cannot be taken out, so then it counts as having no home.
    local old = text(row.legacy_garage)
    if old then
        local mapped = type(legacy) == 'table' and text(legacy[old]) or nil
        local function public(candidate)
            local g = candidate and get(candidate)
            return g ~= nil and g.kind == 'public' and GarageHome.typeMatches(row.type, g.type)
        end
        if public(mapped) then return mapped end
        if public(old) then return old end
    end
    return nil
end

--- The fixed garage for homeless private vehicles of this type, or nil for "every public garage".
--- Only a configured public garage of the right type counts, so a typo cannot make vehicles unreachable.
--- @param defaults table|nil ExistingVehicles.defaultGarage = { car = id, boat = id, air = id }
function GarageHome.defaultFor(vehType, get, defaults)
    if type(defaults) ~= 'table' then return nil end
    local kind = GarageHome.typeOf(vehType)
    local id = text(defaults[kind])
    local garage = id and get(id)
    if not garage or garage.kind ~= 'public' or not GarageHome.typeMatches(vehType, garage.type) then return nil end
    return id
end

--- Is the vehicle offered in this garage? Ownership is checked elsewhere (Garage.OwnsVehicle).
--- @param ctx table { get = fn, legacy = map, defaults = map }
function GarageHome.offers(row, garageId, garage, ctx)
    if not row or not garage then return false end
    local home = GarageHome.of(row, ctx.get, ctx.legacy)
    if home then return home == garageId end

    if not GarageHome.typeMatches(row.type, garage.type) then return false end

    local job = jobOf(row.owner)
    if job then
        return garage.kind == 'job' and type(garage.jobs) == 'table' and garage.jobs[job] ~= nil
    end

    -- An ESX society vehicle belongs to a job although a player owns the row: never in a public garage. Old ESX
    -- schemas fill the column with 'civ' for ordinary cars.
    local legacyJob = text(row.legacy_job)
    if legacyJob and legacyJob ~= 'civ' then return false end

    local fixed = GarageHome.defaultFor(row.type, ctx.get, ctx.defaults)
    if fixed then return fixed == garageId end
    return garage.kind == 'public'
end

--- Does this garage list its stock in Lua through GarageHome.offers (true), or only by garage_id in SQL (false)?
--- Public and job garages can hold homeless vehicles; house and custody garages cannot, and custody may look at
--- every owner, where only the garage_id filter keeps the query on an index.
function GarageHome.takesHomeless(garage)
    return garage ~= nil and (garage.kind == 'public' or garage.kind == 'job')
end

--- SELECT expression for the framework's own garage column: QBCore/Qbox `garage`, ESX `parking`, else NULL.
--- @param has function column name -> boolean (Garage.HasColumn)
function GarageHome.legacySelect(has, alias)
    local prefix = (alias and alias ~= '') and (alias .. '.') or ''
    for _, column in ipairs({ 'garage', 'parking' }) do
        if has(column) then return ('%s`%s` AS legacy_garage'):format(prefix, column) end
    end
    return 'NULL AS legacy_garage'
end

--- SELECT expression for the release fee an old garage script stored (QBCore/Qbox `depotprice`), else NULL.
function GarageHome.depotSelect(has, alias)
    local prefix = (alias and alias ~= '') and (alias .. '.') or ''
    if has('depotprice') then return ('%s`depotprice` AS legacy_fee'):format(prefix) end
    return 'NULL AS legacy_fee'
end

--- SELECT expression for ESX's `job` column (a society vehicle a player bought for his job), else NULL.
function GarageHome.jobSelect(has, alias)
    local prefix = (alias and alias ~= '') and (alias .. '.') or ''
    if has('job') then return ('%s`job` AS legacy_job'):format(prefix) end
    return 'NULL AS legacy_job'
end

--- SELECT expression for the framework's spawn name column (QBCore/Qbox `vehicle`), else NULL: qb-vehicleshop stores
--- `{}` as props, and the model then is only there.
--- @param column string|nil the model column of VehicleDb.schema(), nil on ESX
--- @param props string|nil the props column, never read as a model (ESX calls it `vehicle`)
function GarageHome.modelSelect(has, alias, column, props)
    local prefix = (alias and alias ~= '') and (alias .. '.') or ''
    if type(column) == 'string' and column ~= props and has(column) then
        return ('%s`%s` AS legacy_model'):format(prefix, column)
    end
    return 'NULL AS legacy_model'
end

--- The old script's columns, as Garage.VehicleColumns appends them. `schema` = VehicleDb.schema() or nil.
function GarageHome.extraSelect(has, alias, schema)
    schema = type(schema) == 'table' and schema or {}
    return table.concat({
        GarageHome.legacySelect(has, alias), GarageHome.depotSelect(has, alias), GarageHome.jobSelect(has, alias),
        GarageHome.modelSelect(has, alias, schema.model, schema.props),
    }, ', ')
end

--- The fee a record-less impounded vehicle costs: the old script's amount when it set one, else nil (default rate).
function GarageHome.legacyFee(row)
    local fee = tonumber(row and row.legacy_fee)
    if fee and fee > 0 then return math.floor(fee) end
    return nil
end

--- The nearest garage that offers the vehicle, for the waypoint. `garages` = { [id] = definition }.
--- @return string|nil id, table|nil garage
function GarageHome.nearest(row, garages, from, ctx)
    local bestId, best, bestDist
    for id, garage in pairs(garages or {}) do
        local c = type(garage) == 'table' and garage.coords
        if c and GarageHome.offers(row, id, garage, ctx) then
            local d = from and ((c.x - from.x) ^ 2 + (c.y - from.y) ^ 2) or 0
            if not bestDist or d < bestDist or (d == bestDist and id < bestId) then
                bestId, best, bestDist = id, garage, d
            end
        end
    end
    return bestId, best
end

--- Where a stored or impounded vehicle can be collected, for readers outside te_garage (te_bridge getOwnedVehicles).
--- Same rules as the own vehicle list, without a player position: an impound without a lot on record names the
--- only lot of its type, or any lot.
--- @param v table { type, status = 'stored' | 'impound', garage, legacyGarage, legacyJob, impoundGarage }
--- @param all table { [id] = definition } (Garage.All)
--- @return table|nil { garage = id|nil, label = text|nil, any = 'garage' | 'impound' | nil }
function GarageHome.describe(v, ctx, all)
    if type(v) ~= 'table' then return nil end
    if v.status == 'impound' then
        local id = text(v.impoundGarage)
        local lot = id and ctx.get(id)
        if lot then return { garage = id, label = lot.label or id } end
        local onlyId, only, count = nil, nil, 0
        for candidate, g in pairs(all or {}) do
            if type(g) == 'table' and g.kind == 'impound' and GarageHome.typeMatches(v.type, g.type) then
                count = count + 1
                if not onlyId or candidate < onlyId then onlyId, only = candidate, g end
            end
        end
        if count == 1 then return { garage = onlyId, label = only.label or onlyId } end
        return { any = 'impound' }
    end
    if v.status ~= 'stored' then return nil end
    local row = { garage_id = v.garage, legacy_garage = v.legacyGarage, legacy_job = v.legacyJob, type = v.type }
    local home = GarageHome.of(row, ctx.get, ctx.legacy)
    if home then
        local g = ctx.get(home)
        return { garage = home, label = g.label or home }
    end
    -- a society vehicle of an old ESX script is in no public garage; what it is, te_garage cannot say
    local legacyJob = text(v.legacyJob)
    if legacyJob and legacyJob ~= 'civ' then return nil end
    local fixed = GarageHome.defaultFor(v.type, ctx.get, ctx.defaults)
    if fixed then
        local g = ctx.get(fixed)
        return { garage = fixed, label = g.label or fixed }
    end
    return { any = 'garage' }
end

-- Statements around the stored state, as VehicleDb templates (tokens {vehicles}/{stored}).
GarageHome.SQL = {
    -- Back into the lot what an officer took out of the impound and a restart left without an entity.
    impoundBack = 'UPDATE {vehicles} v JOIN impound_records r ON r.plate = v.plate SET v.{stored} = 2'
        .. ' WHERE v.{stored} = 0',
    -- Every vehicle still "out" after a restart parks again, also without a garage_id; never one with a record.
    reset = 'UPDATE {vehicles} SET {stored} = 1 WHERE {stored} = 0'
        .. ' AND NOT EXISTS (SELECT 1 FROM impound_records r WHERE r.plate = {vehicles}.plate) LIMIT %d',
    -- Taking out of a garage also writes garage_id, so a vehicle without a home gets this one.
    takeOutGarage = 'UPDATE {vehicles} SET {stored} = 0, garage_id = ? WHERE plate = ? AND {stored} = 1',
    takeOutImpound = 'UPDATE {vehicles} SET {stored} = 0 WHERE plate = ? AND {stored} = 2',
}

--- The take-out UPDATE and its parameters. Atomic: only whoever turns the row from `fromStored` to 0 may spawn.
function GarageHome.takeOut(plate, garageId, fromStored)
    if fromStored == 1 then return GarageHome.SQL.takeOutGarage, { garageId, plate } end
    return GarageHome.SQL.takeOutImpound, { plate }
end
