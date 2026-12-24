Fallback = {}

-- The roadside fallback.
--
-- Tuning always needs a mechanic, that is the point of the job. But someone
-- who can no longer drive cannot wait for the next shift. So there is a way
-- to repair without a workshop - with three conditions, so it does not
-- devalue the job:
--
--   1. Only when really no workshop is staffed, and for long enough
--   2. Clearly more expensive than the regular way
--   3. Only basic function - looks, wear and service book stay as they are.
--      The car drives again, nothing more.
--
-- The numbers are placeholders and live in Config.Fallback.

-- Since when no workshop has been staffed. nil means: someone is there now.
--
-- At start the clock is set to now and not nil: a freshly started server is
-- unstaffed until someone goes on duty. With nil the fallback would be open
-- right after a restart.
local unstaffedSince = os.time()

local SAMPLE_SECONDS = 60

local function config()
    return Config.Fallback or {}
end

local function enabled()
    return config().enabled == true
end

--- How long nobody has been on duty, in minutes.
function Fallback.unstaffedMinutes()
    if not unstaffedSince then return 0 end
    return (os.time() - unstaffedSince) / 60
end

--- Where the player stands, if at an allowed place. An empty list in the
--- config means "anywhere" - then there is nothing to check.
local function locationFor(coords)
    local locations = config().locations

    if type(locations) ~= 'table' or #locations == 0 then
        return { label = '' }
    end

    for _, entry in ipairs(locations) do
        if entry.coords and #(coords - entry.coords) <= (entry.radius or 25.0) then
            return entry
        end
    end

    return nil
end

--- What the fallback costs: the regular price for engine and body, with the
--- surcharge from Config.Pricing on top.
---
--- The surcharge is deliberately NOT in Config.Fallback: it is a price
--- surcharge like the one for illegal work, and two places holding the same
--- number drift apart sooner or later.
function Fallback.price(vehicleValue, vehicleClass)
    local base = Pricing.orderTotal({ 'engine', 'body' }, vehicleValue, vehicleClass, nil)
    return Pricing.applySurcharge(base, 'fallback')
end

--- Whether the fallback is open right now. Returns the reason on no, so the
--- player does not have to guess.
function Fallback.isOpen(coords)
    -- SWITCHED OFF is different from STAFFED.
    --
    -- 'fallback.unavailable' means "a workshop is on duty - go there". With the
    -- fallback switched off entirely (Config.Fallback.enabled) that would be the
    -- wrong answer: the player would look for a workshop that does not exist
    -- instead of learning that this path is closed.
    if not enabled() then return false, 'fallback.disabled' end
    if not Economy.allPriced({ 'engine', 'body' }) then return false, 'economy.no_price' end

    if Towing.isAnyoneOnDuty() then return false, 'fallback.unavailable' end

    if Fallback.unstaffedMinutes() < (config().unstaffedMinutes or 30) then
        return false, 'fallback.unavailable'
    end

    if coords and not locationFor(coords) then
        return false, 'general.too_far_away'
    end

    return true
end

--- What the fallback actually restores. Comes from the config, so you can
--- adjust how makeshift the result should be.
function Fallback.restores()
    local restores = config().restores or {}

    return {
        engine = restores.engine ~= false,
        body   = restores.body ~= false,
        tires  = restores.tires ~= false,
        health = config().restoreHealth or 600.0,
        holdsMinutes = config().holdsMinutes or 0,
    }
end

local function playerCoords(source)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end
    return GetEntityCoords(ped)
end

local function charge(xPlayer, amount)
    if amount <= 0 then return true end
    -- Bank first, then cash, with a readable line on the statement.
    return (Banking.chargeCustomer(xPlayer.source, amount, Banking.reason('fallback'))) == true
end

-- The state for display: is it open, what does it cost. Asked before the
-- player sees the progress bar - an emergency repair that fails on money at
-- the end is the worst way to find out.
TE.callback.registerCb('te_mechanic:fallbackState', function(source, cb, netId, vehicleClass)
    local coords = playerCoords(source)
    if not coords then return cb({ ok = false, reason = 'general.internal_error' }) end

    local open, reason = Fallback.isOpen(coords)
    if not open then return cb({ ok = false, reason = reason }) end

    -- The server resolves value and class. From the client,
    -- 'vehicleValue = 1' would make the repair cost the minimum price.
    local value, class = Valuation.resolve(netId, vehicleClass)

    cb({ ok = true, price = Fallback.price(value, class) })
end)

TE.callback.registerCb('te_mechanic:fallbackRepair', function(source, cb, plate, netId, vehicleClass)
    if type(plate) ~= 'string' then
        return cb({ ok = false, reason = 'general.internal_error' })
    end

    -- Only repair what the player is actually standing at.
    if not Permissions.standsAt(source, plate, 8.0) then
        return cb({ ok = false, reason = 'general.too_far_away' })
    end

    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({ ok = false, reason = 'general.internal_error' }) end

    local coords = playerCoords(source)
    if not coords then return cb({ ok = false, reason = 'general.internal_error' }) end

    -- Checked again, not just on display: someone may have gone on duty between
    -- opening the menu and the end of the progress bar.
    local open, reason = Fallback.isOpen(coords)
    if not open then return cb({ ok = false, reason = reason }) end

    -- Bound to the plate: the net id alone would again be a client claim, and
    -- with a compact's net id the repair on a supercar would cost the compact
    -- price.
    local value, class = Valuation.resolveFor(plate, netId, vehicleClass)
    local price = Fallback.price(value, class)
    if not charge(xPlayer, price) then
        return cb({ ok = false, reason = 'quote.deposit_failed' })
    end

    local trimmed = Const.Plate(plate)
    local restores = Fallback.restores()

    -- THE FALLBACK TIMER RUNS ON THE SERVER.
    --
    -- A client thread that waits 'holdsMinutes' and then drops the engine dies
    -- on reconnect, resource restart and despawn - whoever reconnected would
    -- drive on with the repair forever. Same defect as with the roadside
    -- emergency repair, fixed in the same place: 'Wear.markPatched' stores the
    -- marker in the wear data of the vehicle table, the maintenance loop
    -- triggers the fallback (server/vehicle/wear.lua).
    --
    -- 'locks = false' on purpose: the fallback is the safety net for the night.
    -- A lock "once per vehicle until the workshop" as for the emergency repair
    -- would strand exactly the players it exists for - nobody is on duty to
    -- lift it. An ALREADY EXISTING lock stays anyway: 'Wear.markPatched'
    -- inherits it.
    --
    -- The state BEFORE the repair is read there; the 'netId' has already been
    -- checked against the plate above.
    local marker = Wear.markPatched(trimmed, {
        kind = 'fallback',
        by = xPlayer.identifier,
        netId = netId,
        holdsMinutes = restores.holdsMinutes or 0,
        locks = false,
    })

    -- Without a row in the vehicle table there is no marker - nothing falls
    -- back, and that should be logged instead of happening silently.
    if not marker then
        Log.debug('Roadside fallback on %s: no marker set (vehicle not in '
            .. 'the vehicle table or not found) - no fallback timer',
            trimmed)
    end

    Log.debug('Roadside fallback: %s (%s) on %s for %d, engine %.0f, body %.0f '
        .. 'before the repair, fallback timer %s',
        xPlayer.getName(), xPlayer.identifier, trimmed, price,
        marker and marker.engine or 0, marker and marker.body or 0,
        (restores.holdsMinutes or 0) > 0 and (restores.holdsMinutes .. ' min') or 'off')

    cb({ ok = true, price = price, restores = restores })
end)

-- Check once a minute whether anyone is on duty. That is the cheapest way to
-- answer "how long has nobody been there": it cannot be answered from an
-- event, because going off duty also happens by logging out.
CreateThread(function()
    -- Do not start at all when the fallback is off.
    --
    -- A thread that cannot do anything should not run - and the answer does
    -- not change, because 'Config.Fallback.enabled' is read when the resource
    -- starts.
    if not enabled() then
        Log.debug('Roadside fallback is switched off - the duty clock does not run')
        return
    end
    if not Bootstrap.awaitReady() then return end

    while true do
        Wait(SAMPLE_SECONDS * 1000)

        if Towing.isAnyoneOnDuty() then
            unstaffedSince = nil
        elseif not unstaffedSince then
            unstaffedSince = os.time()
        end
    end
end)
