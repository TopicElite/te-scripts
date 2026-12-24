-- Server: list / park / unpark / rename
--
-- Main trick against race conditions (e.g. two officers taking out the same
-- patrol car at once): we set `stored` with a conditional UPDATE and check
-- affectedRows. Only whoever wins the transition may spawn. So no vehicle
-- can end up in the world twice.

-----------------------------------------------------------------------
-- LIST: vehicles of a garage for the player
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:list', function(source, cb, garageId)
    local xPlayer = TE.getPlayer(source)
    local garage  = Garage.Get(garageId)

    if not xPlayer or not garage or not Garage.CanAccess(xPlayer, garage) then
        return cb({ ok = false, reason = 'no_access', vehicles = {} })
    end
    Garage.SetViewer(source, garageId)

    -- Scope: a faction garage shows only the fleet, a public garage only
    -- private vehicles, the impound both.
    local isImpound = garage.kind == 'impound'

    -- Every garage also lists the impounded vehicles that belong to it.
    -- Otherwise a car is simply missing from the list without saying where
    -- it went.
    --
    -- The custody garage of a workshop depends on the viewer: the business
    -- sees everything parked with it, the customer only his own car. Hence
    -- 'ScopeFor' and not 'ScopeOf'.
    local scope = Garage.ScopeFor(xPlayer, garage)
    local where, params = Garage.OwnedWhere(xPlayer, scope, 'v')

    -- 'vehicle' is ESX's default type and counts as car garage, otherwise
    -- half the stock would be invisible (see Garage.TypeCondition).
    local typeCond, typeParams = Garage.TypeCondition(garage.type, 'v')

    -- Impound garage: everything impounded (stored=2), regardless of the
    -- garage_id – that is where you pick up, wherever the vehicle lives.
    --
    -- Any other garage: its whole stock instead of only the gaps. Stored
    -- (1), currently out (0) and impounded (2). garage_id stays on the garage
    -- the vehicle was last in for all three cases.
    local query
    local filterHome = false
    if isImpound then
        -- The impound record comes along: the player should see before the
        -- click what the release costs and how long the vehicle is still
        -- locked.
        --
        -- Remaining time and "deadline passed" are computed by the DB
        -- (UTC_TIMESTAMP, matching what we write with os.date('!...')). So the
        -- client does not have to interpret the DATETIME values itself – they
        -- arrive as string or as milliseconds depending on the oxmysql
        -- version, see loadImpoundRecord in server/impound.lua.
        --
        -- LEFT JOIN, not INNER: a stored=2 vehicle without a record (from a
        -- foreign script or set by hand) should not become invisible, but
        -- stand out in the UI as "no record".
        query = ([[
            SELECT %s,
                   r.reason, r.release_at, r.permanent, r.released, r.fee,
                   %s,
                   (r.plate IS NOT NULL) AS has_record,
                   TIMESTAMPDIFF(SECOND, UTC_TIMESTAMP(), r.release_at) AS seconds_left
            FROM {vehicles} v
            LEFT JOIN impound_records r ON r.plate = v.plate
            WHERE %s AND v.{stored} = 2 AND %s
            ORDER BY v.plate
        ]]):format(
            Garage.VehicleColumns('v'),
            Garage.ImpoundColumn('garage_id', 'impound_garage_id'),
            where,
            typeCond
        )
    else
        -- stored 0, 1 AND 2: stored, out and impounded. The lot comes along,
        -- so the UI says "Impound Sandy" instead of just "Impounded" – then
        -- you know right away where to pick the vehicle up.
        --
        -- garage_id stays untouched on impound, so the vehicle can still be
        -- found here.
        --
        -- The order in the UI is done by the client: first status (stored,
        -- out, impounded), then name or spawn name, then plate –
        -- compareVehicles in web/src/vehicle.js. The DB cannot provide the
        -- spawn name, only the client resolves it from the model hash. The
        -- ORDER BY here only makes the response stable at all.
        --
        -- Public and job garages also hold the vehicles without a home (garage_id NULL or unknown, see
        -- server/home.lua). Which those are cannot be said in SQL, so there the query only filters by owner (on
        -- its index) and GarageHome.offers picks after the fetch. House and custody garages keep the garage_id
        -- filter: they never take homeless vehicles, and custody may list every owner.
        local byHome = GarageHome.takesHomeless(garage) and scope ~= 'any'
        query = ([[
            SELECT %s, %s
            FROM {vehicles} v
            LEFT JOIN impound_records r ON r.plate = v.plate
            WHERE %s AND v.{stored} IN (0, 1, 2) AND %s AND %s
            ORDER BY FIELD(v.{stored}, 1, 0, 2), v.plate
        ]]):format(
            Garage.VehicleColumns('v'),
            Garage.ImpoundColumn('garage_id', 'impound_garage_id'),
            where,
            byHome and '1 = 1' or 'v.garage_id = ?',
            typeCond
        )
        if not byHome then params[#params+1] = garageId end
        filterHome = byHome
    end

    for _, p in ipairs(typeParams) do params[#params+1] = p end

    -- adopt: on QBCore/Qbox, vehicles other scripts bought get their `owner` first (no-op on ESX).
    VehicleDb.adopt(function()
    MySQL.query(VehicleDb.sql(query), params, function(rows)
        -- With scope 'any' the query deliberately did not filter by
        -- ownership - then this post filter must not do it after all.
        local vehicles = Garage.FilterOwned(xPlayer, rows, scope == 'any')
        if filterHome then
            local kept = {}
            for _, v in ipairs(vehicles) do
                if Garage.Offers(v, garageId, garage) then
                    v.homeless = GarageHome.of(v, Garage.Get, Garage.HomeContext().legacy) == nil
                    kept[#kept + 1] = v
                end
            end
            vehicles = kept
        end

        -- `fee` from the record is optional (NULL = default rate). We replace
        -- it here with the amount actually due, so the UI shows exactly the
        -- sum impoundReleasePrepare charges later.
        if isImpound then
            for _, v in ipairs(vehicles) do
                -- Without a record (another script impounded it) the old script's amount or the default rate.
                local hasRecord = v.has_record == 1 or v.has_record == true or v.has_record == '1'
                v.fee = Garage.ImpoundFee(hasRecord and v.fee or GarageHome.legacyFee(v), v.type)

                -- Vehicles from other lots stay in the list, just locked:
                -- "is in Impound Sandy" helps the owner, a car that is
                -- missing without a trace does not.
                local g = Garage.Get(v.impound_garage_id)
                v.impound_garage_label = g and g.label or nil
            end
        else
            -- Only name the lot: reason and deadline are none of the
            -- garage's business, they are in the impound tab.
            for _, v in ipairs(vehicles) do
                local g = Garage.Get(v.impound_garage_id)
                v.impound_garage_label = g and g.label or nil
            end
        end

        -- The preview shows what the take-out spawns: the look the game would otherwise roll anew.
        Garage.CompleteLookRows(vehicles)

        -- A vehicle in workshop custody is not in its garage, but should
        -- still be findable: a car missing without a trace causes a ticket,
        -- "in custody at the workshop" does not.
        Garage.AttachCustody(vehicles)

        Garage.AttachFavourites(xPlayer.identifier, vehicles, function()
            cb({
                ok       = true,
                vehicles = vehicles,
                -- Controls whether the UI shows the "Fleet" tab and offers
                -- renaming/transferring on fleet vehicles. The client cannot
                -- check ACE permissions itself, so it comes from here.
                canManageFleet = Garage.CanManageFleet(source),
                -- Whether ordinary faction members may rename fleet vehicles.
                -- Without this value the UI hides the pencil, even if the
                -- server allows it.
                fleetRenameByMembers = Config.FleetRenameByMembers == true,
            })
        end)
    end)
    end)
end)

-----------------------------------------------------------------------
-- MY VEHICLES: all private vehicles of the player with their location.
--
-- Answers "where is my car actually?" without visiting every garage on the
-- map. So deliberately not limited to the current garage.
--
-- The location has three sources:
--   stored = 1  -> the garage it is in (coordinates from the config)
--   stored = 2  -> the impound lot from the record; without a mapping
--                  (legacy) we know no more than "Impound"
--   stored = 0  -> the vehicle is in the world. We only know the position
--                  while we track the entity (server/spawn.lua) – not after
--                  a restart or for foreign spawns.
--
-- Only private vehicles: the faction fleet does not belong to the player
-- and has nothing to do with "my vehicles".
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:myVehicles', function(source, cb)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, vehicles = {} }) end

    VehicleDb.adopt(function()
    MySQL.query(VehicleDb.sql(([[
        SELECT %s, %s
        FROM {vehicles} v
        LEFT JOIN impound_records r ON r.plate = v.plate
        WHERE v.owner = ?
        ORDER BY v.{stored}, v.plate
    ]]):format(
        Garage.VehicleColumns('v'),
        Garage.ImpoundColumn('garage_id', 'impound_garage_id')
    )), { xPlayer.identifier }, function(rows)

        local ctx = Garage.HomeContext()
        local ped = GetPlayerPed(source)
        local here = ped and ped ~= 0 and GetEntityCoords(ped) or nil

        for _, veh in ipairs(rows or {}) do
            local label, coords

            if veh.stored == 2 then
                local lot = Garage.Get(veh.impound_garage_id)
                if not lot then
                    -- No lot on record (another script impounded it): any impound lot of its type releases it.
                    local best
                    for _, g in pairs(Garage.All()) do
                        if g.kind == 'impound' and g.coords and Garage.TypeMatches(veh.type, g.type) then
                            local d = here and #(vector3(g.coords.x, g.coords.y, g.coords.z) - here) or 0
                            if not best or d < best.d then best = { g = g, d = d } end
                        end
                    end
                    coords = best and best.g.coords
                else
                    coords = lot.coords
                end
                label = lot and lot.label or L('location_impound')
            elseif veh.stored == 1 then
                -- Garage.Get instead of Config.Garages: otherwise the house
                -- garage would be called "house_42" here instead of its label.
                Garage.NoteUnknownGarage(veh.garage_id)
                local home = GarageHome.of(veh, ctx.get, ctx.legacy)
                local g = home and Garage.Get(home)
                if g then
                    label, coords = g.label or home, g.coords
                else
                    -- No home: it can be taken out at every public garage of its type (or the default garage);
                    -- the waypoint leads to the nearest one.
                    local _, near = GarageHome.nearest(veh, Garage.All(), here, ctx)
                    label  = GarageHome.defaultFor(veh.type, ctx.get, ctx.defaults) and near and near.label
                        or L('location_any_garage')
                    coords = near and near.coords
                end
            else
                local active = GarageGetActive(veh.plate)
                if active and DoesEntityExist(active.entity) then
                    coords = GetEntityCoords(active.entity)
                    label  = L('location_on_the_road')
                else
                    label = L('location_unknown')
                end
            end

            veh.locationLabel = label
            if coords then
                -- Only x/y: SetNewWaypoint needs no more, and the response
                -- stays lean.
                veh.locationX = coords.x + 0.0
                veh.locationY = coords.y + 0.0
            end
        end

        local vehicles = rows or {}
        Garage.AttachFavourites(xPlayer.identifier, vehicles, function()
            cb({ ok = true, vehicles = vehicles })
        end)
    end)
    end)
end)

-----------------------------------------------------------------------
-- TOGGLE FAVOURITE
--
-- Per player, not per vehicle: a faction vehicle belongs to the faction,
-- but the mark belongs to the person in front of the screen.
--
-- No proof of ownership needed – whoever sees a vehicle in his list may
-- remember it. Marking wrongly can at most affect oneself: the table only
-- controls the sorting of one's own view and is read nowhere else.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:favourite', function(source, cb, plate, enabled)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false }) end
    if type(plate) ~= 'string' or plate == '' then
        return cb({ ok = false, reason = 'bad_input' })
    end

    -- Cap against a client filling up the table.
    plate = plate:gsub('[%c]', ''):sub(1, 12)

    if enabled then
        MySQL.update('INSERT IGNORE INTO te_garage_favourites (owner, plate) VALUES (?, ?)',
            { xPlayer.identifier, plate }, function()
            cb({ ok = true, favourite = true })
        end)
    else
        MySQL.update('DELETE FROM te_garage_favourites WHERE owner = ? AND plate = ?',
            { xPlayer.identifier, plate }, function()
            cb({ ok = true, favourite = false })
        end)
    end
end)

-----------------------------------------------------------------------
-- UNPARK: replaced by te_garage:spawnRequest in server/spawn.lua.
-- Status change + vehicle spawn happen there atomically.
-----------------------------------------------------------------------

-----------------------------------------------------------------------
-- PARK: store a vehicle (with properties, fuel, engine, body)
-----------------------------------------------------------------------
function GarageParkVehicle(src, payload, done)
    done = done or function() end
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or type(payload) ~= 'table' then return done(false, 'bad_input') end

    local function fail(reason, kind)
        TriggerClientEvent('te_garage:notify', src, reason, kind or 'error')
        return done(false, reason)
    end

    local garage = Garage.Get(payload.garageId)
    if not garage or not Garage.CanAccess(xPlayer, garage) then
        return fail('no_access')
    end
    -- Only whoever manages the impound may park in it. For everyone else
    -- the lot is a one-way street: a vehicle only gets in through /impound.
    local toImpound = garage.kind == 'impound'
    if toImpound and not Permissions.CanManageImpound(xPlayer.job) then
        return fail('cant_park_impound')
    end

    local plate = payload.plate
    if type(plate) ~= 'string' then return done(false, 'bad_input') end
    plate = plate:gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then return done(false, 'bad_input') end

    -- The plate must belong to the vehicle of the netId; every check of
    -- seat, position and speed is about that vehicle. The tracking comes
    -- first: shortly after taking out the server still sees the random spawn
    -- plate on the entity.
    local ent = NetworkGetEntityFromNetworkId(tonumber(payload.netId) or 0)
    if not ent or ent == 0 or not DoesEntityExist(ent) then return fail('not_in_vehicle') end
    local bound, why = GaragePlateBound(ent, plate)
    if not bound then
        Garage.Logger.Warn(('Store refused (%s): %s (%s) sent plate [%s] for netId %s (server plate [%s])')
            :format(why, GetPlayerName(src) or '?', tostring(src), plate, tostring(payload.netId),
                    tostring(GetVehicleNumberPlateText(ent))))
        return fail('park_wrong_vehicle')
    end

    -- 'vehicle' belongs in the query: the stored props are the base when
    -- storing, not what the client sends (Garage.MergeParkProps in
    -- server/utils.lua).
    --
    -- 'fuel', 'engine' and 'body' for the store guard further down.
    MySQL.single(VehicleDb.sql([[
        SELECT v.owner, v.type, v.{stored} AS stored, v.min_grade, v.{props} AS vehicle, v.fuel, v.engine, v.body,
               v.garage_id,
               (r.plate IS NOT NULL) AS has_record
        FROM {vehicles} v LEFT JOIN impound_records r ON r.plate = v.plate
        WHERE v.plate = ?
    ]]), { plate }, function(row)

        if not row then
            Garage.Logger.Debug(
                ('park: not_found | player=%s (%s) | plate=[%s] raw=[%s] | garage=%s | netId=%s | model=%s')
                :format(GetPlayerName(src) or '?', xPlayer.identifier or '?',
                        plate, tostring(payload.plate),
                        tostring(payload.garageId), tostring(payload.netId),
                        tostring(payload.modelName)))
            return fail('not_found')
        end

        -- The query took a moment: the vehicle may be gone by now, or its
        -- handle in use for another one.
        if not GaragePlateBound(ent, plate) then return fail('not_in_vehicle') end

        -- In the lot and in a workshop's custody garage the scope of own
        -- garages does not apply: officers and mechanics park other people's
        -- vehicles there. Which ones is decided further down.
        local toCustody = garage.kind == 'custody'

        if not toImpound and not toCustody then
            if not Garage.OwnsVehicle(xPlayer, row) then
                return fail('not_owner')
            end
            -- Fleet and private vehicles stay separate: the patrol car must
            -- not disappear into a private garage, and the private car has
            -- no business in the faction garage.
            if not Garage.GarageAcceptsVehicle(garage, row) then
                local reason = Garage.IsFleet(row) and 'fleet_job_garage_only' or 'private_no_job_garage'
                return fail(reason)
            end
        end

        -- Who may store whose vehicle where:
        --   own and faction garages: the owner (Garage.OwnsVehicle above)
        --   impound: whoever manages the impound, any vehicle he drives there
        --   custody: the owner or a holder of one of its keys (customer, or
        --            the mechanic the customer gave a key)
        if toCustody and not Garage.OwnsVehicle(xPlayer, row) and not GarageHoldsKey(ent, xPlayer) then
            return fail('park_no_key')
        end

        -- A different model under the same plate is another vehicle.
        local okProps, stored = pcall(json.decode, row.vehicle or '')
        local storedModel = okProps and type(stored) == 'table' and Garage.ModelHash(stored.model) or nil
        if storedModel and Garage.ModelHash(GetEntityModel(ent)) ~= storedModel then
            Garage.Logger.Warn(('Store refused (model): %s (%s) plate [%s] on another model')
                :format(GetPlayerName(src) or '?', tostring(src), plate))
            return fail('park_wrong_vehicle')
        end

        if not Garage.TypeMatches(row.type, garage.type) then
            return fail('wrong_type')
        end

        -- Out with an impound record = an officer took it out of the lot.
        -- It only goes back there; anywhere else the owner would have it
        -- back without the fee.
        local hasRecord = row.has_record == 1 or row.has_record == true or row.has_record == '1'
        if hasRecord and not toImpound then
            return fail('park_impounded')
        end

        -- A restart of te_garage parks what was out, but the vehicle stays in the world and its driver at the wheel.
        -- Storing that copy only removes it and moves the row to this garage. Condition and look stay as in the
        -- database: the row already counts as parked, so nothing from the copy may improve it.
        if tonumber(row.stored) == 1 and not toImpound and not GarageFindActive(plate) then
            MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET garage_id = ? WHERE plate = ? AND {stored} = 1'),
                { payload.garageId, plate }, function(affected)
                if affected == 0 then return fail('not_out') end
                -- Only this entity: the row may have been taken out again meanwhile, and that vehicle must stay.
                if GaragePlateBound(ent, plate) then
                    DeleteEntity(ent)
                    GarageFlushVehicleInventories(plate)
                end
                if not payload.silent then
                    TriggerClientEvent('te_garage:parked', src, plate)
                    if Hall and Hall.Touch then Hall.Touch(payload.garageId) end
                end
                Garage.StockChanged(row.garage_id or payload.garageId)
                Garage.StockChanged(payload.garageId)
                done(true, plate)
            end)
            return
        end

        -- STORE COOLDOWN: whoever wants to store again within
        -- Config.ParkCooldownMs after taking out is refused. The client
        -- already blocks that itself, this is the limit against a
        -- manipulated client.
        do
            local _, active = GarageFindActive(plate)
            local since = active and active.unparkedAt and (GetGameTimer() - active.unparkedAt)
            if since and since < (Config.ParkCooldownMs or 5000) then
                Garage.Logger.Debug(('Store %s refused %d ms after taking out (cooldown) | player=%s (%s)')
                    :format(plate, since, GetPlayerName(src) or '?', tostring(src)))
                return fail('park_cooldown', 'info')
            end
        end

        -- pcall around json.encode below: a manipulated client could send a
        -- broken/cyclic props table. Without it json.encode would abort the
        -- handler with an unhandled error (same bug class as the JSON decode
        -- in server/spawn.lua).
        -- Appearance and tuning come from the database, not the client. Why
        -- is at Garage.MergeParkProps in server/utils.lua.
        -- STORE GUARD: not prepared yet -> database instead of client.
        --
        -- Otherwise taking out and storing again quickly repairs and refuels
        -- the vehicle for free.
        --
        -- When taking out, the client puts the player into the vehicle
        -- IMMEDIATELY to force network ownership (client/spawn.lua) -
        -- properties, condition and fuel only come after. Whoever stores at
        -- that moment sends the factory state of 'CreateVehicleServerSetter':
        -- engine and body 1000, full tank. 'MergeParkProps' already rejects the
        -- appearance, but condition and fuel would go into the database unchecked.
        --
        -- The client blocks storing itself while preparing. This is the
        -- hard limit behind it: until it has reported 'te_garage:prepared'
        -- - at most the budget Config.UnparkTotalMs plus the 5 s it waits for
        -- the vehicle - the stored state stays. Nothing worth saving happened
        -- in that time anyway.
        local _, active = GarageFindActive(plate)
        local protectMs = Config.ParkProtectMs or ((Config.UnparkTotalMs or 12000) + 5000)
        local sinceUnpark = active and active.unparkedAt and (GetGameTimer() - active.unparkedAt)
        local fromDb = active and not active.prepared
            and sinceUnpark and sinceUnpark < protectMs
            and type(row.vehicle) == 'string' and row.vehicle ~= ''

        if fromDb then
            Garage.Logger.Debug(('Store %s %d ms after taking out, not prepared yet: '
                .. 'keeping condition, fuel and appearance from the DB (DB engine=%s body=%s fuel=%s | '
                .. 'client engine=%s body=%s fuel=%s) | player=%s (%s)')
                :format(plate, sinceUnpark,
                        tostring(row.engine), tostring(row.body), tostring(row.fuel),
                        tostring(payload.engine), tostring(payload.body), tostring(payload.fuel),
                        GetPlayerName(src) or '?', tostring(src)))

            payload.engine = row.engine
            payload.body   = row.body
            payload.fuel   = row.fuel
        end

        -- In the guard window the merge gets no client state at all: damage,
        -- tyres and dirt would be the factory state too.
        -- Condition from the vehicle as the server sees it, not from the
        -- payload: a client could report a wreck as new and an empty tank as
        -- full. The payload only fills what the server cannot read.
        if not fromDb then
            local server = {
                engine = GetVehicleEngineHealth(ent),
                body   = GetVehicleBodyHealth(ent),
                fuel   = Entity(ent).state.fuel,
            }
            local cond = GarageChecks.parkCondition(server, payload)
            payload.engine, payload.body, payload.fuel = cond.engine, cond.body, cond.fuel
        end

        local mergedProps, rejected =
            Garage.MergeParkProps(row.vehicle, (not fromDb) and payload.props or {}, plate)

        -- Determine the native vehicle type ANEW here, on the live vehicle.
        --
        -- The value from the client (and thus the one in the database) comes
        -- from a model detection that does not know submarines - every
        -- submarine ended up as 'boat' and then spawned as a Dinghy. The full
        -- reasoning is at 'Garage.NativeTypeFromEntity'.
        --
        -- Only overwrite if the type could be determined reliably: nil means
        -- "vehicle not reachable or model does not match", and then the stored
        -- value is still better than a guess.
        local realType = Garage.NativeTypeFromEntity(payload.netId, mergedProps.model)

        if realType and realType ~= mergedProps.vehicleType then
            Garage.Logger.Debug(('Store %s: vehicle type corrected, %s -> %s')
                :format(plate, tostring(mergedProps.vehicleType), realType))
            mergedProps.vehicleType = realType
        end

        -- A field listed here means the client had a different state than
        -- the database and would have overwritten the database with it. Same
        -- log as in the workshop, so both sides can be read side by side.
        if rejected then
            Garage.Logger.Debug(('Store %s: client state rejected (%d): %s')
                :format(plate, #rejected, table.concat(rejected, ', ')))
        end

        local encodeOk, encodedProps = pcall(json.encode, mergedProps)
        if not encodeOk then
            return fail('db_error')
        end

        -- Also write the readable model name if the column exists. The
        -- impound management searches the vehicle type by it – the vehicle
        -- JSON only holds the joaat hash, which the server cannot translate
        -- back. The client sends the name, because only it has the model
        -- natives.
        local modelName = Garage.CleanModelName(payload.modelName)

        -- Build the assignments one by one: which columns are written depends
        -- on the target, and a parameter list with a gap would shift all
        -- following values.
        local sets, params = {}, {}

        sets[#sets+1] = '{stored} = ?'
        -- 2 = impounded. When parking in the lot garage_id stays untouched:
        -- that is the home garage the vehicle belongs to after release.
        params[#params+1] = toImpound and 2 or 1

        if not toImpound then
            sets[#sets+1] = 'garage_id = ?'
            params[#params+1] = payload.garageId
        end

        sets[#sets+1] = '{props} = ?'; params[#params+1] = encodedProps
        -- Fuel: clamp to 0..100 and round.
        --
        -- The column is INT, so a fraction gets lost anyway – but
        -- `math.floor` alone always cut it off, 43.9 became 43. And the value
        -- comes from the client: without a cap a 99999 or a negative number
        -- would end up in the DB.
        local tank = tonumber(payload.fuel)
        if not tank then tank = 100 end
        tank = math.max(0, math.min(100, math.floor(tank + 0.5)))
        sets[#sets+1] = 'fuel = ?';    params[#params+1] = tank
        sets[#sets+1] = 'engine = ?';  params[#params+1] = tonumber(payload.engine) or 1000.0
        sets[#sets+1] = 'body = ?';    params[#params+1] = tonumber(payload.body) or 1000.0

        if modelName and Garage.HasColumn('model_name') then
            sets[#sets+1] = 'model_name = ?'
            params[#params+1] = modelName
        end

        params[#params+1] = plate

        -- Atomic: we may only store if stored=0.
        MySQL.update(VehicleDb.sql(('UPDATE {vehicles} SET %s WHERE plate = ? AND {stored} = 0')
            :format(table.concat(sets, ', '))), params, function(affected)

            if affected == 0 then
                return fail('not_out')
            end

            -- Log WHAT paint the client sent when storing.
            --
            -- If a freshly painted car comes back in the old paint after
            -- storing, this line shows whether the client read an outdated
            -- state - the suspicion being a read without network ownership,
            -- where the natives report the local copy instead of the real
            -- vehicle.
            -- In the guard window this is the factory paint - already in the
            -- log above.
            local p = not fromDb and type(payload.props) == 'table' and payload.props or nil
            if p and (p.paintType1 ~= nil or p.color1 ~= nil or p.colorPrimary ~= nil) then
                -- A custom mixed colour is a triple table in the same field as
                -- the palette index. 'tostring' on it would give a memory
                -- address - and the RGB cases are exactly the interesting ones.
                local function colour(value)
                    if type(value) ~= 'table' then return tostring(value) end
                    return ('rgb(%s,%s,%s)'):format(tostring(value[1]),
                        tostring(value[2]), tostring(value[3]))
                end

                -- 'modLivery' is included on purpose: for cars that look
                -- different after every take-out although the bought livery
                -- is stored correctly. An invalid livery index makes GTA roll
                -- a variation from the carvariations (see ParkCurrentVehicle) -
                -- this measuring point shows whether the value tips over on
                -- the way.
                Garage.Logger.Debug(('Store %s: paint from client - color1=%s '
                    .. 'paintType1=%s pearlescent=%s wheel=%s color2=%s paintType2=%s '
                    .. 'livery=%s roof=%s')
                    :format(tostring(plate),
                        colour(p.color1 ~= nil and p.color1 or p.colorPrimary),
                        tostring(p.paintType1), tostring(p.pearlescentColor),
                        tostring(p.wheelColor),
                        colour(p.color2 ~= nil and p.color2 or p.colorSecondary),
                        tostring(p.paintType2),
                        tostring(p.modLivery), tostring(p.liveryRoof)))
            end

            -- Delete the world entity: through tracking + NetId fallback.
            -- Details at Garage.DeleteWorldVehicle in server/utils.lua.
            local _, alreadyRemoved = Garage.DeleteWorldVehicle(plate, payload.netId)

            -- And the vehicle the player is sitting in right now.
            --
            -- The plate came from the client, which reads it off exactly this
            -- vehicle. But shortly after taking out the SERVER still sees the
            -- random spawn plate, and then none of the three stages in
            -- DeleteWorldVehicle applied: the vehicle stayed while the row
            -- already said "stored" - the next take-out put a second one next
            -- to it.
            --
            -- Only if the player really sits in it and the model matches the
            -- row. A foreign netId cannot delete anything this way.
            local ownNetId = tonumber(payload.netId)
            local ownVeh = ownNetId and NetworkGetEntityFromNetworkId(ownNetId) or 0
            if ownVeh ~= 0 and not alreadyRemoved[ownVeh] and DoesEntityExist(ownVeh) then
                local ped = GetPlayerPed(src)

                if ped ~= 0 and GetVehiclePedIsIn(ped, false) == ownVeh
                    and Garage.ModelHash(GetEntityModel(ownVeh)) == Garage.ModelHash(mergedProps.model) then
                    Garage.Logger.Debug(('Store %s: vehicle removed despite different server plate [%s] | netId=%s')
                        :format(plate, tostring(GetVehicleNumberPlateText(ownVeh)), tostring(ownNetId)))
                    DeleteEntity(ownVeh)
                end
            end

            if toImpound then
                -- Without a record the vehicle would never come out again.
                GarageEnsureImpoundRecord(plate, payload.garageId, xPlayer.identifier)
                TriggerClientEvent('te_garage:notify', src, 'impound_parked', 'success')
            elseif not payload.silent then
                TriggerClientEvent('te_garage:parked', src, plate)
            end

            if not payload.silent and Hall and Hall.Touch then Hall.Touch(payload.garageId) end
            Garage.StockChanged(row.garage_id or payload.garageId)
            Garage.StockChanged(payload.garageId)
            done(true, plate)
        end)
    end)
end

-- What the server sees before a client may store: the player drives the
-- vehicle, it stands at the garage and is (nearly) at rest, and no
-- pursuer from Config.ParkChaseBlock is close. Halls call GarageParkVehicle
-- directly and check their own gate and slots.
local function parkRefusal(src, payload)
    local ped = GetPlayerPed(src)
    local veh = NetworkGetEntityFromNetworkId(tonumber(payload.netId) or 0)
    if ped == 0 or not veh or veh == 0 or not DoesEntityExist(veh)
        or GetVehiclePedIsIn(ped, false) ~= veh or GetPedInVehicleSeat(veh, -1) ~= ped then
        return 'not_in_vehicle'
    end

    local garage = Garage.Get(payload.garageId)
    if garage and not Garage.AtGarage(payload.garageId, garage, GetEntityCoords(veh)) then
        return 'garage_too_far'
    end

    local v = GetEntityVelocity(veh)
    local speed = math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
    if speed > (tonumber(Config.ParkMaxSpeed) or 5.0) then return 'park_too_fast' end

    local chase = Config.ParkChaseBlock
    if type(chase) == 'table' and type(chase.jobs) == 'table' and #chase.jobs > 0 then
        local me = TE.getPlayer(src)
        local here = GetEntityCoords(veh)
        local radius = tonumber(chase.radius) or 75.0
        local nearby = {}
        for _, id in ipairs(GetPlayers()) do
            local other = tonumber(id)
            local otherPed = other ~= src and GetPlayerPed(other) or 0
            if otherPed ~= 0 and #(GetEntityCoords(otherPed) - here) <= radius then
                local xp = TE.getPlayer(other)
                nearby[#nearby + 1] = { job = xp and xp.job and xp.job.name }
            end
        end
        if GarageChecks.chased(me and me.job and me.job.name, nearby, chase.jobs) then
            return 'park_chased'
        end
    end
    return nil
end

RegisterNetEvent('te_garage:park', function(payload)
    local src = source
    if type(payload) ~= 'table' then return end
    payload.silent = nil
    local refusal = parkRefusal(src, payload)
    if refusal then
        return TriggerClientEvent('te_garage:notify', src, refusal, refusal == 'park_chased' and 'error' or 'info')
    end
    GarageParkVehicle(src, payload)
end)

-----------------------------------------------------------------------
-- RENAME
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:rename', function(source, cb, plate, nickname)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false }) end
    -- nil or empty = remove the tag (nickname -> NULL)
    if nickname == nil then nickname = '' end
    if type(nickname) ~= 'string' then return cb({ ok = false, reason = 'bad_input' }) end

    nickname = nickname:gsub('[%c]', ''):sub(1, 64)
    if type(plate) ~= 'string' or plate == '' then return cb({ ok = false, reason = 'bad_input' }) end

    MySQL.single(VehicleDb.sql('SELECT owner, min_grade FROM {vehicles} WHERE plate = ?'), { plate }, function(row)
        if not row or not Garage.OwnsVehicle(xPlayer, row) then
            return cb({ ok = false, reason = 'not_owner' })
        end
        -- Names of fleet vehicles: who may change them?
        --
        -- By default only the management, so "Patrol 01" does not suddenly
        -- become "lol". With Config.FleetRenameByMembers everyone who may
        -- drive the vehicle may.
        --
        -- The opening is narrow: Garage.OwnsVehicle above already checked job
        -- and minimum grade. Someone outside the faction never gets here, and
        -- neither does someone without the grade for this vehicle.
        if Garage.IsFleet(row)
            and not Config.FleetRenameByMembers
            and not Garage.CanManageFleet(source) then
            return cb({ ok = false, reason = 'fleet_admin_only' })
        end
        if nickname == '' then
            MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET nickname = NULL WHERE plate = ?'),
                { plate }, function(_)
                cb({ ok = true, nickname = nil })
            end)
        else
            MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET nickname = ? WHERE plate = ?'),
                { nickname, plate }, function(_)
                cb({ ok = true, nickname = nickname })
            end)
        end
    end)
end)

-----------------------------------------------------------------------
-- No REVERT UNPARK: with server-side spawning, status change + vehicle creation happen
-- atomically in the same server function. If the vehicle does not spawn,
-- the status is rolled back directly – no client round trip needed.
-----------------------------------------------------------------------

-----------------------------------------------------------------------
-- FILL IN MODEL NAMES
--
-- Legacy vehicles have no `model_name`: they were bought or stored by
-- another script long before we filled the column. Without it the search in
-- the impound management finds a vehicle only by plate.
--
-- Only the client can resolve the joaat hash (game natives). It does that
-- for every list anyway (GarageWithSpawnNames) and reports the gaps here.
-- Only empty fields are written: a manipulated client cannot overwrite an
-- existing name, at most falsify a search hit.
-----------------------------------------------------------------------
local VALID_VEHICLE_TYPES = { car = true, boat = true, air = true }

-- Budget per player.
--
-- The cap of 100 entries below only limits a SINGLE call. But every client
-- can trigger the event as often as it likes, and every entry triggers up
-- to two UPDATEs – without a window up to 200 writes per call, as fast as
-- the client wants to send them.
local metaBudget = {}
local META_MAX_CALLS = 6
local META_WINDOW_MS = 10000

AddEventHandler('playerDropped', function()
    metaBudget[source] = nil
end)

RegisterNetEvent('te_garage:reportVehicleMeta', function(data)
    if type(data) ~= 'table' then return end

    local src = source
    local now = GetGameTimer()
    local b = metaBudget[src]
    if not b or now - b.start >= META_WINDOW_MS then
        b = { start = now, used = 0 }
        metaBudget[src] = b
    end
    b.used = b.used + 1
    if b.used > META_MAX_CALLS then return end

    local xPlayer = TE.getPlayer(src)
    local jobName = xPlayer and xPlayer.job and xPlayer.job.name

    local written = 0
    for plate, meta in pairs(data) do
        -- Cap against flood calls: a list page is much smaller.
        if written >= 100 then break end

        if type(plate) == 'string' and plate ~= '' and type(meta) == 'table' then
            written = written + 1

            local name = Garage.CleanModelName(meta.model)
            if name and Garage.HasColumn('model_name') then
                MySQL.update(VehicleDb.sql([[
                    UPDATE {vehicles}
                    SET model_name = ?
                    WHERE plate = ? AND (model_name IS NULL OR model_name = '')
                ]]), { name, plate })
            end

            -- Only replace the undetermined default value 'vehicle'. An
            -- already set 'car'/'boat'/'air' stays as it is – otherwise a
            -- manipulated client could move other people's vehicles into
            -- other garages.
            --
            -- And only for the sender's own vehicles or his faction's: an
            -- undetermined type of somebody else's car is left for its owner's
            -- client, which sees the model too.
            if VALID_VEHICLE_TYPES[meta.vtype] and xPlayer then
                MySQL.update(VehicleDb.sql([[
                    UPDATE {vehicles}
                    SET type = ?
                    WHERE plate = ? AND (type IS NULL OR type = '' OR type = 'vehicle')
                      AND owner IN (?, ?)
                ]]), { meta.vtype, plate, xPlayer.identifier, Garage.FleetOwner(jobName or '') })
            end
        end
    end
end)

-----------------------------------------------------------------------
-- Check at start: count garage_id values that name no garage
-----------------------------------------------------------------------
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    CreateThread(function()
        -- Wait briefly: garages of other resources (house garages from
        -- te_housing) only register after the start. Without the pause
        -- there would be a warning for every house in the log.
        Wait(15000)
        MySQL.query(VehicleDb.sql('SELECT DISTINCT garage_id FROM {vehicles} WHERE {stored} = 1 AND garage_id IS NOT NULL'), {}, function(rows)
            -- Only count instead of printing every single id: on a grown
            -- server that is quickly over a hundred lines.
            --
            -- If something shows up here, a garage was removed from
            -- config/garages.lua while vehicles were still stored in it, or
            -- the vehicles come from another garage script. They are offered
            -- at every public garage of their type (server/home.lua); an entry
            -- in ExistingVehicles.legacyGarages pins them to one.
            local orphan, sample = 0, {}

            for _, r in ipairs(rows or {}) do
                if not Garage.Get(r.garage_id) then
                    Garage.MarkUnknownGarageNoted(r.garage_id)
                    orphan = orphan + 1
                    if #sample < 5 then sample[#sample+1] = ('"%s"'):format(r.garage_id) end
                end
            end

            if orphan > 0 then
                Garage.Logger.Warn(('%d garage_id values without a matching garage (e.g. %s): those vehicles are offered at every public garage of their type. Add the garages or correct the resource that wrote them.')
                    :format(orphan, table.concat(sample, ', ')))
            end
        end)
    end)
end)
