-- Faction fleet: management by admins with an ACE permission.
--
-- Faction vehicles are not bought by single players, but added by an admin
-- in the respective job garage:
--
--   owner     = 'job:police'   (belongs to the faction, not a character)
--   garage_id = <job garage>
--   stored    = 1
--   min_grade = minimum grade to take it out
--
-- One DB entry is exactly one physical vehicle. The usual atomic status
-- change in server/spawn.lua makes sure it can only be in the world once at
-- a time.
--
-- All endpoints here check Config.FleetAce. The vehicle models are
-- pre-validated on the client (IsModelInCdimage), on the server we check
-- format and length – a manipulated client should not be able to write
-- broken strings into the DB.

local PLATE_MAX_LEN = 8

-----------------------------------------------------------------------
-- Helpers
-----------------------------------------------------------------------

-- Valid nativeType values for CreateVehicleServerSetter. We store the value
-- in the props on creation already, so a motorcycle in a 'car' garage is
-- created correctly on the very first spawn.
-- One source, see Garage.VALID_NATIVE_TYPES in server/utils.lua.
local VALID_NATIVE_TYPES = Garage.VALID_NATIVE_TYPES

--- Checks ACE + returns the garage. Returns nil + reason on errors.
local function resolveAdminGarage(src, garageId)
    if not Garage.CanManageFleet(src) then return nil, 'no_permission' end
    local garage = Garage.Get(garageId)
    if not garage or garage.kind ~= 'job' then return nil, 'no_fleet_garage' end
    return garage, nil
end

--- Determines the job for a fleet action. The job must belong to the
--- garage, otherwise an admin could create vehicles for EMS through a PD
--- garage (and they would then stand in a garage without access).
local function resolveJob(garage, wanted)
    local jobs = Garage.JobsOf(garage)
    if #jobs == 0 then return nil end
    if wanted == nil or wanted == '' then
        return #jobs == 1 and jobs[1] or nil
    end
    for _, j in ipairs(jobs) do
        if j == wanted then return j end
    end
    return nil
end

local function sanitizeModel(model)
    if type(model) ~= 'string' then return nil end
    model = model:lower():gsub('%s+', '')
    if model == '' or #model > 32 then return nil end
    if not model:match('^[%w_%-]+$') then return nil end
    return model
end

local function sanitizeNickname(nickname)
    if type(nickname) ~= 'string' then return nil end
    nickname = nickname:gsub('[%c]', ''):sub(1, 64)
    if nickname == '' then return nil end
    return nickname
end

local function sanitizeGrade(grade)
    local n = tonumber(grade)
    if not n then return 0 end
    return math.max(0, math.min(100, math.floor(n)))
end

-----------------------------------------------------------------------
-- Plates
--
-- With a prefix the numbers count up (LSPD001, LSPD002, ...), so a fleet
-- stays sorted and recognisable in the list. Without a prefix we fall back
-- to random letters.
-----------------------------------------------------------------------

local function randomPlate()
    local s = ''
    for _ = 1, PLATE_MAX_LEN do s = s .. string.char(math.random(65, 90)) end
    return s
end

local function sanitizePrefix(prefix)
    if type(prefix) ~= 'string' then return nil end
    prefix = prefix:upper():gsub('[^%u%d]', '')
    if prefix == '' then return nil end
    return prefix:sub(1, Config.FleetPlatePrefixMaxLen or 5)
end

--- Asks which of a list of candidates are already taken.
local function findTakenPlates(candidates, cb)
    if #candidates == 0 then return cb({}) end
    local placeholders = string.rep('?,', #candidates):sub(1, -2)
    MySQL.query(VehicleDb.sql(('SELECT plate FROM {vehicles} WHERE plate IN (%s)'):format(placeholders)),
        candidates, function(rows)
        local taken = {}
        for _, r in ipairs(rows or {}) do
            taken[(r.plate or ''):gsub('%s+$', '')] = true
        end
        cb(taken)
    end)
end

--- Returns `count` free plates.
---
--- With a prefix the numbers count up: we query all plates of this prefix
--- once and fill the gaps. Without a prefix we roll candidates and let the
--- DB tell in ONE query which are taken – a full table scan would be
--- needlessly expensive with a few thousand vehicles.
---
--- Plate assignment and INSERT are serialised.
---
--- There is a DB round trip between "which numbers are free?" and the
--- INSERT. If two admins create vehicles with the same prefix at the same
--- time, both read the same stock and both get LSPD001..LSPD010 – the
--- second multi-row INSERT then violates the unique key on `plate` and fails
--- COMPLETELY, not only for the colliding row. Result: not a single
--- vehicle, and since oxmysql does not call the callback on an error, the UI
--- hangs without an answer.
---
--- Creating is a rare admin action; a simple one-after-the-other is the
--- right size of solution here.
local fleetAddBusy = false
local fleetAddSeq  = 0
local function reservePlates(prefix, count, cb)
    if prefix then
        MySQL.query(VehicleDb.sql('SELECT plate FROM {vehicles} WHERE plate LIKE ?'),
            { prefix .. '%' }, function(rows)
            local taken = {}
            for _, r in ipairs(rows or {}) do
                taken[(r.plate or ''):gsub('%s+$', '')] = true
            end

            -- The prefix must not push the plate beyond 8 characters
            local digits = math.max(1, math.min(Config.FleetPlateDigits or 3, PLATE_MAX_LEN - #prefix))
            local maxNum = (10 ^ digits) - 1
            local out, n = {}, 1
            while #out < count and n <= maxNum do
                local plate = ('%s%0' .. digits .. 'd'):format(prefix, n)
                if not taken[plate] then out[#out+1] = plate end
                n = n + 1
            end

            if #out < count then return cb(nil, 'plate_range_full') end
            cb(out, nil)
        end)
        return
    end

    -- Twice as many candidates as needed: with 8 random letters a collision
    -- is so unlikely that one pass practically always suffices.
    local candidates, seen = {}, {}
    while #candidates < count * 2 do
        local plate = randomPlate()
        if not seen[plate] then
            seen[plate] = true
            candidates[#candidates+1] = plate
        end
    end

    findTakenPlates(candidates, function(taken)
        local out = {}
        for _, plate in ipairs(candidates) do
            if not taken[plate] then
                out[#out+1] = plate
                if #out == count then break end
            end
        end
        if #out < count then return cb(nil, 'plate_failed') end
        cb(out, nil)
    end)
end

-----------------------------------------------------------------------
-- LIST: fleet of the jobs of this garage.
--
-- Across all garages, but only of the type of the current garage: the admin
-- should see where the cars are and be able to redistribute them from here.
-- Helicopters are managed at the helipad accordingly – a helicopter could
-- not be moved into a 'car' garage anyway.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:fleetList', function(source, cb, garageId)
    local garage, reason = resolveAdminGarage(source, garageId)
    if not garage then return cb({ ok = false, reason = reason, vehicles = {} }) end

    local jobs = Garage.JobsOf(garage)
    if #jobs == 0 then return cb({ ok = false, reason = 'no_fleet_garage', vehicles = {} }) end

    local params, placeholders = {}, {}
    for _, jobName in ipairs(jobs) do
        params[#params+1] = Garage.FleetOwner(jobName)
        placeholders[#placeholders+1] = '?'
    end

    -- Garage.TypeCondition instead of `type = ?`.
    --
    -- 'vehicle' is ESX's default value and counts as car garage everywhere
    -- else. With a hard `type = ?` a fleet vehicle with type='vehicle'
    -- (legacy, created by SQL, or not yet filled in by the client) would be
    -- usable in the faction garage, but never show up in the management:
    -- not renamable, not movable, not deletable.
    local typeCond, typeParams = Garage.TypeCondition(garage.type)
    for _, p in ipairs(typeParams) do params[#params+1] = p end

    -- No VehicleDb.adopt here: fleet owners are 'job:<name>', never a citizenid of the framework.
    local q = VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE owner IN (%s) AND %s ORDER BY garage_id, plate')
        :format(Garage.VehicleColumns(), table.concat(placeholders, ','), typeCond))

    MySQL.query(q, params, function(rows)
        -- Target garages for "move": same type, kind='job', and the job must
        -- really have access there.
        local targets = {}
        for id, g in pairs(Config.Garages) do
            if g.kind == 'job' and g.type == garage.type then
                for _, jobName in ipairs(jobs) do
                    if g.jobs and g.jobs[jobName] ~= nil then
                        targets[#targets+1] = { id = id, label = g.label, type = g.type }
                        break
                    end
                end
            end
        end
        table.sort(targets, function(a, b) return a.label < b.label end)

        cb({
            ok        = true,
            -- the look the preview and the take-out give a vehicle whose props leave it out
            vehicles  = Garage.CompleteLookRows(rows or {}),
            jobs      = jobs,
            garages   = targets,
            garageType = garage.type,
        })
    end)
end)

-----------------------------------------------------------------------
-- ADD: add new vehicles to the fleet.
-- payload = { job, model, vehicleType, minGrade, count, platePrefix, nickname }
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:fleetAdd', function(source, cb, garageId, payload)
    local garage, reason = resolveAdminGarage(source, garageId)
    if not garage then return cb({ ok = false, reason = reason }) end
    if type(payload) ~= 'table' then return cb({ ok = false, reason = 'bad_input' }) end

    local jobName = resolveJob(garage, payload.job)
    if not jobName then return cb({ ok = false, reason = 'bad_job' }) end

    local model = sanitizeModel(payload.model)
    if not model then return cb({ ok = false, reason = 'bad_model' }) end

    local count = math.floor(tonumber(payload.count) or 1)
    local maxAdd = Config.FleetMaxPerAdd or 20
    if count < 1 or count > maxAdd then
        return cb({ ok = false, reason = 'bad_count', max = maxAdd })
    end

    local minGrade  = sanitizeGrade(payload.minGrade)
    local nickname  = sanitizeNickname(payload.nickname)
    local prefix    = sanitizePrefix(payload.platePrefix)

    -- vehicleType comes from the client (determined there on the real
    -- model). We discard invalid values – server/spawn.lua then falls back
    -- to the rough mapping through garage.type.
    local nativeType = payload.vehicleType
    if not VALID_NATIVE_TYPES[nativeType] then nativeType = nil end

    if fleetAddBusy then
        return cb({ ok = false, reason = 'fleet_busy' })
    end
    fleetAddBusy = true

    -- Sequence number of this run.
    --
    -- Without it the timer below releases the lock of a FOREIGN, later run:
    -- call A locks and is done after a second, call B locks at t=20s – and
    -- at t=30s A's timer clears B's lock although B is still running. That
    -- would reopen exactly the race the lock is built against.
    fleetAddSeq = fleetAddSeq + 1
    local mySeq = fleetAddSeq

    -- From here EVERY way back must release the lock, the error case too.
    local function finish(res)
        if fleetAddSeq == mySeq then fleetAddBusy = false end
        return cb(res)
    end

    -- Safety net: if one of the two queries gets no answer (oxmysql does
    -- not call the callback on an error), the lock would otherwise stay for
    -- the server's lifetime and nobody could create fleet vehicles any more.
    CreateThread(function()
        Wait(30000)
        if fleetAddBusy and fleetAddSeq == mySeq then
            fleetAddBusy = false
            Garage.Logger.Warn('Fleet creation hung – lock released after 30s.')
        end
    end)

    reservePlates(prefix, count, function(plates, plateErr)
        if not plates then return finish({ ok = false, reason = plateErr }) end

        local owner = Garage.FleetOwner(jobName)
        local rows, params = {}, {}

        -- On creation we know the spawn name in plain text ("police3"). We
        -- write it along, so the impound management can later search by
        -- model – the server cannot get the name back from the joaat hash
        -- in the vehicle JSON.
        local hasModelName = Garage.HasColumn('model_name')
        local modelNameCol = hasModelName and ', model_name' or ''
        local modelNameVal = hasModelName and ', ?' or ''

        -- Columns the framework needs on a new row (QBCore/Qbox: model name, hash). The same for every
        -- row of this INSERT; sorted so columns and values line up. Columns we write anyway are skipped.
        local own = { owner = true, plate = true, type = true, garage_id = true, fuel = true, engine = true,
            body = true, nickname = true, min_grade = true, model_name = hasModelName,
            [VehicleDb.schema().props] = true, [VehicleDb.schema().stored] = true }
        local extra = VehicleDb.insertValues(owner, model, source)
        local extraCols = {}
        for column in pairs(extra) do
            if not own[column] then extraCols[#extraCols + 1] = column end
        end
        table.sort(extraCols)
        local extraColSql, extraValSql = '', ''
        for _, column in ipairs(extraCols) do
            extraColSql = extraColSql .. ', `' .. tostring(column):gsub('`', '') .. '`'
            extraValSql = extraValSql .. ', ?'
        end

        for _, plate in ipairs(plates) do
            local props = { model = joaat(model), plate = plate }
            if nativeType then props.vehicleType = nativeType end
            -- colours from the start: without them the game rolls new ones every time the vehicle is created
            VehicleLook.complete(props)

            -- NULLIF instead of a nil parameter: `params[#params+1] = nil`
            -- would append nothing and shift all following values by one
            -- position (Lua tables have no nil elements). So the empty string
            -- goes out and SQL turns it into NULL.
            rows[#rows+1] = ('(?, ?, ?, ?, 1, ?, 100, 1000.0, 1000.0, NULLIF(?, \'\'), ?%s%s)')
                :format(modelNameVal, extraValSql)
            params[#params+1] = owner
            params[#params+1] = plate
            params[#params+1] = json.encode(props)
            params[#params+1] = garage.type
            params[#params+1] = garageId
            params[#params+1] = nickname or ''
            params[#params+1] = minGrade
            if hasModelName then params[#params+1] = model end
            for _, column in ipairs(extraCols) do params[#params+1] = extra[column] end
        end

        local q = VehicleDb.sql(([[
            INSERT INTO {vehicles}
                (owner, plate, {props}, type, {stored}, garage_id, fuel, engine, body, nickname, min_grade%s%s)
            VALUES %s
        ]]):format(modelNameCol, extraColSql, table.concat(rows, ',')))

        MySQL.insert(q, params, function(id)
            if not id then return finish({ ok = false, reason = 'db_error' }) end
            Garage.Logger.Info(('Fleet: %s created %dx "%s" for %s in %s (%s)')
                :format(GetPlayerName(source) or source, count, model, jobName, garageId,
                        table.concat(plates, ', ')))
            Garage.StockChanged(garageId)
            finish({ ok = true, plates = plates })
        end)
    end)
end)

-----------------------------------------------------------------------
-- UPDATE: adjust minimum grade and/or name.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:fleetUpdate', function(source, cb, garageId, plate, changes)
    local garage, reason = resolveAdminGarage(source, garageId)
    if not garage then return cb({ ok = false, reason = reason }) end
    if type(plate) ~= 'string' or plate == '' or type(changes) ~= 'table' then
        return cb({ ok = false, reason = 'bad_input' })
    end

    MySQL.single(VehicleDb.sql('SELECT owner FROM {vehicles} WHERE plate = ?'), { plate }, function(row)
        if not row then return cb({ ok = false, reason = 'not_found' }) end

        local fleetJob = Garage.JobFromOwner(row.owner)
        if not fleetJob or not resolveJob(garage, fleetJob) then
            return cb({ ok = false, reason = 'not_fleet' })
        end

        local sets, params = {}, {}
        if changes.minGrade ~= nil then
            sets[#sets+1] = 'min_grade = ?'
            params[#params+1] = sanitizeGrade(changes.minGrade)
        end
        if changes.nickname ~= nil then
            -- NULLIF: an empty name removes the name again. A nil parameter
            -- would shift the parameter list (see fleetAdd).
            sets[#sets+1] = "nickname = NULLIF(?, '')"
            params[#params+1] = sanitizeNickname(changes.nickname) or ''
        end
        if #sets == 0 then return cb({ ok = false, reason = 'bad_input' }) end

        params[#params+1] = plate
        MySQL.update(VehicleDb.sql(('UPDATE {vehicles} SET %s WHERE plate = ?'):format(table.concat(sets, ', '))),
            params, function(affected)
            if affected == 0 then return cb({ ok = false, reason = 'not_found' }) end
            Garage.StockChanged(garageId)
            cb({ ok = true })
        end)
    end)
end)

-----------------------------------------------------------------------
-- MOVE: move a fleet vehicle into another job garage.
-- Only possible while it is stored (stored = 1).
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:fleetMove', function(source, cb, garageId, plate, toGarageId)
    local garage, reason = resolveAdminGarage(source, garageId)
    if not garage then return cb({ ok = false, reason = reason }) end

    -- Type check like in fleetUpdate/fleetRemove: without it a `plate = nil`
    -- goes into a query with a placeholder as an empty parameter list,
    -- oxmysql aborts and the callback never fires – the UI then waits
    -- forever for an answer.
    if type(plate) ~= 'string' or plate == '' then return cb({ ok = false, reason = 'bad_input' }) end

    local target = Garage.Get(toGarageId)
    if not target or target.kind ~= 'job' then return cb({ ok = false, reason = 'bad_garage' }) end
    if target.type ~= garage.type then return cb({ ok = false, reason = 'wrong_type' }) end

    MySQL.single(VehicleDb.sql('SELECT owner, type FROM {vehicles} WHERE plate = ?'), { plate }, function(row)
        if not row then return cb({ ok = false, reason = 'not_found' }) end

        local fleetJob = Garage.JobFromOwner(row.owner)
        if not fleetJob or not resolveJob(garage, fleetJob) then
            return cb({ ok = false, reason = 'not_fleet' })
        end
        if row.type ~= target.type then return cb({ ok = false, reason = 'wrong_type' }) end
        -- The target garage must be open to the job, otherwise the vehicle is gone.
        if not target.jobs or target.jobs[fleetJob] == nil then
            return cb({ ok = false, reason = 'no_access' })
        end

        MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET garage_id = ? WHERE plate = ? AND {stored} = 1'),
            { toGarageId, plate }, function(affected)
            if affected == 0 then return cb({ ok = false, reason = 'not_stored' }) end
            Garage.StockChanged(toGarageId)
            Garage.StockChanged(garageId)
            cb({ ok = true })
        end)
    end)
end)

-----------------------------------------------------------------------
-- REMOVE: delete a vehicle from the fleet for good.
--
-- Only if it is stored (stored = 1). With stored = 0 there would be an
-- entity in the world without a DB entry; with stored = 2 an impound record
-- would be left without a vehicle.
--
-- Note: ox_inventory keys trunk/glovebox by plate. If the plate is assigned
-- again later, the new vehicle inherits the old content – the random or
-- prefix assignment above avoids that in practice, because taken plates
-- are not reused.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:fleetRemove', function(source, cb, garageId, plate)
    local garage, reason = resolveAdminGarage(source, garageId)
    if not garage then return cb({ ok = false, reason = reason }) end
    if type(plate) ~= 'string' or plate == '' then return cb({ ok = false, reason = 'bad_input' }) end

    MySQL.single(VehicleDb.sql('SELECT owner, {stored} AS stored FROM {vehicles} WHERE plate = ?'), { plate }, function(row)
        if not row then return cb({ ok = false, reason = 'not_found' }) end

        local fleetJob = Garage.JobFromOwner(row.owner)
        if not fleetJob or not resolveJob(garage, fleetJob) then
            return cb({ ok = false, reason = 'not_fleet' })
        end
        if row.stored == 2 then return cb({ ok = false, reason = 'is_impounded' }) end
        if row.stored ~= 1 then return cb({ ok = false, reason = 'not_stored' }) end

        MySQL.update(VehicleDb.sql('DELETE FROM {vehicles} WHERE plate = ? AND {stored} = 1'),
            { plate }, function(affected)
            if affected == 0 then return cb({ ok = false, reason = 'not_stored' }) end
            Garage.Logger.Info(('Fleet: %s deleted %s (%s)')
                :format(GetPlayerName(source) or source, plate, fleetJob))
            Garage.StockChanged(garageId)
            cb({ ok = true })
        end)
    end)
end)
