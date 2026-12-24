-- Server-side vehicle spawn.
--
-- Why not client side (the framework's SpawnVehicle)?
-- Entities spawned client side belong to the spawner. If that client
-- crashes/disconnects and no other client is within streaming distance
-- (~300m), the entity is garbage collected. For garage vehicles that means:
-- car gone, tuning gone, fuel gone.
--
-- CreateVehicleServerSetter is the official FiveM server native for
-- persistent vehicles. It is owned server side and survives client
-- disconnects.
--
-- Tracking:
--   ActiveVehicles[plate] = { entity, netId, src (spawner) }
-- So we can clean up on resource stop / player disconnect and stay
-- consistent with the DB.

ActiveVehicles = {}

-- Reverse lookup: entity -> plate, so we can clean up quickly on
-- entityRemoved.
local entityToPlate = {}

-- Maps our garage.type (UI friendly) to the FiveM native values.
-- CREATE_VEHICLE_SERVER_SETTER expects one of these strings:
--   automobile, bike, boat, heli, plane, submarine, trailer, train
-- We map our three types to the GTA classes the native accepts:
local TYPE_TO_NATIVE = {
    car  = 'automobile',
    boat = 'boat',
    air  = 'heli',     -- if you also want planes: separate garage.type 'plane'
}

-- Valid values for CreateVehicleServerSetter. Whitelist for the vehicleType
-- persisted in the props (DB JSON is not trustworthy).
-- One source, see Garage.VALID_NATIVE_TYPES in server/utils.lua.
local VALID_NATIVE_TYPES = Garage.VALID_NATIVE_TYPES

local HELI_SPAWN_LIFT = 2.0

-- Which native types the client may report per garage kind when taking out.
--
-- Air garages only: the client detects heli or plane reliably. Not for
-- boats - it takes submarines for 'boat', which Garage.NativeTypeFromEntity
-- solves server side. A client type here would overwrite that value again.
local NATIVE_FITS_GARAGE = {
    air = { heli = true, plane = true },
}

local function trackVehicle(plate, entity, netId, src)
    -- 'unparkedAt' and 'prepared' belong to
    -- the store guard in server/main.lua: until the client has prepared the
    -- vehicle it stands there in FACTORY STATE, and what it reports when
    -- stored is not the vehicle's state. Both are set further down.
    ActiveVehicles[plate] = { entity = entity, netId = netId, src = src,
                              unparkedAt = nil, prepared = false }
    entityToPlate[entity] = plate
end

local function untrackVehicle(plate)
    local rec = ActiveVehicles[plate]
    if rec then
        entityToPlate[rec.entity] = nil
        ActiveVehicles[plate] = nil
    end
end

-- Exports for other modules
function GarageGetActive(plate) return ActiveVehicles[plate] end
function GarageUntrack(plate)    untrackVehicle(plate) end
function GarageIsTrackedEntity(entity) return entity ~= nil and entityToPlate[entity] ~= nil end
function GaragePlateOfEntity(entity) return entity and entityToPlate[entity] or nil end

--- Does this plate belong to this vehicle? Rules in GarageChecks.plateBinding.
--- @return boolean bound, string|nil reason
function GaragePlateBound(entity, plate)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return false, 'no_vehicle' end
    local _, rec = GarageFindActive(plate)
    -- A tracking entry whose vehicle is gone says nothing about this one.
    local tracked = rec and DoesEntityExist(rec.entity) and rec.entity or nil
    return GarageChecks.plateBinding({
        plate       = plate,
        entity      = entity,
        entityPlate = entityToPlate[entity],
        plateEntity = tracked,
        serverPlate = GetVehicleNumberPlateText(entity),
    })
end

--- Like GarageGetActive, but case-insensitive.
--- Returns the key in the tracking AND the entry.
---
--- Tracking uses the plate from the database, where plates are often lower
--- case ('fl26kyly'). When storing, the plate comes from the client, and GTA
--- always returns it upper case ('FL26KYLY'). 'GarageGetActive' never found
--- the entry then: storing only deleted the vehicle through the netId
--- fallback - which compares with the plate the SERVER sees, i.e. shortly
--- after taking out still the random plate. The vehicle stayed in the world
--- although the row already said 'stored'.
function GarageFindActive(plate)
    if type(plate) ~= 'string' or plate == '' then return nil, nil end

    local rec = ActiveVehicles[plate]
    if rec then return plate, rec end

    local lower = plate:lower()
    for tracked, entry in pairs(ActiveVehicles) do
        if tracked:lower() == lower then return tracked, entry end
    end
    return nil, nil
end

--- Which plate belongs to which NetId? Returns nil if unknown.
---
--- The plate on the world vehicle is not reliable:
--- CreateVehicleServerSetter assigns a random one on spawn, the real one is
--- only set by the client with the properties – and that can fail if it does
--- not get entity control in time.
---
--- But we know the right plate since the spawn from our own bookkeeping.
--- This function makes it accessible through the NetId.
---
--- Currently unused, but the base for an obvious extension: when storing,
--- fall back to the tracked plate if no DB row exists for the reported one.
--- Then nobody would be stuck with an unstorable vehicle if setting the
--- plate fails after all.
function GaragePlateForNetId(netId)
    netId = tonumber(netId)
    if not netId or netId == 0 then return nil end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    return entityToPlate[entity]
end

-----------------------------------------------------------------------
-- APPEARANCE RECHECK
--
-- Fix for the most persistent symptom of this script: "colour and tuning
-- only apply after the player gets out and back in."
--
-- Why it happens is in the official FiveM documentation of
-- CREATE_VEHICLE_SERVER_SETTER:
--
--   "Currently, in rare cases it's possible that the ownership of the
--    entity changes [...] before the CVehicleAppearanceDataNode is synced
--    to the server. In these cases, the changes [...] will not apply. It is
--    highly recommended that you have a mechanism to check if the changes
--    applied server-side (for example checking GET_VEHICLE_COLOURS) and to
--    recreate the vehicle if they fail to apply after a certain amount of
--    time."
--
-- The core: colour, mods, livery, window tint, wheel type AND the plate all
-- live in the SAME sync node. The node is always serialized as a whole by
-- the current owner from its local vehicle state. If ownership changes
-- between our set and the sync, the new owner reports its state – which for
-- a freshly server-created vehicle is the factory state. Our colour is then
-- gone, although the setting client read back the right value: it reads its
-- own local copy.
--
-- So checking WHETHER control existed (`propsOhneControl` in
-- client/spawn.lua) is not enough - control can be there and the colour
-- still wrong.
--
-- There is no server-side 'GetVehicleMod' – parts cannot be read from
-- here. So their check sits on the client (GarageModDiff in
-- client/utils.lua).
--
-- Server-side setters exist for colours (SET_VEHICLE_COLOURS and the two
-- custom colour natives are in the RPC list,
-- ext/natives/rpc_spec_natives.lua), not for mods, livery and extras.
-----------------------------------------------------------------------

--- Always returns an empty list. See the reasoning in the function body.
---
--- Livery and window tint cannot be read back unambiguously anyway
--- (`modLivery` comes from mod 48 OR GetVehicleLivery depending on the
--- vehicle, `windowTint` is -1 or 0 for "not set").
local function appearanceDiff(entity, plate, props)
    -- NO server-side comparison: the server does not read the
    -- actual state here, but a mirror that is not updated after the spawn.
    --
    -- Measured against the client: in every comparable case the CLIENT read
    -- the target value, several times the client owned the entity and read
    -- the right plate while the server still returned the random spawn
    -- plate. The owner of an entity is the truth for its state - not this
    -- mirror. 'windowTint -1' means "no tint node", not "wrong tint".
    --
    -- Each false alarm would cost up to FOUR state bag repairs, each replicated to
    -- all clients nearby, and an error line at the end.
    --
    -- Checks still happen where the measurement is worth something:
    --   * plate and mods on the CLIENT, with ownership (plate check and
    --     GarageModDiff in client/spawn.lua and client/utils.lua). Both report
    --     through 'te_garage:spawnProblem', so the repair below stays active.
    --   * If ownership never arrives, the follow-up thread in
    --     client/spawn.lua reports 'spawnProblem' with problem 'ownership'.
    --
    -- Whoever wants to bring this back: first prove that the server-side
    -- read value follows the owner's state - on a running server, client and
    -- server in the same second.
    local diff = {}

    -- NO livery check either. Comparing 'props.modLivery' with the
    -- server-side 'GetVehicleLivery' reported a mismatch for more than every
    -- second vehicle, always 'actual = target + 1': the two counting schemes
    -- differ, and guessing an offset would be the same guessing that caused
    -- the false alarm. To retry: first measure the counting against
    -- 'GetVehicleMod(veh, 48)' and 'GetVehicleLivery' on the CLIENT.

    return diff
end

--- Checks after the spawn and lets the client reapply if needed.
local function verifyAppearance(netId, plate, props, data, src)
    local cfg = Config.SpawnVerify or {}
    if cfg.enabled == false then return end
    if type(props) ~= 'table' then return end

    CreateThread(function()
        Wait(cfg.delayMs or 2500)

        local attempts = math.max(1, cfg.attempts or 4)
        for i = 1, attempts do
            -- Resolve through the netId again instead of keeping the handle:
            -- handles are recycled (same pattern as for the plate further
            -- down).
            local entity = NetworkGetEntityFromNetworkId(netId)
            if not entity or entity == 0 or not DoesEntityExist(entity) then return end
            if entityToPlate[entity] ~= plate then return end

            local diff = appearanceDiff(entity, plate, props)

            if #diff == 0 then
                if i > 1 then
                    Garage.Logger.Debug(('appearance ok after %d attempt(s) | plate=[%s] | netId=%s')
                        :format(i - 1, tostring(plate), tostring(netId)))
                end
                -- Clear the bag so a client joining later does not process
                -- it again.
                Entity(entity).state:set('te_garage:apply', nil, true)
                return
            end

            Garage.Logger.Debug(('appearance differs (%s) | plate=[%s] | netId=%s | attempt=%d/%d | player=%s')
                :format(table.concat(diff, ','), tostring(plate), tostring(netId),
                        i, attempts, GetPlayerName(src) or '?'))

            -- Let the client reapply. Only a client can set mods, livery and
            -- extras – there are no server-side setters for them.
            --
            -- Colours do have RPC setters (ext/natives/rpc_spec_natives.lua)
            -- and could be called from the server directly. Sending the
            -- colour case the same way anyway is deliberate – one path that
            -- provably works is worth more than two that behave differently.
            --
            -- Through a REPLICATED state bag, not a client event. That is the
            -- pattern the FiveM docs of CREATE_VEHICLE_SERVER_SETTER prescribe
            -- ("set an initialization statebag, which is then handled
            -- client-side when a client takes ownership of the entity") and
            -- that ox_lib, ox_core, qbx_core and ESX OneSync all use.
            --
            -- Why better than TriggerClientEvent(-1): the bag goes to the
            -- clients that have the entity in scope – also to one that only
            -- becomes owner later. A broadcast event only reaches whoever is
            -- there right now, and keeps everyone else busy.
            --
            -- The counter has to be included: setting the same value again
            -- counts as unchanged and the handler does not fire again.
            --
            -- Only send what the handler really needs: a state bag is
            -- replicated to EVERY client that has the entity in scope. `data`
            -- is the whole spawn response with fuel, engine, body and
            -- nickname – that does not belong on the wire for every repair
            -- attempt. Props and plate are enough.
            Entity(entity).state:set('te_garage:apply', {
                attempt = i,
                netId   = netId,
                props   = props,
                plate   = plate,
            }, true)

            Wait(cfg.intervalMs or 2000)
        end

        Garage.Logger.Error(('appearance still wrong after %d attempts | plate=[%s] | netId=%s')
            :format(attempts, tostring(plate), tostring(netId)))

        -- Clear the bag when giving up too.
        --
        -- A leftover bag is not harmless: it carries the DB state FROM TAKING
        -- OUT. If the player later has the vehicle repainted or tuned and
        -- another client then streams it in, its handler could write the old
        -- props over it and undo the fresh work. After four failed attempts
        -- the repair has failed – then it should stop.
        local last = NetworkGetEntityFromNetworkId(netId)
        if last and last ~= 0 and DoesEntityExist(last)
            and entityToPlate[last] == plate then
            Entity(last).state:set('te_garage:apply', nil, true)
        end
    end)
end

-----------------------------------------------------------------------
-- Puts a vehicle from a DB row into the world.
--
-- The status change (stored) does NOT belong here: the caller does it
-- atomically before coming here – only whoever wins the transition may
-- spawn. If the spawn fails, we roll it back here, otherwise the vehicle
-- would be stuck in stored = 0 forever.
--
-- o: { row, garage, slot, src, fromStored, extraKeys }
--    extraKeys: additional key IDs set next to the owner key (e.g. for the
--    officer who takes an impounded vehicle out).
-----------------------------------------------------------------------
function GarageSpawnStored(o, cb)
    local row, garage, slot = o.row, o.garage, o.slot
    local plate = row.plate

    -- A vanished entity is the player's to retry; a bad model or a failed spawn needs the admin.
    local function rollback(reason)
        local report = reason == 'entity_gone' and Garage.Logger.Debug or Garage.Logger.Warn
        report(('spawn aborted (%s) | player=%s (%s) | plate=[%s] | garage=%s')
            :format(reason, GetPlayerName(o.src) or '?', tostring(o.src),
                    tostring(plate), tostring(o.garageId)))
        MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {stored} = ? WHERE plate = ?'), { o.fromStored, plate })

        -- Everything the caller changed before the spawn only it can undo
        -- – when releasing from the impound that is the fee and the impound
        -- record. Without this hook a failed spawn ended as "money gone,
        -- vehicle not releasable".
        if o.onFail then
            local ok, err = pcall(o.onFail)
            if not ok then
                Garage.Logger.Error(('Undo failed | plate=[%s]: %s')
                    :format(tostring(plate), tostring(err)))
            end
        end

        return cb({ ok = false, reason = reason })
    end

    -- pcall inside: with broken JSON (manual DB edit, foreign script) this should
    -- cleanly end in 'bad_model' and roll back instead of aborting with an
    -- unhandled error. Missing colours and a missing model (qb-vehicleshop stores `{}`) are filled the way the
    -- list filled them for the preview, and stored once, so this vehicle keeps that look from now on. One row,
    -- never a mass UPDATE: large tables only change vehicle by vehicle, as they are taken out.
    local props, completed = Garage.CompleteLook(row)
    if type(props) ~= 'table' then return rollback('bad_model') end
    if completed then
        MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {props} = ? WHERE plate = ?'), { row.vehicle, plate })
    end

    local model = props.model
    if type(model) == 'string' then model = joaat(model) end
    if not model or model == 0 then return rollback('bad_model') end

    -- Determine the native type:
    -- 1. props.vehicleType — determined on the real entity at the last
    --    store. Needed because garage.type 'car' also covers motorbikes/quads,
    --    and a bike spawned as 'automobile' is re-instantiated by OneSync
    --    (→ entityRemoved → tracking gone → storing does not delete).
    -- 2. Fallback: rough mapping through garage.type (legacy vehicles never
    --    stored with the fix).
    --
    -- Before that comes the type the client determined from the model when
    -- taking out (o.clientType). The stored one does not heal itself: a plane
    -- stored as 'heli' comes out as a Buzzard, on storing the model does not
    -- match the row, and NativeTypeFromEntity leaves 'heli'. The client value
    -- is only accepted in air garages and only as 'heli' or 'plane' - a car
    -- cannot become a heli this way.
    local nativeType = props.vehicleType
    local clientType = o.clientType
    if NATIVE_FITS_GARAGE[garage.type] and NATIVE_FITS_GARAGE[garage.type][clientType] then
        if clientType ~= nativeType then
            Garage.Logger.Debug(('Take out %s: vehicle type corrected, %s -> %s')
                :format(plate, tostring(nativeType), clientType))
        end
        nativeType = clientType
    end
    if not VALID_NATIVE_TYPES[nativeType] then
        nativeType = TYPE_TO_NATIVE[garage.type]
    end
    if not nativeType then return rollback('bad_type') end

    -- Do not put a second vehicle with this plate into the world.
    --
    -- We only get here if the row was just "stored" or "impounded". If one
    -- with this plate is still outside anyway, it is a twin - and it can be
    -- used to duplicate the trunk (reasoning at GarageClearPlateForSpawn).
    local clear, why = GarageClearPlateForSpawn(plate, model, o.src)
    if not clear then return rollback(why) end

    local spawnZ = slot.z + (nativeType == 'heli' and HELI_SPAWN_LIFT or 0.0)
    local entity = CreateVehicleServerSetter(model, nativeType, slot.x, slot.y, spawnZ, slot.w)
    if not entity or entity == 0 then return rollback('spawn_failed') end

    if o.bucket then SetEntityRoutingBucket(entity, o.bucket) end

    -- Without orphan mode the entity disappears as soon as its last owner
    -- goes – exactly what server-side spawning is supposed to prevent.
    SetEntityOrphanMode(entity, 2)

    local netId = NetworkGetNetworkIdFromEntity(entity)

    -- Track immediately, not after the wait below: until the callback goes
    -- out, a second spawn request must end in 'already_active'.
    trackVehicle(plate, entity, netId, o.src)

    CreateThread(function()
        -- Freshly created, the entity belongs to nobody: NetworkGetEntityOwner
        -- returns -1, it is a stub without attributes. Only when a client
        -- streams it does it materialize. If netId and properties go to the
        -- client before that, it runs into an entity it cannot get ownership
        -- of – plate and tuning then only land in its local copy.
        local waited = 0
        while NetworkGetEntityOwner(entity) == -1 and waited < Config.SpawnOwnerTimeoutMs do
            Wait(Config.SpawnOwnerPollMs)
            waited = waited + Config.SpawnOwnerPollMs

            if not DoesEntityExist(entity) then
                untrackVehicle(plate)
                return rollback('entity_gone')
            end
        end

        -- No abort: the vehicle exists, and the client follows up later. A
        -- rollback would take away a car whose owner arrives a tenth of a
        -- second too late.
        if NetworkGetEntityOwner(entity) == -1 then
            Garage.Logger.Debug(('spawn without owner after %dms | player=%s (%s) | plate=[%s] | netId=%s')
                :format(waited, GetPlayerName(o.src) or '?', tostring(o.src),
                        tostring(plate), tostring(netId)))
        end

        -- Set the plate here, not only on the client.
        --
        -- At this point the entity already belongs to a client, but the server
        -- may still set it directly – without a control request that can
        -- fail. That is what failed on the client: without entity control
        -- SetVehicleNumberPlateText only writes into its local copy, reading
        -- back still reports success, and on the next sync the random plate
        -- from the spawn returns. Control requests failed often enough to
        -- matter.
        --
        -- Note: this is NOT a real server native. Server side there are only
        -- getters for vehicles; SET_VEHICLE_NUMBER_PLATE_TEXT is in the RPC
        -- list (ext/natives/rpc_spec_natives.lua) and is sent to the owner
        -- client, which runs it. If the entity has no owner yet, the server
        -- holds the call back and replays it on the first ownership change.
        --
        -- Consequence to know: the executing client then reports the WHOLE
        -- appearance node from its local state. If it is a foreign client that
        -- never set the props, it overwrites colour and tuning with the
        -- factory state. That is why verifyAppearance exists – it catches
        -- exactly this case.
        SetVehicleNumberPlateText(entity, plate)

        -- And align the props with the column value, so the client does not
        -- put a different plate on it right away with the framework's
        -- SetVehicleProperties. On the next store the client writes this value
        -- back – a stock with a wrong or differently written plate in the JSON
        -- thus repairs itself.
        props.plate = plate

        -- The plate is rechecked by the client (see verifyAppearance and the
        -- plate check in client/spawn.lua), not here.

        -- The counterpart to 'park: not_found' in server/main.lua. If the plate
        -- does not stick on the client, the player later reports a vehicle
        -- with a random GTA plate – and without this line nothing links it to
        -- the target plate. The netId is the connecting link.
        -- model_name is not in Garage.VEHICLE_COLUMNS, so it is never filled
        -- here. The joaat hash from the props is always there and enough to
        -- match; the readable name comes from the client's park log anyway.
        Garage.Logger.Debug(('spawn ok | player=%s (%s) | plate=[%s] | netId=%s | garage=%s | model=%s | type=%s | owner-wait=%dms')
            :format(GetPlayerName(o.src) or '?', tostring(o.src),
                    tostring(plate), tostring(netId), tostring(o.garageId),
                    tostring(row.model_name or model), tostring(nativeType), waited))

        -- An officer taking a car out of the impound drives it alone: with
        -- the owner's key the owner could drive it off and store it.
        local keys = o.ownerKey == false and {} or Keys.InitialForOwner(row.owner)
        for _, id in ipairs(o.extraKeys or {}) do
            if id then keys[id] = true end
        end

        -- Through keys.lua, which keeps the server's copy the state bag
        -- guard compares against.
        GarageKeysSet(entity, keys)
        GarageLockSet(entity, false)

        local response = {
            ok       = true,
            netId    = netId,
            plate    = plate,
            props    = props,

            -- WHICH GARAGE the vehicle comes from.
            --
            -- The client passes the field on to 'te_garage:vehicleSpawned', and
            -- te_mechanic uses it to hand out the workshop key
            -- (server/vehicle/lifecycle.lua, 'WorkshopKey.spawned'). Without the
            -- id that check always came up empty - and it is meant for the
            -- case the job no longer covers: a repaired vehicle waiting for
            -- pickup in the custody garage, whose job is already closed.
            garageId = o.garageId,

            fuel     = row.fuel,
            engine   = row.engine,
            body     = row.body,
            nickname = row.nickname,
        }

        -- From now on the client prepares the vehicle (budget
        -- Config.UnparkTotalMs). Until it reports 'te_garage:prepared',
        -- storing takes state, fuel and appearance from the database and not
        -- from the client - see server/main.lua.
        local active = ActiveVehicles[plate]
        if active and active.entity == entity then
            active.unparkedAt = GetGameTimer()
            active.prepared = false
        end

        cb(response)

        -- And now check whether the appearance really arrives.
        verifyAppearance(netId, plate, props, response, o.src)
    end)
end

-----------------------------------------------------------------------
-- SPAWN: the client triggers with plate + spawn slot index (after the
-- client check). The server loads from the DB, spawns server side and sends
-- the NetId to the client.
-----------------------------------------------------------------------
function GarageUnpark(source, cb, garageId, plate, slot, clientType, opts)
    local answer = cb
    cb = function(res)
        if res and res.ok then Garage.StockChanged(garageId) end
        return answer(res)
    end
    if not (opts and opts.bucket ~= nil) then
        local done = cb
        cb = function(res)
            if res and res.ok and Hall and Hall.Touch then Hall.Touch(garageId) end
            return done(res)
        end
    end

    local xPlayer = TE.getPlayer(source)
    local garage  = Garage.Get(garageId)

    -- Log every refusal: for the player "does not work" always looks the
    -- same, the log then has the reason.
    -- Players run into most refusals in normal play; a failed write or malformed input does not happen there.
    local function refuse(reason)
        local report = (reason == 'db_error' or reason == 'bad_input') and Garage.Logger.Warn or Garage.Logger.Debug
        report(('spawn refused (%s) | player=%s (%s) | plate=[%s] | garage=%s')
            :format(reason, GetPlayerName(source) or '?', tostring(source),
                    tostring(plate), tostring(garageId)))
        return cb({ ok = false, reason = reason })
    end

    if not xPlayer or not garage then
        return refuse('no_access')
    end
    -- Type check like in fleetMove/impoundReleaseByCop/impoundStatus: a
    -- `plate = nil` would go into a query with a placeholder as an empty
    -- parameter list, oxmysql would abort, and the callback would never
    -- answer – the UI would wait forever.
    if type(plate) ~= 'string' or plate == '' then
        return refuse('bad_input')
    end
    -- Check access to the garage itself, not just ownership of the vehicle.
    -- Otherwise someone whose house key was revoked could still take out
    -- his car parked there – he knows the garage_id from before.
    if not Garage.CanAccess(xPlayer, garage) then
        return refuse('no_access')
    end
    if not slot then
        return refuse('bad_slot')
    end

    -- Prevent a double spawn: if the plate is already active, abort.
    -- Otherwise there would be two entities with the same plate (= chaos when storing).
    if ActiveVehicles[plate] then
        return refuse('already_active')
    end

    -- DB: check ownership + status, set atomically to stored=0
    MySQL.single(VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE plate = ?'):format(Garage.VehicleColumns())),
        { plate }, function(row)

        if not row then return refuse('not_found') end

        -- In the custody garage ownership does not apply to the BUSINESS:
        -- the customer vehicle it repaired stands there, and without this
        -- exception it could put it in (server/main.lua makes the same
        -- exception when storing) but never take it out again.
        --
        -- For everyone else - also a customer picking up his vehicle - it
        -- stays in force. He gets his own, not other people's.
        if not Garage.HasControl(xPlayer, garage) and not Garage.OwnsVehicle(xPlayer, row) then
            return refuse('not_owner')
        end
        if not Garage.TypeMatches(row.type, garage.type) then
            return refuse('wrong_type')
        end

        -- The impound needs its own status change (2->0), a garage 1->0
        local fromStored = (garage.kind == 'impound') and 2 or 1
        -- A vehicle without a home (garage_id NULL or unknown) is offered at several garages, see server/home.lua.
        if fromStored == 1 and not Garage.Offers(row, garageId, garage) then
            return refuse('wrong_garage')
        end

        --- From here on everything is checked. `fee`/`rec` are only set when
        --- releasing from the impound.
        local function proceed(fee, rec)
            -- Whether the fee was really charged. Only then may a failed
            -- spawn refund it – otherwise the player would get money back he
            -- never paid (the case where the record vanished between check
            -- and charge).
            local feeCharged = false

            -- Taking out of a garage also writes garage_id: a vehicle without a home gets this one, and comes back
            -- here after a restart. The impound leaves it alone (it is the garage the vehicle returns to).
            local sql, params = GarageHome.takeOut(plate, garageId, fromStored)
            MySQL.update(VehicleDb.sql(sql), params, function(affected)
                if affected == 0 then
                    return refuse('already_out')
                end

                local function doSpawn()
                    GarageSpawnStored({
                        row        = row,
                        garage     = garage,
                        garageId   = garageId,
                        slot       = slot,
                        bucket     = opts and opts.bucket,
                        src        = source,
                        fromStored = fromStored,
                        clientType = clientType,
                        -- If the spawn fails, GarageSpawnStored rolls the
                        -- status back itself. It cannot know fee and impound
                        -- record – that is undone here.
                        onFail     = fee and function()
                            Garage.ImpoundReleaseUndo(xPlayer, plate,
                                feeCharged and fee or 0, rec)
                        end or nil,
                    }, cb)
                end

                if fee then
                    -- Only charge now: the status change above is won, a
                    -- second attempt no longer gets here.
                    Garage.ImpoundReleaseCommit(xPlayer, plate, fee, rec == nil, function(ok, charged, reason)
                        if not ok then
                            -- The record could not be removed. Do not spawn,
                            -- go back cleanly to "in the impound" – otherwise
                            -- stored = 0 would remain without a vehicle in the
                            -- world, and the car could be found neither in a
                            -- garage nor in the lot.
                            MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {stored} = 2 WHERE plate = ? AND {stored} = 0'),
                                { plate })
                            return refuse(reason or 'db_error')
                        end

                        -- Only refund what was actually charged.
                        feeCharged = charged
                        doSpawn()
                    end)
                else
                    doSpawn()
                end
            end)
        end

        if fromStored ~= 2 then
            return proceed(nil, nil)
        end

        -- Release from the impound.
        --
        -- The preceding callback 'impoundReleasePrepare' alone is not enough:
        -- a manipulated client can skip it, and a direct 'spawnRequest' on
        -- the impound garage only checked stored=2, ownership and type -
        -- deadline, 'permanent', the right lot and the fee were skipped. So
        -- everything is checked again here.
        Garage.ImpoundReleaseCheck(xPlayer, garageId, plate, row, function(res)
            if not res or not res.ok then
                return refuse(res and res.reason or 'not_impounded')
            end
            proceed(res.fee, res.rec)
        end)
    end)
end

TE.callback.registerCb('te_garage:spawnRequest', function(source, cb, garageId, plate, slotIndex, clientType)
    local garage = Garage.Get(garageId)
    local slot = garage and garage.spawn and garage.spawn[tonumber(slotIndex) or 0]
    -- The player is put into the vehicle at the slot: from anywhere else
    -- this would be a teleport. Halls call GarageUnpark directly and check
    -- their own gate.
    local ped = GetPlayerPed(source)
    if garage and (ped == 0 or not Garage.AtGarage(garageId, garage, GetEntityCoords(ped))) then
        return cb({ ok = false, reason = 'garage_too_far' })
    end
    GarageUnpark(source, cb, garageId, plate, slot, clientType)
end)

-----------------------------------------------------------------------
-- ENTITY-REMOVED: when a vehicle is deleted from outside (admin command,
-- crash for everyone, resource restart), we remove it from the tracking.
-- That does NOT reset stored – we only do that on a controlled stop
-- (onResourceStop). For spontaneous entity removals this avoids a player
-- getting "vehicle is not out" when sitting in the car and using the garage
-- 30 seconds later.
-----------------------------------------------------------------------
AddEventHandler('entityRemoved', function(entity)
    local plate = entityToPlate[entity]
    if plate then
        untrackVehicle(plate)
    end
end)

-----------------------------------------------------------------------
-- RESOURCE-START: set all vehicles marked as "out" that currently have no
-- active entity (resource restart, server crash etc.) back to stored=1.
--
-- Every stored=0 row, also those without a garage_id (bought from another
-- script's shop and driven off, out under the old garage script): they come
-- back as vehicles without a home, offered at every public garage of their
-- type (server/home.lua). A copy still standing in the world is removed by
-- the twin check when the vehicle is taken out again.
--
-- ALWAYS runs on start – even if onResourceStop did not run cleanly.
-----------------------------------------------------------------------
--- Rows per pass. Small enough to keep the lock short.
local RESET_BATCH = 500

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end

    -- In batches instead of one go.
    --
    -- On a grown server there are quickly several thousand rows here. A
    -- single UPDATE locks them all at once and deadlocks as soon as another
    -- script (or our own adoption of legacy data) writes to the vehicle
    -- table in parallel.
    --
    -- Pause briefly between batches and retry on a deadlock: MariaDB only
    -- rolls back its own transaction, the batches already done stay.
    --
    -- After the schema run: both statements read impound_records, which a fresh install only has from then on.
    Garage.OnColumnsReady(function()
    CreateThread(function()
        local total, retries = 0, 0

        -- First back into the lot what an officer took out of the impound (stored 0 with a record still there).
        -- The reset below skips those rows anyway, so a failure here leaves them out, never free.
        local backOk, back = pcall(function()
            return MySQL.update.await(VehicleDb.sql(GarageHome.SQL.impoundBack))
        end)
        if not backOk then
            Garage.Logger.Warn(('Reset: impounded vehicles not returned to the lot (%s).'):format(tostring(back)))
        elseif (back or 0) > 0 then
            Garage.Logger.Debug(('Resource start: %d vehicles back in the impound.'):format(back))
        end

        while true do
            local ok, affected = pcall(function()
                return MySQL.update.await(VehicleDb.sql(
                    GarageHome.SQL.reset:format(RESET_BATCH)))
            end)

            if not ok then
                retries = retries + 1
                if retries > 5 then
                    Garage.Logger.Warn(('Reset aborted (%s). %d vehicles were already done.')
                        :format(tostring(affected), total))
                    return
                end
                Wait(1000)
            else
                affected = affected or 0
                total    = total + affected
                retries  = 0
                if affected < RESET_BATCH then break end
                Wait(50)
            end
        end

        if total > 0 then
            Garage.Logger.Debug(('Resource start: %d vehicles reset to stored=1.'):format(total))
        end
    end)
    end)
end)

-----------------------------------------------------------------------
-- RESOURCE-STOP: set all active vehicles back to stored=1.
-- The garage ID stays (the last one it was in). So the player finds his car
-- in his last garage after a restart.
-----------------------------------------------------------------------
AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    local plates = {}
    for plate, _ in pairs(ActiveVehicles) do plates[#plates+1] = plate end
    if #plates == 0 then return end

    -- One UPDATE with an IN list is more efficient than N updates
    local placeholders = string.rep('?,', #plates):sub(1, -2)
    MySQL.update(
        VehicleDb.sql(('UPDATE {vehicles} SET {stored} = 1 WHERE plate IN (%s) AND {stored} = 0'):format(placeholders)),
        plates
    )
    Garage.Logger.Debug(('Resource stop: %d active vehicles reset to stored=1.'):format(#plates))
end)

-----------------------------------------------------------------------
-- PLAYER-DROP: we do NOTHING actively. The vehicle stays because it is
-- server owned. When the player comes back he can simply get in and drive
-- on. That is why vehicles are spawned by the server.
-----------------------------------------------------------------------

-----------------------------------------------------------------------
-- CLIENT ERROR REPORTS
--
-- Only the client can tell whether plate and tuning really sit on the
-- vehicle. But its print() ends up in its F8 console and never here.
-- Without this receiver a silent failure looks exactly like success in the
-- server log.
--
-- In normal operation nothing ever arrives here. So no switch in front of
-- it: a message that only fires on errors is not spam.
-----------------------------------------------------------------------
local lastProblemReport = {}

RegisterNetEvent('te_garage:spawnProblem', function(problem, data)
    local src = source

    -- Short lock per player against a manipulated client firing the event
    -- in a loop.
    local now = GetGameTimer()
    if lastProblemReport[src] and now - lastProblemReport[src] < 5000 then return end
    lastProblemReport[src] = now

    local ok, text = pcall(json.encode, data or {})
    Garage.Logger.Debug(('%s (%s) reports spawn problem [%s]: %s')
        :format(GetPlayerName(src) or '?', tostring(src),
                tostring(problem), ok and text or '?'))

    -- MISSING NETWORK OWNERSHIP: back into the garage.
    --
    -- The client only reports 'ownership' after requesting control in vain
    -- for the WHOLE budget (Config.UnparkTotalMs, 12 s) - if it arrives
    -- after all, it prepares the vehicle and stays silent; if the vehicle is
    -- gone or the netId recycled, it also aborts silently (client/spawn.lua).
    -- So the report really means only this one case, and it is rare.
    --
    -- Without ownership the client sets neither plate nor properties. The
    -- vehicle then stands there with the RANDOM PLATE 'CreateVehicleServerSetter'
    -- assigns on spawn, without tuning and paint - and since no key fits this
    -- plate, it cannot even be driven.
    --
    -- The FiveM docs recommend RECREATING the vehicle in this case (quoted
    -- further up in this file). That is the riskier path - a vehicle can be
    -- duplicated or lost that way. Instead we put it back into the garage: an
    -- unusable car becomes a "take it out again", and the second attempt gets
    -- a fresh netId.
    if problem == 'ownership' or problem == 'arrival' then
        local netId = tonumber(data and data.netId)
        local plate = type(data) == 'table' and data.plate or nil
        if not netId or type(plate) ~= 'string' or plate == '' then return end

        local entity = NetworkGetEntityFromNetworkId(netId)
        if not entity or entity == 0 or not DoesEntityExist(entity) then return end

        -- Same cross-check as in the parts branch: a manipulated client must
        -- not take away a vehicle for a foreign netId.
        if entityToPlate[entity] ~= plate then
            Garage.Logger.Warn(('Ownership report rejected: netId=%s belongs to [%s], not to [%s]')
                :format(tostring(netId), tostring(entityToPlate[entity]), plate))
            return
        end

        -- And only for the take-out the reporter is in the middle of: once
        -- the vehicle is prepared, or for anybody else, the report would
        -- delete a car somebody is driving.
        local window = (Config.UnparkTotalMs or 12000) + 15000
        local allowed, why = GarageChecks.problemReport(ActiveVehicles[plate], src, GetGameTimer(), window)
        if not allowed then
            local report = why == 'not_spawner' and Garage.Logger.Warn or Garage.Logger.Debug
            report(('Spawn problem report refused (%s): %s (%s) for [%s]')
                :format(why, GetPlayerName(src) or '?', tostring(src), plate))
            return
        end

        DeleteEntity(entity)
        GarageUntrack(plate)

        -- 'AND stored = 0', so a second pass touches nothing.
        MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {stored} = 1 WHERE plate = ? AND {stored} = 0'),
            { plate })

        Garage.Logger.Debug(('%s: [%s] (netId %s) put back into the garage')
            :format(problem == 'arrival' and 'Vehicle never arrived at the player' or 'Taken out without network ownership',
                    plate, tostring(netId)))

        TriggerClientEvent('te_garage:notify', src, 'unpark_ownership', 'error')
        return
    end

    -- Missing PARTS are the only other case we can repair.
    --
    -- 'appearanceDiff' does not see the mods – 'GetVehicleMod' does not exist
    -- server side. So the check sits on the client (GarageModDiff), and its
    -- result arrives here. From there it takes the same path as a wrong
    -- colour: a replicated state bag processed by the client with network
    -- ownership.
    --
    -- Do not believe the client about what should be on it: it only reports
    -- THAT something is missing. What gets applied comes from the database.
    if problem ~= 'mods' then return end

    local netId = tonumber(data and data.netId)
    local plate = type(data) == 'table' and data.plate or nil
    if not netId or type(plate) ~= 'string' or plate == '' then return end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end

    -- Cross-check through our own tracking: a manipulated client must not
    -- trigger a repair for a foreign netId.
    if entityToPlate[entity] ~= plate then
        Garage.Logger.Warn(('Parts report rejected: netId=%s belongs to [%s], not to [%s]')
            :format(tostring(netId), tostring(entityToPlate[entity]), plate))
        return
    end

    MySQL.single(VehicleDb.sql('SELECT {props} AS vehicle FROM {vehicles} WHERE plate = ?'), { plate },
        function(row)
            if not row or type(row.vehicle) ~= 'string' or row.vehicle == '' then return end

            local decoded, props = pcall(json.decode, row.vehicle)
            if not decoded or type(props) ~= 'table' then return end

            if not DoesEntityExist(entity) then return end

            Garage.Logger.Debug(('Reapplying parts | plate=[%s] | netId=%s')
                :format(plate, tostring(netId)))

            Entity(entity).state:set('te_garage:apply', {
                attempt = 'mods',
                netId   = netId,
                props   = props,
                plate   = plate,
            }, true)
        end)
end)

AddEventHandler('playerDropped', function()
    lastProblemReport[source] = nil
end)


-----------------------------------------------------------------------
-- PREPARATION DONE
--
-- The client reports that plate, properties, condition and fuel sit on the
-- vehicle - WITH network ownership. Only from then on is what it sends when
-- storing the vehicle's state. Before that it reads the factory state
-- 'CreateVehicleServerSetter' created (reasoning at the store guard in
-- server/main.lua).
--
-- Only the player who took it out, and only for the netId we track for this
-- plate. A manipulated client can at most end the guard early for its OWN
-- freshly taken out vehicle - and then what applied before the guard applies
-- again.
-----------------------------------------------------------------------
RegisterNetEvent('te_garage:prepared', function(netId, plate)
    local src = source
    netId = tonumber(netId)
    if not netId or type(plate) ~= 'string' or plate == '' then return end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end

    local key = entityToPlate[entity]
    local rec = key and ActiveVehicles[key]
    if not rec or rec.entity ~= entity or rec.src ~= src then return end
    if key:lower() ~= plate:lower() then return end
    if rec.prepared then return end

    rec.prepared = true

    Garage.Logger.Debug(('prepared | plate=[%s] | netId=%s | %s ms after taking out')
        :format(key, tostring(netId),
                rec.unparkedAt and tostring(GetGameTimer() - rec.unparkedAt) or '?'))
end)

-----------------------------------------------------------------------
-- TWINS: two vehicles with the same plate
--
-- A second vehicle with the same plate can be used to duplicate items.
--
-- Why that works at all is in ox_inventory (read only, not changed): trunk
-- and glovebox are called 'trunk<PLATE>' and 'glove<PLATE>' there, saved in
-- the vehicle table (columns 'trunk' and 'glovebox') by plate - not by
-- vehicle. ox_inventory reads the plate on the SERVER
-- (GetVehicleNumberPlateText).
--
--   * A loaded inventory is tied to the netId it was first opened with. If
--     it is opened through another vehicle and the first no longer exists
--     (or carries a different plate server side), ox_inventory drops the
--     stored state ('Inventory.Remove', saves ASYNCHRONOUSLY through
--     'MySQL.prepare') and immediately reloads from the database
--     ('MySQL.prepare.await'). If the load arrives before the save, the old
--     state is back in the trunk - including the items just taken out.
--   * And as long as two vehicles carry the same plate, every opening of
--     the other one takes exactly this path.
--
-- So te_garage makes sure in three places that there is no twin and a
-- trunk is never open through a second vehicle:
--   1. Taking out: GarageClearPlateForSpawn (below), before spawning.
--   2. Storing: Garage.DeleteWorldVehicle removes ALL vehicles with the plate
--      and then closes trunk and glovebox in the inventory
--      (GarageFlushVehicleInventories).
--   3. Opening: an openInventory hook refuses to open while more than one
--      vehicle carries this plate.
-----------------------------------------------------------------------
local function trimPlate(p)
    return ((p or ''):gsub('^%s+', ''):gsub('%s+$', ''))
end

--- All vehicles in the world that carry this plate server side.
---
--- Case-insensitive: the database keeps many plates lower case, GTA always
--- shows them upper case.
---
--- Only knows what the server sees. A freshly taken out vehicle carries the
--- random spawn plate here for a short time - a possible miss (not found),
--- never a wrong hit. That is why tracking is added everywhere as well.
function GarageWorldVehiclesByPlate(plate)
    local wanted = trimPlate(plate):upper()
    local hits = {}
    if wanted == '' then return hits end

    for _, veh in ipairs(GetAllVehicles()) do
        if DoesEntityExist(veh)
            and trimPlate(GetVehicleNumberPlateText(veh)):upper() == wanted then
            hits[#hits + 1] = veh
        end
    end
    return hits
end

--- Is a player sitting in this vehicle? Returns his server id.
local function playerInVehicle(veh)
    for _, id in ipairs(GetPlayers()) do
        local ped = GetPlayerPed(id)
        if ped ~= 0 and GetVehiclePedIsIn(ped, false) == veh then
            return tonumber(id)
        end
    end
    return nil
end

-- Which trunks and gloveboxes the inventory currently has loaded, as far as
-- we know: filled by the openInventory hook below. Key is the inventory id
-- in upper case, value the id as the inventory keeps it.
local openVehicleInventories = {}

--- Closes trunk and glovebox of a plate in the inventory.
---
--- 'RemoveInventory' closes the inventory for everyone who has it open,
--- saves it if it changed and drops it from memory. So nobody can rummage
--- in it after the vehicle is deleted, and the next opening loads the saved
--- state.
---
--- Only for inventories opened since the last time: if one is not loaded at
--- all, ox_inventory tries to LOAD it on the call first (pass over all
--- vehicles, query to the client) - we do not want to trigger that when
--- storing.
function GarageFlushVehicleInventories(plate)
    if GetResourceState('te_bridge') ~= 'started' then return end

    local upper = trimPlate(plate):upper()
    if upper == '' then return end

    for _, prefix in ipairs({ 'TRUNK', 'GLOVE' }) do
        local invKey = prefix .. upper
        local id = openVehicleInventories[invKey]

        if id then
            openVehicleInventories[invKey] = nil

            CreateThread(function()
                -- te_bridge area `inventory` (unloadInventory; ox_inventory: RemoveInventory).
                local ok, err = pcall(function()
                    return exports.te_bridge:unloadInventory(id)
                end)
                if ok then
                    Garage.Logger.Debug(('Vehicle inventory closed | %s'):format(id))
                else
                    Garage.Logger.Warn(('Vehicle inventory %s could not be closed: %s')
                        :format(id, tostring(err)))
                end
            end)
        end
    end
end

--- Before taking out: is there already a vehicle with this plate in the
--- world?
---
--- We only get here if the row was just "stored" (1) or "impounded" (2) - a
--- vehicle with this plate has no business outside then. It is a leftover a
--- store did not catch (panel, foreign script, failed delete).
---
---   * Empty and same model: remove, close trunk, carry on.
---   * Someone sitting in it or a different model: do NOT take out. We do not
---     delete a car from under anyone, and a different model with this plate
---     (swapped plates or similar) is not ours - but a second vehicle next to
---     it would be exactly the twin this is about.
---
--- @return boolean clear, string|nil reason
function GarageClearPlateForSpawn(plate, model, src)
    local candidates, seen = {}, {}

    local key, rec = GarageFindActive(plate)
    if rec then
        if DoesEntityExist(rec.entity) then
            candidates[#candidates + 1] = rec.entity
            seen[rec.entity] = true
        else
            -- Tracking without vehicle: just clean up.
            untrackVehicle(key)
        end
    end

    for _, veh in ipairs(GarageWorldVehiclesByPlate(plate)) do
        if not seen[veh] then
            candidates[#candidates + 1] = veh
            seen[veh] = true
        end
    end

    if #candidates == 0 then return true, nil end

    for _, veh in ipairs(candidates) do
        local occupant = playerInVehicle(veh)
        if occupant or Garage.ModelHash(GetEntityModel(veh)) ~= Garage.ModelHash(model) then
            Garage.Logger.Debug(('Take out refused, [%s] is already in the world | player=%s (%s) | netId=%s | %s')
                :format(tostring(plate), GetPlayerName(src) or '?', tostring(src),
                        tostring(NetworkGetNetworkIdFromEntity(veh)),
                        occupant and ('occupant=' .. (GetPlayerName(occupant) or '?') .. ' (' .. occupant .. ')')
                                 or ('other model ' .. tostring(GetEntityModel(veh)))))
            return false, 'plate_in_world'
        end
    end

    for _, veh in ipairs(candidates) do
        local c = GetEntityCoords(veh)
        Garage.Logger.Debug(('Twin removed before taking out | plate=[%s] | netId=%s | at %.0f, %.0f, %.0f | owner=%s | player=%s (%s)')
            :format(tostring(plate), tostring(NetworkGetNetworkIdFromEntity(veh)),
                    c.x, c.y, c.z, tostring(NetworkGetEntityOwner(veh)),
                    GetPlayerName(src) or '?', tostring(src)))

        local trackedPlate = entityToPlate[veh]
        DeleteEntity(veh)
        if trackedPlate then untrackVehicle(trackedPlate) end
    end

    GarageFlushVehicleInventories(plate)
    return true, nil
end

-----------------------------------------------------------------------
-- openInventory hook in the inventory
--
-- Through te_bridge (area `inventory`, registerInventoryHook): only inventories with item hooks
-- (ox_inventory) have it; without one there is no guard and trunks open as the inventory decides.
-- te_bridge removes the hook when te_garage stops. When the inventory or te_bridge restarts, its
-- hooks are gone - then it is registered again.
-----------------------------------------------------------------------
local PLATE_WAIT_MS = 60000

local VEHICLE_INVENTORIES = { trunk = true, glovebox = true }

local function registerTrunkHook()
    if GetResourceState('te_bridge') ~= 'started' then return end

    local ok, err = pcall(function()
        return exports.te_bridge:registerInventoryHook('openInventory', function(payload)
            local id = payload and payload.inventoryId
            if type(id) ~= 'string' then return end
            -- Only trunks and gloveboxes (the hook sees every inventory that opens).
            if payload.inventoryType and not VEHICLE_INVENTORIES[payload.inventoryType] then return end
            if not payload.inventoryType and not (id:sub(1, 5) == 'trunk' or id:sub(1, 5) == 'glove') then return end

            local plate = id:sub(6)

            -- Two vehicles with this plate: do not open.
            local count = #GarageWorldVehiclesByPlate(plate)

            -- Tracking counts too, because the server still sees a freshly
            -- taken out vehicle under the random plate.
            local _, rec = GarageFindActive(trimPlate(plate))
            local netId = tonumber(payload.netId)
            local opened = netId and NetworkGetEntityFromNetworkId(netId) or 0

            local expected = opened ~= 0 and entityToPlate[opened]
            if expected and trimPlate(expected):upper() ~= trimPlate(plate):upper() then
                local _, entry = GarageFindActive(expected)
                local since = entry and entry.unparkedAt and (GetGameTimer() - entry.unparkedAt)
                if not since or since < PLATE_WAIT_MS then
                    Garage.Logger.Debug(('%s refused: plate [%s] not set yet | %s ms after taking out | player=%s (%s) | netId=%s')
                        :format(id, expected, tostring(since or '?'), GetPlayerName(payload.source) or '?',
                                tostring(payload.source), tostring(payload.netId)))
                    TriggerClientEvent('te_garage:notify', payload.source, 'park_preparing_retry', 'info')
                    return false
                end
            end

            if rec and DoesEntityExist(rec.entity) and opened ~= 0
                and rec.entity ~= opened then
                count = math.max(count, 2)
            end

            if count > 1 then
                Garage.Logger.Warn(('%s refused: %d vehicles with plate [%s] | player=%s (%s) | netId=%s')
                    :format(id, count, plate, GetPlayerName(payload.source) or '?',
                            tostring(payload.source), tostring(payload.netId)))
                return false
            end

            openVehicleInventories[id:upper()] = id
        end)
    end)

    if not ok then
        Garage.Logger.Warn(('openInventory hook not registered: %s'):format(tostring(err)))
    end
end

AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() and res ~= 'ox_inventory' and res ~= 'te_bridge' then return end

    -- Wait a moment: an inventory loads its modules after it reports as started.
    CreateThread(function()
        Wait(2000)
        registerTrunkHook()
    end)
end)
