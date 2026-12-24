-- Bell sign, alarm system and cancelling from the house UI.

RegisterNUICallback('housing/getSettingsData', function(data, cb)
    if not data or not data.house_id then return cb(false) end

    CreateThread(function()
        local settings = TE.callback.await('settings:data', data.house_id)

        if not settings or not settings.success then
            Notify({
                description = settings and settings.message or Lang.settings.no_data,
                type = 'error',
            })
            return cb(false)
        end

        cb(settings)
    end)
end)

RegisterNUICallback('housing/setBellSign', function(data, cb)
    if not data or not data.house_id or not data.icon or not data.colour then return cb(false) end

    TriggerServerEvent('te_housing:settings:bellSign', data.house_id, data.icon, data.colour)
    SetTimeout(250, function() cb(true) end)
end)

-- The UI does send the current stage along, but the server reads it from its own table.
RegisterNUICallback('housing/upgradeAlarm', function(data, cb)
    if not data or not data.house_id then return cb(false) end

    CreateThread(function()
        local price = ConfirmPrice(Lang.settings.alarm_title, data.price)
        if price then
            TriggerServerEvent('te_housing:settings:alarmUpgrade', data.house_id, price)
            Wait(250)
        end
        cb(true)
    end)
end)

-- Sale and cancellation run over the same button and are both final, so a confirmation with the amount at stake
-- comes first.
RegisterNUICallback('housing/stopContract', function(data, cb)
    if not data or not data.house_id then return cb(false) end
    if not GetCatalog(data.house_id) then return cb(false) end

    local info = GetHouseOwner(data.house_id)
    if not info then return cb(false) end

    CreateThread(function()
        local title, text, button
        local payout = math.floor(info.kaution or 0)

        if info.type == 'rented' then
            title  = Lang.contract.confirm_rent_title:format(data.house_id)
            text   = Lang.contract.confirm_rent_text:format(TE.money(payout))
            button = Lang.contract.confirm_rent_button
        else
            payout = math.floor((info.kaution or 0) * ((Economy.Price(Economy.Keys.sell) or 0) / 100))
            title  = Lang.contract.confirm_sell_title:format(data.house_id)
            text   = Lang.contract.confirm_sell_text:format(TE.money(payout))
            button = Lang.contract.confirm_sell_button
        end

        if not OpenConfirm(title, text, button, true) then
            return cb(false)
        end

        TriggerServerEvent('te_housing:contract:stop', data.house_id, payout)

        -- Refused (the amount changed meanwhile): the house is still theirs, nobody walks out.
        local waited = 0
        while GetHouseOwner(data.house_id) and waited < 5000 do
            Wait(250)
            waited = waited + 250
        end
        cb(true)
        if GetHouseOwner(data.house_id) then return end

        if IsUIOpen then SetDisplayMenu(false) end
        LeaveHouse()
    end)
end)
