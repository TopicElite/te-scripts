-- Tracker and police report.
--
-- With a tracker: once the vehicle is hot-wired a police alert goes out, and the police on duty gets a
-- tracking on the map every Config.Tracker.interval seconds until the thief removes the tracker under
-- the bonnet. Without one: a witness calls with Config.Police.witnessChance, nothing more.

Tracker = {}

local bridge = exports.te_bridge

-- order.id -> true while it is being tracked
local live = {}

-- src -> GetGameTimer() from which a new removal attempt is allowed
local retry = {}

local function report(order, entity, withTracker)
    local pos = GetEntityCoords(entity)

    -- Police alert through te_bridge (area `dispatch`): a dispatch script, else a message to the jobs.
    local ok, err = pcall(function()
        bridge:dispatch({
            title    = Config.Police.title,
            text     = withTracker and L('dispatch_tracker') or L('dispatch_witness'),
            code     = Config.Police.code,
            kind     = 'vehicle_theft',
            priority = 2,
            coords   = pos,
            jobs     = Config.Police.jobs,
            fields   = { { label = L('field_vehicle'), value = order.label }, { label = L('field_plate'), value = order.plate } },
        })
    end)
    if not ok then Log.Warn('te_carsteal:tracker', 'dispatch failed: %s', tostring(err)) end

    Report.Log('Reported', order.src or order.identifier, 'vehicle', order.label,
        'plate', order.plate, 'kind', withTracker and 'tracker' or 'witness')
end

local function ping(order)
    if not live[order.id] then return end

    local entity = Orders.VehicleOf(order)
    if not entity then return Tracker.Stop(order) end

    local pos = GetEntityCoords(entity)
    local data = {
        id = order.id, x = pos.x, y = pos.y, z = pos.z,
        label = order.label, plate = order.plate, colour = order.colour,
        radius = Config.Tracker.radius,
    }

    for _, src in ipairs(FW.GetPolice()) do
        TriggerClientEvent('te_carsteal:ping', src, data)
    end

    SetTimeout(Config.Tracker.interval * 1000, function() ping(order) end)
end

function Tracker.OnTaken(order)
    local entity = Orders.VehicleOf(order)
    if not entity then return end

    if order.tracker then
        report(order, entity, true)
        live[order.id] = true
        ping(order)
    elseif math.random() < Config.Police.witnessChance then
        report(order, entity, false)
    end
end

function Tracker.Stop(order)
    if not live[order.id] then return end
    live[order.id] = nil

    local entity = Orders.VehicleOf(order)
    local pos = entity and GetEntityCoords(entity)

    for _, src in ipairs(FW.GetPolice()) do
        TriggerClientEvent('te_carsteal:pingEnd', src, order.id, pos and { x = pos.x, y = pos.y, z = pos.z } or nil)
    end
end

-- The tracking belongs to the vehicle, not to the thief: it goes on while his connection is gone. Both
-- stay as hooks for orders.lua.
function Tracker.Pause() end
function Tracker.Resume() end

local function gameSetup()
    local g = Config.Tracker.game
    return { rounds = g.rounds, start = g.start, pads = g.pads, misses = g.misses, seconds = g.seconds }
end

--- Starts removing. Answer: { ok, round } or { ok = false, reason }.
TE.callback.register('te_carsteal:tracker:begin', function(src, netId)
    if not Security.Cooldown('tracker:begin', 1500, src) then return { ok = false, reason = 'busy' } end

    local order = Orders.ByNet(tonumber(netId) or -1)
    if not order or order.over or order.stage ~= 'taken' or order.src ~= src then
        return { ok = false, reason = 'failed' }
    end

    local entity = Orders.VehicleOf(order)
    if not entity or not Security.DistanceCheck(src, GetEntityCoords(entity), 4.5) then
        return { ok = false, reason = 'too_far' }
    end

    if GetVehiclePedIsIn(GetPlayerPed(src), false) ~= 0 then return { ok = false, reason = 'failed' } end
    if #GetEntityVelocity(entity) > 0.5 then return { ok = false, reason = 'tracker_moving' } end

    if not order.tracker or order.trackerOut then return { ok = false, reason = 'tracker_none', soft = true } end

    if (retry[src] or 0) > GetGameTimer() then return { ok = false, reason = 'tracker_wait' } end

    local round, why = Games.Deal(src, {
        game    = 'tracker',
        purpose = 'tracker',
        setup   = gameSetup(),
        spot    = GetEntityCoords(entity),
        reach   = 6.0,
        tries   = { n = 6, perMs = 600000 },
    })
    if not round then return { ok = false, reason = why == 'tries' and 'tracker_wait' or 'failed' } end

    return { ok = true, round = round }
end)

TE.callback.register('te_carsteal:tracker:finish', function(src, netId, id, result)
    local order = Orders.ByNet(tonumber(netId) or -1)
    if not order or order.over or order.src ~= src or order.trackerOut then
        Games.Void(src)
        return { ok = false, reason = 'failed' }
    end

    local ok = Games.Settle(src, id, result)
    if not ok then
        retry[src] = GetGameTimer() + Config.Tracker.retry * 1000
        return { ok = false, reason = 'tracker_failed' }
    end

    order.trackerOut = true
    Tracker.Stop(order)
    Orders.Push(order)

    Report.Log('TrackerRemoved', src, 'vehicle', order.label, 'plate', order.plate)

    return { ok = true, message = L('tracker_removed') }
end)

AddEventHandler('playerDropped', function()
    retry[source] = nil
end)
