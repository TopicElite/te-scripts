-- `or {}`, not `= {}`: server/schema.lua runs before this file (see
-- fxmanifest.lua) and attaches Garage.EnsureSchema to the same table. A
-- fresh `= {}` would throw that function away again, and the call further
-- down in MySQL.ready would run against nil.
Garage = Garage or {}

-----------------------------------------------------------------------
-- Owner model
--
-- There are exactly two forms:
--   'char1:abc123'  -> private vehicle (identifier of the character)
--   'job:police'    -> fleet vehicle of the faction "police"
--
-- A character identifier never starts with "job:", so the 'job:' prefix
-- cannot collide with a real identifier.
--
-- Fleet vehicles belong to no player. Whoever has the matching job and at
-- least the grade stored in `min_grade` may use them. They exist in a fixed
-- number: one DB row = one vehicle.
-----------------------------------------------------------------------

local FLEET_PREFIX = 'job:'

--- Column list for all vehicle SELECTs.
--- Central because Garage.OwnsVehicle needs both `owner` AND `min_grade`:
--- if min_grade were missing from the SELECT, the grade check would silently
--- run against 0 and let everyone through.
---
--- Contains the VehicleDb tokens `{props}` and `{stored}` (aliased back to `vehicle` / `stored`, so a row
--- looks the same on every framework): every query using it must go through VehicleDb.sql().
Garage.VEHICLE_COLUMNS =
    'plate, {props} AS vehicle, type, {stored} AS stored, garage_id, fuel, engine, body, nickname, owner, min_grade'

--- Attaches personal favourites to a finished vehicle list.
---
--- Deliberately a second query instead of a JOIN in the list queries: they
--- build their SQL from several parts (scope, type, impound), and an extra
--- JOIN would have to sit in the right place in every variant – with the
--- matching parameter order. A primary-key lookup costs nothing and cannot
--- break anything there.
---
--- Favourites belong to the player, not the vehicle: if one officer marks
--- "Patrol 01", his colleagues see nothing of it.
function Garage.AttachFavourites(identifier, vehicles, cb)
    if type(identifier) ~= 'string' or identifier == '' or #vehicles == 0 then
        return cb()
    end

    MySQL.query('SELECT plate FROM te_garage_favourites WHERE owner = ?', { identifier },
        function(rows)
            local marked = {}
            for _, r in ipairs(rows or {}) do marked[r.plate] = true end
            for _, v in ipairs(vehicles) do
                v.favourite = marked[v.plate] == true
            end
            cb()
        end)
end

--- The same column list with a table alias, for JOIN queries.
--- As soon as impound_records is joined, `plate` is ambiguous and MySQL
--- aborts the query – so always go through this function there.
---
--- Also brings the framework's own garage column, old release fee and ESX job (`legacy_garage`, `legacy_fee`,
--- `legacy_job`, see server/home.lua): every query whose rows reach GarageHome.offers must use this, not VEHICLE_COLUMNS.
function Garage.VehicleColumns(alias)
    local extra = GarageHome.extraSelect(Garage.HasColumn, alias, VehicleDb.schema())
    if not alias or alias == '' then return Garage.VEHICLE_COLUMNS .. ', ' .. extra end
    -- Prefix each list entry, not the `AS name` behind it: `{props} AS vehicle` -> `v.{props} AS vehicle`.
    local out = {}
    for item in Garage.VEHICLE_COLUMNS:gmatch('[^,]+') do
        out[#out + 1] = alias .. '.' .. item:match('^%s*(.-)%s*$')
    end
    return table.concat(out, ', ') .. ', ' .. extra
end

--- The props of a row (from Garage.VehicleColumns) with what the game would otherwise roll anew each time the vehicle
--- is created: colours, pearl, wheel colour, plate style (VehicleLook), the model from the framework's column when the
--- props have none, and the plate. Lists and take-out use the same, so the preview shows the vehicle that comes out
--- before anything is stored. Sets row.vehicle to the completed JSON.
--- @return table|nil props (nil = broken JSON, left alone), boolean changed (worth storing)
function Garage.CompleteLook(row)
    local ok, props = pcall(json.decode, row.vehicle or '')
    if not ok or type(props) ~= 'table' then return nil, false end
    local changed = false
    if props.model == nil and type(row.legacy_model) == 'string' and row.legacy_model ~= '' then
        props.model, changed = row.legacy_model, true
    end
    if props.model == nil then return props, false end
    if #VehicleLook.complete(props) > 0 then changed = true end
    if props.plate == nil and row.plate then props.plate = row.plate end
    if changed then row.vehicle = json.encode(props) end
    return props, changed
end

--- Garage.CompleteLook for every row of a list sent to a client (preview).
function Garage.CompleteLookRows(rows)
    for _, row in ipairs(rows or {}) do Garage.CompleteLook(row) end
    return rows
end

--- What GarageHome needs from the settings and the garage register.
function Garage.HomeContext()
    local existing = Config.ExistingVehicles or {}
    return { get = Garage.Get, legacy = existing.legacyGarages, defaults = existing.defaultGarage }
end

local noted = {}

--- One warning per run for a garage_id that names no garage (a removed garage, or another resource wrote an id
--- te_garage does not know, e.g. a workshop's return garage). The vehicles stay reachable through the fallback.
function Garage.NoteUnknownGarage(id)
    if type(id) ~= 'string' or id == '' or noted[id] or Garage.Get(id) then return end
    noted[id] = true
    Garage.Logger.Warn(('Vehicles are parked under garage_id "%s", which names no garage: they are offered at every public garage of their type. Add the garage or correct the resource that wrote it.')
        :format(id))
end

--- Marks ids as already reported, so a summary at start is not followed by one line each.
function Garage.MarkUnknownGarageNoted(id)
    if type(id) == 'string' then noted[id] = true end
end

--- Is this vehicle offered in this garage? (see server/home.lua)
function Garage.Offers(row, garageId, garage)
    Garage.NoteUnknownGarage(row and row.garage_id)
    return GarageHome.offers(row, garageId, garage, Garage.HomeContext())
end


--- Effective release fee of an impounded vehicle.
---
--- The fee set by the officer wins – including 0, which is a deliberate
--- "free" decision. Only if none is stored does the catalogue value
--- garage.impound.<type> from te_economy apply (nil = release refused);
--- without te_economy the setting ImpoundFee.<type>.
---
--- Must live in exactly one place: the list then shows the player exactly
--- the amount that releasing the vehicle later charges.
function Garage.ImpoundFee(recFee, vehType)
    local fee = tonumber(recFee)
    if fee == nil then
        -- ESX stores cars as 'vehicle' or without a type; their rate is the car rate.
        vehType = GarageHome.typeOf(vehType)
        fee = Garage.CatalogPrice('garage.impound.' .. tostring(vehType), (Config.ImpoundFee or {})[vehType])
    end
    if fee == nil then return nil end
    return math.max(0, math.floor(fee))
end

--- A price from the catalogue of te_economy, or `fallback` while te_economy does not run.
--- With te_economy running a key it does not know gives nil: the operator removed the price there on purpose.
function Garage.CatalogPrice(key, fallback)
    if GetResourceState('te_economy') ~= 'started' then return tonumber(fallback) end
    local ok, price = pcall(function() return exports.te_economy:Price(key) end)
    return ok and tonumber(price) or nil
end

-- Name of the vehicle type for the fee label (locales: vehicle_type_<type>).
local function vehicleTypeLabel(vehType)
    local key = 'vehicle_type_' .. tostring(vehType)
    local text = L(key)
    return text ~= key and text or tostring(vehType)
end

local function SeedEconomy()
    if GetResourceState('te_economy') ~= 'started' then return end
    local entries = {}
    for vehType, fee in pairs(Config.ImpoundFee or {}) do
        entries[#entries + 1] = {
            key = 'garage.impound.' .. vehType,
            category = 'fee',
            label = L('economy_impound_fee', vehicleTypeLabel(vehType)),
            value = fee,
            unit = 'usd',
            min = 0,
        }
    end
    pcall(function() exports.te_economy:Seed(GetCurrentResourceName(), entries) end)
end

AddEventHandler('onServerResourceStart', function(resource)
    if resource == 'te_economy' or resource == GetCurrentResourceName() then SeedEconomy() end
end)

-----------------------------------------------------------------------
-- Registered garages (runtime)
--
-- Besides the fixed garages from config/garages.lua another resource can
-- register some – currently te_housing for house garages. They are
-- deliberately NOT in the config: they come and go with the houses, and
-- only the housing script knows who may see them.
--
-- Two rules follow:
--   * te_garage draws neither blip nor marker for them (unless they ask for
--     it, see shared/garagedef.lua). The interaction belongs to the
--     registering resource, otherwise every house would show a marker only
--     the owner may use.
--   * Access is asked there on EVERY call (Garage.CanAccess), not cached at
--     registration. Otherwise the old owner would keep reaching the
--     vehicles after a house sale.
-----------------------------------------------------------------------
local registered = {}

--- All registered garages that want to be drawn by te_garage.
---
--- Only those with 'draw' - off by default (see shared/garagedef.lua). So
--- the house garages do not show up here at all, and the effort stays with
--- the handful it concerns.
function Garage.Drawable()
    local list = {}

    for id, g in pairs(registered) do
        if g.draw then list[id] = g end
    end
    return list
end

--- Tells the clients that something changed in the drawable garages. They
--- then fetch the list again.
---
--- Needed because garages come and go at runtime: te_housing unregisters and
--- re-registers all its garages on every restart. Without this message there
--- would be blips on the map for garages that no longer exist.
---
--- Only a nudge, no data: what a single player may see depends on him, and
--- the callback below answers that for each one.
local function announceDrawable()
    TriggerClientEvent('te_garage:drawableChanged', -1)
end

-- Players with an open garage window: src -> garage id. They are told when the stock changes; nobody else is.
local viewers, pending, flushing = {}, {}, false

function Garage.SetViewer(src, garageId) viewers[src] = garageId end

AddEventHandler('playerDropped', function() viewers[source] = nil end)
RegisterNetEvent('te_garage:viewClosed', function() viewers[source] = nil end)

--- Tells the open windows of a garage to load their list again; without an id those of every garage. Several
--- changes in a row become one message.
function Garage.StockChanged(garageId)
    if next(viewers) == nil then return end
    pending[garageId or '*'] = true
    if flushing then return end
    flushing = true
    SetTimeout(300, function()
        local changed = pending
        pending, flushing = {}, false
        for src, id in pairs(viewers) do
            if changed['*'] or changed[id] then TriggerClientEvent('te_garage:stockChanged', src) end
        end
    end)
end

--- Returns the garage definition for a garage_id, or nil.
function Garage.Get(id)
    if id == nil then return nil end
    return Config.Garages[id] or registered[id]
end

--- Every garage known right now: Config.Garages plus the ones other resources registered.
function Garage.All()
    local out = {}
    for id, g in pairs(Config.Garages or {}) do out[id] = g end
    for id, g in pairs(registered) do out[id] = g end
    return out
end

--- Registers a garage. Returns: ok, reason.
function Garage.Register(id, def)
    if type(id) ~= 'string' or id == '' then return false, 'bad_id' end
    if Config.Garages[id] then return false, 'id_in_use' end

    local clean, reason = GarageNormalizeDef(def)
    if not clean then return false, reason end

    if not clean.access.resource or not clean.access.id then
        return false, 'no_access_source'
    end

    registered[id] = clean
    Garage.Log(('Garage registered: %s (%s)'):format(id, clean.label))

    -- Only if it is drawn at all. te_housing registers all its garages in
    -- one go - without this condition that would be one broadcast to all
    -- clients per garage for something none of them sees.
    if clean.draw then announceDrawable() end

    return true
end

function Garage.Unregister(id)
    local gone = registered[id]
    if gone == nil then return false end

    registered[id] = nil
    Garage.Log('Garage unregistered: ' .. tostring(id))

    if gone.draw then announceDrawable() end

    return true
end

--- Removes all registered garages of a resource.
--- Runs when the resource stops: otherwise a house garage would remain whose
--- access check nobody can answer any more.
function Garage.UnregisterResource(resource)
    local n, drawn = 0, false

    for id, g in pairs(registered) do
        if g.access.resource == resource then
            if g.draw then drawn = true end
            registered[id] = nil
            n = n + 1
        end
    end

    -- Once at the end, not per garage: stopping te_housing would otherwise
    -- cause one broadcast per garage in a row.
    if drawn then announceDrawable() end

    return n
end

--- May this player use a registered garage?
---
--- The resource that registered it answers – it knows owners and key
--- holders. If the export is missing or the resource is not running, the
--- answer is "no": better a garage that does not open than one open to all.
function Garage.ExternalAccess(src, garage)
    local acc = garage and garage.access
    if type(acc) ~= 'table' or not acc.resource or not acc.id then return false end
    if GetResourceState(acc.resource) ~= 'started' then return false end

    local ok, res = pcall(function()
        return exports[acc.resource]:HasGarageAccess(src, acc.id)
    end)
    if not ok then
        Garage.Log(('Access query to %s failed: %s'):format(acc.resource, tostring(res)))
        return false
    end

    return res == true or res == 1
end

--- May this player also handle OTHER people's vehicles in this garage?
---
--- Second, optional level of the access contract. `HasGarageAccess` only
--- answers "may enter at all" - not enough for a custody garage, because two
--- very different people may enter there:
---
---   * The BUSINESS. It sees everything parked there and takes it out again
---     - the customer vehicle does not belong to it.
---   * The CUSTOMER whose vehicle is released for pickup. He may take out
---     exactly one: his own.
---
--- Without this distinction one of the two answers would have to be chosen,
--- and both would be wrong: either the business cannot reach the car it just
--- repaired, or a customer empties the workshop garage.
---
---   exports('HasGarageControl', function(src, id) return boolean end)
---
--- If the export is missing, the answer is "no". A garage whose operator does
--- not answer the question behaves like any other: ownership counts.
function Garage.ExternalControl(src, garage)
    local acc = garage and garage.access
    if type(acc) ~= 'table' or not acc.resource or not acc.id then return false end
    if GetResourceState(acc.resource) ~= 'started' then return false end

    local ok, res = pcall(function()
        return exports[acc.resource]:HasGarageControl(src, acc.id)
    end)

    -- NO log on failure, unlike above: the export is optional, and a
    -- resource that does not offer it would otherwise write a line on every
    -- open about a state that is perfectly fine.
    if not ok then return false end

    return res == true or res == 1
end

-----------------------------------------------------------------------
-- Column introspection for the vehicle table of the framework (VehicleDb.schema().table)
--
-- On grown servers the table holds fields from earlier scripts:
-- `model_name` (jg-advancedgarages/te_staff) holds the readable spawn name,
-- `vehiclename` is the legacy version of it. A fresh database has neither.
--
-- We ask once at start what really exists instead of guessing: a query
-- against a missing column would otherwise break the whole vehicle list.
-- After that `Garage.HasColumn` is a plain table lookup.
-----------------------------------------------------------------------
local ownedColumns   = {}
local impoundColumns = {}
local columnsReady   = false
local columnWaiters  = {}

function Garage.HasColumn(name)
    return ownedColumns[name] == true
end

function Garage.HasImpoundColumn(name)
    return impoundColumns[name] == true
end

--- SELECT expression for an impound_records column that may not exist yet.
---
--- Background: we add `garage_id` ourselves at start. That runs
--- asynchronously – on a `restart te_garage` during operation a player can
--- open the garage faster than the ALTER finishes, and the whole vehicle
--- list would fail with "Unknown column". If the column is missing we
--- return NULL instead: the list works, only the location is missing for
--- those few seconds.
function Garage.ImpoundColumn(name, alias, tableAlias)
    tableAlias = tableAlias or 'r'
    if Garage.HasImpoundColumn(name) then
        return ('%s.%s AS %s'):format(tableAlias, name, alias)
    end
    return ('NULL AS %s'):format(alias)
end

--- Runs the callback as soon as the existing columns are known.
--- Everything that evaluates Garage.HasColumn at start (e.g. adopting legacy
--- data) must go through here – otherwise it checks against a still empty
--- list and considers every column missing.
function Garage.OnColumnsReady(cb)
    if columnsReady then return cb() end
    columnWaiters[#columnWaiters+1] = cb
end

--- Columns that may hold a readable model name – for the search in the
--- impound management. Order = priority.
function Garage.ModelNameColumns()
    local out = {}
    if Garage.HasColumn('model_name')  then out[#out+1] = 'model_name'  end
    if Garage.HasColumn('vehiclename') then out[#out+1] = 'vehiclename' end
    return out
end

--- Reads the column lists of both tables.
--- The result columns get their own aliases (`t`, `c`): MySQL and MariaDB
--- return INFORMATION_SCHEMA names in different case.
local function loadColumns(done)
    MySQL.query([[
        SELECT TABLE_NAME AS t, COLUMN_NAME AS c
        FROM INFORMATION_SCHEMA.COLUMNS
        WHERE TABLE_SCHEMA = DATABASE()
          AND TABLE_NAME IN (?, 'impound_records')
    ]], { tostring(VehicleDb.schema().table) }, function(rows)
        ownedColumns, impoundColumns = {}, {}
        local vehicleTable = tostring(VehicleDb.schema().table):lower()
        for _, r in ipairs(rows or {}) do
            local t = tostring(r.t):lower()
            if t == vehicleTable then
                ownedColumns[r.c] = true
            elseif t == 'impound_records' then
                impoundColumns[r.c] = true
            end
        end
        done()
    end)
end

local function finishColumns()
    if columnsReady then return end
    columnsReady = true

    Garage.Log(tostring(VehicleDb.schema().table) .. ': model_name=' .. tostring(Garage.HasColumn('model_name'))
        .. ' vehiclename=' .. tostring(Garage.HasColumn('vehiclename'))
        .. ' impound=' .. tostring(Garage.HasColumn('impound')))

    for _, cb in ipairs(columnWaiters) do cb() end
    columnWaiters = {}
end

MySQL.ready(function()
    -- Set up the schema first (server/schema.lua), then read the columns:
    -- otherwise this list remembers the previous state and considers
    -- freshly created columns missing.
    Garage.EnsureSchema(function()
        loadColumns(finishColumns)
    end)
end)

-- Safety net: if a query never answers (missing privilege, locked table),
-- oxmysql does not call the callback above. Without this all waiters –
-- including the adoption of legacy data – would hang forever. We then
-- simply carry on with what is there.
--
-- Longer than the net in server/schema.lua (30 s): otherwise the column
-- list from before the schema run would be locked in here.
CreateThread(function()
    Wait(35000)
    if not columnsReady then
        Garage.Logger.Warn('Column check hangs – carrying on with what is there.')
        finishColumns()
    end
end)

--- Owner string of a faction fleet.
function Garage.FleetOwner(jobName)
    return FLEET_PREFIX .. jobName
end

--- Reads the faction name from an owner string (or nil for private).
function Garage.JobFromOwner(owner)
    if type(owner) ~= 'string' then return nil end
    return owner:match('^job:(.+)$')
end

--- Is this DB row a fleet vehicle?
function Garage.IsFleet(row)
    return row ~= nil and Garage.JobFromOwner(row.owner) ~= nil
end

--- ACE query as a boolean; te_bridge also refuses an ACE every player holds.
function Garage.AceAllowed(src, ace)
    if not src or not ace then return false end
    return TE.aceAllowed(src, ace)
end

--- Does this position lie at the garage? Generous on purpose (lag, a car
--- parked at the far end of the spawn points), but it rules out taking out
--- or storing from across the map.
function Garage.AtGarage(garageId, garage, pos)
    local peds = Config.GaragePeds and Config.GaragePeds.overrides
    local override = type(peds) == 'table' and type(garageId) == 'string' and peds[garageId]
    local points = GarageChecks.points(garage, override and override.coords or nil)
    return GarageChecks.near(points, pos, tonumber(Config.ServerCheckRadius) or 25.0)
end

--- May this player manage the fleet? (ACE permission, see Config.FleetAce)
function Garage.CanManageFleet(src)
    return Garage.AceAllowed(src, Config.FleetAce or 'te_garage.fleet')
end

--- Which jobs belong to this garage? Sorted list of job names.
function Garage.JobsOf(garage)
    local out = {}
    if not garage or garage.kind ~= 'job' or type(garage.jobs) ~= 'table' then
        return out
    end
    for jobName in pairs(garage.jobs) do out[#out+1] = jobName end
    table.sort(out)
    return out
end

--- May xPlayer access this garage?
function Garage.CanAccess(xPlayer, garage)
    if not garage then return false end
    if garage.kind == 'public' or garage.kind == 'impound' then
        return true
    end
    -- House and custody garage: ask the registering resource
    -- (see Garage.Register).
    if garage.kind == 'house' or garage.kind == 'custody' then
        return Garage.ExternalAccess(xPlayer.source, garage)
    end
    if garage.kind == 'job' then
        local job  = xPlayer.job.name
        local grade = xPlayer.job.grade
        local min = garage.jobs and garage.jobs[job]
        if min == nil then return false end
        return grade >= min
    end
    return false
end

--- May xPlayer dispose of other people's property in this garage?
---
--- Only custody garages know this level - everywhere else ownership
--- decides, and the impound has its own path.
function Garage.HasControl(xPlayer, garage)
    if not xPlayer or not garage then return false end
    if garage.kind ~= 'custody' then return false end

    return Garage.ExternalControl(xPlayer.source, garage)
end

--- May xPlayer move this vehicle?
---
--- IMPORTANT: `row` must come from a SELECT with Garage.VEHICLE_COLUMNS
--- (or contain at least `owner` and `min_grade`).
function Garage.OwnsVehicle(xPlayer, row)
    if not row or not row.owner then return false end

    local fleetJob = Garage.JobFromOwner(row.owner)
    if fleetJob then
        -- Fleet vehicle: the current job must match and the grade suffice.
        local job = xPlayer.job
        if not job or job.name ~= fleetJob then return false end
        if row.min_grade == nil then
            -- No min_grade in the SELECT → we cannot check the grade.
            -- Safe default: refuse instead of failing open.
            Garage.Log('OwnsVehicle: min_grade missing in SELECT for', row.plate or '?')
            return false
        end
        return (job.grade or 0) >= (tonumber(row.min_grade) or 0)
    end

    -- Private vehicle
    return row.owner == xPlayer.identifier
end

--- WHERE clause for the vehicles a player can see.
--- SQL filters roughly, the exact grade check runs in Lua after the fetch
--- (Garage.FilterOwned).
---
--- scope:
---   'private' -> only own private vehicles
---   'fleet'   -> only the fleet of the current job
---   'any'     -> everything, regardless of owner
---   nil       -> own private vehicles AND own fleet
---
--- 'any' is NOT the same as nil. nil means "both that belong to me". The
--- custody garage was meant as "like the impound, without ownership filter"
--- but once used nil - the mechanic then saw his own cars and his fleet, but
--- not the customer vehicle actually parked there.
---
--- alias: table alias for JOIN queries (see Garage.VehicleColumns).
function Garage.OwnedWhere(xPlayer, scope, alias)
    local jobName    = xPlayer.job and xPlayer.job.name or ''
    local fleetOwner = jobName ~= '' and Garage.FleetOwner(jobName) or '__none__'
    local col        = (alias and alias ~= '') and (alias .. '.owner') or 'owner'

    if scope == 'any' then
        return '1 = 1', {}
    elseif scope == 'private' then
        return ('%s = ?'):format(col), { xPlayer.identifier }
    elseif scope == 'fleet' then
        return ('%s = ?'):format(col), { fleetOwner }
    end
    return ('(%s = ? OR %s = ?)'):format(col, col), { xPlayer.identifier, fleetOwner }
end

--- SQL condition for the vehicle type of a garage.
---
--- ESX creates bought vehicles with `type = 'vehicle'` – its default value,
--- meaning just "some vehicle". Our garages know 'car', 'boat' and 'air'.
--- Without this mapping that whole stock would not show up in any garage,
--- although it is in the database.
---
--- So 'vehicle' counts as car garage. The client fills in the real type as
--- soon as it sees such a vehicle in a list (see
--- te_garage:reportVehicleMeta in server/main.lua) – a wrongly sorted boat
--- thus corrects itself.
function Garage.TypeCondition(garageType, alias)
    local col = (alias and alias ~= '') and (alias .. '.type') or 'type'
    if garageType == 'car' then
        return ('%s IN (?, ?)'):format(col), { 'car', 'vehicle' }
    end
    return ('%s = ?'):format(col), { garageType }
end

--- Does a vehicle fit into a garage of this type?
--- Counterpart of Garage.TypeCondition for single checks (store/take out).
function Garage.TypeMatches(vehType, garageType)
    return GarageHome.typeMatches(vehType, garageType)
end

--- Which vehicle scope belongs in this garage?
---
--- Faction garages hold only the faction fleet, public garages only private
--- vehicles. A patrol car has no business in a private garage – and a
--- private car none in a faction garage. The impound shows both, because
--- anything can end up there.
function Garage.ScopeOf(garage)
    if not garage then return nil end
    if garage.kind == 'job'    then return 'fleet'   end
    if garage.kind == 'public' then return 'private' end
    -- House garage: the same as a public garage, just with a doorman.
    -- The faction's patrol car has no business in the private driveway.
    if garage.kind == 'house'  then return 'private' end
    -- Custody garage of a workshop: depends on WHO looks inside, so
    -- 'Garage.ScopeFor' answers it, not this function.
    if garage.kind == 'custody' then return nil end
    return nil
end

--- The same scope, but for a specific viewer.
---
--- Only the custody garage needs this: there the BUSINESS sees everything
--- parked with it (it repairs other people's property), the CUSTOMER only
--- what belongs to him. For every other garage kind the answer is the same
--- as 'Garage.ScopeOf'.
---
--- "What belongs to him" is nil and NOT 'private'. The two differ:
--- 'private' means `owner = <player id>` and thus excludes the own fleet in
--- SQL, nil means `owner = <id> OR owner = <fleet of the current job>` (see
--- 'Garage.OwnedWhere').
---
--- With 'private' the custody garage leaked one way only: putting a vehicle
--- in deliberately checks neither ownership nor scope (server/main.lua,
--- 'toCustody') - so a fleet vehicle got in, but never appeared in the list
--- for taking it out again, and stayed invisible to whoever brought it.
---
--- This opens nothing up: the query only filters roughly, the grade is
--- checked afterwards by 'Garage.FilterOwned' through 'Garage.OwnsVehicle' -
--- which requires the matching job AND 'min_grade' for a fleet vehicle.
function Garage.ScopeFor(xPlayer, garage)
    if garage and garage.kind == 'custody' then
        if Garage.HasControl(xPlayer, garage) then return 'any' end
        return nil
    end

    return Garage.ScopeOf(garage)
end

--- Which resources run custody garages?
---
--- Read from the registrations, not hard-coded: whoever registers a garage
--- with kind = 'custody' is by definition the resource that knows what is
--- inside.
local function custodyProviders()
    local out = {}

    for _, g in pairs(registered) do
        if g.kind == 'custody' and g.access.resource then
            out[g.access.resource] = true
        end
    end
    return out
end

--- Attaches to every vehicle whether it is currently in a workshop's
--- custody. If the workshop does not answer (not started, export missing,
--- error), the field simply stays empty – the vehicle list must not fail
--- because of it.
---
--- No resource name is hard-coded here: te_garage must not depend on a
--- specific workshop resource. Asked are the resources that REGISTERED a
--- custody garage. The contract is the same as for HasGarageAccess - a
--- resource running a custody garage offers an export for it:
---
---   exports('GetCustodyInfo', function(plate) return table|nil end)
function Garage.AttachCustody(vehicles)
    local providers = custodyProviders()
    if next(providers) == nil then return end

    for resource in pairs(providers) do
        if GetResourceState(resource) == 'started' then
            for _, v in ipairs(vehicles or {}) do
                -- What already has an answer is not asked again: with
                -- several workshop resources the first one that knows the
                -- vehicle wins.
                if v.custody == nil then
                    local ok, info = pcall(function()
                        return exports[resource]:GetCustodyInfo(v.plate)
                    end)

                    if ok and type(info) == 'table' then
                        v.custody = info
                    elseif not ok then
                        Garage.Log(('Custody query to %s failed: %s')
                            :format(resource, tostring(info)))
                        break
                    end
                end
            end
        end
    end
end

--- May this vehicle be parked in this garage? (store/transfer)
function Garage.GarageAcceptsVehicle(garage, row)
    if not garage or not row then return false end
    local scope = Garage.ScopeOf(garage)
    if scope == 'fleet'   then return Garage.IsFleet(row) end
    if scope == 'private' then return not Garage.IsFleet(row) end
    return false   -- impound: only through the impound flow, never through park/transfer
end

--- Post filter: reduces a list of DB rows to those the player may currently
--- see (grade check against min_grade for fleet vehicles).
--- Use this after every MySQL.query that uses OwnedWhere.
---
--- 'all' lifts the check entirely - ownership AND grade. Needed for scope
--- 'any': otherwise the SQL condition would let everything through and this
--- filter would throw it away right after. Whoever runs a custody garage may
--- dispose of everything in it anyway - including a patrol car in repair.
function Garage.FilterOwned(xPlayer, rows, all)
    if not rows then return {} end
    if all then return rows end

    local out = {}
    for _, r in ipairs(rows) do
        if Garage.OwnsVehicle(xPlayer, r) then
            out[#out+1] = r
        end
    end
    return out
end

--- Sanitizes a spawn name coming from the client.
---
--- The readable model name can only come from the client: resolving
--- hash -> "sultan" exists only in the game natives. So filter hard here
--- instead of trusting the client – the value ends up in a column the
--- impound search runs against.
--- Valid spawn names consist only of lower-case letters, digits, _ and -.
function Garage.CleanModelName(name)
    if type(name) ~= 'string' then return nil end
    name = name:lower():gsub('[^%w_%-]', ''):sub(1, 32)
    if name == '' then return nil end
    return name
end

-- Stays varargs: some callers pass several values instead of a format
-- string, and they must not vanish as string.format arguments.
function Garage.Log(...)
    if not Config.Debug then return end

    local parts = table.pack(...)
    for i = 1, parts.n do parts[i] = tostring(parts[i]) end
    Garage.Logger.Debug(table.concat(parts, ' ', 1, parts.n))
end

--- Deletes the world entity of a plate.
--- 1. Primarily through our tracking (spawned server side by us).
--- 2. Fallback through the NetId sent by the client. This covers every case
---    where tracking is missing: shop purchases, vehicles after a resource
---    restart, or vehicles whose tracking entityRemoved already cleared.
---    Safety check: the NetId entity is only deleted if its plate matches
---    the stored plate.
--- 3. Then EVERY other vehicle carrying this plate server side, and finally
---    close trunk and glovebox in the inventory (twins - see
---    server/spawn.lua).
---
--- Returns the number of removed vehicles and the set of removed entities
--- (entity -> true).
function Garage.DeleteWorldVehicle(plate, netId)
    plate = (plate or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then return 0, {} end

    -- What was deleted here does not count as a twin in the world pass
    -- below, in case the server still lists it in the same tick.
    local removed, count = {}, 0
    local function drop(ent)
        if removed[ent] then return end
        removed[ent] = true
        count = count + 1
        DeleteEntity(ent)
    end

    -- Case-insensitive: the plate comes from the client when storing (always
    -- upper case), tracking keeps it as it is in the database (often lower
    -- case). With 'GarageGetActive' alone the tracking entry stayed and the
    -- vehicle often remained in the world.
    local key, rec = GarageFindActive(plate)
    if rec then
        if DoesEntityExist(rec.entity) then
            drop(rec.entity)
        end
        GarageUntrack(key)
    end

    netId = tonumber(netId)
    if netId and netId > 0 then
        local ent = NetworkGetEntityFromNetworkId(netId)
        if ent and ent > 0 and DoesEntityExist(ent) then
            -- Trim both sides: GTA pads at the front too (" D54SD  ").
            -- A one-sided trim makes the comparison below fail – then the
            -- vehicle would stay in the world when stored.
            local entPlate = (GetVehicleNumberPlateText(ent) or ''):gsub('^%s+', ''):gsub('%s+$', '')
            if entPlate:upper() == plate:upper() then
                drop(ent)
            end
        end
    end

    -- Everything still carrying this plate now is a twin: after this call
    -- the row says "stored" or "impounded".
    for _, ent in ipairs(GarageWorldVehiclesByPlate(plate)) do
        if not removed[ent] then
            local c = GetEntityCoords(ent)
            Garage.Logger.Debug(('Twin removed while storing | plate=[%s] | netId=%s | at %.0f, %.0f, %.0f | owner=%s')
                :format(plate, tostring(NetworkGetNetworkIdFromEntity(ent)),
                        c.x, c.y, c.z, tostring(NetworkGetEntityOwner(ent))))
            drop(ent)
        end
    end

    GarageFlushVehicleInventories(plate)
    return count, removed
end

-- ── Storing: appearance and tuning belong to the database ────────────
--
-- When storing, the client sends the whole props block. Replacing the
-- 'vehicle' column one to one would write back whatever the client believes
-- it sees - even when that is wrong, e.g. a colour the workshop has just
-- refused, which wipes out paid work.
--
-- So the stored state is the base, and
-- the client may only contribute the fields that really belong to it - what
-- happened to the body, how dirty the car is, what was in the tank.
-- Appearance and tuning stay what the workshop entered.
--
-- The car menu (neon, antilag, xenon colour) is not affected: it saves
-- itself into the database through 'te_mechanic:tuningSet' and never relied
-- on storing.
-----------------------------------------------------------------------
-- Native vehicle type
--
-- The eight strings 'CreateVehicleServerSetter' accepts as second argument.
-- According to the CFX docs the value must match the 'type' field of
-- vehicles.meta; if it does not fit the model, a vehicle of the wrong
-- archetype is created.
--
-- The list lives here only, because server/utils.lua loads before all other
-- server modules (see fxmanifest.lua).
--- Model hash as an unsigned 32-bit number.
---
--- The same hash arrives signed or unsigned depending on the source: the
--- stored props hold it as the client read it (in the log e.g.
--- 'model=-898533270'), 'GetEntityModel' on the server may return it
--- unsigned. A direct comparison would then always be "different".
function Garage.ModelHash(h)
    if type(h) == 'string' then h = joaat(h) end
    h = tonumber(h)
    if not h then return nil end
    h = math.floor(h) % 4294967296
    return h
end

Garage.VALID_NATIVE_TYPES = {
    automobile = true, bike = true, boat = true, heli = true,
    plane = true, submarine = true, trailer = true, train = true,
}

--- Determines the native type on the live vehicle.
---
--- WHY NOT FROM THE MODEL: the client determines the type in
--- 'GarageNativeTypeFromModel' (client/utils.lua) through the
--- 'IsThisModelA...' natives - and there is no branch for SUBMARINES there.
--- 'IsThisModelABoat' says "yes" for the Avisa, so it was stored as 'boat',
--- 'CreateVehicleServerSetter' created a boat archetype with a submarine
--- model, and the game showed the default boat - a Dinghy.
---
--- 'GetVehicleType' is the answer of the game itself: namespace CFX, apiset
--- 'shared' (so also server side), and it returns exactly the eight values
--- of the list above, 'submarine' included - or nil for an entity that is no
--- vehicle. So the type is right for addon models too, where a model list
--- would fail.
---
--- The MODEL is cross-checked, not the plate. The server reads a plate from
--- a mirror that lags behind the owner's state (see appearanceDiff in
--- server/spawn.lua). The model is fixed at creation and never changes.
---
--- Returns nil if the type cannot be determined reliably - then the stored
--- value stays instead of being replaced by a guess.
function Garage.NativeTypeFromEntity(netId, model)
    if type(netId) ~= 'number' then return nil end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    if type(model) == 'string' then model = joaat(model) end
    if type(model) ~= 'number' or GetEntityModel(entity) ~= model then return nil end

    local typ = GetVehicleType(entity)
    if not Garage.VALID_NATIVE_TYPES[typ] then return nil end

    return typ
end

local PARK_CLIENT_FIELDS = {
    damage       = true,  -- windows/doors/tyres, see GarageCaptureDamage
    dirtLevel    = true,
    bodyHealth   = true,
    engineHealth = true,
    tankHealth   = true,
    fuelLevel    = true,
    -- The vehicle type from the client is only the STARTING VALUE.
    --
    -- 'GetVehicleType' has the apiset 'shared' per the CFX declaration and is
    -- available server side too - and the model
    -- detection on the client knows no submarines (see
    -- Garage.NativeTypeFromEntity).
    --
    -- The field stays in this list so legacy vehicles and cases where the
    -- server cannot get hold of the entity get a value at all. It is
    -- corrected right after in server/main.lua on the live vehicle - that
    -- correction runs AFTER the merge and therefore wins over the client.
    vehicleType  = true,

    -- The same damage again, in the notation of the framework's vehicle
    -- properties.
    --
    -- 'damage' above is our own capture (GarageCaptureDamage); next to it the
    -- framework's GetVehicleProperties keeps its own and applies it again when
    -- taking the vehicle out. Both describe the same state.
    --
    -- Without these six fields tyre and door damage froze at the stored state,
    -- and they were by far the most frequent rejections: whoever had wrecked
    -- his tyres got them repaired for free by storing and taking out again.
    -- Wear belongs to the driver, not the database.
    windowStatus        = true,
    doorStatus          = true,
    tireHealth          = true,
    tireBurstState      = true,
    tireBurstCompletely = true,
    oilLevel            = true,
}

--- Merges the stored props with the client's snapshot.
---
--- Returns the new props table and next to it the names of the fields the
--- client saw differently and that were rejected - they are worth logging,
--- because each of them can be paid work.
function Garage.MergeParkProps(storedJson, clientProps, plate)
    if type(clientProps) ~= 'table' then clientProps = {} end

    -- No or broken stored state: then the client is the only source.
    -- That is the normal case on the very first store after buying.
    local ok, stored = pcall(json.decode, storedJson or '')
    if not ok or type(stored) ~= 'table' or next(stored) == nil then
        return clientProps, nil
    end

    local merged, rejected = {}, {}

    for key, value in pairs(stored) do
        merged[key] = value
    end

    for key, value in pairs(clientProps) do
        if PARK_CLIENT_FIELDS[key] then
            merged[key] = value
        elseif stored[key] == nil then
            -- A field the stored state does not know at all. Taking it over
            -- would be the old behaviour through the back door; it gets
            -- reported, not taken over.
            rejected[#rejected + 1] = key
        elseif not Garage.SameValue(stored[key], value) then
            rejected[#rejected + 1] = key
        end
    end

    -- The exception: look values the stored state does not have. The game rolls colours, extras and a legacy livery
    -- anew each time the vehicle is created while they are missing, and only a client knows which extras and liveries
    -- a model has ('ParkCurrentVehicle' fills in the legacy livery the framework loses when reading, client/spawn.lua).
    -- Only filling in is accepted, never changing a stored value: a bought paint job or wrap cannot be overwritten
    -- this way, and a value the game does not know is refused (VehicleLook.valid).
    local filled = {}
    for _, key in ipairs(VehicleLook.fillFromClient(merged, stored, clientProps)) do filled[key] = true end
    for i = #rejected, 1, -1 do
        if filled[rejected[i]] then table.remove(rejected, i) end
    end

    -- The plate comes from the row, not from the props: the row was found
    -- through exactly this plate.
    if plate then merged.plate = plate end

    table.sort(rejected)
    return merged, (#rejected > 0 and rejected or nil)
end

--- Compares two props values, tables included.
---
--- Shallow recursion is enough: props are numbers, strings, booleans and at
--- most two-level tables (RGB triples, extras, damage list).
function Garage.SameValue(a, b)
    if a == b then return true end
    if type(a) ~= 'table' or type(b) ~= 'table' then return false end

    for key, value in pairs(a) do
        if not Garage.SameValue(value, b[key]) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end

    return true
end
