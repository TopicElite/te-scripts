Repair = {}

local SEVERITY = { MINOR = 'minor', MAJOR = 'major', CRITICAL = 'critical' }

local function severityFor(percent)
    if percent >= 70 then return SEVERITY.CRITICAL end
    if percent >= 35 then return SEVERITY.MAJOR end
    return SEVERITY.MINOR
end

--- A part whose HEALTH has suffered - i.e. the acute damage.
---
--- The wear of the same part is a SEPARATE item next to it: engine damage
--- and engine wear are two states, fixed by different services. A brand new
--- engine can die in a crash, an old one can be worn out without a crash -
--- and whoever only pays for the crash gets a patched engine, not a new one.
local function healthFault(id, label, health, service)
    local percent = math.floor((1000.0 - math.max(0.0, health)) / 10)
    if percent < 5 then return nil end

    return {
        id = id, label = label, percent = percent,
        severity = severityFor(percent), service = service,
    }
end

function Repair.diagnose(plate, report)
    local faults = {}

    -- Loaded once and reused below: the condition of the parts comes from
    -- the database, the acute damage from the client's report.
    local vehicle = Db.vehicle(plate)
    local stored = vehicle and vehicle.wear or {}

    local engine = healthFault('engine', L('part.engine'), report.engineHealth or 1000.0, 'engine')
    if engine then faults[#faults + 1] = engine end

    local body = healthFault('body', L('part.body'), report.bodyHealth or 1000.0, 'body')
    if body then faults[#faults + 1] = body end

    if (report.paint or 0) > 5 then
        faults[#faults + 1] = {
            id = 'paint', label = L('part.paint'), percent = math.floor(report.paint),
            severity = severityFor(report.paint), service = 'paintdamage',
        }
    end

    for _, entry in ipairs({
        { 'windows', L('part.windows'), 'window' },
        { 'doors', L('part.doors'), 'door' },
        { 'tires', L('part.tires'), 'tire' },
        { 'headlights', L('part.headlights'), 'headlight' },
    }) do
        local count = report[entry[1]] or 0
        if count > 0 then
            faults[#faults + 1] = {
                id = entry[1], label = entry[2], count = count,
                severity = count > 2 and SEVERITY.MAJOR or SEVERITY.MINOR,
                service = entry[3],
            }
        end
    end

    if vehicle then
        local worn = Config.Wear.states.worn
        local critical = Config.Wear.states.critical

        -- No SERVICE twice in the report.
        --
        -- Meant is the service, not the part: engine damage and engine wear
        -- deliberately stand side by side, because they are fixed by two
        -- different services ('engine' and 'engine_overhaul'). The same one
        -- twice would be the same work twice on an invoice.
        local reported = {}

        for _, fault in ipairs(faults) do
            reported[fault.service] = true
        end

        -- The core parts: engine, transmission, brake system, radiator,
        -- alternator, battery.
        --
        -- Through the TABLE instead of the stored wear. Looping over
        -- 'vehicle.wear' and reporting only what is above 85 % would miss
        -- everything below, including damage a crash just caused - crash damage
        -- lands on these parts (Repair.applyCrash) and would be visible nowhere.
        --
        -- From 'critical' it is damage and goes into the estimate unasked; below
        -- that it is a status report the mechanic adds if needed.
        for part, core in pairs(Config.Wear.coreParts) do
            -- The service that fixes the WEAR. For the engine that is the
            -- overhaul and not fixing the crash damage.
            local serviceId = core.service or part

            if not reported[serviceId] and Pricing.findService(serviceId) then
                local value = math.floor(stored[part] or 0)

                -- From when the part is noticeable. Normally from 'worn'
                -- (60 %). For the engine already from 'effectsFrom' (25 %): from
                -- there the wear costs the car power
                -- (client/vehicle/handling.lua), and the readout must show that.
                -- Otherwise a car with 40 % engine wear would drive noticeably
                -- weaker while the diagnosis called the engine fine.
                local noticeable = worn
                local effectsFrom = Config.Wear.effects and Config.Wear.effects.effectsFrom

                if part == 'engine' and type(effectsFrom) == 'number' and effectsFrom > 0 then
                    noticeable = math.min(worn, effectsFrom)
                end

                faults[#faults + 1] = {
                    -- An id of its own: 'engine' is already the crash damage
                    -- above, and two items with the same id could not be ticked
                    -- separately.
                    id = 'core_' .. part,
                    label = core.label,
                    percent = value,
                    -- '>' at the effect threshold: exactly on it nothing applies yet.
                    severity = value >= critical and SEVERITY.CRITICAL
                        or ((value >= worn or (noticeable < worn and value > noticeable))
                            and SEVERITY.MINOR or nil),
                    service = serviceId,
                    optional = value < critical,
                    group = 'core',
                }
            end
        end

        -- The service parts - oil, filter, spark plugs, pads, tyres, clutch.
        --
        -- Without them the readout would only know core parts, and a car with
        -- oil 4,000 km overdue would come out as "nothing found". Whoever wanted
        -- to sell a service would have to open the service book first.
        --
        -- They carry 'optional': a due oil change is not damage, and nobody should
        -- find it on the invoice unasked. The mechanic ticks it when the customer
        -- wants it.
        -- ALL, not only the due ones: the mechanic should see how every part is
        -- doing - including those with room left. Otherwise it stays unclear
        -- whether a part is fine or the readout simply does not know it.
        for part, definition in pairs(Config.Wear.serviceParts) do
            if not reported[part] and Pricing.findService(part) then
                local value = math.floor((vehicle.wear or {})[part] or 0)

                faults[#faults + 1] = {
                    id = 'due_' .. part,
                    label = definition.label,
                    percent = value,
                    -- Without a grade a part is fine. The system knows
                    -- three grades and no fourth for "OK" - so such a part
                    -- gets none.
                    severity = value >= 100 and SEVERITY.MAJOR
                        or (value >= worn and SEVERITY.MINOR or nil),
                    service = part,
                    optional = true,
                    group = 'service',
                }
            end
        end
    end

    return faults
end

-- One step per damaged unit for the repeatable services, otherwise a single one.
--
-- 'withOptional' includes the service items. Without the flag they stay
-- out: they are in the findings so the mechanic SEES them, and only go into
-- the order when he ticks them.
function Repair.buildSteps(faults, withOptional)
    local services = {}

    for _, fault in ipairs(faults) do
        local service = (withOptional or not fault.optional)
            and Pricing.findService(fault.service) or nil

        if service then
            local repeats = (service.perUnit and fault.count) and fault.count or 1
            for _ = 1, repeats do
                services[#services + 1] = fault.service
            end
        end
    end

    return services
end

--- Distributes the force of an impact to the core parts.
---
--- Returns whether anything was added at all - below that neither a write
--- nor a message to the client is worth it.
function Repair.applyCrash(wear, impact)
    local crash = Config.Wear.crash
    if not crash or not impact then return false end

    local from = crash.fromImpact or 75.0
    if impact < from then return false end

    -- How severe, between 0 and 1. An impact at the threshold does not count
    -- yet, one at 'fullImpact' fully, anything above also only fully.
    local span = math.max(1.0, (crash.fullImpact or 400.0) - from)
    local force = math.min(1.0, (impact - from) / span)

    local hurt = false

    for part, weight in pairs(crash.parts or {}) do
        -- Only what exists as a core part. A typo in the config should not
        -- put wear on a part nobody can repair.
        if Config.Wear.coreParts[part] then
            local add = (crash.maxPerCrash or 10) * weight * force

            if add > 0 then
                wear[part] = math.min(100.0, (wear[part] or 0) + add)
                hurt = true
            end
        end
    end

    if hurt then
        Log.debug('Crash with force %.0f: core parts worn by up to %.1f points',
            impact, (crash.maxPerCrash or 10) * force)
    end

    return hurt
end

-- When this player last reported damage. Without the throttle this is a net
-- event with two database calls that any client can fire with any plate as
-- often as it likes.
local lastReport = {}
local REPORT_INTERVAL = 5000

AddEventHandler('playerDropped', function()
    lastReport[source] = nil
end)

RegisterNetEvent('te_mechanic:reportDamage', function(plate, report)
    if type(plate) ~= 'string' or type(report) ~= 'table' then return end

    local src = source
    local now = GetGameTimer()

    if lastReport[src] and now - lastReport[src] < REPORT_INTERVAL then return end
    lastReport[src] = now

    local paint = tonumber(report.paint)
    if not paint or paint < 0 or paint > 100 then return end

    -- Reports are only allowed from the DRIVER of that vehicle: a passenger
    -- must not be able to wreck somebody else's car.
    local ped = GetPlayerPed(src)
    local current = ped and ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0

    if current == 0 or GetPedInVehicleSeat(current, -1) ~= ped
        or not Const.SamePlate(GetVehicleNumberPlateText(current), plate) then
        return
    end

    local impact = tonumber(report.impact)
    if impact and (impact ~= impact or impact < 0 or impact > 5000) then
        Log.warn('Damage report from %d for %s refused: impact %s', src, plate, tostring(report.impact))
        return
    end

    local vehicle = Db.vehicle(plate)
    if not vehicle then return end

    local wear = vehicle.wear or {}
    wear.paint = math.max(wear.paint or 0, paint)

    -- Distribute the force of the impact to the core parts.
    --
    -- 'report.impact' comes from the client crash report; storing only the
    -- paint would let a car drive as well after a heavy crash as before. The
    -- numbers are in Config.Wear.crash.
    local hurt = Repair.applyCrash(wear, impact)

    Db.saveWear(plate, wear)

    -- Noticeable immediately, not only on the next entry.
    --
    -- 'Handling.apply' sets the wear once on entering, and at that point the
    -- crash had not happened yet. Without this line the car drives on until
    -- the driver gets out as if nothing happened - and the damage only shows
    -- after restarting the trip.
    if hurt then
        TriggerClientEvent('te_mechanic:wearChanged', src, plate, wear)
    end
end)

TE.callback.registerCb('te_mechanic:diagnose', function(source, cb, plate, report)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer or type(plate) ~= 'string' or type(report) ~= 'table' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    local workshopId = xPlayer.job and xPlayer.job.name
    if not workshopId or not Config.Workshops[workshopId] then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    local faults = Repair.diagnose(plate, report)
    local services = Repair.buildSteps(faults)

    -- Value and class from the net id, not from the report: the estimate must
    -- show the same number that later appears on the invoice.
    local value, class = Valuation.resolve(report.netId, report.vehicleClass)
    local total = Pricing.orderTotal(services, value, class, workshopId)

    -- The price PER item, so the total follows while the mechanic ticks and
    -- unticks service items. Computed with the same function as the total - it
    -- is additive over the items, so parts and whole agree.
    for _, fault in ipairs(faults) do
        local service = Pricing.findService(fault.service)
        local units = (service and service.perUnit and fault.count) or 1
        local single = Pricing.orderTotal({ fault.service }, value, class, workshopId)

        fault.price = single * units
        fault.units = units
    end

    -- THE TOWING FEE ALREADY BELONGS IN THE DIAGNOSIS WINDOW.
    --
    -- The estimate the CUSTOMER gets already contains the fee
    -- ('server/workshop/estimate.lua'). The mechanic's diagnosis window
    -- computes its headline from 'total' plus the ticked service items, so
    -- without it the sum would be exactly the towing fee below what he sends
    -- shortly after. Whoever is to collect the fee must see it first.
    --
    -- Same question, same answer as in the estimate: a continuable tow order of
    -- this workshop, and from it the sum of its fee lines. Two different paths
    -- to the same number would be exactly the mistake 'Lifecycle.feeTotal' is
    -- meant to prevent.
    local towOrder = Lifecycle.continuableTow(Repository.openForPlate(plate), workshopId)
    local towing = Lifecycle.feeTotal(towOrder)

    if towing > 0 then
        Log.debug('Diagnosis %s: tow order #%d is running, %d fee is added',
            plate, towOrder.id or 0, towing)
    end

    cb({
        ok       = true,
        faults   = faults,
        services = services,
        total    = total + towing,

        -- As a field of its own and NOT as another 'fault': the finding lists
        -- can be ticked or carry a severity, and the trip is neither - it
        -- happened and is fixed. The UI therefore shows it as a fixed line above
        -- the findings (web/src/features/diagnosis/DiagnosisPanel.jsx).
        towing   = towing > 0 and { label = L('tow.fee_line'), price = towing } or nil,
    })
end)

TE.callback.registerCb('te_mechanic:createRepairOrder', function(source, cb, request)
    if type(request) ~= 'table' or type(request.plate) ~= 'string'
        or type(request.services) ~= 'table' or #request.services == 0 then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    if #request.services > Config.Catalog.maxServices then
        Log.warn('Repair order from %s refused: %d services, %d allowed',
            tostring(source), #request.services, Config.Catalog.maxServices)
        return cb({ ok = false, reason = 'catalog.too_many' })
    end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    request.workshop = xPlayer.job and xPlayer.job.name
    request.type = Const.OrderType.REPAIR

    if not request.workshop or not Config.Workshops[request.workshop] then
        return cb({ ok = false, reason = 'general.no_permission' })
    end

    -- The order is for the car that is here, not for any plate typed in.
    if not Valuation.presentVehicle(source, request.plate, request.netId, Config.WorkGuard.orderReach) then
        return cb({ ok = false, reason = 'general.vehicle_not_found' })
    end

    request.vehicleValue, request.vehicleClass =
        Valuation.resolveFor(request.plate, request.netId, request.vehicleClass)

    -- The same check as for the catalog. Without it a repair order could
    -- contain ANY service id, including illegal ones in a legal workshop and
    -- ones for which the workshop has no station.
    local valid, offending, why = Availability.validateSelection(request.services,
        request.workshop, request.vehicleClass, nil)

    if not valid then
        -- As in the catalog and the estimate: reason and service name go into
        -- the log, otherwise the case cannot be cleared up later.
        local service = Pricing.findService(offending)
        local label = service and service.label or tostring(offending)

        Log.debug('rejected repair service %s (%s) from %s: %s, workshop %s, '
            .. 'vehicle class %s', tostring(offending), label, tostring(source),
            why or 'catalog.unavailable', tostring(request.workshop),
            tostring(request.vehicleClass))

        return cb({ ok = false, reason = why or 'catalog.unavailable' })
    end

    -- The customer of a repair order is the vehicle owner, not the mechanic
    -- who wrote it up. It is set HERE, never from the call: otherwise a
    -- mechanic could hang any order at any price on any owner.
    request.customerOverride = nil
    request.serverDiscount = nil
    request.consented = nil
    request.shownDeposit = nil

    local owner = Garage.vehicleOwner(request.plate)
    if owner and owner.identifier then request.customerOverride = owner.identifier end

    local order, reason = Lifecycle.create(source, request)
    if order and request.customerOverride then
        Repository.update(order, { customer = request.customerOverride })
    end
    if order then Lifecycle.tellCustomer(source, order, 'order.created_customer') end

    cb(order and { ok = true, order = order } or { ok = false, reason = reason })
end)
