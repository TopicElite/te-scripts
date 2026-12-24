local function notifyIdentifier(identifier, kind, key, ...)
    local xPlayer = TE.getPlayerByIdentifier(identifier)
    if not xPlayer then return end

    TriggerClientEvent('te_mechanic:notify', xPlayer.source, kind, key, ...)
end

local function warnAboutExpiringCustody()
    for _, warning in ipairs(Custody.warnings()) do
        notifyIdentifier(warning.order.customer, 'warning', 'custody.expires_soon',
            warning.order.plate, warning.hoursLeft)
    end
end

local function warnAboutLowStock()
    for workshopId in pairs(Config.Workshops) do
        local low = Stash.lowStock(workshopId)
        if #low > 0 then
            Log.debug('%s: %d parts below minimum stock', workshopId, #low)
        end
    end
end

CreateThread(function()
    -- Not before startup is through: without the tables every round would end
    -- in a SCRIPT ERROR, and on a failed start nothing may run at all.
    if not Bootstrap.awaitReady() then return end

    local intervalMs = Config.MaintenanceIntervalMinutes * 60 * 1000

    while true do
        Wait(intervalMs)

        local expired = Custody.expire()
        if expired > 0 then
            Log.debug('%d custody records expired', expired)
        end

        -- Book what the bank did not accept during an outage
        -- (server/bridge/banking.lua). Costs nothing while nothing is pending.
        local booked = Banking.flushPending()
        if booked > 0 then
            Log.info('%d pending credit(s) booked', booked)
        end
        Banking.flushRefunds()

        -- Fallback after an emergency repair.
        --
        -- It belongs here and not in a client thread: a client thread dies on
        -- reconnect, resource restart and despawn, and the temporary values would
        -- stay forever. The clock triggers it, not a player - same as the impound
        -- fallback further down.
        local fallen = Wear.sweepSelfRepair()
        if fallen > 0 then
            Log.debug('%d roadside repair(s) expired', fallen)
        end

        warnAboutExpiringCustody()
        warnAboutLowStock()
        Stations.sweep()

        -- Without this call a tow request nobody accepted stays open forever: the
        -- player is stuck with a broken car, and since only one open request per plate
        -- may exist, they cannot file a new one. The impound fallback depends on it.
        Towing.expire()

        -- What no event tells: a duty script changed somebody's duty, an event got lost.
        WorkshopKey.refreshAll(true)
    end
end)
