-- Contact (sells the access) and buyer (takes the goods).

local function near(src, place, reach)
    return Security.DistanceCheck(src, vec3(place.x, place.y, place.z), reach or 6.0)
end

--- What the contact says. status: open | running | cooldown | units
local function brief(src)
    local phase = Heist.Phase()
    local S = Heist.State
    local mine = S.leader and S.leader == FW.GetIdentifier(src)

    local status, note = 'open', nil
    if phase == 'cooldown' then
        status, note = 'cooldown', TE.locale('contract_cooldown', Heist.CooldownText())
    elseif phase == 'contract' or phase == 'breached' then
        status = mine and 'mine' or 'running'
        note = not mine and TE.locale('contract_running') or nil
    else
        local missing = Heist.MissingUnits()
        if missing then status, note = 'units', TE.locale('contract_units', missing) end
    end

    return {
        ok      = true,
        status  = status,
        note    = note,
        fee     = Config.Contract.fee,
        account = Config.Contract.account,
        window  = Config.Contract.window,
        left    = mine and phase == 'contract' and math.max(0, S.contractUntil - os.time()) or nil,
        phase   = phase,
        balance = FW.GetMoney(src, Config.Contract.account),
    }
end

TE.callback.register('te_humanelabs:contract:open', function(src)
    if not near(src, Config.Contract.place) then return { ok = false, reason = 'too_far' } end
    return brief(src)
end)

local buying = false

TE.callback.register('te_humanelabs:contract:buy', function(src)
    if not Security.Cooldown('contract:buy', 3000, src) then return { ok = false, reason = 'busy' } end
    if not near(src, Config.Contract.place) then return { ok = false, reason = 'too_far' } end
    if not Heist.Ready() then return { ok = false, reason = 'busy' } end

    local b = brief(src)
    if b.status ~= 'open' then return { ok = false, reason = 'failed', error = b.note } end

    -- There is one contract. Paying may wait, and a second buyer meanwhile would pay for nothing.
    if buying then return { ok = false, reason = 'busy' } end
    buying = true
    local paid = FW.RemoveMoney(src, Config.Contract.account, Config.Contract.fee, TE.locale('booking_contract'))
    buying = false
    if not paid then
        return { ok = false, reason = 'contract_money', args = { Audit.Money(Config.Contract.fee) } }
    end

    Heist.StartContract(src)
    Audit.Log('ContractTaken', src, 'fee', Config.Contract.fee, 'minutes', Config.Contract.window)

    local answer = brief(src)
    answer.message = TE.locale('contract_done', Config.Contract.window)
    return answer
end)

-- ---------------------------------------------------------------- Buyer

--- Trunk of the vehicle last driven, if it stands close enough.
local function lastTrunk(src)
    local ped = GetPlayerPed(src)
    local veh = GetVehiclePedIsIn(ped, true)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return nil end
    if #(GetEntityCoords(veh) - GetEntityCoords(ped)) > Config.Buyer.vehicleRange then return nil end

    return Inv.Trunk(veh)
end

local function goodsList(src)
    local trunk = lastTrunk(src)
    local rows, total = {}, 0

    for item, goods in pairs(Config.Goods) do
        local mine = Inv.Count(src, item)
        local stored = trunk and Inv.TrunkCount(trunk, item) or 0

        if mine + stored > 0 then
            rows[#rows + 1] = {
                item = item, label = goods.label, price = goods.price,
                pocket = mine, trunk = stored, sum = (mine + stored) * goods.price,
            }
            total = total + (mine + stored) * goods.price
        end
    end

    table.sort(rows, function(a, b) return a.sum > b.sum end)
    return rows, total, trunk
end

TE.callback.register('te_humanelabs:buyer:open', function(src)
    if not near(src, Config.Buyer.place, Config.Buyer.vehicleRange) then return { ok = false, reason = 'too_far' } end

    local rows, total, trunk = goodsList(src)
    return { ok = true, rows = rows, total = total, trunk = trunk ~= nil, account = Config.Buyer.account }
end)

TE.callback.register('te_humanelabs:buyer:sell', function(src)
    if not Security.Cooldown('buyer:sell', 3000, src) then return { ok = false, reason = 'busy' } end
    if not near(src, Config.Buyer.place, Config.Buyer.vehicleRange) then return { ok = false, reason = 'too_far' } end

    local rows, _, trunk = goodsList(src)
    if #rows == 0 then return { ok = false, reason = 'sell_nothing' } end

    -- Paid is what actually went out.
    local paid, sold = 0, 0
    for _, row in ipairs(rows) do
        if row.pocket > 0 and Inv.Remove(src, row.item, row.pocket) then
            row.fromPocket = true
            paid = paid + row.pocket * row.price
            sold = sold + row.pocket
        end
        if row.trunk > 0 and trunk and Inv.TrunkRemove(trunk, row.item, row.trunk) then
            row.fromTrunk = true
            paid = paid + row.trunk * row.price
            sold = sold + row.trunk
        end
    end

    if paid <= 0 then return { ok = false, reason = 'failed' } end

    -- A framework without dirty money (QBCore, Qbox) books nothing on that account: then the goods go back.
    if not FW.AddMoney(src, Config.Buyer.account, paid, TE.locale('booking_goods')) then
        for _, row in ipairs(rows) do
            if row.fromPocket then Inv.Add(src, row.item, row.pocket) end
            if row.fromTrunk then Inv.TrunkAdd(trunk, row.item, row.trunk) end
        end
        Log.Warn('te_humanelabs:contract', 'nothing could be paid into the account %s, set Buyer.account to one of your framework', Config.Buyer.account)
        return { ok = false, reason = 'sell_no_account' }
    end
    Audit.Log('GoodsSold', src, 'pieces', sold, 'earned', paid)

    return { ok = true, rows = {}, total = 0, trunk = trunk ~= nil, account = Config.Buyer.account,
        message = TE.locale('sell_done', Audit.Money(paid)) }
end)
