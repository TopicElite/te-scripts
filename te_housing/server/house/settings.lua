-- Bell sign, alarm system and terminating the contract.

local RES = GetCurrentResourceName()

local function wholePrice(key)
    local price = Economy.Price(key)
    return price and math.floor(price) or nil
end

--- The upgradable stages for the UI. Stage 0 is the factory state and does not show
--- up there, it cannot be bought.
local function alarmStages()
    local stages = {}

    for _, row in ipairs(Config.Alarm) do
        if row.stage > 0 then
            stages[#stages + 1] = { level = row.stage, dispatch = row.dispatch or 0, price = wholePrice(Economy.AlarmKey(row.stage)) }
        end
    end

    table.sort(stages, function(a, b) return a.level < b.level end)

    return stages
end

--- How likely a burglary in this house reaches the police. A system without power
--- reports nothing, no matter how far it is upgraded.
function Housing.AlarmChance(houseId)
    if not Upkeep.HasPower(houseId) then return 0 end

    local house = Houses[houseId]
    local row = Housing.AlarmStage(house and house.alarm or 0)

    return row and row.dispatch or 0
end

TE.callback.register('settings:data', function(src, houseId)
    houseId = houseId and tostring(houseId)
    local house = houseId and Houses[houseId]
    if not house then
        return { success = false, message = Lang.common.no_house }
    end

    local ok, reason = Housing.Perm(src, houseId, 'settings')
    if not ok then
        return { success = false, message = reason }
    end

    local stages = alarmStages()
    local now = os.time()
    local rented = house.type == 'rented'

    return {
        success = true,
        settings = {
            icon   = house.settings.icon or 'icon_1',
            colour = house.settings.colour or 'red',
        },
        alarm = {
            stage    = house.alarm,
            chance   = Housing.AlarmChance(houseId),
            maxStage = Housing.AlarmMax(),
            stages   = stages,
        },
        contract = {
            type          = house.type,
            kaution       = house.kaution,
            ownerName     = house.ownerName or Lang.common.unknown,
            nextDue       = rented and (Housing.DateFormat(house.rent_date) or '-') or nil,
            isOverdue     = rented and house.rent_date ~= nil and house.rent_date <= now or false,
            rentEnd       = rented and (Housing.DateFormat(house.rent_end) or '-') or nil,
            remainingDays = rented and house.rent_end and math.max(0, math.ceil((house.rent_end - now) / 86400)) or 0,
            duration      = rented and (Housing.DateFormat(house.rent_date) or 0) or 0,
        },
    }
end)

RegisterNetEvent('te_housing:settings:bellSign', function(houseId, icon, colour)
    local src = source
    if type(houseId) ~= 'string' then return end

    local ok, reason = Housing.Perm(src, houseId, 'settings')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    if type(icon) ~= 'string' or not icon:match('^icon_%d$') or not Housing.BellColour(colour) then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    local settings = { icon = icon, colour = colour }

    if not Housing.Set(houseId, 'settings', json.encode(settings)) then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    Houses[houseId].settings = settings
    Housing.Sync()

    Notify({ target = src, description = Lang.settings.bellsign_saved, type = 'success' })

    Audit.Log('BellSign', src, houseId, 'Icon', settings.icon, 'Colour', colour)
end)

-- The stage comes from our own table, not from the call: a client could otherwise skip
-- all stages for the price of the last one.
local function alarmUpgrade(src, houseId, seen)
    local ok, reason = Housing.Perm(src, houseId, 'settings')
    if not ok then
        return Notify({ target = src, description = reason, type = 'error' })
    end

    if not Security.Cooldown('te_housing:upgrade', Config.UpgradeCooldown * 1000, src) then
        return Notify({
            target = src,
            description = Lang.settings.upgrade_wait:format(Config.UpgradeCooldown),
            type = 'error',
        })
    end

    local house = Houses[houseId]
    local nextStage = house.alarm + 1
    local cfg = Housing.AlarmStage(nextStage)

    if not cfg or nextStage <= 0 then
        return Notify({ target = src, description = Lang.settings.alarm_max, type = 'error' })
    end

    local price = Economy.Price(Economy.AlarmKey(nextStage))
    if not price then
        return Notify({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end
    price = math.floor(price)
    if not Money.Agreed(src, price, seen) then return end

    local balance = Money.Balance(src)
    if balance < price then
        return Notify({
            target = src,
            description = Lang.settings.alarm_money:format(Audit.Money(price - balance)),
            type = 'error',
        })
    end

    if price > 0 and not Money.Remove(src, price, Lang.booking.alarm:format(houseId)) then
        return Notify({ target = src, description = Lang.settings.alarm_pay_fail, type = 'error' })
    end

    if not Housing.Set(houseId, 'alarm', nextStage) then
        if price > 0 then Money.Add(src, price, Lang.booking.alarm_refund:format(houseId)) end
        Log.Error(RES, 'could not raise the alarm stage of house %s', houseId)
        return Notify({ target = src, description = Lang.settings.alarm_fail, type = 'error' })
    end

    house.alarm = nextStage
    Housing.Sync()

    Notify({
        target = src,
        description = Lang.settings.alarm_done:format(Audit.Money(price), nextStage),
        type = 'success',
    })

    Housing.PaymentSlip(src, 'success', houseId, price, Lang.payment.alarm)

    Audit.Log('AlarmUpgrade', src, houseId,
        'Stage', ('%d → %d'):format(nextStage - 1, nextStage),
        'Price', Audit.Money(price))
end

RegisterNetEvent('te_housing:settings:alarmUpgrade', function(houseId, seen)
    local src = source
    if type(houseId) ~= 'string' then return end

    Security.OnHouse(src, houseId, function() alarmUpgrade(src, houseId, seen) end)
end)

RegisterNetEvent('te_housing:contract:stop', function(houseId, seen)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:contract', 3000, src) then return end

    local house = Houses[houseId]
    if not house then
        return Notify({ target = src, description = Lang.contract.already_ended, type = 'error' })
    end

    if house.owner ~= FW.GetIdentifier(src) then
        return Notify({ target = src, description = Lang.contract.not_owner, type = 'error' })
    end

    local contractType = house.type
    local kaution = math.floor(house.kaution or 0)

    if contractType ~= 'rented' and contractType ~= 'bought' then
        return Notify({ target = src, description = Lang.contract.already_ended, type = 'error' })
    end

    local sellPct = 0
    if contractType == 'bought' then sellPct = Economy.Price(Economy.Keys.sell) end
    if not sellPct then
        return Notify({ target = src, description = Lang.common.price_unavailable, type = 'error' })
    end

    -- What the owner gets back was named in the question before; the house is only given up for that.
    local payout = contractType == 'bought' and math.floor(kaution * (sellPct / 100)) or kaution
    if not Money.Agreed(src, payout, seen) then return end

    if not Housing.Delete(houseId, 'contract_stop') then
        Log.Error(RES, 'could not end the %s contract of house %s', contractType, houseId)
        return Notify({ target = src, description = Lang.contract.cancel_failed, type = 'error' })
    end

    if contractType == 'rented' then
        local paid = kaution <= 0
            or Money.PayFromJob(Config.Agents.job, src, kaution, Lang.booking.deposit_refund:format(houseId))

        Notify({
            target = src,
            description = paid and Lang.contract.rent_cancelled:format(Audit.Money(kaution))
                or Lang.contract.rent_payout_bad:format(Audit.Money(kaution)),
            type = paid and 'success' or 'error',
        })

        Audit.Log('ContractCancelled', src, houseId,
            'Deposit', Audit.Money(kaution),
            'Paid out', paid and true or false)
        return
    end

    local paid = payout <= 0 or Money.Add(src, payout, Lang.booking.house_sale:format(houseId))

    if payout <= 0 then
        Log.Warn(RES, 'house %s was sold but its purchase price in the database is %s', houseId, tostring(kaution))
    end

    Notify({
        target = src,
        description = paid and Lang.contract.sold:format(Audit.Money(payout)) or Lang.contract.sold_payout_bad:format(Audit.Money(payout)),
        type = paid and 'success' or 'error',
    })

    Audit.Log('HouseSold', src, houseId,
        'Price in the contract', Audit.Money(kaution),
        'Payout', Audit.Money(payout),
        'Paid out', paid and true or false)
end)
