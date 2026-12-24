Paperwork = {}

-- The illegal services whose result is not a part on the car but a number in
-- the papers. They need an input from the mechanic, so they cannot be settled
-- on the server the way a finished step normally is.

local METERS_PER_KM = 1000

local function rollbackMileage(plate)
    local current = TE.callback.await('te_mechanic:vehicleWear', plate)
    local km = math.floor(((current and current.mileage) or 0) / METERS_PER_KM)

    local lowest = 0
    local maxRollback = Config.Services.illegal.rollback_mileage.maxRollbackKm

    if maxRollback > 0 then
        lowest = math.max(0, km - maxRollback)
    end

    local input = Dialog.ask({
        kind    = 'number',
        title   = L('illegal.rollback_title'),
        confirm = L('general.confirm'),
        cancel  = L('general.cancel'),
        field   = {
            label   = L('illegal.rollback_target'),
            hint    = L('illegal.rollback_current', km),
            default = lowest,
            min     = lowest,
            max     = km,
        },
    })

    if not input.confirmed then return end

    local response = TE.callback.await('te_mechanic:rollbackMileage', plate,
        input.value or lowest)

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    Notify.success('illegal.rollback_done', response.mileage)
end

-- Asked at the last possible moment and answered by a human, because there is
-- no way back from it: the vehicle is deleted from the database, not stored.
local function scrapVehicle(order, vehicle)
    -- 'danger': the main button is red. The vehicle is deleted from the
    -- database, not stored - there is no way back, and the button should
    -- show that.
    local answer = Dialog.ask({
        kind    = 'confirm',
        title   = L('illegal.scrap_title'),
        text    = L('illegal.scrap_warning', order.plate),
        confirm = L('illegal.scrap_confirm'),
        cancel  = L('illegal.scrap_cancel'),
        danger  = true,
    })

    if not answer.confirmed then return Notify.info('illegal.scrap_cancelled') end

    local netId = nil
    if vehicle and vehicle ~= 0 and DoesEntityExist(vehicle) then
        netId = VehToNet(vehicle)
    end

    local response = TE.callback.await('te_mechanic:scrapVehicle', order.id, netId)

    if not response or not response.ok then
        return Notify.error(response and response.reason or 'general.internal_error')
    end

    Notify.success('illegal.scrap_done', order.plate)
end

--- Runs after a step was booked as finished. Everything in here is optional
--- extra work: the step itself is already done and paid for.
function Paperwork.afterStep(service, order, vehicle)
    if type(service) ~= 'table' or type(order) ~= 'table' then return end

    if service.rollsBackMileage then
        rollbackMileage(order.plate)
    end

    if service.scraps then
        scrapVehicle(order, vehicle)
    end
end

--- '2026-09-20 14:37:00' from the database as '20.09.2026 14:37'.
---
--- The same format the service book and the police show
--- (Inspection.status). If the pattern does not match, the value stays as is.
local function readableDate(value)
    local year, month, day, hour, minute =
        tostring(value or ''):match('^(%d+)-(%d+)-(%d+)[ T](%d+):(%d+)')

    if not year then return value end
    return ('%s.%s.%s %s:%s'):format(day, month, year, hour, minute)
end

function Paperwork.notifyEffect(effect)
    if type(effect) ~= 'table' or not effect.kind then return end

    -- Removing the ECU takes the modules attached to it along. The mechanic
    -- has to learn that before the customer notices - otherwise the customer
    -- is back the next day with "my neon is gone".
    if effect.cascaded and #effect.cascaded > 0 then
        local labels = {}
        for _, module in ipairs(effect.cascaded) do
            labels[#labels + 1] = L('tuning.module_' .. module)
        end

        Notify.warn('tuning.cascade_removed', table.concat(labels, ', '))
    end

    if effect.kind == 'vin' then
        if not effect.vin then return Notify.error('general.vehicle_not_found') end
        return Notify.success('illegal.vin_changed', effect.vin)
    end

    -- ONLY the inspection sticker and its forgery report anything here.
    --
    -- Checking only 'if not effect.validUntil then -> inspection.failed' is
    -- wrong: only the inspection sticker carries a date. Paint protection
    -- returns '{ kind = "protection", expires = ... }', tuning
    -- '{ kind = "tuning", feature = ... }' (server/order/steps.lua,
    -- Steps.applyEffects). Both would fall into that branch, and EVERY
    -- finished tuning and wax step would end with "inspection failed" - on a
    -- vehicle that was never inspected.
    if effect.kind ~= 'inspection' and effect.kind ~= 'forgery' then return end

    if not effect.validUntil then
        -- A real rejection names the defects; a technical failure names its
        -- own reason. Without either, 'failed' would be a claim without
        -- content - so the case without a defect list gets its own text.
        local details = table.concat(effect.details or {}, ', ')

        if effect.reason then
            return Notify.warn(effect.reason, details)
        end

        if details == '' then
            Log.warn('Inspection of %s without result and without reason - ' ..
                'this is not a "failed", it is a malfunction',
                tostring(effect.plate or '?'))

            return Notify.error('inspection.failed_unknown')
        end

        return Notify.warn('inspection.failed', details)
    end

    if effect.kind == 'forgery' then
        return Notify.success('inspection.valid_until', readableDate(effect.validUntil))
    end

    Notify.success('inspection.passed', readableDate(effect.validUntil))
end
