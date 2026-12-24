Wear = {}

local METERS_PER_KM = 1000
local NEGLECT_REFERENCE_KM = 1000

local ELECTRIC = {}

for _, name in ipairs(Config.Wear.electricModels) do
    ELECTRIC[name] = true
    ELECTRIC[GetHashKey(name)] = true
end

local function intervalFor(part, vehicleClass, model)
    local base = Config.Wear.serviceParts[part].km
    local factor = Classes.wearFactor(vehicleClass)

    if model and ELECTRIC[model] then
        factor = factor * Config.Wear.electricFactor
    end

    return base * factor
end

function Wear.stateOf(percent)
    local states = Config.Wear.states

    if percent >= states.failed then return Const.WearState.FAILED end
    if percent >= states.critical then return Const.WearState.CRITICAL end
    if percent >= states.worn then return Const.WearState.WORN end
    return Const.WearState.OPTIMAL
end

-- Service parts wear with distance. Core parts do not - they suffer from
-- crashes and from service parts that were left worn for too long. That is what
-- makes a cheap oil change worth doing.
function Wear.recalculate(plate, vehicleClass, model)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    local wear = vehicle.wear or {}
    local km = vehicle.mileage / METERS_PER_KM

    for part in pairs(Config.Wear.serviceParts) do
        local since = km - (wear[part .. '_since'] or 0)
        local interval = intervalFor(part, vehicleClass, model)
        wear[part] = math.min(200.0, (since / interval) * 100)
    end

    local driven = math.max(0, km - (wear.neglect_km or km))

    for part, core in pairs(Config.Wear.neglectDamages) do
        local overdue = (wear[part] or 0) - 100
        if overdue > 0 then
            local damage = (overdue / 100) * Config.Wear.neglectDamagePerKm * (driven / NEGLECT_REFERENCE_KM)
            wear[core] = math.min(100.0, (wear[core] or 0) + damage)
        end
    end

    wear.neglect_km = km

    Db.saveWear(plate, wear)
    return wear
end

function Wear.reset(plate, parts)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return false end

    local wear = vehicle.wear or {}
    local km = vehicle.mileage / METERS_PER_KM

    for _, part in ipairs(type(parts) == 'table' and parts or { parts }) do
        wear[part] = 0.0
        wear[part .. '_since'] = km
    end

    Db.saveWear(plate, wear)

    -- The service book entry lives in server/order/steps.lua
    -- (Steps.logToServiceBook): there it is known which order and which
    -- workshop it belongs to - and that the illegal workshop enters nothing.
    -- Here it would be the same entry twice as soon as other services book.
    return true
end

--- Lowers a wear value only PROPORTIONALLY.
---
--- For services billed per piece ('perUnit'): whoever changes one of four
--- tyres has renewed a quarter of the set, not the whole.
---
--- Without this distinction "change tyre" (one tyre from storage) would be
--- worth as much as "renew tyres" (four tyres): 'Wear.reset' knows no piece
--- count and sets to 0. A player who shoots out one tyre would get the set
--- change at half the price and a quarter of the material - and the
--- maintenance service would become unsellable.
---
--- '_since' stays untouched: the counter runs from the last COMPLETE change,
--- and a single tyre is none.
function Wear.reduce(plate, parts, share)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return false end

    local wear = vehicle.wear or {}
    local amount = (tonumber(share) or 0) * 100.0

    if amount <= 0 then return false end

    for _, part in ipairs(type(parts) == 'table' and parts or { parts }) do
        wear[part] = math.max(0.0, (tonumber(wear[part]) or 0.0) - amount)
    end

    Db.saveWear(plate, wear)
    return true
end

function Wear.repairCore(plate, part)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return false end

    local wear = vehicle.wear or {}
    wear[part] = 0.0
    Db.saveWear(plate, wear)
    return true
end

--- Resets the paint damage.
---
--- Own function and not Wear.reset: paint is no wear part by distance, there
--- is no '_since' for it, and Wear.reset would create one.
function Wear.resetPaint(plate)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return false end

    local wear = vehicle.wear or {}
    wear.paint = 0.0

    Db.saveWear(plate, wear)
    return true
end

function Wear.dueFor(vehicle)
    if not vehicle then return {} end

    local due = {}

    for part, config in pairs(Config.Wear.serviceParts) do
        local percent = (vehicle.wear or {})[part] or 0
        if percent >= Config.Wear.states.worn then
            due[#due + 1] = { part = part, label = config.label, percent = math.floor(percent) }
        end
    end

    return due
end

function Wear.dueParts(plate)
    return Wear.dueFor(Db.vehicle(plate))
end

TE.callback.registerCb('te_mechanic:vehicleWear', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb({ ok = false }) end

    -- Normalise at the entry: the caller may send an order plate
    -- (client/work/paperwork.lua). Without it 'decayWatch' would get two
    -- entries for the same vehicle.
    plate = Const.Plate(plate)
    if not plate then return cb({ ok = false }) end

    local vehicle = Db.vehicle(plate)
    if not vehicle then return cb({ ok = true, wear = nil }) end

    cb({
        ok = true,
        wear = vehicle.wear,
        mileage = vehicle.mileage,
        due = Wear.dueFor(vehicle),
        inspection = Config.Inspection.enabled and Inspection.status(vehicle) or nil,

        -- The self-repair state travels along.
        --
        -- Not as a separate call: this is the one server call on entering,
        -- and driving behaviour and the dashboard display
        -- (client/vehicle/condition.lua) already hang on it. Through it the
        -- speed limit and a due relapse come back to the client - also after
        -- reconnect, restart and despawn.
        --
        -- 'deliver' only if the asker sits in the vehicle: only then does his
        -- client actually apply a due relapse. If someone asks from outside
        -- (papers, client/work/paperwork.lua), it stays open.
        selfrepair = Wear.selfRepairState(plate, vehicle, Permissions.sitsIn(source, plate)),
    })
end)

-- The panel has no access to Config, so the labels and the state travel with
-- the numbers instead of the part ids alone.
local function conditionOf(vehicle, parts)
    local wear = vehicle.wear or {}
    local report = {}

    for part, config in pairs(parts) do
        local percent = wear[part] or 0

        report[#report + 1] = {
            part = part,
            label = config.label,
            percent = math.min(100, math.floor(percent)),
            state = Wear.stateOf(percent),
        }
    end

    table.sort(report, function(a, b) return a.percent > b.percent end)
    return report
end

TE.callback.registerCb('te_mechanic:serviceBook', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb({ ok = false }) end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer or not xPlayer.job or not Config.Workshops[xPlayer.job.name] then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local vehicle = Db.vehicle(plate)
    if not vehicle then return cb({ ok = false, reason = 'general.vehicle_not_found' }) end

    cb({
        ok = true,
        plate = plate,
        mileage = vehicle.mileage,
        mileageGap = (vehicle.wear or {}).mileage_gap,
        service = conditionOf(vehicle, Config.Wear.serviceParts),
        core = conditionOf(vehicle, Config.Wear.coreParts),
        log = vehicle.service_log,
        inspection = Config.Inspection.enabled and Inspection.status(vehicle) or nil,
        due = Wear.dueFor(vehicle),
        -- Wax and sealant belong where everything else about the car is shown,
        -- not in a menu of their own.
        protection = Config.Protection.enabled and Protection.status(plate) or nil,
    })
end)

-- Deformation data is large, comes from the client and ends up permanently in
-- the database. Without throttling, a proximity check and a hard limit any
-- client could write any number of dents into any vehicle.
local lastDeformation = {}
local DEFORMATION_INTERVAL = 10000
local MAX_SAMPLES = 40

AddEventHandler('playerDropped', function()
    lastDeformation[source] = nil
end)

--- Really counts the entries of a table - also when it arrives as a JSON
--- object instead of an array, where '#' always returns 0.
local function countEntries(value)
    if type(value) ~= 'table' then return 0 end

    local count = 0
    for _ in pairs(value) do count = count + 1 end
    return count
end

RegisterNetEvent('te_mechanic:saveDeformation', function(plate, samples)
    if type(plate) ~= 'string' or type(samples) ~= 'table' then return end

    -- '#samples' is 0 when the table arrives as a JSON object - a plain
    -- '#' limit would not apply at all.
    if countEntries(samples) > MAX_SAMPLES then return end

    local src = source
    local now = GetGameTimer()

    if lastDeformation[src] and now - lastDeformation[src] < DEFORMATION_INTERVAL then
        return
    end

    -- Only for a vehicle the sender actually stands at.
    if not Permissions.sitsIn(src, plate) and not Permissions.standsAt(src, plate, 20.0) then
        return
    end

    lastDeformation[src] = now

    local vehicle = Db.vehicle(plate)
    if not vehicle then return end

    local wear = vehicle.wear or {}
    wear.deformation = samples
    Db.saveWear(plate, wear)
end)

-- ── Self-repair ─────────────────────────────────────────────────────────
--
-- EVERYTHING decided about the self-repair is here. The client only says
-- that it wants to try; which tier applies, whether the vehicle is locked,
-- whether a kit is there and what the car withstands afterwards is answered
-- by the server. The client does not pick the tier, check the kit or book
-- it out itself.
--
-- THE MARKER lives in the vehicle table's 'wear' column under the key
-- 'selfrepair'. No new table, no new column: the column is JSON, belongs to
-- us, is read on every entry anyway and survives reconnect, despawn and
-- restart. It looks like this:
--
--   { kind, at, by, tier, engine, body, expires, decayed, locks }
--
--   kind     'selfrepair' or 'fallback' - WHO patched last
--   at       when it was patched (Unix time) - the reference date for the lock
--   by       who it was, for the log
--   tier     which tier (self-repair only)
--   engine   engine state BEFORE patching - the target of the relapse
--   body     the same for the body
--   expires  when the relapse is due (Unix time), nil = holds
--   decayed  relapse already reported
--   locks    whether a further SELF-REPAIR is locked
--
-- TWO USERS, ONE MARKER. The self-repair and the emergency fallback
-- (server/modules/fallback.lua) are two different things, but their
-- relapse is the same mechanism. A client thread would die on reconnect,
-- restart and despawn, and the makeshift values would stay forever.
--
-- They are told apart by 'kind': the message to the player, the log line,
-- the speed limit and the crash threshold depend on it.
--
-- The LOCK on the other hand does not depend on 'kind' but on 'locks'.
-- Only the self-repair sets it; the fallback is the safety net for the
-- night and would strand players with a lock. A fallback does INHERIT a
-- lock already in place though, otherwise it would be the way to get rid
-- of it.
--
-- The marker is only gone after a workshop visit (see
-- 'workshopRepairedSince') - then there is nothing to relapse to either.

local function selfRepairConfig()
    return Config.SelfRepair or {}
end

--- The numbers that apply to THIS kind of patchwork.
---
--- Durability, speed limit and crash threshold are each with their own
--- feature - the fallback is expensive, takes three times as long and should
--- therefore not hang on the same numbers as a kit at the roadside.
local function kindConfig(kind)
    if kind == 'fallback' then return Config.Fallback or {} end
    return selfRepairConfig()
end

--- The marker as it is stored in the database. Without any interpretation.
local function storedMarker(vehicle)
    local marker = (vehicle and vehicle.wear or {}).selfrepair
    return type(marker) == 'table' and marker or nil
end

local function saveMarker(plate, vehicle, marker)
    local wear = vehicle.wear or {}
    wear.selfrepair = marker
    Db.saveWear(plate, wear)
end

--- Has a WORKSHOP restored engine or body since 'since'?
---
--- The order table is asked and not a marker of its own: the truth is
--- already there, with timestamp, workshop and per step the state. A second
--- flag next to it would be a second truth about the same thing.
---
--- The finished STEP counts, not the finished order: whoever has his engine
--- repaired and waits for the invoice has already had the car in the
--- workshop. Only cancelled orders do not count.
---
--- 'UNIX_TIMESTAMP(updated_at)' instead of 'FROM_UNIXTIME(?)': both sides are
--- then in the same time zone as CURRENT_TIMESTAMP, and a database set up
--- differently from the operating system does not shift the lock by hours.
local ORDER_LOOKBACK = 20

local function clearsLock(serviceId)
    local service = Pricing.findService(serviceId)
    if not service then return false end

    local rules = selfRepairConfig().clearedBy or {}

    if rules.repairs and service.repairs == true then return true end

    if type(service.restores) == 'string'
        and (rules.restores or {})[service.restores]
    then
        return true
    end

    return type(service.repairsCore) == 'string'
        and (rules.repairsCore or {})[service.repairsCore] == true
end

local function workshopRepairedSince(plate, since)
    if type(since) ~= 'number' then return true end

    local rows = MySQL.query.await(([[
        SELECT steps FROM te_mechanic_orders
        WHERE plate = ? AND state <> ? AND UNIX_TIMESTAMP(updated_at) >= ?
        ORDER BY id DESC LIMIT %d
    ]]):format(ORDER_LOOKBACK), { plate, Const.OrderState.CANCELLED, math.floor(since) })

    for _, row in ipairs(rows or {}) do
        local ok, steps = pcall(json.decode, row.steps or '[]')

        if ok and type(steps) == 'table' then
            -- Via 'pairs' and not 'ipairs': the order went through JSON, its
            -- keys can be strings. The same pattern is in
            -- Steps.releaseOrphaned.
            for _, step in pairs(steps) do
                if type(step) == 'table'
                    and step.state == Const.StepState.DONE
                    and clearsLock(step.service)
                then
                    return true
                end
            end
        end
    end

    return false
end

--- Which vehicles have a relapse ahead of them.
---
--- Only a schedule for the maintenance loop, NO state: the truth is in the
--- database. After a restart the list is empty and fills again as soon as
--- someone enters such a vehicle (see 'Wear.selfRepairFor'). A relapse is
--- never lost - it is then applied on entering instead of to the second.
--- EVERY self-repair not yet torn open is noted - also one without expiry.
--- 'math.huge' then means "no alarm, but can be torn open": setting
--- 'holdsMinutes' to 0 switches off the CLOCK, not the crash.
local NO_TIMER = math.huge

local decayWatch = {}

local function watchDecay(plate, marker)
    if marker.decayed then
        decayWatch[plate] = nil
        return
    end

    decayWatch[plate] = type(marker.expires) == 'number' and marker.expires or NO_TIMER
end

--- Lifts the lock. Called as soon as a workshop visit can be proven.
function Wear.clearSelfRepair(plate, reason)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return false end
    if not storedMarker(vehicle) then return false end

    saveMarker(plate, vehicle, nil)
    decayWatch[plate] = nil

    Log.debug('Self-repair lock for %s lifted (%s)', plate, tostring(reason))
    return true
end

--- The valid state for a plate, or nothing.
---
--- Here and only here it is decided whether the lock still stands: if it no
--- longer does, the marker disappears with it. Every caller thus gets the
--- same answer, and nobody has to know the rule a second time.
--- 'vehicle' may be the already loaded row. The call on entering has it in
--- hand anyway, and a second SELECT per entry would be work for nothing.
function Wear.selfRepairFor(plate, vehicle)
    if type(plate) ~= 'string' or plate == '' then return nil end

    vehicle = vehicle or Db.vehicle(plate)
    local marker = storedMarker(vehicle)
    if not marker then return nil end

    if workshopRepairedSince(plate, marker.at) then
        Wear.clearSelfRepair(plate, 'workshop visit')
        return nil
    end

    watchDecay(plate, marker)
    return marker
end

local KIND_LABEL_STATE = { selfrepair = 'self-repair', fallback = 'fallback' }

--- What the client needs to know about it.
---
--- Travels with the answer to 'te_mechanic:vehicleWear', the one server call
--- that happens on entering anyway. A second would be a second chance to
--- drift apart (see client/vehicle/condition.lua).
---
--- 'restore' is set as soon as the relapse is due: the client then sets
--- engine and body back to the original value.
---
--- ONLY ONCE. If it came on EVERY entry while the marker stands (until the
--- workshop visit), whoever got the car fixed some other way in between
--- (admin, no workshop nearby) would fall back to the old damage on every
--- entry. The relapse counts as applied once a client sitting in the
--- vehicle received it ('deliver'); that is stored as 'restoreDelivered' in
--- the marker. Speed limit and lock stay untouched until the workshop.
function Wear.selfRepairState(plate, vehicle, deliver)
    vehicle = vehicle or Db.vehicle(plate)

    local marker = Wear.selfRepairFor(plate, vehicle)
    if not marker then return nil end

    local due = type(marker.expires) == 'number' and os.time() >= marker.expires
    local restore = nil

    if due and not marker.restoreDelivered then
        restore = { engine = marker.engine, body = marker.body }

        if deliver and vehicle then
            marker.restoreDelivered = true
            saveMarker(plate, vehicle, marker)

            Log.debug('%s on %s: relapse applied on entering (engine %.0f, '
                .. 'body %.0f) - will not come a second time',
                KIND_LABEL_STATE[marker.kind or 'selfrepair'] or tostring(marker.kind),
                plate, marker.engine or 0, marker.body or 0)
        end
    end

    return {
        -- 'locked' is the lock, not "a marker exists". After a fallback the
        -- vehicle drives around patched and is still not locked.
        locked = marker.locks == true,
        kind = marker.kind or 'selfrepair',
        speedLimit = kindConfig(marker.kind).speedLimit or 0,
        restore = restore,
    }
end

--- Applies the relapse, now.
---
--- One place for both triggers - expired time and crash. The marker STAYS:
--- only the repair is torn, the lock holds until the workshop visit.
---
--- 'expires' moves to now, so a client not listening right now still finds
--- the relapse on the next entry ('Wear.selfRepairState' then delivers it as
--- 'restore').
local KIND_LABEL = { selfrepair = 'self-repair', fallback = 'fallback' }

local function decayNow(plate, target, reason)
    local vehicle = Db.vehicle(plate)
    local marker = storedMarker(vehicle)

    decayWatch[plate] = nil
    if not marker or marker.decayed then return false end

    local kind = marker.kind or 'selfrepair'

    marker.decayed = true
    marker.expires = os.time()

    -- On a crash the message goes to whoever sits inside (checked in the
    -- handler below) - with that the relapse is applied, and the next
    -- entry does not bring it again. On expiry it goes to everyone,
    -- without knowing whether someone sits inside; then entering catches
    -- up on it.
    if target ~= -1 then marker.restoreDelivered = true end

    saveMarker(plate, vehicle, marker)

    -- 'kind' goes along so the player learns WHAT just came loose. "The
    -- self-repair came loose" on a car that never had one sends him on the
    -- wrong troubleshooting.
    TriggerClientEvent('te_mechanic:selfRepairDecayed', target, plate,
        marker.engine, marker.body, reason, kind)

    Log.debug('%s on %s torn open (%s) - back to engine %.0f, body %.0f; '
        .. 'lock %s',
        KIND_LABEL[kind] or kind, plate, reason,
        marker.engine or 0, marker.body or 0,
        marker.locks and 'stays until the workshop' or 'was not set')

    return true
end

-- A CRASH TEARS THE PATCHWORK OPEN.
--
-- A makeshift patched body does not withstand a second hit: whoever crashes
-- somewhere is immediately back where he was, instead of sitting out
-- 'holdsMinutes'.
--
-- The threshold is per kind with its own feature. The fallback is higher:
-- it is paid work and only exists when no workshop at all is on duty -
-- letting it tear as easily as a quick roadside patch would strand players
-- at night. A real impact still tears it open.
--
-- SECOND handler on the same event - the first is in
-- server/modules/repair.lua and books the accident wear. Both run, and that
-- is intended: the wear belongs there, the marker belongs here, and a
-- shared handler would have two topics in one function.
--
-- Kept cheap: the table lookup in 'decayWatch' costs nothing, and only if
-- there really is an open self-repair is anything asked further. The seat
-- check is mandatory - without it anyone could tear open someone else's
-- self-repair with a foreign plate.
RegisterNetEvent('te_mechanic:reportDamage', function(plate, report)
    if type(plate) ~= 'string' or type(report) ~= 'table' then return end

    local impact = tonumber(report.impact)
    if not impact then return end

    local src = source
    local trimmed = Const.Plate(plate)

    if not decayWatch[trimmed] then return end
    if not Permissions.sitsIn(src, trimmed) then return end

    -- Only now into the database: which threshold applies depends on WHAT
    -- patched the vehicle - and that is only in the marker.
    local marker = storedMarker(Db.vehicle(trimmed))
    if not marker or marker.decayed then
        decayWatch[trimmed] = nil
        return
    end

    local threshold = kindConfig(marker.kind).breakOnImpact or 0
    if threshold <= 0 or impact < threshold then return end

    decayNow(trimmed, src, 'crash')
end)

--- The relapse for everyone whose time has run out.
---
--- Runs in the maintenance loop (server/core/maintenance.lua) and not in a
--- client thread, which would die on reconnect, resource restart and
--- despawn, leaving the makeshift values forever.
---
--- The client is told the relapse because only it can apply it -
--- 'SetVehicleEngineHealth' does not exist on the server. It is sent to
--- everyone: whoever does not sit in the vehicle throws the message away.
function Wear.sweepSelfRepair()
    local now = os.time()
    local due = {}

    -- Collect first, then process: 'decayNow' removes from 'decayWatch',
    -- and changing a table during its own 'pairs' is the way to skipped
    -- entries.
    for plate, expires in pairs(decayWatch) do
        if now >= expires then due[#due + 1] = plate end
    end

    local fallen = 0

    for _, plate in ipairs(due) do
        -- To EVERYONE: whoever does not sit in the vehicle throws the message
        -- away. Unlike a crash no sender is known here - the clock triggers,
        -- not a player.
        if decayNow(plate, -1, 'expired') then fallen = fallen + 1 end
    end

    return fallen
end

-- ── Self-repair: the checks ─────────────────────────────────────────────

--- The vehicle for a NetId, if the plate matches.
---
--- Both must match: the NetId alone is a client claim, and with that of a
--- foreign car the marker of any plate could be set.
local function vehicleOf(plate, netId)
    if type(netId) ~= 'number' then return nil end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end
    if not Const.SamePlate(GetVehicleNumberPlateText(entity), plate) then return nil end

    return entity
end

--- Engine and body state, read by the SERVER.
---
--- 'claimed' is the state the client reports, and it only counts as a
--- fallback: some builds do not deliver the two natives server-side. It is
--- then believed within the limits GTA itself sets - there is nothing above
--- 1000, and whoever claims less only harms himself.
local function healthOf(entity, claimed)
    local function read(native, fallback)
        local ok, value = pcall(native, entity)
        if ok and type(value) == 'number' and value > 0 then return value end

        return math.max(0.0, math.min(1000.0, tonumber(fallback) or 0.0))
    end

    claimed = type(claimed) == 'table' and claimed or {}

    return read(GetVehicleEngineHealth, claimed.engine),
        read(GetVehicleBodyHealth, claimed.body)
end

--- Enters a patch. THE way to the marker, for both users.
---
--- The self-repair (further down) and the fallback
--- (server/modules/fallback.lua) call the same thing here. Without this
--- shared place the fallback would get its own version, and that is exactly
--- how two relapses come about that behave differently after a few months.
---
--- What the caller passes:
---
---   kind          'selfrepair' or 'fallback'
---   by            identifier, for the log
---   netId         where engine and body are read from
---   claimed       the state the client reports - only as fallback
---   engine/body   values already read, instead of 'netId'
---   holdsMinutes  durability; 0 means "no alarm, but can be torn open"
---   locks         whether a further self-repair is locked
---   tier          only stored, for the log
---   engineWear    percentage points of engine wear on top
---
--- TWO THINGS ARE INHERITED when a marker already exists:
---
---   The lock. Otherwise the fallback would be the way to get rid of a
---   self-repair lock - of all things the way that only exists when nobody
---   is on duty.
---
---   The original state, as the WORSE of old marker and current state.
---   Without that a wreck could be laundered: first fallback to 600, then a
---   self-repair that notes 600 as "state before" - and the relapse ends at
---   600 instead of the wreck. With 'math.min' the worst state ever noted
---   always applies, and damage added AFTER patching counts too.
---
--- Returns the marker and the written wear table.
function Wear.markPatched(plate, options)
    if type(plate) ~= 'string' or type(options) ~= 'table' then return nil end

    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    local engine, body = options.engine, options.body

    if type(engine) ~= 'number' or type(body) ~= 'number' then
        local entity = vehicleOf(plate, options.netId)
        if not entity then return nil end

        engine, body = healthOf(entity, options.claimed)
    end

    local previous = storedMarker(vehicle)

    if previous then
        engine = math.min(engine, tonumber(previous.engine) or engine)
        body = math.min(body, tonumber(previous.body) or body)
    end

    local holds = options.holdsMinutes or 0
    local now = os.time()

    local marker = {
        kind = options.kind or 'selfrepair',
        at = now,
        by = options.by,
        tier = options.tier,
        engine = engine,
        body = body,
        expires = holds > 0 and (now + holds * 60) or nil,
        locks = (options.locks == true or (previous and previous.locks == true)) or nil,
    }

    local wear = vehicle.wear or {}
    wear.selfrepair = marker

    -- The wear through the existing mechanism. 'engine' is a core part
    -- (Config.Wear.coreParts), only the engine overhaul brings it back.
    local added = 0

    if Config.Wear.enabled and (options.engineWear or 0) > 0 then
        local before = wear.engine or 0
        wear.engine = math.min(100.0, before + options.engineWear)
        added = wear.engine - before
    end

    Db.saveWear(plate, wear)
    watchDecay(plate, marker)

    return marker, wear, added
end

--- Which tier fits this state - or the reason why none.
---
--- 'still intact enough' and 'already too broken' are two different answers.
--- Above 'fromHealth' there is nothing to patch, and a self-repair there
--- would only cost kit, wear and lock.
local function tierFor(engine, body)
    local config = selfRepairConfig()
    local worst = math.min(engine, body)

    if worst >= (config.fromHealth or 900.0) then return nil, 'selfrepair.not_damaged' end
    if worst >= (config.light or {}).threshold then return 'light' end
    if worst >= (config.medium or {}).threshold then return 'medium' end

    return nil, 'selfrepair.too_damaged'
end

--- Is a tyre on this vehicle burst or completely gone?
---
--- Checked server-side so the client cannot simply bypass the lock.
--- 'IsVehicleTyreBurst' exists on the server; a wheel the model does not
--- have reports 'not burst'.
local function hasBurstTyre(entity)
    local config = selfRepairConfig()
    if config.blockOnBurstTyre == false then return false end

    for index = 0, (config.maxTyreIndex or 5) do
        local ok, burst = pcall(IsVehicleTyreBurst, entity, index, false)
        if ok and burst then return true end
    end

    return false
end

--- The first repair kit this player really carries.
local function kitOf(source)
    for _, item in ipairs(selfRepairConfig().items or {}) do
        if Inventory.playerHas(source, item, 1) then return item end
    end

    return nil
end

--- Everything that applies before AND after the progress bar, in one place.
---
--- Asked twice, on purpose: between the first and the second call lie up to
--- 25 seconds in which the kit can be passed on, the vehicle driven away or
--- a second self-repair started.
---
--- Returns vehicle, tier, state and kit on success, otherwise the reason.
local function selfRepairCheck(source, plate, netId, claimed)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return nil, 'general.internal_error' end

    local config = selfRepairConfig()

    -- A vehicle without a row in the vehicle table cannot carry the marker
    -- at all - on a world vehicle there is nothing to lock and therefore
    -- nothing to repair.
    if not Db.isRegistered(plate) then return nil, 'selfrepair.not_yours' end

    local entity = vehicleOf(plate, netId)
    if not entity then return nil, 'general.vehicle_not_found' end

    if not Permissions.standsAt(source, plate, config.serverDistance or 8.0) then
        return nil, 'general.too_far_away'
    end

    -- The proof of ownership. Through te_garage, because the keys live
    -- there - own vehicles, company cars and lent keys in one question.
    if not Garage.hasKey(source, netId) then return nil, 'selfrepair.not_yours' end

    -- Locked is what WAS locked. A vehicle only patched by the fallback
    -- carries a marker but no lock.
    local standing = Wear.selfRepairFor(plate)
    if standing and standing.locks then return nil, 'selfrepair.locked' end

    if hasBurstTyre(entity) then return nil, 'selfrepair.tyre_broken' end

    local engine, body = healthOf(entity, claimed)

    local tier, why = tierFor(engine, body)
    if not tier then return nil, why end

    local kit = kitOf(source)
    if not kit then return nil, 'selfrepair.needs_kit' end

    return {
        xPlayer = xPlayer,
        entity = entity,
        tier = tier,
        engine = engine,
        body = body,
        kit = kit,
    }
end

--- The pre-check: may the player start at all?
---
--- The tier comes from HERE and not from the client - it only learns how
--- long it has to work.
TE.callback.registerCb('te_mechanic:selfRepairBegin', function(source, cb, plate, netId, claimed)
    if type(plate) ~= 'string' then return cb({ ok = false, reason = 'general.internal_error' }) end

    plate = Const.Plate(plate)

    local state, reason = selfRepairCheck(source, plate, netId, claimed)
    if not state then
        Log.debug('Self-repair on %s by %s refused: %s', plate, tostring(source), reason)
        return cb({ ok = false, reason = reason })
    end

    cb({
        ok = true,
        tier = state.tier,
        duration = (selfRepairConfig()[state.tier] or {}).duration or 20000,
    })
end)

--- The finish: book, enter, lock.
---
--- FIRST the kit, THEN the rest. The other way round the marker would stand
--- even if the item is no longer there - and the player would have a lock
--- for a repair he never paid for.
TE.callback.registerCb('te_mechanic:selfRepairFinish', function(source, cb, plate, netId, claimed)
    if type(plate) ~= 'string' then return cb({ ok = false, reason = 'general.internal_error' }) end

    plate = Const.Plate(plate)

    local state, reason = selfRepairCheck(source, plate, netId, claimed)
    if not state then
        Log.debug('Self-repair on %s by %s refused at finish: %s',
            plate, tostring(source), reason)
        return cb({ ok = false, reason = reason })
    end

    if not Inventory.takeFromPlayer(source, state.kit, 1) then
        return cb({ ok = false, reason = 'selfrepair.needs_kit' })
    end

    local config = selfRepairConfig()
    local tier = config[state.tier] or {}
    local holds = config.holdsMinutes or 0

    -- Marker, wear and lock in one go - the same function the fallback
    -- uses.
    local marker, wear, added = Wear.markPatched(plate, {
        kind = 'selfrepair',
        by = state.xPlayer.identifier,
        tier = state.tier,
        engine = state.engine,
        body = state.body,
        holdsMinutes = holds,
        engineWear = config.engineWear,
        locks = true,
    })

    if not marker then
        -- The kit is gone and the marker does not stand: better to give it
        -- back and be loud than to let the player drive off with a repair
        -- nobody knows about any more.
        Inventory.giveToPlayer(source, state.kit, 1)

        Log.error('Self-repair on %s could not be entered - '
            .. 'kit %s returned to %s', plate, state.kit, state.xPlayer.identifier)

        return cb({ ok = false, reason = 'general.internal_error' })
    end

    -- The wear should be noticeable right away and not only at the next
    -- entry - the same way as after an accident
    -- (server/modules/repair.lua).
    if added > 0 then
        TriggerClientEvent('te_mechanic:wearChanged', source, plate, wear)
    end

    Log.debug('Self-repair: %s (%s) on %s, tier %s, engine %.0f -> %.0f, '
        .. 'body %.0f -> %.0f, engine wear +%.0f to %.0f, kit %s, '
        .. 'relapse %s, locked until the workshop visit',
        state.xPlayer.getName(), state.xPlayer.identifier, plate, state.tier,
        marker.engine, math.max(state.engine, tier.restoreEngine or state.engine),
        marker.body, math.max(state.body, tier.restoreBody or state.body),
        added, (wear or {}).engine or 0, state.kit,
        holds > 0 and (holds .. ' min') or 'off')

    cb({
        ok = true,
        tier = state.tier,
        engine = tier.restoreEngine or state.engine,
        body = tier.restoreBody or state.body,
        speedLimit = config.speedLimit or 0,
    })
end)

local function legacyConfig()
    local legacy = selfRepairConfig().legacy
    if type(legacy) == 'table' and legacy.enabled then return legacy end
    return nil
end

local function legacyCheck(source, netId)
    if not legacyConfig() then return nil, 'general.internal_error' end
    if type(netId) ~= 'number' then return nil, 'general.vehicle_not_found' end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) or GetEntityType(entity) ~= 2 then
        return nil, 'general.vehicle_not_found'
    end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil, 'general.internal_error' end

    if #(GetEntityCoords(ped) - GetEntityCoords(entity)) > (selfRepairConfig().serverDistance or 8.0) then
        return nil, 'general.too_far_away'
    end

    local kit = kitOf(source)
    if not kit then return nil, 'selfrepair.needs_kit' end

    return entity, kit
end

TE.callback.registerCb('te_mechanic:legacyRepairBegin', function(source, cb, netId)
    local entity, reason = legacyCheck(source, netId)
    if not entity then return cb({ ok = false, reason = reason }) end

    cb({ ok = true, duration = legacyConfig().duration or 10000 })
end)

TE.callback.registerCb('te_mechanic:legacyRepairFinish', function(source, cb, netId)
    local entity, kit = legacyCheck(source, netId)
    if not entity then return cb({ ok = false, reason = kit }) end

    if not Inventory.takeFromPlayer(source, kit, 1) then
        return cb({ ok = false, reason = 'selfrepair.needs_kit' })
    end

    local plate = Const.Plate(GetVehicleNumberPlateText(entity))

    local vehicle = plate and Db.vehicle(plate)
    local wear = vehicle and vehicle.wear

    if type(wear) == 'table' and (wear.selfrepair or wear.deformation) then
        wear.selfrepair = nil
        wear.deformation = nil
        Db.saveWear(plate, wear)
        decayWatch[plate] = nil
    end

    local xPlayer = TE.getPlayer(source)
    Log.debug('Repair kit: %s (%s) on %s, kit %s, fully restored',
        xPlayer and xPlayer.getName() or tostring(source),
        xPlayer and xPlayer.identifier or '-', tostring(plate), kit)

    cb({ ok = true })
end)

--- Only the state, without doing anything. For the eye option on the vehicle:
--- it should not even offer the option when the vehicle is locked.
TE.callback.registerCb('te_mechanic:selfRepairState', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb(nil) end
    cb(Wear.selfRepairState(Const.Plate(plate)))
end)
