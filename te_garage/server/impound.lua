-- Impound with reason, duration and release mechanism.
--
-- Data flow:
--   1. /impound on the client → modal opens
--   2. Officer picks reason + duration (or permanent), confirms
--   3. Client: te_garage:impound event with { plate, reason, days, hours,
--      minutes, permanent, fee }
--   4. Server: stored = 2 in the vehicle table + insert an impound_records row
--
-- Release paths:
--   A) Normal player picks up from the impound garage:
--      - record.released = 1, or
--      - record.permanent = 0 AND record.release_at <= NOW()
--   B) Officer releases a permanently impounded car:
--      - set record.released = 1
--      - the player can then pick it up in the impound garage

--- Truth value of a TINYINT(1) column.
---
--- oxmysql casts columns when reading: the same typeCast that turns DATETIME
--- into a millisecond number (see loadImpoundRecord further down) returns
--- TINYINT(1) as a real boolean instead of 1/0. A plain comparison against 1
--- then treats `true` as "not set" – that is how the release by the police
--- failed: `released` arrived as true, isReleasable still said no and the
--- owner could not get his car. So accept both forms, like
--- Garage.AceAllowed does.
local function isTrue(v)
    return v == 1 or v == true or v == '1'
end

local function nowSql() return os.date('!%Y-%m-%d %H:%M:%S') end

-- Plates te_garage is impounding right now. stored = 2 is written before the record, so for a moment the vehicle
-- looks like one another script impounded; the record-less release must not take it in that window.
local impounding = {}
local IMPOUNDING_MS = 30000

local function markImpounding(plate)
    impounding[plate] = GetGameTimer()
end

local function isImpounding(plate)
    local since = impounding[plate]
    if not since then return false end
    if GetGameTimer() - since > IMPOUNDING_MS then
        impounding[plate] = nil
        return false
    end
    return true
end

--- Makes a DATETIME value read from the DB writable again.
---
--- Needed because oxmysql returns DATETIME as string OR as millisecond number
--- depending on the version (the same pitfall is described at
--- legacyReleaseAt further down). Writing a number back into a DATETIME
--- column unchanged gives garbage.
local function sqlDateTime(v)
    if v == nil then return nil end
    if type(v) == 'number' then
        return os.date('!%Y-%m-%d %H:%M:%S', math.floor(v / 1000))
    end
    if type(v) ~= 'string' or v == '' then return nil end

    -- "2026-08-01T18:30:00.000Z" -> "2026-08-01 18:30:00"
    local y, mo, d, h, mi, s = v:match('^(%d%d%d%d)-(%d%d)-(%d%d)[T ](%d%d):(%d%d):(%d%d)')
    if y then return ('%s-%s-%s %s:%s:%s'):format(y, mo, d, h, mi, s) end
    return nil
end

--- Writes an impound record.
---
--- Column list and placeholders are built together, because several values
--- may be missing: `release_at` is empty for "permanent", `fee` for the
--- default rate, `garage_id` may not exist depending on the schema state.
---
--- The reason for this: a Lua table cannot hold nil. If the parameter list
--- has a nil in fourth place, the table ends there – all following values
--- shift one column to the left. That is how the impound lot once ended up
--- in the `fee` column.
---
--- Omitted columns get their default value (NULL), and since a whole row is
--- always written here, that is exactly right.
local function writeImpoundRecord(verb, f, cb)
    local cols, marks, params = {}, {}, {}

    local function add(col, value)
        if value == nil then return end
        cols[#cols + 1]   = col
        marks[#marks + 1] = '?'
        params[#params + 1] = value
    end

    add('plate', f.plate)
    add('reason', f.reason)
    add('impounded_by', f.impoundedBy)
    add('impounded_at', f.impoundedAt or nowSql())
    add('release_at', f.releaseAt)
    add('permanent', f.permanent and 1 or 0)
    add('fee', f.fee)
    if Garage.HasImpoundColumn('garage_id') then add('garage_id', f.garageId) end

    -- Freshly impounded always means "not released".
    cols[#cols + 1]   = 'released'
    marks[#marks + 1] = '0'

    MySQL.query(('%s INTO impound_records (%s) VALUES (%s)')
        :format(verb, table.concat(cols, ', '), table.concat(marks, ', ')), params, cb)
end

-- The column `garage_id` (which lot the vehicle was sent to) is added at
-- start (server/schema.lua). Records from before have NULL there and stay
-- deliberately collectable in every impound instead of suddenly showing up
-- nowhere.
local function tsAddSeconds(seconds)
    return os.date('!%Y-%m-%d %H:%M:%S', os.time() + seconds)
end

--- Which lot does a vehicle of this type go to?
---
--- `wanted` is the requested choice (the officer picks it in the modal,
--- preset with the nearest). It is still checked: kind and type must fit,
--- otherwise the vehicle would stand in a lot where nobody can pick it up.
---
--- If the choice does not fit or is missing, the first matching lot applies
--- instead of a refusal – an impounded vehicle must never end up nowhere.
---
--- Own function, because there are two callers: the net event for the
--- police and the export `ImpoundVehicle` for other resources. The same
--- choice written twice drifts apart sooner or later, and then police
--- impounds and system impounds land in different lots.
---
--- @return string|nil lot id, or nil if there is none for this type
local function impoundTargetLot(vehType, wanted)
    local selected = wanted and Config.Garages[wanted]
    if selected and selected.kind == 'impound' and Garage.TypeMatches(vehType, selected.type) then
        return wanted
    end

    for id, g in pairs(Config.Garages) do
        if g.kind == 'impound' and Garage.TypeMatches(vehType, g.type) then return id end
    end

    Garage.Logger.Warn(("Impound refused: no kind='impound' with type='%s' in config/garages.lua")
        :format(tostring(vehType)))
    return nil
end

--- Duration from the three fields of the modal in seconds.
--- Returns nil + reason if the input is no good.
local function durationSeconds(payload)
    local function part(v)
        local n = tonumber(v)
        if not n or n < 0 then return nil end
        return math.floor(n)
    end

    local d, h, m = part(payload.days), part(payload.hours), part(payload.minutes)
    if not d or not h or not m then return nil, 'bad_duration' end

    local total = d * 86400 + h * 3600 + m * 60
    if total <= 0 then return nil, 'duration_zero' end

    local maxSeconds = (Config.ImpoundMaxDays or 365) * 86400
    if total > maxSeconds then return nil, 'duration_too_long' end

    return total, nil
end

-----------------------------------------------------------------------
-- IMPOUND (police) – with modal data
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:impoundDefaultFee', function(source, cb, vehType)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or not Permissions.CanImpound(xPlayer.job) or type(vehType) ~= 'string' or #vehType > 32 then
        return cb(nil)
    end
    cb(Garage.ImpoundFee(nil, vehType))
end)

RegisterNetEvent('te_garage:impound', function(payload)
    local src     = source
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or type(payload) ~= 'table' then return end

    if not Permissions.CanImpound(xPlayer.job) then
        return TriggerClientEvent('te_garage:notify', src, 'no_permission', 'error')
    end

    local plate     = payload.plate
    local reason    = type(payload.reason) == 'string' and payload.reason:gsub('^%s+', ''):gsub('%s+$', '') or ''
    local permanent = payload.permanent == true

    -- Fee optional: empty/invalid = nil = on release garage.impound.<type> from te_economy applies.
    -- Clamped server side to an integer >= 0, so a manipulated client cannot
    -- abuse removeMoney() with a negative fee.
    local fee = tonumber(payload.fee)
    if fee ~= nil then
        fee = math.max(0, math.floor(fee))
    end

    if type(plate) ~= 'string' or plate == '' then
        return TriggerClientEvent('te_garage:notify', src, 'not_found', 'error')
    end
    plate = plate:gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then
        return TriggerClientEvent('te_garage:notify', src, 'not_found', 'error')
    end
    if #reason < (Config.ImpoundReasonMinLen or 5) then
        return TriggerClientEvent('te_garage:notify', src, 'reason_too_short', 'error')
    end

    -- The vehicle must really stand in front of the officer.
    --
    -- The plate alone must not be enough: otherwise an officer (grade 0 is
    -- enough with Config.ImpoundJobs) could impound any vehicle whose plate
    -- he knows – even one stored safely in a private garage for days. Plates
    -- are trivial to get.
    --
    -- So we check three things: the entity exists, its plate matches the
    -- reported one, and the officer stands next to it.
    local veh = NetworkGetEntityFromNetworkId(tonumber(payload.netId) or 0)
    if not veh or veh == 0 or not DoesEntityExist(veh) then
        return TriggerClientEvent('te_garage:notify', src, 'no_vehicle', 'error')
    end

    -- The tracking decides before the plate text, which the client owning
    -- the entity can change.
    local bound, why = GaragePlateBound(veh, plate)
    if not bound then
        Garage.Logger.Warn(('Impound refused (%s): %s (%s) sent plate [%s] for netId %s')
            :format(why, GetPlayerName(src) or '?', tostring(src), plate, tostring(payload.netId)))
        return TriggerClientEvent('te_garage:notify', src, 'no_vehicle', 'error')
    end

    local ped = GetPlayerPed(src)
    if ped == 0 then return end
    if #(GetEntityCoords(ped) - GetEntityCoords(veh)) > (Config.ImpoundMaxDistance or 15.0) then
        return TriggerClientEvent('te_garage:notify', src, 'too_far', 'error')
    end

    -- Duration from days/hours/minutes. "Permanent" overrides it.
    local releaseAt = nil
    if not permanent then
        local seconds, durErr = durationSeconds(payload)
        if not seconds then
            return TriggerClientEvent('te_garage:notify', src, durErr, 'error')
        end
        releaseAt = tsAddSeconds(seconds)
    end

    reason = reason:sub(1, 255)

    -- Which lot does the vehicle go to? See impoundTargetLot above.
    MySQL.scalar(VehicleDb.sql('SELECT type FROM {vehicles} WHERE plate = ?'), { plate }, function(vehType)
        if not vehType then
            return TriggerClientEvent('te_garage:notify', src, 'already_impounded_or_missing', 'error')
        end

        local target = impoundTargetLot(vehType, payload.garageId)
        if not target then
            return TriggerClientEvent('te_garage:notify', src, 'no_impound_for_type', 'error')
        end

        -- Atomic: set stored=2 only if not impounded already
        markImpounding(plate)
        MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {stored} = 2 WHERE plate = ? AND {stored} <> 2'),
            { plate }, function(affected)
            if affected == 0 then
                return TriggerClientEvent('te_garage:notify', src, 'already_impounded_or_missing', 'error')
            end

            -- REPLACE, so the old data is overwritten after impounding again
            -- (the vehicle was in the impound before and out again).
            writeImpoundRecord('REPLACE', {
                plate       = plate,
                reason      = reason,
                impoundedBy = xPlayer.identifier,
                releaseAt   = releaseAt,
                permanent   = permanent,
                fee         = fee,
                garageId    = target,
            })

            TriggerClientEvent('te_garage:notify', src, 'impounded', 'success')

            -- Active entity in the world? Delete cleanly (tracking + NetId fallback).
            Garage.DeleteWorldVehicle(plate, payload.netId)
            Garage.StockChanged()
        end)
    end)
end)

-----------------------------------------------------------------------
-- EXPORT: impound by another resource
-----------------------------------------------------------------------
--- Puts a vehicle into the impound without an officer on site.
---
--- Built for te_mechanic: a towing job nobody accepted in time should put
--- the vehicle into the impound instead of leaving the player with a broken
--- down car. There is no officer, no entity in range and no player who
--- triggers it — the clock does.
---
--- So NOT through 'te_garage:impound': the net event requires a resolvable
--- netId, a matching plate on the vehicle and an initiator within
--- Config.ImpoundMaxDistance. These three checks are exactly right for an
--- officer and impossible for a system call. This export follows the same
--- internal steps instead:
---
---   determine lot -> stored = 2 (atomic) -> record -> remove entity
---
--- Difference to the event in the UPDATE: here `stored = 0`, there
--- `stored <> 2`. A towing job always refers to a vehicle standing outside.
--- If it were already in a garage (stored = 1), the job would be outdated,
--- and pulling it into the impound anyway would be wrong.
---
--- `impounded_by` gets a system marker instead of an identifier, so the
--- impound management does not show an empty officer. The marker carries the
--- name of the calling resource, not a fixed one — otherwise this file would
--- have to know every resource that uses the export.
---
--- Runs synchronously through oxmysql await and therefore needs a thread on
--- the caller's side. Outside a thread `.await` throws — which looks like a
--- `false` to the caller if it calls in a pcall (as te_mechanic does through
--- `Safe.Export`).
---
--- @param plate string plate; trimmed on both sides
--- @param reason string|nil reason for the record; empty = default text
--- @param fee number|nil release fee; nil = catalogue value garage.impound.<type>
--- @param garageId string|nil wanted lot; invalid or nil = first matching
--- @return boolean true if the vehicle is now in the impound
---
--- Deliberately WITHOUT a netId parameter: the entity is found by the pass at
--- the end, and a system call has none anyway.
exports('ImpoundVehicle', function(plate, reason, fee, garageId)
    if type(plate) ~= 'string' then return false end

    plate = plate:gsub('^%s+', ''):gsub('%s+$', '')
    if plate == '' then return false end

    local caller = GetInvokingResource() or GetCurrentResourceName()

    local text = type(reason) == 'string' and reason:gsub('^%s+', ''):gsub('%s+$', '') or ''
    if text == '' then text = L('reason_system') end
    text = text:sub(1, 255)

    -- Clamped server side like in the event: a negative fee would turn into
    -- a payout on release.
    local amount = tonumber(fee)
    if amount ~= nil then amount = math.max(0, math.floor(amount)) end

    local vehType = MySQL.scalar.await(VehicleDb.sql('SELECT type FROM {vehicles} WHERE plate = ?'), { plate })
    if not vehType then
        Garage.Log(('ImpoundVehicle(%s) from %s: no vehicle with this plate')
            :format(plate, caller))
        return false
    end

    local target = impoundTargetLot(vehType, garageId)
    if not target then return false end

    -- Atomic, and the only point where two simultaneous attempts can be
    -- separated: whoever turns the row from 0 to 2 has won.
    --
    -- This must come BEFORE the record, not after: only whoever won the
    -- status change may write to impound_records with REPLACE. The other way
    -- round a second call could overwrite the record of an already impounded
    -- vehicle – e.g. replace a 30-day police lock with "releasable now".
    markImpounding(plate)
    local affected = MySQL.update.await(
        VehicleDb.sql('UPDATE {vehicles} SET {stored} = 2 WHERE plate = ? AND {stored} = 0'), { plate })

    if not affected or affected == 0 then
        Garage.Log(('ImpoundVehicle(%s) from %s: vehicle is not outside (stored ~= 0)')
            :format(plate, caller))
        return false
    end

    -- Releasable immediately, at the default rate or the given fee. A lock
    -- period belongs to the police, not the towing service: whoever finds
    -- his car in the impound because no workshop was staffed at night should
    -- pay and drive on, not wait.
    --
    -- And CHECKED. A fire-and-forget here has a failure case without return:
    -- if the REPLACE does not happen, the vehicle is at stored = 2 without a
    -- record. Then loadImpoundRecord returns nil, isReleasable(nil) is false,
    -- and the owner never gets his car back.
    --
    -- The deadline is mandatory, not decoration: oxmysql does not call the
    -- callback at all on an error. Just waiting for it would hang exactly in
    -- the failure case.
    local written = promise.new()
    local settled = false

    writeImpoundRecord('REPLACE', {
        plate       = plate,
        reason      = text,
        impoundedBy = ('system:%s'):format(caller),
        releaseAt   = nowSql(),
        permanent   = false,
        fee         = amount,
        garageId    = target,
    }, function()
        if settled then return end
        settled = true
        written:resolve(true)
    end)

    CreateThread(function()
        Wait(10000)
        if settled then return end
        settled = true
        written:resolve(false)
    end)

    if not Citizen.Await(written) then
        -- Log line first, then the undo.
        --
        -- The other way round the operation vanishes without a trace if the
        -- rollback UPDATE throws: then the export aborts with an error that
        -- lands in a pcall at the caller (te_mechanic calls through
        -- Safe.Export), the line below never runs, and nobody learns that a
        -- vehicle was left at stored = 2 WITHOUT a record - exactly the state
        -- this place is meant to prevent. The trace matters more than the
        -- order.
        --
        -- Not awaited, like the rollback in server/spawn.lua: whether the
        -- UPDATE goes through no longer changes the answer.
        Garage.Logger.Error(('ImpoundVehicle(%s) from %s: record not written, rolling back the status change.')
            :format(plate, caller))

        -- No record: undo the status change. Better a vehicle that keeps
        -- standing around than one nobody can release any more.
        --
        -- 'AND stored = 2', so the rollback only undoes its own change and
        -- not a state someone else has set in the meantime.
        MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {stored} = 0 WHERE plate = ? AND {stored} = 2'), { plate })

        -- One remaining case stays deliberately: if the deadline expires and
        -- the REPLACE goes through a second later after all, there is a
        -- record for a vehicle with stored = 0. That is harmless -
        -- 'release_at' is now and 'permanent' 0, so isReleasable says yes,
        -- and it blocks neither taking out nor releasing. The next impound
        -- overwrites it with REPLACE.
        --
        -- Deleting it here would be wrong: if the REPLACE never goes through,
        -- the DELETE would hit an OLDER record we did not touch (legacy,
        -- GarageEnsureImpoundRecord) - and deleting that would be worse than
        -- an orphaned one.
        return false
    end

    -- Thorough, not only through our tracking: a broken-down vehicle can
    -- come from anywhere. The export does tracking AND the pass over
    -- GetAllVehicles.
    exports[GetCurrentResourceName()]:DeleteWorldVehicle(plate)
    Garage.StockChanged()

    Garage.Logger.Info(('ImpoundVehicle: %s from %s into lot %s (%s)')
        :format(plate, caller, target, text))

    return true
end)

-----------------------------------------------------------------------
-- Load IMPOUND RECORD data (for the UI display on pickup)
-----------------------------------------------------------------------
--- Loads an impound record.
---
--- `time_up` is computed by the database, not by us. Reason: DATETIME
--- arrives as string OR millisecond number depending on the oxmysql
--- version. A comparison in Lua ("release_at <= nowSql()") only worked in
--- the string case and would have crashed with "attempt to compare number
--- with string" for a number – right when releasing.
---
--- UTC_TIMESTAMP() matches what we write (os.date('!...')).
local function loadImpoundRecord(plate, cb)
    MySQL.single([[
        SELECT *,
               (release_at IS NOT NULL AND release_at <= UTC_TIMESTAMP()) AS time_up
        FROM impound_records
        WHERE plate = ?
    ]], { plate }, cb)
end

-- Is the car released for pickup by the player?
local function isReleasable(rec)
    if not rec then return false end
    if isTrue(rec.released) then return true end
    if isTrue(rec.permanent) then return false end
    -- time_up comes from the query above (0/1 or false/true depending on the driver)
    return isTrue(rec.time_up)
end

-- The release fee comes out of cash, else out of the bank account. What was taken goes back where it came from.
local paidFrom = {}   -- plate -> 'cash' | 'bank', from the charge until the release is through

local function bankOf(xPlayer)
    local account = xPlayer.getAccount and xPlayer.getAccount('bank')
    return account and tonumber(account.money) or 0
end

local function canPayFee(xPlayer, fee)
    return xPlayer.getMoney() >= fee or bankOf(xPlayer) >= fee
end

local function takeFee(xPlayer, plate, fee)
    if xPlayer.removeMoney(fee) == true then return 'cash' end
    -- The reason is what the account statement of a bank script shows for this booking.
    if bankOf(xPlayer) >= fee and xPlayer.removeAccountMoney('bank', fee, L('booking_impound_fee', plate)) == true then return 'bank' end
    return nil
end

local function giveFee(xPlayer, plate, fee)
    local account = paidFrom[plate]
    paidFrom[plate] = nil
    if account == 'bank' then xPlayer.addAccountMoney('bank', fee, L('booking_impound_refund', plate)) else xPlayer.addMoney(fee) end
end

-----------------------------------------------------------------------
-- IMPOUND RELEASE PRE-CHECK: the player picks up his car at an impound garage.
-- Conditions:
--   - player is the owner
--   - car is stored=2
--   - impound record allows release (time up OR released by an officer)
--   - the fee fits the account
-----------------------------------------------------------------------
--- May this player release the vehicle, and what does it cost?
---
--- READ ONLY. Charging here and deleting the record while the vehicle is
--- only created in the following 'te_garage:spawnRequest' had two holes:
---
---   * If the spawn failed (bad_slot, already_active, connection loss,
---     player closes the UI), the money was gone AND the record deleted –
---     but `stored` stayed 2. On the next attempt loadImpoundRecord returns
---     nil, isReleasable(nil) is false, and the vehicle was unreachable
---     forever.
---   * Two calls in the same tick both got through and charged twice.
---
--- So charging only happens once the status change 2 -> 0 is won
--- (server/spawn.lua). It is atomic and thus the only point where two
--- simultaneous attempts can be separated.
---
--- cb(result) with { ok, reason, fee, rec }.
function Garage.ImpoundReleaseCheck(xPlayer, garageId, plate, row, cb)
    local garage = Garage.Get(garageId)
    if not xPlayer or not garage or garage.kind ~= 'impound' then
        return cb({ ok = false, reason = 'no_access' })
    end
    if not row then return cb({ ok = false, reason = 'not_found' }) end
    if not Garage.OwnsVehicle(xPlayer, row) then
        return cb({ ok = false, reason = 'not_owner' })
    end
    if row.stored ~= 2 then
        return cb({ ok = false, reason = 'not_impounded' })
    end
    if not Garage.TypeMatches(row.type, garage.type) then
        return cb({ ok = false, reason = 'wrong_type' })
    end

    loadImpoundRecord(plate, function(rec)
        -- The vehicle stands in exactly one lot. Records without a mapping
        -- (legacy, adopted from an old system) stay collectable everywhere.
        if rec and rec.garage_id and rec.garage_id ~= garageId then
            return cb({ ok = false, reason = 'wrong_impound' })
        end

        -- No record: another script impounded it (QBCore/Qbox state 2), or a record was deleted by hand. Nothing
        -- says how long it is locked, so it is released at once, but never for free: the old script's amount
        -- (`depotprice`) or the default rate. A vehicle te_garage impounded always has a record, so this is no
        -- way around its deadline or a permanent impound.
        if not rec then
            if isImpounding(plate) then
                return cb({ ok = false, reason = 'not_yet_releasable' })
            end
            local fee = Garage.ImpoundFee(GarageHome.legacyFee(row), row.type)
            if fee == nil then
                return cb({ ok = false, reason = 'fee_unavailable' })
            end
            if not canPayFee(xPlayer, fee) then
                return cb({ ok = false, reason = 'no_money', need = fee })
            end
            return cb({ ok = true, fee = fee, rec = nil })
        end

        if not isReleasable(rec) then
            if rec and isTrue(rec.permanent) then
                return cb({ ok = false, reason = 'permanent_not_released' })
            end
            return cb({ ok = false, reason = 'not_yet_releasable', release_at = rec and rec.release_at })
        end

        -- The fee set by the officer wins (0 = free is valid too), otherwise
        -- the default fee applies. The same calculation as in the list
        -- (server/main.lua), so the amount in the UI and the charge later
        -- never drift apart.
        local fee = Garage.ImpoundFee(rec.fee, row.type)
        if fee == nil then
            return cb({ ok = false, reason = 'fee_unavailable' })
        end
        if not canPayFee(xPlayer, fee) then
            return cb({ ok = false, reason = 'no_money', need = fee })
        end

        cb({ ok = true, fee = fee, rec = rec })
    end)
end

--- Charges and removes the record. Only call once the status change
--- 2 -> 0 is won.
---
--- The fee is taken first: between the check and here the player may have
--- spent the money, and a release that charges afterwards would then be free.
--- The DELETE checks affectedRows: it is the second safeguard against two
--- simultaneous releases. Only whoever really removed the row pays; the others
--- get the fee back.
--- cb(ok, charged, reason) — `charged` says whether money was really taken.
---
--- The deadline is mandatory: oxmysql does not call the callback at all on
--- an SQL error. Without it the whole release would hang on a single
--- DELETE – the callback of 'te_garage:spawnRequest' would never answer,
--- leaving a vehicle with stored = 0 without an entity in the world: in no
--- garage list and no impound lot, so gone for the owner. The same safeguard
--- as in the ImpoundVehicle export and the fleet creation.
function Garage.ImpoundReleaseCommit(xPlayer, plate, fee, recordless, cb)
    local paid = false
    if fee > 0 then
        local account = takeFee(xPlayer, plate, fee)
        if not account then return cb(false, false, 'no_money') end
        paid = true
        paidFrom[plate] = account
    end

    local done    = promise.new()
    local settled = false

    local function settleOnce(ok, charged)
        if settled then return end
        settled = true
        done:resolve({ ok = ok, charged = charged })
    end

    MySQL.update('DELETE FROM impound_records WHERE plate = ?', { plate }, function(affected)
        -- A record that vanished between check and charge (an officer released the vehicle meanwhile): let it
        -- through, the status change above is what counts, but do not charge. A vehicle that never had a record
        -- pays the fee the check computed for it. An answer after the deadline changes nothing: the deadline
        -- already refunded and aborted.
        local answer = GarageChecks.releaseAnswer(paid, settled, affected, recordless)
        if answer.ignore then return end
        -- Settle before paying back: addMoney may yield, and the deadline
        -- must not find the fee still open meanwhile.
        settleOnce(true, answer.charged)
        if answer.refund then giveFee(xPlayer, plate, fee) end
    end)

    CreateThread(function()
        Wait(10000)
        local refund = GarageChecks.releaseDeadline(paid, settled)
        settleOnce(false, false)
        if refund then giveFee(xPlayer, plate, fee) end
    end)

    CreateThread(function()
        local res = Citizen.Await(done)
        if not res.ok then
            Garage.Logger.Error(('Impound release: DELETE without answer | plate=[%s] – aborting.')
                :format(tostring(plate)))
        end
        cb(res.ok, res.charged)
    end)
end

--- Undo if the spawn fails after charging after all.
--- server/spawn.lua resets `stored` itself; here record and money come
--- back.
function Garage.ImpoundReleaseUndo(xPlayer, plate, fee, rec)
    if fee and fee > 0 and xPlayer then
        giveFee(xPlayer, plate, fee)
    end
    if not rec then return end

    writeImpoundRecord('REPLACE', {
        plate       = plate,
        reason      = rec.reason,
        impoundedBy = rec.impounded_by,
        -- Both time values through sqlDateTime: when read they arrive as
        -- string or millisecond number depending on the oxmysql version, and
        -- a number does not belong unchanged in a DATETIME column.
        impoundedAt = sqlDateTime(rec.impounded_at),
        releaseAt   = sqlDateTime(rec.release_at),
        permanent   = isTrue(rec.permanent),
        fee         = rec.fee,
        garageId    = rec.garage_id,
    }, function()
        -- writeImpoundRecord always writes released as 0 – right for a
        -- freshly impounded vehicle, wrong when rolling back.
        --
        -- If the record was released by an officer (released = 1), that must
        -- be kept. Otherwise a permanently impounded vehicle would be "not
        -- released" again after a failed spawn – and the player would need
        -- an officer again, although he was just about to pay.
        if isTrue(rec.released) then
            -- No nil in the parameter list.
            --
            -- If `released_by` is NULL or sqlDateTime returns nil for
            -- `released_at` (legacy, hand edit), exactly the gap the comment
            -- on writeImpoundRecord warns about would appear: a Lua table
            -- ends at the first nil, the following values shift one column to
            -- the left, and the query aborts. Since it is fire-and-forget,
            -- nobody would notice – the vehicle would silently be "not
            -- released" again.
            --
            -- COALESCE simply leaves the column as it is in that case.
            MySQL.update([[
                UPDATE impound_records
                SET released = 1,
                    released_by = COALESCE(NULLIF(?, ''), released_by),
                    released_at = COALESCE(NULLIF(?, ''), released_at)
                WHERE plate = ?
            ]], { rec.released_by or '', sqlDateTime(rec.released_at) or '', plate })
        end
    end)

    Garage.Logger.Warn(('Impound release rolled back | plate=[%s] | fee=%s refunded')
        :format(tostring(plate), tostring(fee)))
end

-----------------------------------------------------------------------
-- Preview for the UI. Changes nothing – the actual release runs entirely
-- in server/spawn.lua.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:impoundReleasePrepare', function(source, cb, garageId, plate)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(plate) ~= 'string' or plate == '' then
        return cb({ ok = false, reason = 'no_access' })
    end

    -- The same columns as the release in server/spawn.lua, so the fee shown here is the fee charged there.
    MySQL.single(VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE plate = ?'):format(Garage.VehicleColumns())),
        { plate }, function(row)
        Garage.ImpoundReleaseCheck(xPlayer, garageId, plate, row, function(res)
            -- `rec` is the whole record from SELECT * and contains among
            -- others `impounded_by` and `released_by` – the identifiers of the
            -- officers involved. It belongs in the server flow
            -- (server/spawn.lua needs it for rolling back), but not on the
            -- client.
            --
            -- The same restriction as for 'te_garage:impoundStatus': the UI
            -- needs fee and deadline, not the personal details.
            cb({
                ok         = res.ok,
                reason     = res.reason,
                fee        = res.fee,
                need       = res.need,
                release_at = res.release_at,
            })
        end)
    end)
end)

-----------------------------------------------------------------------
-- OFFICER: list of all impounded vehicles (menu "impound management")
--
-- Paged instead of all at once: on a running server several hundred
-- vehicles quickly stand in the impound. Pushing the whole list through
-- the NUI on every open makes the menu sluggish, and the officer never
-- scrolls through 300 entries anyway – he looks for a specific one.
--
-- So the search runs in the DB too and not in the UI: a search in the
-- browser could only filter what is on the current page.
-----------------------------------------------------------------------

--- LIKE pattern from a search input.
--- % and _ are wildcards in LIKE: without escaping the input "%" would
--- simply match everything and "_" any character.
local function likePattern(term)
    return '%' .. term:gsub('[%%_\\]', '\\%0') .. '%'
end

TE.callback.registerCb('te_garage:impoundAdminList', function(source, cb, garageId, opts)
    local xPlayer = TE.getPlayer(source)
    local garage  = Garage.Get(garageId)

    if not xPlayer or not garage or garage.kind ~= 'impound' then
        return cb({ ok = false, vehicles = {} })
    end
    -- Own permission: the management sees the whole stock, which is more
    -- than impounding needs.
    if not Permissions.CanManageImpound(xPlayer.job) then
        return cb({ ok = false, vehicles = {} })
    end

    opts = type(opts) == 'table' and opts or {}

    local pageSize = math.floor(tonumber(Config.ImpoundAdminPageSize) or 25)
    pageSize = math.max(5, math.min(100, pageSize))

    local page = math.floor(tonumber(opts.page) or 1)
    if page < 1 then page = 1 end

    local search = type(opts.search) == 'string' and opts.search or ''
    search = search:gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 64)

    -- Build WHERE once, the count and page queries share it. Otherwise hit
    -- count and page content drift apart on a change.
    -- 'vehicle' is ESX's default type and counts as car garage
    -- (see Garage.TypeCondition).
    local typeCond, typeParams = Garage.TypeCondition(garage.type, 'v')

    local where  = { 'v.{stored} = 2', typeCond }
    local params = {}
    for _, p in ipairs(typeParams) do params[#params+1] = p end

    if search ~= '' then
        local like = likePattern(search)

        -- Plate and nickname are always in the table. Searching by model only
        -- works if the server has a name column: the vehicle JSON usually
        -- only holds the joaat hash, which the server cannot translate back
        -- into "sultan".
        local fields = { 'v.plate', 'v.nickname' }
        for _, col in ipairs(Garage.ModelNameColumns()) do
            fields[#fields+1] = 'v.' .. col
        end

        local ors = {}
        for _, f in ipairs(fields) do
            ors[#ors+1] = ('%s LIKE ?'):format(f)
            params[#params+1] = like
        end
        where[#where+1] = '(' .. table.concat(ors, ' OR ') .. ')'
    end

    local whereSql = table.concat(where, ' AND ')

    -- Only request additional name columns if they exist.
    local extraCols = ''
    for _, col in ipairs(Garage.ModelNameColumns()) do
        extraCols = extraCols .. (', v.%s'):format(col)
    end

    MySQL.scalar(VehicleDb.sql(([[
        SELECT COUNT(*)
        FROM {vehicles} v
        INNER JOIN impound_records r ON r.plate = v.plate
        WHERE %s
    ]]):format(whereSql)), params, function(total)

        total = tonumber(total) or 0
        local pages = math.max(1, math.ceil(total / pageSize))
        if page > pages then page = pages end
        local offset = (page - 1) * pageSize

        -- LIMIT/OFFSET deliberately formatted into the query instead of as
        -- parameters: both values are already clamped to integers in a fixed
        -- range here (no injection path), and placeholders in LIMIT are not
        -- supported by every driver version.
        MySQL.query(VehicleDb.sql(([[
            SELECT v.plate, v.{props} AS vehicle, v.type, v.nickname, v.owner%s,
                   r.reason, r.impounded_by, r.impounded_at,
                   r.release_at, r.permanent, r.released, r.fee,
                   %s,
                   TIMESTAMPDIFF(SECOND, UTC_TIMESTAMP(), r.release_at) AS seconds_left
            FROM {vehicles} v
            INNER JOIN impound_records r ON r.plate = v.plate
            WHERE %s
            ORDER BY r.impounded_at DESC, v.plate
            LIMIT %d OFFSET %d
        ]]):format(
            extraCols,
            Garage.ImpoundColumn('garage_id', 'impound_garage_id'),
            whereSql, pageSize, offset
        )), params, function(rows)
            -- Make the location readable: the garage definitions are in the
            -- shared script, so the server knows the labels itself.
            for _, row in ipairs(rows or {}) do
                local g = row.impound_garage_id and Config.Garages[row.impound_garage_id]
                row.impound_garage_label = g and g.label or nil
            end

            cb({
                ok       = true,
                vehicles = rows or {},
                total    = total,
                page     = page,
                pages    = pages,
                pageSize = pageSize,
                search   = search,
                -- Tells the UI whether the search field also finds model names.
                canSearchModel = #Garage.ModelNameColumns() > 0,
            })
        end)
    end)
end)

--- Makes sure an impounded vehicle has a record.
---
--- Needed when an officer parks a vehicle directly in the lot
--- (server/main.lua, te_garage:park). Without an entry isReleasable refuses
--- to hand it out and nobody could get the vehicle any more.
---
--- If one exists already – e.g. because the officer only took the same
--- vehicle out briefly – it stays untouched: reason, deadline and fee of the
--- original case still apply.
function GarageEnsureImpoundRecord(plate, garageId, officer)
    loadImpoundRecord(plate, function(rec)
        if rec then
            -- Only update the lot, in case it was moved to another one.
            if garageId and Garage.HasImpoundColumn('garage_id') then
                MySQL.update('UPDATE impound_records SET garage_id = ? WHERE plate = ?',
                    { garageId, plate })
            end
            return
        end

        -- Without a case there is no deadline either: releasable at once, at
        -- the default rate. Whoever wants a lock period uses /impound.
        writeImpoundRecord('INSERT IGNORE', {
            plate       = plate,
            reason      = L('reason_police_stored'),
            impoundedBy = officer,
            releaseAt   = nowSql(),
            permanent   = false,
            garageId    = garageId,
        })
    end)
end

-----------------------------------------------------------------------
-- OFFICER: take an impounded vehicle out of the lot
--
-- For working on the vehicle – searching the trunk, moving it, presenting
-- it. Deliberately different from the owner's release:
--
--   * no fee, no deadline, no ownership check
--   * the impound record STAYS. The vehicle is still impounded, it is just
--     outside right now. Whoever parks it again puts it back into the
--     impound (server/main.lua, te_garage:park).
--   * the officer gets a personal key, otherwise he would not get a metre.
--     Colleagues can get one through /givekey. The owner gets none, and
--     storing it anywhere but the impound is refused while the record
--     exists (server/main.lua).
--   * the officer must stand at the impound (Garage.AtGarage).
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:impoundCopUnpark', function(source, cb, garageId, plate, slotIndex, clientType)
    local xPlayer = TE.getPlayer(source)
    local garage  = Garage.Get(garageId)

    if not xPlayer or not garage or garage.kind ~= 'impound' then
        return cb({ ok = false, reason = 'no_access' })
    end
    if not Permissions.CanManageImpound(xPlayer.job) then
        return cb({ ok = false, reason = 'no_permission' })
    end
    if type(plate) ~= 'string' or plate == '' then
        return cb({ ok = false, reason = 'bad_input' })
    end
    slotIndex = tonumber(slotIndex)
    if not slotIndex or not garage.spawn or not garage.spawn[slotIndex] then
        return cb({ ok = false, reason = 'bad_slot' })
    end
    local ped = GetPlayerPed(source)
    if ped == 0 or not Garage.AtGarage(garageId, garage, GetEntityCoords(ped)) then
        return cb({ ok = false, reason = 'garage_too_far' })
    end
    if ActiveVehicles[plate] then
        return cb({ ok = false, reason = 'already_active' })
    end

    MySQL.single(VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE plate = ?'):format(Garage.VehicleColumns())),
        { plate }, function(row)

        if not row then return cb({ ok = false, reason = 'not_found' }) end
        if row.stored ~= 2 then return cb({ ok = false, reason = 'not_impounded' }) end
        if not Garage.TypeMatches(row.type, garage.type) then
            return cb({ ok = false, reason = 'wrong_type' })
        end

        loadImpoundRecord(plate, function(rec)
            -- Only take it out of the lot it actually stands in.
            if rec and rec.garage_id and rec.garage_id ~= garageId then
                return cb({ ok = false, reason = 'wrong_impound' })
            end

            MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET {stored} = 0 WHERE plate = ? AND {stored} = 2'),
                { plate }, function(affected)

                if affected == 0 then
                    return cb({ ok = false, reason = 'already_out' })
                end

                GarageSpawnStored({
                    row        = row,
                    garage     = garage,
                    garageId   = garageId,
                    slot       = garage.spawn[slotIndex],
                    src        = source,
                    fromStored = 2,
                    clientType = clientType,
                    -- The officer must be able to drive it, the owner must
                    -- not: the record stays, so the car is still impounded.
                    extraKeys  = { Keys.PersonalId(xPlayer.identifier) },
                    ownerKey   = false,
                }, function(res)
                    if res and res.ok then Garage.StockChanged() end
                    cb(res)
                end)
            end)
        end)
    end)
end)

-----------------------------------------------------------------------
-- OFFICER: release a permanently impounded car
-----------------------------------------------------------------------
RegisterNetEvent('te_garage:impoundReleaseByCop', function(plate)
    local src     = source
    local xPlayer = TE.getPlayer(src)
    if not xPlayer then return end
    -- Releasing is a management task, not patrol duty.
    if not Permissions.CanManageImpound(xPlayer.job) then
        return TriggerClientEvent('te_garage:notify', src, 'no_permission', 'error')
    end
    -- Type check: a `plate = nil` would go into a query with three
    -- placeholders as an empty parameter list and make oxmysql abort.
    if type(plate) ~= 'string' or plate == '' then return end

    MySQL.update([[
        UPDATE impound_records
        SET released = 1, released_by = ?, released_at = ?
        WHERE plate = ? AND released = 0
    ]], { xPlayer.identifier, nowSql(), plate }, function(affected)
        if affected == 0 then
            return TriggerClientEvent('te_garage:notify', src, 'already_released', 'info')
        end
        TriggerClientEvent('te_garage:notify', src, 'released_by_cop', 'success')
        Garage.StockChanged()
    end)
end)

-----------------------------------------------------------------------
-- ADOPTION FROM AN OLD GARAGE SYSTEM
--
-- jg-advancedgarages does not mark impounded vehicles through `stored`, but
-- through its own column `impound` (> 0 = impounded). For us they are
-- invisible that way: we only look for stored = 2. The vehicles are in no
-- garage and no impound – for the owner they are simply gone.
--
-- The lock period comes along: jg knows the same two cases as we do.
-- `impound_data` (JSON) holds `reason`, `retrieval_date` and
-- `retrieval_cost`, and `impound_retrievable = 0` means "the owner cannot
-- get it himself, an officer has to hand it out" – exactly our `permanent`.
-- We adopt that 1:1 instead of setting everything to "collect now": a
-- vehicle seized for 30 days should not be back in the yard right after the
-- move.
--
-- Flow:
--   1. Create an impound record per vehicle (without a record isReleasable
--      refuses to hand it out).
--   2. Set stored to 2.
--   3. Reset `impound` to 0. That is the only write to a foreign column, but
--      necessary: otherwise the adoption would apply on every server start
--      and seize a long released vehicle again.
--
-- Idempotent (INSERT IGNORE + the stored/impound conditions) and can be
-- switched off with Config.ImportLegacyImpound.
-----------------------------------------------------------------------

--- `retrieval_date` from the old record in our DATETIME format.
---
--- jg writes a JS date there: a millisecond number or an ISO string
--- depending on the version. Both forms must work here, otherwise the
--- deadline lands on "now" and the adoption gives away lock periods.
local function legacyReleaseAt(value)
    if type(value) == 'number' then
        return os.date('!%Y-%m-%d %H:%M:%S', math.floor(value / 1000))
    end
    if type(value) ~= 'string' or value == '' then return nil end

    -- "2026-08-01T18:30:00.000Z" -> "2026-08-01 18:30:00".
    -- Without a zone suffix we take the value as UTC – jg writes with
    -- toISOString(), which is always UTC.
    local y, mo, d, h, mi, s = value:match('^(%d%d%d%d)-(%d%d)-(%d%d)[T ](%d%d):(%d%d):(%d%d)')
    if y then
        return ('%s-%s-%s %s:%s:%s'):format(y, mo, d, h, mi, s)
    end

    local n = tonumber(value)
    if n then return os.date('!%Y-%m-%d %H:%M:%S', math.floor(n / 1000)) end
    return nil
end

Garage.OnColumnsReady(function()
    if Config.ImportLegacyImpound == false then return end
    if not Garage.HasColumn('impound') then return end

    CreateThread(function()
    -- Give the start priority: server/spawn.lua resets the vehicles that
    -- are out on startup. Both write broadly to the vehicle table, and run
    -- at the same time they deadlock each other. The adoption is in no
    -- hurry – it runs once and again on the next start if needed.
    Wait(8000)

    local hasRetrievable = Garage.HasColumn('impound_retrievable')
    local hasData        = Garage.HasColumn('impound_data')

    local cols = 'plate'
    if hasRetrievable then cols = cols .. ', impound_retrievable' end
    if hasData        then cols = cols .. ', impound_data' end

    MySQL.query(VehicleDb.sql(('SELECT %s FROM {vehicles} WHERE impound > 0 AND {stored} <> 2'):format(cols)),
        {}, function(rows)

        if not rows or #rows == 0 then return end

        -- Only when all records exist may stored be switched: a vehicle with
        -- stored = 2 without a record would be visible to its owner, but not
        -- releasable.
        --
        -- Two safeguards against the adoption getting stuck:
        --
        -- 1. The UPDATE depends on a JOIN on impound_records. So only what
        --    really has a record is switched – even if not all INSERTs went
        --    through. Before, the counter was the ONLY safeguard: if a single
        --    oxmysql callback never came (error, deadlock with the parallel
        --    reset in server/spawn.lua), `pending` never reached 0 and the
        --    vehicles stayed missing for their owners until the next start.
        -- 2. A timer triggers the completion itself if needed.
        local pending = #rows
        local finished = false

        local function complete()
            if finished then return end
            finished = true

            MySQL.update(VehicleDb.sql([[
                UPDATE {vehicles} v
                JOIN impound_records r ON r.plate = v.plate
                SET v.{stored} = 2
                WHERE v.impound > 0 AND v.{stored} <> 2
            ]]), {}, function(affected)

                if not affected or affected == 0 then return end
                MySQL.update(VehicleDb.sql('UPDATE {vehicles} SET impound = 0 WHERE impound > 0 AND {stored} = 2'), {})
                Garage.Logger.Info(('%d vehicles adopted into the impound from the old garage system.')
                    :format(affected))
            end)
        end

        local function afterInserts()
            pending = pending - 1
            if pending > 0 then return end
            complete()
        end

        CreateThread(function()
            Wait(60000)
            if finished then return end
            Garage.Logger.Warn(('Impound adoption: %d of %d records without answer – switching what has records.')
                :format(pending, #rows))
            complete()
        end)

        for _, row in ipairs(rows) do
            local data = {}
            if hasData and type(row.impound_data) == 'string' and row.impound_data ~= '' then
                local ok, decoded = pcall(json.decode, row.impound_data)
                if ok and type(decoded) == 'table' then data = decoded end
            end

            -- Only if the column is missing do we assume "collectable" –
            -- otherwise the stored value decides.
            local permanent = hasRetrievable and tonumber(row.impound_retrievable) == 0

            -- No date stored means "Available immediately" for jg.
            local releaseAt = nil
            if not permanent then
                releaseAt = legacyReleaseAt(data.retrieval_date) or nowSql()
            end

            -- Only adopt a real fee. A 0 means "nothing entered" in the old
            -- system, for us it would be an explicit "free" – hence NULL, so
            -- the default fee applies.
            local fee = tonumber(data.retrieval_cost)
            if fee and fee > 0 then fee = math.floor(fee) else fee = nil end

            local reason = type(data.reason) == 'string' and data.reason ~= ''
                and data.reason:sub(1, 255)
                or L('reason_legacy_import')

            writeImpoundRecord('INSERT IGNORE', {
                plate     = row.plate,
                reason    = reason,
                releaseAt = releaseAt,
                permanent = permanent,
                fee       = fee,
            }, afterInserts)
        end
    end)
    end)
end)

-----------------------------------------------------------------------
-- Convenience: gives officers a quick look at the impound status of a
-- plate without going to the garage (e.g. for radio traffic).
-- Optional, no UI part.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:impoundStatus', function(source, cb, plate)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or not Permissions.CanImpound(xPlayer.job) then
        return cb(nil)
    end
    if type(plate) ~= 'string' or plate == '' then return cb(nil) end

    loadImpoundRecord(plate, function(rec)
        if not rec then return cb(nil) end

        -- Do not hand out the whole record.
        --
        -- loadImpoundRecord does a SELECT * – it also contains `impounded_by`
        -- and `released_by`, the identifiers of the officers involved. The
        -- permission here is CanImpound (possibly grade 0), not
        -- CanManageImpound. The display needs reason, deadline and status;
        -- who entered it belongs in the management, not in the status query.
        cb({
            plate        = rec.plate,
            reason       = rec.reason,
            impounded_at = rec.impounded_at,
            release_at   = rec.release_at,
            permanent    = rec.permanent,
            released     = rec.released,
            fee          = rec.fee,
            garage_id    = rec.garage_id,
            time_up      = rec.time_up,
        })
    end)
end)
