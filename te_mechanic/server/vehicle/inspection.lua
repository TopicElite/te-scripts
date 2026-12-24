Inspection = {}

-- For te_hud: if the inspection is off, the HUD shows no inspection sticker
-- in the speedometer and its settings. GlobalState instead of an export, so
-- neither resource depends on the other.
GlobalState["te_mechanic:inspection"] = Config.Inspection.enabled == true

local DAY = 86400

local function expiryDate(days)
    return Db.stamp(os.time() + days * DAY)
end

--- Turns what the database returns into a number of seconds.
---
--- Three forms are possible:
---
---   '2026-09-16 15:56:21'      string, as MySQL writes it
---   '2026-09-16T15:56:21.000Z' string in ISO form
---   1789567581000              NUMBER in milliseconds since the epoch
---
--- Which one arrives depends on the driver under oxmysql, not on
--- te_mechanic. Matching only the string pattern would return nil for the
--- number - a freshly issued sticker would count as "none" although it is in
--- the database.
local function timestampOf(value)
    local epoch = Db.toEpoch(value)
    if not epoch then
        Log.warn('Inspection sticker: date not readable (%s: %s)', type(value), tostring(value))
    end
    return epoch
end

local function number(value, fallback)
    return type(value) == 'number' and value or fallback
end

local function failureReasons(plate, report)
    local rules = Config.Inspection.failsOn
    local reasons = {}

    if number(report.bodyHealth, 1000) < rules.bodyHealthBelow then
        reasons[#reasons + 1] = L('part.body')
    end
    if number(report.engineHealth, 1000) < rules.engineHealthBelow then
        reasons[#reasons + 1] = L('part.engine')
    end
    if rules.brokenWindows and number(report.windows, 0) > 0 then
        reasons[#reasons + 1] = L('part.windows')
    end
    if rules.brokenDoors and number(report.doors, 0) > 0 then
        reasons[#reasons + 1] = L('part.doors')
    end
    if rules.burstTires and number(report.tires, 0) > 0 then
        reasons[#reasons + 1] = L('part.tires')
    end

    local vehicle = Db.vehicle(plate)
    for part, value in pairs(vehicle and vehicle.wear or {}) do
        if Config.Wear.coreParts[part] and (100 - value) < rules.corePartBelow then
            reasons[#reasons + 1] = Config.Wear.coreParts[part].label
        elseif Config.Wear.serviceParts[part] and value > rules.servicePartAbove then
            reasons[#reasons + 1] = Config.Wear.serviceParts[part].label
        end
    end

    return reasons
end

function Inspection.perform(plate, report, workshopId)
    if Config.Inspection.legalOnly and not Permissions.allowsLegal(workshopId) then
        return nil, 'general.no_permission'
    end

    local reasons = failureReasons(plate, report)

    if #reasons > 0 then
        -- WITH the measured values the decision was based on.
        --
        -- Without them you cannot tell whether a vehicle really failed or
        -- whether the limits in Config.Inspection are too strict.
        Log.debug('Inspection for %s failed: %s ' ..
            '(body %s, engine %s, windows %s, doors %s, tyres %s)',
            plate, table.concat(reasons, ', '),
            tostring(report.bodyHealth), tostring(report.engineHealth),
            tostring(report.windows), tostring(report.doors), tostring(report.tires))

        return nil, 'inspection.failed', reasons
    end

    local validUntil = expiryDate(Config.Inspection.validDays)

    if not Db.setInspection(plate, validUntil, false) then
        Log.debug('inspection sticker for %s not saved: vehicle not in the vehicle table', plate)
        return nil, 'order.needs_registration'
    end

    Log.debug('Inspection sticker for %s issued, valid until %s', plate, validUntil)
    return validUntil
end

function Inspection.forge(plate, workshopId)
    if not Config.Inspection.forgery.enabled then return nil, 'general.no_permission' end
    if not Permissions.allowsIllegal(workshopId) then return nil, 'general.no_permission' end

    local validUntil = expiryDate(Config.Inspection.forgery.validDays)

    -- Only return a date if it is also in the database. Otherwise the mechanic
    -- would get "sticker valid until ..." for a vehicle where the UPDATE hit
    -- nothing.
    if not Db.setInspection(plate, validUntil, true) then
        Log.debug('forged inspection sticker for %s not saved: vehicle not in the vehicle table', plate)
        return nil, 'order.needs_registration'
    end

    Log.debug('Forged inspection sticker for %s (%s), valid until %s', plate, workshopId, validUntil)
    return validUntil
end

--- How long the sticker is still valid, as readable remainder.
---
--- Below one day in hours: otherwise every sticker expiring today (and every
--- fresh one while 'validDays' is on a test value of 1) would show "0 days
--- left".
---
--- Below one HOUR in minutes, rounded up: otherwise a sticker expiring in two
--- minutes would show "1 hour left". The same steps as for custody
--- (Custody.remainingText), so both remaining times are counted the same way
--- in game and do not have two different rounding errors.
local function remainingText(remaining)
    if remaining <= 0 then return nil end

    if remaining < 3600 then
        local minutes = math.max(1, math.ceil(remaining / 60))
        return L(minutes == 1 and 'inspection.remaining_minute'
            or 'inspection.remaining_minutes', minutes)
    end

    if remaining < DAY then
        local hours = math.max(1, math.floor(remaining / 3600))
        return L(hours == 1 and 'inspection.remaining_hour' or 'inspection.remaining_hours', hours)
    end

    local days = math.floor(remaining / DAY)
    return L(days == 1 and 'inspection.remaining_day' or 'inspection.remaining_days', days)
end

--- The plain facts about a sticker. No dice are rolled here, so it is safe to
--- ask on every vehicle entry.
---
--- 'until_' is FINISHED TEXT ('2026-09-20 14:37', German '20.09.2026 14:37'). The raw database value
--- arrives as a millisecond number depending on the driver - the service book
--- would show "valid until 1789905495000". To calculate, use 'expiresAt' (Unix
--- seconds, as for paint protection).
function Inspection.status(vehicle)
    if not vehicle or not vehicle.inspection_until then
        return { valid = false, none = true }
    end

    local expiry = timestampOf(vehicle.inspection_until)
    if not expiry then return { valid = false, none = true } end

    local remaining = expiry - os.time()

    return {
        valid = remaining > 0,
        expired = remaining <= 0,
        until_ = TE.date(expiry, true, Config.Locale),
        expiresAt = expiry,
        days = math.floor(remaining / DAY),
        hours = math.floor(remaining / 3600),
        -- The minutes go along so the UI does not have to fall back to "1 hour
        -- left" below an hour (web/src/features/servicebook). Rounded up, as in
        -- 'remainingText' above.
        minutes = math.max(0, math.ceil(remaining / 60)),
        remaining = remainingText(remaining),
        expiringSoon = remaining > 0
            and remaining <= Config.Inspection.remindBeforeDays * DAY,
    }
end

function Inspection.check(plate)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    local status = Inspection.status(vehicle)

    status.suspicious = vehicle.inspection_fake == 1
        and math.random(100) <= Config.Inspection.forgery.detectionChance

    return status
end

-- There is deliberately no 'te_mechanic:inspect' event.
--
-- A second entry to the sticker - job on duty is enough, the inspection
-- report comes from the client, plate and frequency are free - would make
-- the sticker free for any vehicle: no order, no fee, no need for the car to
-- be nearby.
--
-- The regular path is the work step: the service 'inspection' carries
-- 'inspects = true', and Steps.applyEffects calls Inspection.perform with the
-- report the mechanic took at the vehicle. There the order is the proof, and
-- the fee is in the price of the service.

TE.callback.registerCb('te_mechanic:checkInspection', function(source, cb, plate)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(plate) ~= 'string' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    -- 'enabled' belongs here as well, not just 'policeCanCheck'.
    --
    -- The police ox_target point is already gone when the inspection is off
    -- (client/police/inspection.lua), but the callback would still answer. An
    -- entry point only reachable from outside should give no information.
    if not Config.Inspection.enabled
        or not Config.Inspection.policeCanCheck
        or not Permissions.canInspect(xPlayer.job)
    then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local result = Inspection.check(plate)
    cb(result and { ok = true, inspection = result } or { ok = false, reason = 'general.vehicle_not_found' })
end)

exports('HasValidInspection', function(plate)
    local result = Inspection.check(plate)
    return result ~= nil and result.valid == true
end)

exports('GetVehicleCondition', function(plate)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    return { wear = vehicle.wear, mileage = vehicle.mileage, vin = vehicle.vin }
end)

exports('GetMileage', function(plate)
    return Db.mileage(plate)
end)
