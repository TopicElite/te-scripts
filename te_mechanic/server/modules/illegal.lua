Illegal = {}

--- Is this service part of an order this mechanic is working on, and is the
--- step done?
---
--- Without this check the callbacks below only checked job and duty and then
--- took the plate from the client - no order, no invoice, any vehicle, as
--- often as wanted. An employee of the illegal workshop could hand out forged
--- stickers and odometer rollbacks for free or sell them privately for cash,
--- bypassing the workshop till and the configured prices.
local function orderedStep(source, plate, predicate)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(plate) ~= 'string' then return nil end

    local order = Repository.activeForPlate(Const.Plate(plate))
    if not order then return nil end
    if order.mechanic ~= xPlayer.identifier then return nil end

    if not Permissions.isOnDuty(xPlayer.job, order.workshop) then return nil end
    if not Permissions.allowsIllegal(order.workshop) then return nil end
    if not Permissions.standsAt(source, order.plate, Config.WorkGuard.finishReach) then return nil end

    -- One paid step, one use: the flag is claimed before the effect (the effect
    -- waits on the database) and given back if it fails.
    for _, step in ipairs(order.steps or {}) do
        local service = Pricing.findService(step.service)

        if service and predicate(service) and step.state == Const.StepState.DONE
            and not step.extraUsed then
            step.extraUsed = true
            Repository.saveSteps(order)
            return order, step
        end
    end

    return nil
end

local function giveBack(order, step)
    step.extraUsed = nil
    Repository.saveSteps(order)
end

-- Nothing new is invented here. These services put what the server already has
-- into a place where it can be sold, plus the paperwork side of it.
--
-- Availability is decided by the workshop kind, never by a job name - so a
-- second illegal shop is one config entry and no code.

local VIN_ALPHABET = 'ABCDEFGHJKLMNPRSTUVWXYZ0123456789'

local function generateVin()
    local characters = {}

    for index = 1, 17 do
        local position = math.random(#VIN_ALPHABET)
        characters[index] = VIN_ALPHABET:sub(position, position)
    end

    return table.concat(characters)
end

function Illegal.ensureVin(plate)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    if vehicle.vin and vehicle.vin ~= '' then return vehicle.vin end

    local vin = generateVin()
    Db.setVin(plate, vin)
    return vin
end

function Illegal.changeVin(plate)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    local vin = generateVin()
    Db.setVin(plate, vin)
    return vin
end

function Illegal.rollbackMileage(plate, targetKm)
    local vehicle = Db.vehicle(plate)
    if not vehicle then return nil end

    local maxRollback = Config.Services.illegal.rollback_mileage.maxRollbackKm
    local currentKm = vehicle.mileage / 1000
    local lowest = maxRollback > 0 and math.max(0, currentKm - maxRollback) or 0

    local newKm = math.max(lowest, math.min(currentKm, targetKm or 0))
    Db.setMileage(plate, math.floor(newKm * 1000))

    -- What was turned away stays on record. A serious workshop can see the gap
    -- in the service book, which is what makes the used car market interesting.
    local wear = vehicle.wear or {}
    wear.mileage_gap = math.floor((wear.mileage_gap or 0) + (currentKm - newKm))
    Db.saveWear(plate, wear)

    return math.floor(newKm)
end

-- These three callbacks require an order with the step done. A job on duty
-- and any plate must not be enough - that would make every illegal service
-- free and available for any vehicle.
--
-- 'changeVin' also has a regular path through the work step
-- (Steps.applyEffects, 'changesVin'). This callback stays for the case that
-- the number has to be drawn again later.
TE.callback.registerCb('te_mechanic:changeVin', function(source, cb, plate)
    local order, step = orderedStep(source, plate, function(service) return service.changesVin end)
    if not order then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local vin = Illegal.changeVin(plate)
    if not vin then giveBack(order, step) end
    cb(vin and { ok = true, vin = vin } or { ok = false, reason = 'general.vehicle_not_found' })
end)

TE.callback.registerCb('te_mechanic:rollbackMileage', function(source, cb, plate, targetKm)
    if type(targetKm) ~= 'number' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    if targetKm ~= targetKm then return cb({ ok = false, reason = 'general.internal_error' }) end

    local order, step = orderedStep(source, plate, function(service) return service.rollsBackMileage end)
    if not order then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local km = Illegal.rollbackMileage(plate, targetKm)
    if not km then giveBack(order, step) end
    cb(km and { ok = true, mileage = km } or { ok = false, reason = 'general.vehicle_not_found' })
end)

TE.callback.registerCb('te_mechanic:forgeInspection', function(source, cb, plate)
    local order, step = orderedStep(source, plate, function(service) return service.forges end)
    if not order then return cb({ ok = false, reason = 'general.no_permission' }) end

    local workshopId = order.workshop
    local validUntil, reason = Inspection.forge(plate, workshopId)
    if not validUntil then giveBack(order, step) end
    cb(validUntil and { ok = true, validUntil = validUntil } or { ok = false, reason = reason })
end)

-- Every vehicle gets a VIN the first time somebody asks for one, so existing
-- vehicles are not left without.
TE.callback.registerCb('te_mechanic:readVin', function(source, cb, plate)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(plate) ~= 'string' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    if not Permissions.canInspect(xPlayer.job)
        and not (xPlayer.job and Config.Workshops[xPlayer.job.name]) then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    cb({ ok = true, vin = Illegal.ensureVin(plate) })
end)
