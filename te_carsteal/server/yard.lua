-- Yard and inspection. The thief drives up, the buyer looks at the vehicle and names the price; the
-- payout only comes with the confirmation.
--
-- Only the server works out the values: body and engine it reads from the vehicle itself.

local function yardOf(order)
    return Config.Yards[order.yard]
end

local function policeNear(coords, except)
    for _, src in ipairs(FW.GetPolice()) do
        if src ~= except then
            local ped = GetPlayerPed(src)
            if ped ~= 0 and #(GetEntityCoords(ped) - coords) <= Config.Inspection.policeRadius then return true end
        end
    end

    return false
end

--- Deduction in percent for a condition 0-1000.
local function wear(value, perHundred)
    value = math.max(0, math.min(1000, value))
    return math.ceil((1000 - value) / 100) * perHundred
end

--- Check before presenting and before the payout. Returns order, entity, yard or nil and the reason.
local function check(src)
    local order = ActiveOrders[src]
    if not order or order.over or order.paying or order.stage ~= 'taken' then return nil, 'failed' end

    local entity = Orders.VehicleOf(order)
    if not entity then return nil, 'failed' end

    local ped = GetPlayerPed(src)
    if GetVehiclePedIsIn(ped, false) ~= entity or GetPedInVehicleSeat(entity, -1) ~= ped then
        return nil, 'yard_not_driver'
    end

    local yard = yardOf(order)
    if #(GetEntityCoords(entity) - yard.coords) > Config.Inspection.radius + 3.0 then return nil, 'too_far' end

    if order.tracker and not order.trackerOut then return nil, 'yard_tracker' end
    if policeNear(yard.coords, src) then return nil, 'yard_wait_police' end

    return order, entity, yard
end

--- Engine and body, read by the server. Some builds do not have the natives on the server (then 0);
--- only then counts what the client reports, within the limits GTA sets. Reporting less only hurts
--- oneself.
local function healthOf(entity, claimed)
    claimed = type(claimed) == 'table' and claimed or {}

    local function read(native)
        local ok, value = pcall(native, entity)
        return ok and type(value) == 'number' and value or 0
    end
    local function limited(value)
        value = tonumber(value) or 0.0
        return value == value and math.max(0.0, math.min(1000.0, value)) or 0.0
    end

    local body, engine = read(GetVehicleBodyHealth), read(GetVehicleEngineHealth)
    if body == 0 and engine == 0 then return limited(claimed.body), limited(claimed.engine) end
    return body, engine
end

local function appraise(order, entity, claimed)
    local cfg = Config.Inspection
    local body, engine = healthOf(entity, claimed)

    local lines = {}
    local percent = 100

    local bodyCut = wear(body, cfg.bodyPerHundred)
    lines[#lines + 1] = { label = L('line_body'), value = math.floor(body / 10) .. ' %', delta = -bodyCut }
    percent = percent - bodyCut

    local engineCut = wear(engine, cfg.enginePerHundred)
    lines[#lines + 1] = { label = L('line_engine'), value = math.floor(math.max(0, engine) / 10) .. ' %', delta = -engineCut }
    percent = percent - engineCut

    local minutesLeft = math.floor(math.max(0, order.endsAt - os.time()) / 60)
    local bonus = math.min(cfg.earlyBonusMax, math.floor(minutesLeft * cfg.earlyBonusPerMinute))
    lines[#lines + 1] = { label = L('line_lead'), value = minutesLeft .. ' min', delta = bonus }
    percent = percent + bonus

    lines[#lines + 1] = { label = L('line_tracker'), value = L(order.tracker and 'line_tracker_out' or 'line_tracker_none'), delta = 0 }

    percent = math.max(0, percent)
    local pay = math.floor(order.pay * percent / 100)
    local gain = math.floor((Config.Reputation.gain[order.tier] or 8) * math.min(1, percent / 100) + 0.5)

    return {
        lines   = lines,
        base    = order.pay,
        percent = percent,
        pay     = pay,
        gain    = math.max(1, gain),
        engine  = engine,
    }
end

TE.callback.register('te_carsteal:yard:present', function(src, claimed)
    if not Security.Cooldown('yard:present', 1500, src) then return { ok = false, reason = 'busy' } end

    local order, entity = check(src)
    if not order then return { ok = false, reason = entity } end

    local result = appraise(order, entity, claimed)
    if result.engine < Config.Inspection.minEngine then return { ok = false, reason = 'yard_engine' } end

    return {
        ok      = true,
        vehicle = order.label,
        plate   = order.plate,
        colour  = order.colour,
        yard    = yardOf(order).label,
        lines   = result.lines,
        base    = result.base,
        percent = result.percent,
        pay     = result.pay,
        gain    = result.gain,
        account = Config.PayoutAccount,
    }
end)

TE.callback.register('te_carsteal:yard:accept', function(src, claimed)
    if not Security.Cooldown('yard:accept', 2000, src) then return { ok = false, reason = 'busy' } end

    local order, entity = check(src)
    if not order then return { ok = false, reason = entity } end

    -- Worked out again: something may have happened between presenting and confirming.
    local result = appraise(order, entity, claimed)
    if result.engine < Config.Inspection.minEngine then return { ok = false, reason = 'yard_engine' } end

    -- Paid first: a framework without dirty money (QBCore, Qbox) books nothing on that account, and the vehicle would be
    -- gone for nothing. `paying` keeps a second confirmation out meanwhile.
    order.paying = true
    local paid = result.pay <= 0 or FW.AddMoney(src, Config.PayoutAccount, result.pay, L('booking_payout'))
    order.paying = nil
    if not paid then
        Log.Warn('te_carsteal:yard', 'nothing could be paid into the account %s, set PayoutAccount to one of your framework', Config.PayoutAccount)
        return { ok = false, reason = 'yard_no_account' }
    end
    Orders.Complete(order)

    local points, rankUp = Reputation.Delivered(order.identifier, result.gain, result.pay)
    local _, tier = Orders.Tier(points)

    Report.Log('Delivered', src, 'vehicle', order.label, 'plate', order.plate,
        'condition', result.percent .. ' %', 'payout', Report.Money(result.pay), 'reputation', ('+%d (%d)'):format(result.gain, points),
        'Abnahme', yardOf(order).label)

    local message = L('yard_done', Report.Money(result.pay), result.gain)
    if rankUp then Notify(src, L('yard_rank_up', tier.label), 'success') end

    return { ok = true, message = message }
end)
