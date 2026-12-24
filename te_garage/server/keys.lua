-- Server-side key management.
--
-- All writes to the state bags 'keys' and 'locked' happen here on the
-- server with replicated=true. The network owner of a vehicle can write
-- its state bags too, though, so the server keeps its own copy, decides
-- only from that copy, and puts back any value it did not set itself
-- (guard further down).

-----------------------------------------------------------------------
-- Internal helpers
-----------------------------------------------------------------------
local function getVehicleByNetId(netId)
    if not netId or netId == 0 then return nil end
    local veh = NetworkGetEntityFromNetworkId(netId)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    return veh
end

-- entity -> keys table / lock state as the server set them.
local keysCopy, lockedCopy = {}, {}
-- Vehicles keys:apiGive secured; the 'garageForeign' bag alone is client-writable.
local foreignByServer = {}

local function copyKeys(t)
    local out = {}
    for k, v in pairs(t or {}) do out[k] = v end
    return out
end

local function setKeysState(veh, keyTable)
    keysCopy[veh] = copyKeys(keyTable)
    -- replicated=true: all clients see the value.
    Entity(veh).state:set('keys', keyTable, true)
end

--- Sets the lock state: state bag AND door lock.
---
--- With only the state bag, every client set the doors itself ('locked'
--- handler in client/keys.lua) - on ITS copy of the vehicle. But GTA syncs
--- the lock state from the network owner, and if that one missed the change,
--- its old value won again for everyone else. The client's verification had
--- to correct that thousands of times a day, and after a routing bucket
--- change the car still stayed locked.
---
--- 'SetVehicleDoorsLocked' is an RPC native on the server: the server sends
--- the call to the owner, and from there it goes to everyone. So the value
--- applies regardless of whether any client noticed the state bag change.
--- The client handler stays - it sets the same value and does no harm.
local function setLockedState(veh, locked)
    lockedCopy[veh] = locked and true or false
    Entity(veh).state:set('locked', locked and true or false, true)
    SetVehicleDoorsLocked(veh, locked and 2 or 1)
end

local function getKeysState(veh)
    return copyKeys(keysCopy[veh])
end

--- Did the server put this vehicle under the key system?
local function isManaged(veh)
    return keysCopy[veh] ~= nil
end

function GarageKeysSet(veh, keyTable) setKeysState(veh, keyTable) end
function GarageLockSet(veh, locked) setLockedState(veh, locked) end
function GarageHoldsKey(veh, xPlayer)
    if not xPlayer then return false end
    return Keys.TableHasAny(getKeysState(veh), Keys.PlayerKeyIds(xPlayer.identifier, xPlayer.job and xPlayer.job.name))
end

-----------------------------------------------------------------------
-- STATE BAG GUARD
--
-- A value that differs from the server's copy did not come from here: put
-- the copy back. One warn line per vehicle and minute, so a client that
-- keeps trying does not flood the log. Locking through the bag stays
-- allowed (te_carsteal locks its targets that way), unlocking does not.
-----------------------------------------------------------------------
local guardWarned = {}

local function guardWarn(veh, key, value)
    local now = GetGameTimer()
    if guardWarned[veh] and now - guardWarned[veh] < 60000 then return end
    guardWarned[veh] = now
    local owner = NetworkGetEntityOwner(veh)
    Garage.Logger.Warn(('State bag "%s" on [%s] changed outside te_garage (owner %s (%s), value %s) - put back')
        :format(key, (GetVehicleNumberPlateText(veh) or '?'), GetPlayerName(owner) or '-', tostring(owner),
                type(value) == 'table' and 'table' or tostring(value)))
end

AddStateBagChangeHandler('keys', nil, function(bagName, _, value)
    local veh = GetEntityFromStateBagName(bagName)
    if not veh or veh == 0 then return end
    if GarageChecks.keysWrite(keysCopy[veh], value) == 'keep' then return end
    guardWarn(veh, 'keys', value)
    local restore = keysCopy[veh] and copyKeys(keysCopy[veh]) or nil
    SetTimeout(0, function()
        if DoesEntityExist(veh) then Entity(veh).state:set('keys', restore, true) end
    end)
end)

AddStateBagChangeHandler('locked', nil, function(bagName, _, value)
    local veh = GetEntityFromStateBagName(bagName)
    if not veh or veh == 0 then return end
    if GarageChecks.lockWrite(lockedCopy[veh], value) == 'accept' then
        lockedCopy[veh] = value == true
        return
    end
    guardWarn(veh, 'locked', value)
    SetTimeout(0, function()
        if DoesEntityExist(veh) then
            Entity(veh).state:set('locked', true, true)
            SetVehicleDoorsLocked(veh, 2)
        end
    end)
end)

AddEventHandler('entityRemoved', function(entity)
    keysCopy[entity], lockedCopy[entity], guardWarned[entity] = nil, nil, nil
    foreignByServer[entity] = nil
end)

-- After a restart of te_garage the copies are empty while the vehicles in
-- the world still carry the values set before: take those over once.
AddEventHandler('onResourceStart', function(res)
    if res ~= GetCurrentResourceName() then return end
    for _, veh in ipairs(GetAllVehicles()) do
        local st = Entity(veh).state
        if type(st.keys) == 'table' then keysCopy[veh] = copyKeys(st.keys) end
        if st.locked ~= nil then lockedCopy[veh] = st.locked == true end
    end
end)

-----------------------------------------------------------------------
-- Budget for events a client can fire freely.
--
-- Same pattern as the client log cap in server/log.lua: one time window per
-- player, then it resets. Needed wherever a single call creates work for
-- the WHOLE server – the two broadcasts (alarm, lock effect) go to -1 and
-- are thus multiplied by the player count.
-----------------------------------------------------------------------
local API_KEY_MAX_DIST   = 10.0

local API_GIVE_MAX       = 5      -- keys:apiGive
local API_GIVE_WINDOW_MS = 10000

local ALARM_MAX          = 3      -- keys:alarm (broadcast to all)
local ALARM_WINDOW_MS    = 10000

local LOCK_MAX           = 10     -- keys:toggleLock (broadcast to all)
local LOCK_WINDOW_MS     = 10000

local apiGiveBudget, alarmBudget, lockBudget = {}, {}, {}

--- true if the call still fits into the window (and then uses it up).
local function takeBudget(store, src, maxCalls, windowMs)
    local now = GetGameTimer()
    local b = store[src]
    if not b or now - b.start >= windowMs then
        b = { start = now, used = 0 }
        store[src] = b
    end
    b.used = b.used + 1
    return b.used <= maxCalls
end

AddEventHandler('playerDropped', function()
    local src = source
    apiGiveBudget[src] = nil
    alarmBudget[src]   = nil
    lockBudget[src]    = nil
end)

-----------------------------------------------------------------------
-- Initial keys are set directly on spawn in server/spawn.lua,
-- via Keys.InitialForOwner(row.owner).
-----------------------------------------------------------------------

-----------------------------------------------------------------------
-- /givekey – the owner gives the nearest player a personal key.
-- Server RPC, because the client has no trustworthy "is owner" knowledge.
-----------------------------------------------------------------------
RegisterNetEvent('te_garage:keys:give', function(netId, targetSrc)
    local src = source
    local xPlayer = TE.getPlayer(src)
    local xTarget = TE.getPlayer(tonumber(targetSrc) or 0)
    if not xPlayer or not xTarget then
        return TriggerClientEvent('te_garage:notify', src, 'no_target', 'error')
    end
    if xPlayer.source == xTarget.source then
        return TriggerClientEvent('te_garage:notify', src, 'cant_self', 'error')
    end

    local veh = getVehicleByNetId(netId)
    if not veh then
        return TriggerClientEvent('te_garage:notify', src, 'no_vehicle', 'error')
    end

    -- Only players who have a key themselves (owner or already authorised)
    -- may pass one on.
    local current = getKeysState(veh)
    local myKeys = Keys.PlayerKeyIds(xPlayer.identifier, xPlayer.job and xPlayer.job.name)
    if not Keys.TableHasAny(current, myKeys) then
        return TriggerClientEvent('te_garage:notify', src, 'no_key', 'error')
    end

    local newId = Keys.PersonalId(xTarget.identifier)
    if current[newId] then
        return TriggerClientEvent('te_garage:notify', src, 'already_has_key', 'info')
    end

    -- Both must stand at the vehicle.
    --
    -- The client looks for the nearest player for /givekey, but without a
    -- server check a directly fired event could give any player on the
    -- server a key, across the map. Keys are handed over by hand, not by
    -- radio.
    local pedSrc    = GetPlayerPed(src)
    local pedTarget = GetPlayerPed(xTarget.source)
    if pedSrc == 0 or pedTarget == 0 then return end

    local vehPos = GetEntityCoords(veh)
    if #(GetEntityCoords(pedSrc) - vehPos) > API_KEY_MAX_DIST
        or #(GetEntityCoords(pedTarget) - vehPos) > API_KEY_MAX_DIST then
        return TriggerClientEvent('te_garage:notify', src, 'too_far', 'error')
    end

    -- Mutate the state bag: copy, change, set again (state bags are no refs)
    local nextKeys = {}
    for k, v in pairs(current) do nextKeys[k] = v end
    nextKeys[newId] = true
    setKeysState(veh, nextKeys)

    TriggerClientEvent('te_garage:notify', src, 'key_given', 'success')
    TriggerClientEvent('te_garage:notify', xTarget.source, 'key_received', 'success')
end)

-----------------------------------------------------------------------
-- /removekey – take away another player's key.
-- Requirement: you must have a key yourself AND the target key must exist.
-- For convenience every key holder may remove keys – that simplifies e.g.
-- the case where the owner is offline and a faction member wants to clean
-- up. If you want it stricter: check 'isOwner' here.
-----------------------------------------------------------------------
RegisterNetEvent('te_garage:keys:remove', function(netId, targetSrc)
    local src = source
    local xPlayer = TE.getPlayer(src)
    local xTarget = TE.getPlayer(tonumber(targetSrc) or 0)
    if not xPlayer or not xTarget then
        return TriggerClientEvent('te_garage:notify', src, 'no_target', 'error')
    end

    local veh = getVehicleByNetId(netId)
    if not veh then
        return TriggerClientEvent('te_garage:notify', src, 'no_vehicle', 'error')
    end

    local current = getKeysState(veh)
    local myKeys = Keys.PlayerKeyIds(xPlayer.identifier, xPlayer.job and xPlayer.job.name)
    if not Keys.TableHasAny(current, myKeys) then
        return TriggerClientEvent('te_garage:notify', src, 'no_key', 'error')
    end

    local removeId = Keys.PersonalId(xTarget.identifier)
    if not current[removeId] then
        return TriggerClientEvent('te_garage:notify', src, 'target_no_key', 'info')
    end

    -- Owner protection: if the target is the owner according to the DB, his
    -- personal key cannot be removed – otherwise the owner gets locked out.
    -- We read the owner by plate.
    --
    -- Fleet vehicles have no personal owner: there access hangs on the job
    -- key ('job:police'), which /removekey cannot touch at all (removeId is
    -- always a 'char:' key). So the protection only applies to private
    -- vehicles.
    -- Trim both sides: GTA pads plates to eight characters at the front too
    -- (" D54SD  "). Trimming only the back makes the query below find
    -- nothing, and the owner protection does not apply.
    -- The tracked plate first: the plate text can be changed by the client
    -- that owns the entity.
    local plate = (GaragePlateOfEntity(veh) or GetVehicleNumberPlateText(veh) or '')
        :gsub('^%s+', ''):gsub('%s+$', '')
    MySQL.single(VehicleDb.sql('SELECT owner FROM {vehicles} WHERE plate = ?'), { plate }, function(row)
        if row and not Garage.JobFromOwner(row.owner) then
            if row.owner == xTarget.identifier then
                return TriggerClientEvent('te_garage:notify', src, 'cant_remove_owner', 'error')
            end
        end

        -- Read the key state again AFTER the query, do not keep using the
        -- copy from above. There is a DB round trip in between, and whoever
        -- got a key in that time would vanish again when writing back the
        -- old snapshot.
        local fresh = getKeysState(veh)
        if not fresh[removeId] then
            return TriggerClientEvent('te_garage:notify', src, 'target_no_key', 'info')
        end

        local nextKeys = {}
        for k, v in pairs(fresh) do
            if k ~= removeId then nextKeys[k] = v end
        end
        setKeysState(veh, nextKeys)

        TriggerClientEvent('te_garage:notify', src, 'key_removed', 'success')
        TriggerClientEvent('te_garage:notify', xTarget.source, 'key_revoked', 'info')
    end)
end)

-----------------------------------------------------------------------
-- Exports: for other resources that want to give/remove keys.
-- Example: a tuner shop automatically gives the buyer a key after purchase.
-----------------------------------------------------------------------
local function exportGiveKey(netId, identifier)
    local veh = getVehicleByNetId(netId)
    if not veh or not identifier then return false end
    local cur = getKeysState(veh)
    local nextKeys = {}
    for k, v in pairs(cur) do nextKeys[k] = v end
    nextKeys[Keys.PersonalId(identifier)] = true
    setKeysState(veh, nextKeys)
    return true
end

local function exportRemoveKey(netId, identifier)
    local veh = getVehicleByNetId(netId)
    if not veh or not identifier then return false end
    local cur = getKeysState(veh)
    local removeId = Keys.PersonalId(identifier)
    if not cur[removeId] then return false end
    local nextKeys = {}
    for k, v in pairs(cur) do
        if k ~= removeId then nextKeys[k] = v end
    end
    setKeysState(veh, nextKeys)
    return true
end

local function exportHasKey(netId, identifier, jobName)
    local veh = getVehicleByNetId(netId)
    if not veh then return false end
    return Keys.TableHasAny(getKeysState(veh), Keys.PlayerKeyIds(identifier, jobName))
end

exports('GiveVehicleKey',   exportGiveKey)
exports('RemoveVehicleKey', exportRemoveKey)
exports('HasVehicleKey',    exportHasKey)

-----------------------------------------------------------------------
-- The same three, but by PLATE.
--
-- Why they are needed: foreign scripts know a vehicle by plate, not by
-- netId. A sales contract, for example, knows "WLT123 changes owner" and
-- has no entity at hand.
--
-- And the plate on the world vehicle ITSELF does not help: GTA assigns a
-- random one on spawn through 'CreateVehicleServerSetter', the real one is
-- only set by the client with the properties (the full reasoning is in
-- server/spawn.lua). A world pass with a text comparison finds nothing or
-- the wrong vehicle depending on timing.
--
-- Only our own bookkeeping is reliable:
--
--   ActiveVehicles[plate] = { entity, netId, src }
--
-- It is set on take-out and cleared on despawn. A vehicle that is not in
-- it was not put into the world by this resource - then there is no key to
-- give here either, and 'false' is the right answer. The caller can still
-- go through the netId.
--
-- Needed e.g. for a vehicle sales contract script (okokContract calls
-- 'giveKeys(source, plate, model)' in its open 'sv_utils.lua'): without a
-- plate based interface the buyer got no key.
--
-- NOT to be confused with 'keys:apiGive': that is the path for a PLAYER who
-- fetches a key for himself, and it deliberately rejects vehicles from the
-- vehicle table. These exports are the server path - whoever can call them
-- is already trusted.
-----------------------------------------------------------------------
local function netIdForPlate(plate)
    if type(plate) ~= 'string' then return nil end

    local key = plate:gsub('^%s+', ''):gsub('%s+$', '')
    if key == '' then return nil end

    local rec = ActiveVehicles[key]

    -- Lower case happens: the vehicle table can hold plates in lower case,
    -- and a contract passes on what is in its row.
    if not rec then
        for tracked, entry in pairs(ActiveVehicles) do
            if tracked:lower() == key:lower() then rec = entry; break end
        end
    end

    return rec and rec.netId or nil
end

exports('GiveVehicleKeyByPlate', function(plate, identifier)
    local netId = netIdForPlate(plate)
    if not netId then return false end

    return exportGiveKey(netId, identifier)
end)

exports('RemoveVehicleKeyByPlate', function(plate, identifier)
    local netId = netIdForPlate(plate)
    if not netId then return false end

    return exportRemoveKey(netId, identifier)
end)

exports('HasVehicleKeyByPlate', function(plate, identifier, jobName)
    local netId = netIdForPlate(plate)
    if not netId then return false end

    return exportHasKey(netId, identifier, jobName)
end)

-----------------------------------------------------------------------
-- Securing vehicles of foreign scripts
--
-- A vehicle without key state counts as "not ours" for us and is
-- deliberately left alone by the engine block – otherwise every rental,
-- job or admin vehicle would be blocked. Whoever wants to secure his spawned
-- vehicle registers it here.
--
-- The following exports work with the player's server id instead of the
-- identifier, because that is the value a script has at hand when spawning
-- anyway:
--
--   exports['te_garage']:SecureVehicle(netId, owner)
--       Put under key protection. `owner` as in the vehicle table:
--       'char1:abc' (personal) or 'job:police' (whole faction).
--       Without owner the vehicle is secured but keyless – then nobody gets
--       in.
--
--   exports['te_garage']:GiveKey(src, netId)      player gets a key
--   exports['te_garage']:GiveJobKey(netId, job)   whole faction
--   exports['te_garage']:RemoveJobKey(netId, job) take it away again
--   exports['te_garage']:RemoveKey(src, netId)    remove key
--   exports['te_garage']:HasKey(src, netId)       check
--
-- On the client the same calls are more convenient through the entity
-- (client/api.lua): GiveKeys(vehicle), RemoveKeys(vehicle), HasKeys(vehicle).
-----------------------------------------------------------------------

--- Brings a vehicle into the managed state without losing existing
--- keys.
local function ensureManaged(veh)
    if isManaged(veh) then return end
    setKeysState(veh, {})
    -- Secured vehicles start unlocked; the owner can lock them.
    setLockedState(veh, false)
end

exports('SecureVehicle', function(netId, owner)
    local veh = getVehicleByNetId(netId)
    if not veh then return false end

    local wasManaged = isManaged(veh)
    ensureManaged(veh)
    -- A server script secures it now: no more keys through the client export.
    foreignByServer[veh] = nil

    if type(owner) ~= 'string' or owner == '' then return true end

    -- On a second call only add: overwriting would throw away all keys
    -- given out already.
    local next = {}
    if wasManaged then
        for k, v in pairs(getKeysState(veh)) do next[k] = v end
    end
    for id in pairs(Keys.InitialForOwner(owner)) do next[id] = true end
    setKeysState(veh, next)
    return true
end)

exports('GiveKey', function(src, netId)
    local xPlayer = TE.getPlayer(tonumber(src) or 0)
    local veh     = getVehicleByNetId(netId)
    if not xPlayer or not veh then return false end

    -- This turns a so far unsecured vehicle into a managed one too –
    -- that is exactly the point of the call.
    ensureManaged(veh)
    return exportGiveKey(netId, xPlayer.identifier)
end)

exports('GiveJobKey', function(netId, jobName)
    local veh = getVehicleByNetId(netId)
    if not veh or type(jobName) ~= 'string' or jobName == '' then return false end

    ensureManaged(veh)
    local next = {}
    for k, v in pairs(getKeysState(veh)) do next[k] = v end
    next[Keys.JobId(jobName)] = true
    setKeysState(veh, next)
    return true
end)

exports('RemoveJobKey', function(netId, jobName)
    local veh = getVehicleByNetId(netId)
    if not veh or type(jobName) ~= 'string' or jobName == '' then return false end

    local next = getKeysState(veh)
    local id = Keys.JobId(jobName)
    if not next[id] then return false end
    next[id] = nil
    setKeysState(veh, next)
    return true
end)

--- The vehicle with this plate in the world: { netId, takenOutBy } or nil. Our own record
--- decides; the plate text, which the client owning the entity can change, only counts for
--- vehicles we did not bring out, and only when it is not there twice.
exports('FindVehicleByPlate', function(plate)
    if type(plate) ~= 'string' then return nil end
    local wanted = plate:gsub('^%s+', ''):gsub('%s+$', ''):lower()
    if wanted == '' then return nil end

    local _, rec = GarageFindActive(wanted)
    if rec and DoesEntityExist(rec.entity) then return { netId = rec.netId, takenOutBy = rec.src } end

    local found
    for _, veh in ipairs(GetAllVehicles()) do
        if not GarageIsTrackedEntity(veh)
            and (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', ''):lower() == wanted
        then
            if found then return nil end
            found = veh
        end
    end
    return found and { netId = NetworkGetNetworkIdFromEntity(found) } or nil
end)

exports('PlateForNetId', function(netId) return GaragePlateForNetId(netId) end)

exports('RemoveKey', function(src, netId)
    local xPlayer = TE.getPlayer(tonumber(src) or 0)
    if not xPlayer then return false end
    return exportRemoveKey(netId, xPlayer.identifier)
end)

exports('HasKey', function(src, netId)
    local xPlayer = TE.getPlayer(tonumber(src) or 0)
    if not xPlayer then return false end
    return exportHasKey(netId, xPlayer.identifier, xPlayer.job and xPlayer.job.name)
end)

-----------------------------------------------------------------------
-- Counterpart to the client exports (client/api.lua). The state bag is set
-- exclusively here, otherwise every client could write itself a key.
-----------------------------------------------------------------------
RegisterNetEvent('te_garage:keys:apiGive', function(netId)
    local src     = source
    local xPlayer = TE.getPlayer(src)
    local veh     = getVehicleByNetId(netId)
    if not xPlayer or not veh then return end

    -- This event can be triggered by ANY client through client/api.lua.
    -- Without the three checks below it would be an open endpoint: a loop
    -- over all netIds would give the sender a key for every vehicle on the
    -- server – private cars, fleet, impound.
    --
    -- 1. The player must stand next to it. Prevents trying netIds across
    --    the map.
    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > API_KEY_MAX_DIST then return end

    -- 2. Cap against flood calls.
    if not takeBudget(apiGiveBudget, src, API_GIVE_MAX, API_GIVE_WINDOW_MS) then
        Garage.Logger.Warn(('%s (%s) over budget on keys:apiGive'):format(
            GetPlayerName(src) or '?', tostring(src)))
        return
    end

    -- 3. And the decisive one: only for vehicles nobody looks after yet.
    --
    -- The documented purpose of the export is "a foreign resource puts a
    -- vehicle into the world (job, rental, shop) and secures it" - such
    -- vehicles are not in the vehicle table and carry no keys yet. Private
    -- cars, fleet and impound are in the table; vehicles a server script
    -- secured (te_carsteal targets, te_transport vans) already carry keys.
    -- Nobody issues himself a key for either. A vehicle secured through
    -- this export earlier stays open for more keys: that is the second
    -- occupant of a job vehicle who wants his own.
    --
    -- The entity is checked before the plate: whoever owns the entity can
    -- change the plate text the server sees.
    local myKeys = Keys.PlayerKeyIds(xPlayer.identifier, xPlayer.job and xPlayer.job.name)
    local state = {
        tracked  = GarageIsTrackedEntity(veh),
        managed  = isManaged(veh),
        foreign  = foreignByServer[veh] == true,
        holdsKey = Keys.TableHasAny(getKeysState(veh), myKeys),
    }
    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then return end
    if not state.tracked and GarageFindActive(plate) then state.tracked = true end

    local function refuse(decision)
        Garage.Logger.Warn(('%s (%s) asked keys:apiGive for [%s], refused (%s)')
            :format(GetPlayerName(src) or '?', tostring(src), plate, decision))
    end

    local early = GarageChecks.apiGive(state)
    if early ~= 'give' then
        if early ~= 'has_key' then refuse(early) end
        return
    end

    MySQL.scalar(VehicleDb.sql('SELECT 1 FROM {vehicles} WHERE plate = ?'), { plate }, function(exists)
        state.inDb = exists ~= nil
        local decision = GarageChecks.apiGive(state)
        if decision ~= 'give' then
            if decision ~= 'has_key' then refuse(decision) end
            return
        end

        -- The entity may be gone in the meantime.
        local latest = getVehicleByNetId(netId)
        if not latest or latest ~= veh then return end

        ensureManaged(latest)
        foreignByServer[latest] = true
        Entity(latest).state:set('garageForeign', true, true)
        exportGiveKey(netId, xPlayer.identifier)
    end)
end)

RegisterNetEvent('te_garage:keys:apiRemove', function(netId)
    local src     = source
    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return end
    exportRemoveKey(netId, xPlayer.identifier)
end)

-----------------------------------------------------------------------
-- LOCK TOGGLE
--
-- The lock status is held as a second state bag "locked" on the vehicle,
-- server authoritative like the keys. The client only sends "I want to
-- toggle", the server checks the key and sets the value.
--
-- Meaning in the game (SetVehicleDoorsLocked):
--   1 = unlocked, 2 = locked (a player cannot get in, but those sitting
--       inside can get out – that is what we want).
-----------------------------------------------------------------------
RegisterNetEvent('te_garage:keys:toggleLock', function(netId)
    local src = source
    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return end

    local veh = getVehicleByNetId(netId)
    if not veh then
        return TriggerClientEvent('te_garage:notify', src, 'no_vehicle', 'error')
    end

    -- Ignore unmanaged vehicles (no keys state = no garage)
    if not isManaged(veh) then
        return TriggerClientEvent('te_garage:notify', src, 'unmanaged_vehicle', 'error')
    end

    local myKeys = Keys.PlayerKeyIds(xPlayer.identifier, xPlayer.job and xPlayer.job.name)
    if not Keys.TableHasAny(getKeysState(veh), myKeys) then
        return TriggerClientEvent('te_garage:notify', src, 'no_key', 'error')
    end

    -- Cap like for the alarm: the effect below goes to ALL. The 500 ms
    -- cooldown in the client (toggleLockNearest) does not help here – the
    -- ToggleLock export from client/api.lua bypasses it, and a manipulated
    -- client does anyway.
    if not takeBudget(lockBudget, src, LOCK_MAX, LOCK_WINDOW_MS) then
        Garage.Logger.Warn(('%s (%s) over budget on keys:toggleLock'):format(
            GetPlayerName(src) or '?', tostring(src)))
        return
    end

    local nextLocked = not (lockedCopy[veh] == true)
    setLockedState(veh, nextLocked)

    -- Who, which vehicle, which state - and WHO runs the vehicle on the
    -- network. The owner is the client whose lock state wins; without it
    -- "locked, but still open" (or the other way round) cannot be traced.
    local owner = NetworkGetEntityOwner(veh)
    Garage.Logger.Debug(('%s (%s) %s [%s] | netId=%s | owner=%s (%s)')
        :format(GetPlayerName(src) or '?', tostring(src),
                nextLocked and 'locked' or 'unlocked',
                GaragePlateForNetId(netId) or (GetVehicleNumberPlateText(veh) or '?'),
                tostring(netId),
                (owner and owner > 0) and (GetPlayerName(owner) or '?') or '-',
                tostring(owner)))

    -- The client should play animation + sound + indicators
    TriggerClientEvent('te_garage:keys:lockEffect', -1, netId, nextLocked, true)
end)

-----------------------------------------------------------------------
-- LOCK STATE SYNC
--
-- The counterpart to 'setLockedState': a value set on the server can get
-- lost too - if the owner changes while the call is on its way, or if the
-- vehicle is taken over in another routing bucket by a client that brings
-- its own old state. E.g. entering and leaving an interior that switches
-- the bucket, after which nobody gets in any more.
--
-- Every few seconds go over the vehicles WE put into the world
-- (ActiveVehicles), and only correct where the state on the vehicle
-- differs from the state bag. The state bag is the target, like in the
-- client.
--
-- Works together with the verification in client/keys.lua: both pull to
-- the same value from the same state bag, neither works against the other.
-- As there, only 1 and 2 are touched; 3 and 4 are set by another script on
-- purpose. 0 ("no lock") counts as unlocked.
-----------------------------------------------------------------------
--
-- LOCKING ONLY AFTER A GRACE PERIOD. Unlocking is corrected at once -
-- otherwise the owner cannot get in. A vehicle that is
-- locked by state bag but open on the vehicle is often intended though:
-- te_mechanic unlocks customer vehicles on the client for the duration of
-- a work step, because GTA otherwise holds the hoods shut
-- (client/work/steps.lua), and locks them again afterwards. Locking in the
-- middle of the work would hold the flap. So only once the difference has
-- lasted longer than Config.LockRelockGraceMs (60 s).
local LOCK_SYNC_MS         = Config.LockSyncMs or 5000
local LOCK_RELOCK_GRACE_MS = Config.LockRelockGraceMs or 60000

-- Entity -> since when it is locked by state bag but open on the vehicle.
local openSince = {}

-- netId -> { entity, bis }: freshly cracked vehicles from dmn_carsteal that
-- should stay open (see further down). They run in the same sync.
local carstealOpen = {}

local function syncLock(veh, targetStatus, who)
    local owner = NetworkGetEntityOwner(veh)
    -- Without an owner the server holds the RPC back; it is synced as soon
    -- as there is one.
    if not owner or owner <= 0 then return false end

    local actual = GetVehicleDoorLockStatus(veh)
    if actual == 0 then actual = 1 end
    if actual ~= 1 and actual ~= 2 then openSince[veh] = nil; return false end
    if actual == targetStatus then openSince[veh] = nil; return false end

    if targetStatus == 2 then
        local now = GetGameTimer()
        local since = openSince[veh]
        if not since then
            openSince[veh] = now
            return false
        end
        if now - since < LOCK_RELOCK_GRACE_MS then return false end
    end
    openSince[veh] = nil

    SetVehicleDoorsLocked(veh, targetStatus)

    Garage.Logger.Debug(('Lock state synced on the server | %s | netId=%s | actual=%d target=%d | owner=%s (%s)')
        :format(who, tostring(NetworkGetNetworkIdFromEntity(veh)), actual, targetStatus,
                GetPlayerName(owner) or '?', tostring(owner)))
    return true
end

CreateThread(function()
    while true do
        Wait(LOCK_SYNC_MS)

        for plate, rec in pairs(ActiveVehicles) do
            local veh = rec.entity
            if veh and DoesEntityExist(veh) then
                local st = Entity(veh).state
                if type(st.keys) == 'table' and st.locked ~= nil then
                    syncLock(veh, st.locked == true and 2 or 1, '[' .. plate .. ']')
                end
            end
        end

        local now = GetGameTimer()
        for netId, open in pairs(carstealOpen) do
            if now > open.bis or not DoesEntityExist(open.entity)
                or NetworkGetEntityFromNetworkId(netId) ~= open.entity then
                carstealOpen[netId] = nil
            else
                syncLock(open.entity, 1, 'dmn_carsteal')
            end
        end

        -- Clear markers of vehicles that no longer exist.
        for veh in pairs(openSince) do
            if not DoesEntityExist(veh) then openSince[veh] = nil end
        end
    end
end)

-----------------------------------------------------------------------
-- TRANSITION: unlock car thefts from dmn_carsteal
--
-- dmn_carsteal (encrypted) sends 'dmn_carsteal:client:cracked' (netId)
-- after cracking ONLY to the thief, whose client unlocks with
-- 'SetVehicleDoorsLocked(veh, 1)' - locally. Every other client set 2
-- itself when streaming in through the 'carstealData' handler. If one of
-- them is network owner, the 2 wins again and the thief stands in front of
-- a locked car.
--
-- So te_garage listens to the same event in the client (client/keys.lua)
-- and reports the vehicle here. It is unlocked on the server so it applies
-- to everyone, and the sync above keeps it open for a while.
--
-- Hard-wired, but without 'dependencies': if dmn_carsteal is not running
-- or the event has another name in its version, nothing ever arrives here.
--
-- We check what the server can see itself: the vehicle carries the state
-- bag 'carstealData' (set by dmn_carsteal on spawn, replicated) and the
-- player stands at most 6 m away - the same limit dmn_carsteal gives its
-- cracking minigame. Whether the job was really cracked only dmn_carsteal
-- knows; in the worst case a manipulated client opens a job vehicle it
-- stands next to.
local CARSTEAL_MAX_DIST    = 6.0
local CARSTEAL_OPEN_MS     = 15 * 60 * 1000
local CARSTEAL_MAX         = 3
local CARSTEAL_WINDOW_MS   = 10000
local carstealBudget = {}

AddEventHandler('playerDropped', function()
    carstealBudget[source] = nil
end)

RegisterNetEvent('te_garage:carsteal:cracked', function(netId)
    local src = source
    netId = tonumber(netId)
    if not netId then return end

    if not takeBudget(carstealBudget, src, CARSTEAL_MAX, CARSTEAL_WINDOW_MS) then return end

    local veh = getVehicleByNetId(netId)
    if not veh then return end

    local who = ('%s (%s) | netId=%s'):format(GetPlayerName(src) or '?', tostring(src), tostring(netId))

    if type(Entity(veh).state.carstealData) ~= 'table' then
        Garage.Logger.Debug(('dmn_carsteal unlock refused, no carstealData - %s'):format(who))
        return
    end

    -- The bag can be written by the vehicle's network owner. A dmn_carsteal
    -- target is never one of ours, so a vehicle with keys or from our
    -- take-out is not opened this way.
    if isManaged(veh) or GarageIsTrackedEntity(veh) then
        Garage.Logger.Warn(('dmn_carsteal unlock refused for a vehicle with keys - %s'):format(who))
        return
    end

    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    local distance = #(GetEntityCoords(ped) - GetEntityCoords(veh))
    if distance > CARSTEAL_MAX_DIST then
        Garage.Logger.Debug(('dmn_carsteal unlock refused, %.1f m away - %s'):format(distance, who))
        return
    end

    SetVehicleDoorsLocked(veh, 1)
    carstealOpen[netId] = { entity = veh, bis = GetGameTimer() + CARSTEAL_OPEN_MS }

    local owner = NetworkGetEntityOwner(veh)
    Garage.Logger.Debug(('dmn_carsteal: cracked, unlocked on the server [%s] - %s | owner=%s (%s)')
        :format(tostring(Entity(veh).state.carstealData.plate or GetVehicleNumberPlateText(veh) or '?'),
                who, (owner and owner > 0) and (GetPlayerName(owner) or '?') or '-', tostring(owner)))
end)

-----------------------------------------------------------------------

-----------------------------------------------------------------------
-- CRACKING – server side
--
-- Two stages with a shared check:
--   'door'    -> unlocks the doors (player stands outside)
--   'hotwire' -> gives a key (player sits at the wheel)
--
-- The server decides everything that matters: distance, seat, item, state,
-- cooldown. The client only reports whether the minigame was passed – so
-- every attempt costs an item and has a cooldown.
-----------------------------------------------------------------------

-- src -> { door = timer, hotwire = timer }
local crackCooldown = {}

-- src -> { netId=, stage=, expires= }
--
-- The minigame itself runs entirely on the client (see client/keys.lua,
-- runMinigame) – the server cannot recompute its result. Without this
-- cross-check a manipulated client would not even have to start the
-- minigame: a directly fired 'crackFinish' with success=true would give a
-- key immediately and as often as wanted, as long as distance/seat/item
-- fit, because the cooldown is only set in 'crackPrepare'. This token at
-- least makes it: one attempt per 'crackPrepare' call, and thus bound to
-- the cooldown.
local pendingCrack = {}

-- Generous, but limited: enough for every configured minigame (tries=3/4)
-- plus the loading time of the animation, but prevents a token held open
-- for long.
local CRACK_TOKEN_TTL_MS = 30000
local CRACK_MIN_MS = 1500

local function stageConfig(stage)
    local cfg = Config.Lockpick or {}
    if not cfg.enabled then return nil end
    return cfg[stage]
end

local function itemCount(src, item)
    if not item or item == '' then return 1 end

    return tonumber(exports.te_bridge:getItemCount(src, item)) or 0
end

--- true when nothing is to be used up or the piece is really gone
local function removeItem(src, item)
    if not item or item == '' then return true end

    return exports.te_bridge:removeItem(src, item, 1) == true
end

--- Full check. Runs before the minigame AND again after it.
local function crackChecks(src, netId, stage)
    local cfg = stageConfig(stage)
    if not cfg then return nil, nil, 'lockpick_disabled' end

    local veh = getVehicleByNetId(netId)
    if not veh then return nil, nil, 'no_vehicle' end

    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return nil, nil, 'no_vehicle' end

    -- Only vehicles managed by us
    if not isManaged(veh) then return nil, nil, 'unmanaged_vehicle' end

    -- Whoever has a key does not need to crack anything
    local myKeys = Keys.PlayerKeyIds(xPlayer.identifier, xPlayer.job and xPlayer.job.name)
    if Keys.TableHasAny(getKeysState(veh), myKeys) then return nil, nil, 'lockpick_has_key' end

    local ped = GetPlayerPed(src)
    if not ped or ped == 0 then return nil, nil, 'no_vehicle' end

    if stage == 'door' then
        -- From outside, and only on locked vehicles
        if GetVehiclePedIsIn(ped, false) ~= 0 then return nil, nil, 'lockpick_get_out' end
        if lockedCopy[veh] ~= true then return nil, nil, 'lockpick_already_open' end
        -- +1 m tolerance over the ox_target distance, so a step during the
        -- minigame does not abort right away.
        if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > (cfg.maxDistance or 2.5) + 1.0 then
            return nil, nil, 'lockpick_too_far'
        end
    else
        -- Hotwiring: only from the driver's seat
        if GetVehiclePedIsIn(ped, false) ~= veh then return nil, nil, 'hotwire_not_inside' end
        if GetPedInVehicleSeat(veh, -1) ~= ped then return nil, nil, 'hotwire_not_driver' end
    end

    if itemCount(src, cfg.item) < 1 then return nil, nil, 'lockpick_no_item' end

    return veh, cfg, nil
end

--- Who, on what, which stage - for the log lines below.
---
--- Cracking logs attempt and result, so a report like "sometimes you cannot
--- get into the vehicle after cracking" can be traced in the logs.
local function crackWho(src, veh, stage)
    local plate = veh and (GetVehicleNumberPlateText(veh) or '')
        :gsub('^%s+', ''):gsub('%s+$', '') or '?'

    return ('%s (%s), %s on [%s]'):format(
        GetPlayerName(src) or '?', tostring(src), stage, plate)
end

TE.callback.registerCb('te_garage:keys:crackPrepare', function(source, cb, netId, stage)
    if stage ~= 'door' and stage ~= 'hotwire' then
        return cb({ ok = false, reason = 'bad_input' })
    end

    local veh, cfg, reason = crackChecks(source, netId, stage)
    if not veh then
        -- Refused, with reason. This is the line for "I click it and nothing
        -- happens": the reason is here, the player only sees the message.
        Garage.Logger.Debug('Crack attempt refused - %s: %s',
            crackWho(source, getVehicleByNetId(netId), tostring(stage)),
            tostring(reason))
        return cb({ ok = false, reason = reason })
    end

    local cd = crackCooldown[source] or {}
    local last = cd[stage]
    if last and (GetGameTimer() - last) < (cfg.cooldownMs or 10000) then
        return cb({ ok = false, reason = 'lockpick_cooldown' })
    end

    -- Set the cooldown right away, not only on the result: otherwise you
    -- could abort the attempt and restart it as often as you like.
    cd[stage] = GetGameTimer()
    crackCooldown[source] = cd

    -- Token for exactly this one attempt. 'crackFinish' requires it with a
    -- matching netId+stage, otherwise no reward gets through.
    pendingCrack[source] = { netId = netId, stage = stage, started = GetGameTimer(),
                             expires = GetGameTimer() + CRACK_TOKEN_TTL_MS }

    Garage.Logger.Debug('Crack attempt started - %s', crackWho(source, veh, stage))

    cb({ ok = true })
end)

-----------------------------------------------------------------------
-- Alarm: the client reports the trigger, we distribute it to everyone.
-- Must go through the server, otherwise only the thief himself hears it.
-----------------------------------------------------------------------
local function hasAlarm(veh)
    local cfg = (Config.Lockpick or {}).alarm
    if not cfg or not cfg.enabled then return false end

    local plate = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')
    return joaat(plate) % 100 < (cfg.chance or 50)
end

RegisterNetEvent('te_garage:keys:alarm', function(netId, stage)
    local src = source
    local veh = getVehicleByNetId(netId)
    if not veh then return end

    -- Only for vehicles we manage – and only if the player really stands
    -- next to it.
    if not isManaged(veh) then return end

    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > 10.0 then return end

    -- Cap, because this goes to ALL: without it a single client multiplies
    -- every call by the player count and creates an extra alarm thread on
    -- every receiver.
    if not takeBudget(alarmBudget, src, ALARM_MAX, ALARM_WINDOW_MS) then
        Garage.Logger.Warn(('%s (%s) over budget on keys:alarm'):format(
            GetPlayerName(src) or '?', tostring(src)))
        return
    end

    local who = crackWho(src, veh, tostring(stage))
    if not hasAlarm(veh) then
        Garage.Logger.Debug('No alarm system - %s', who)
        return
    end

    Garage.Logger.Debug('Alarm triggered - %s', who)
    TriggerClientEvent('te_garage:keys:alarmEffect', -1, netId)
end)

RegisterNetEvent('te_garage:keys:crackFinish', function(netId, stage, success)
    local src = source
    if stage ~= 'door' and stage ~= 'hotwire' then return end

    -- Without a matching, fresh token from 'crackPrepare' no result is
    -- used – whatever 'success' claims. It is used up by one attempt, so a
    -- second 'crackFinish' on the same 'crackPrepare' goes nowhere too.
    local pending = pendingCrack[src]
    pendingCrack[src] = nil
    if not pending or pending.netId ~= netId or pending.stage ~= stage
        or GetGameTimer() > pending.expires then
        return TriggerClientEvent('te_garage:notify', src, 'lockpick_failed', 'error')
    end

    local veh, cfg, reason = crackChecks(src, netId, stage)
    if not veh then
        return TriggerClientEvent('te_garage:notify', src, reason, 'error')
    end

    -- A result faster than any minigame can be played was not played.
    if not GarageChecks.crackInTime(pending.started, GetGameTimer(), cfg.minMs or CRACK_MIN_MS) then
        Garage.Logger.Warn('Cracking result too early, refused - %s', crackWho(src, veh, stage))
        return TriggerClientEvent('te_garage:notify', src, 'lockpick_failed', 'error')
    end

    local consume = cfg.consume or 'success'
    -- the item may have left the inventory during the minigame
    if (consume == 'always' or (consume == 'success' and success == true)) and not removeItem(src, cfg.item) then
        return TriggerClientEvent('te_garage:notify', src, 'lockpick_failed', 'error')
    end

    if success ~= true then
        Garage.Logger.Debug('Cracking failed - %s', crackWho(src, veh, stage))
        return TriggerClientEvent('te_garage:notify', src, 'lockpick_failed', 'error')
    end

    if stage == 'door' then
        -- Unlock: the state bag handler on all clients then sets
        -- SetVehicleDoorsLocked, so ALL doors are open.
        setLockedState(veh, false)
        TriggerClientEvent('te_garage:keys:lockEffect', -1, netId, false)
        TriggerClientEvent('te_garage:notify', src, 'lockpick_success', 'success')

        -- From here the server is done. Whether the thief REALLY gets in is
        -- decided by his client - and every other one nearby, since the door
        -- lock state is client local. The cross-check is done by
        -- 'client/keys.lua', which reports it as a lock state correction.
        Garage.Logger.Debug('Cracking succeeded, unlocked - %s',
            crackWho(src, veh, stage))
    else
        -- Hotwired: personal key, so the engine block goes away.
        local xPlayer = TE.getPlayer(src)
        if not xPlayer then return end

        local nextKeys = {}
        for k, v in pairs(getKeysState(veh)) do nextKeys[k] = v end
        nextKeys[Keys.PersonalId(xPlayer.identifier)] = true
        setKeysState(veh, nextKeys)

        Garage.Logger.Debug('Hotwiring succeeded, personal key given - %s',
            crackWho(src, veh, stage))

        TriggerClientEvent('te_garage:notify', src, 'hotwire_success', 'success')
    end
end)

AddEventHandler('playerDropped', function()
    crackCooldown[source] = nil
    pendingCrack[source] = nil
end)
