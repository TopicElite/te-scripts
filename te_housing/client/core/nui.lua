-- Bridge to the UI: focus, the house data and the callbacks that belong to no area of their own.

local function bellSignMap()
    local out = {}
    for _, row in ipairs(Config.BellSignColours) do
        out[row.name] = row.colour
    end
    return out
end

local function alarmMap()
    local out = {}
    for _, row in ipairs(Config.Alarm) do
        out[row.stage] = { dispatch = row.dispatch or 0, price = row.stage > 0 and Economy.Price(Economy.AlarmKey(row.stage)) or 0 }
    end
    return out
end

function SetDisplayMenu(show)
    IsUIOpen = show
    if show then TakeNuiFocus() else DropNuiFocus() end
    SetCursorLocation(0.5, 0.5)
    SendToNui('ToggleUI', show)
end

--- Everything the house UI needs when it opens. data is the catalogue entry, info the state of the allocated
--- house.
function SetHouseData(data)
    if not data or not data.enter then return end

    local posts = TE.callback.await('posts:list', data.house_id)
    if not IsUIOpen then return end

    local info = GetHouseOwner(data.house_id)
    local street = GetStreetNameAtCoord(data.enter.x, data.enter.y, data.enter.z)

    -- Only hides the log entry, the server does the check itself. On a copy, the entry in OwnedHouses belongs to
    -- the sync.
    if info then
        local view = {}
        for key, value in pairs(info) do view[key] = value end

        local player = FW.GetPlayerData()
        view.isOwner = player ~= nil and info.owner == player.identifier
        info = view
    end

    SendToNui('SetHouseData', {
        -- The single rights of a key, as the residents management offers them.
        keyRights = Config.KeyRights,
        street   = GetStreetNameFromHashKey(street),
        info     = info,
        posts    = type(posts) == 'table' and posts or {},
        account  = Config.Account,
        settings = info and info.settings or {},
        -- The UI expects both keyed by name, the config keeps them as a list. So they are rebuilt here, at the border
        -- to the NUI.
        configSettings = {
            bellsign = { colours = bellSignMap() },
            alarm    = alarmMap(),
        },
        image = data.image,
    })
end

RegisterNUICallback('housing/notify', function(data, cb)
    if not data or not data.message then return cb(false) end

    Notify({ description = data.message, type = data.type or 'info' })
    cb(true)
end)

RegisterNUICallback('housing/closeUI', function(_, cb)
    if IsUIOpen then SetDisplayMenu(false) end
    cb({})
end)

RegisterNUICallback('housing/addKeyAccess', function(data, cb)
    if not data or not data.house_id or not data.playerid then
        return cb(false)
    end

    TriggerServerEvent('te_housing:key:add', data.house_id, tonumber(data.playerid), data.rights or {})
    SetTimeout(250, function() cb(true) end)
end)

RegisterNUICallback('housing/updateKeyAccess', function(data, cb)
    if not data or not data.house_id or not data.identifier then
        return cb(false)
    end

    TriggerServerEvent('te_housing:key:update', data.house_id, data.identifier, data.rights or {})
    SetTimeout(250, function() cb(true) end)
end)

RegisterNUICallback('housing/removeKeyAccess', function(data, cb)
    if not data or not data.house_id or not data.identifier then return cb(false) end

    CreateThread(function()
        local L = Lang.keys
        if not OpenConfirm(L.ask_remove_title, L.ask_remove, L.ask_remove_button, true) then return cb(false) end

        TriggerServerEvent('te_housing:key:remove', data.house_id, data.identifier)
        Wait(250)
        cb(true)
    end)
end)

RegisterNetEvent('te_housing:rent:payment', function(data)
    if type(data) ~= 'table' then return end
    SendToNui('LastPayment', data)
end)
