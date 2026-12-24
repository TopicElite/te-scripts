-- Real estate office. The counter is there for everyone; who may use it is decided by the server when the list
-- is fetched.

local agentMarkers = {}

function SetDisplayAgent(show)
    IsUIOpen = show
    if show then TakeNuiFocus() else DropNuiFocus() end
    SetCursorLocation(0.5, 0.5)
    SendToNui('SetAgentMenu', show)
end

local function openAgentMenu()
    local ok, reason = CanInteract()
    if not ok then
        return Notify({ description = reason, type = 'error' })
    end

    CreateThread(function()
        local list = TE.callback.await('agent:list')
        if not list then return Notify({ description = Lang.common.db_error, type = 'error' }) end

        if not list.success then
            return Notify({ description = list.msg, type = 'error' })
        end

        SendToNui('SetAgentData', {
            availableList = list.availableList,
            soldList      = list.soldList,
        })
        SetDisplayAgent(true)

        local dashboard = TE.callback.await('agent:dashboard')
        if dashboard and dashboard.success then
            SendToNui('SetAgentDashboard', dashboard)
        end
    end)
end

CreateThread(function()
    TE.waitForBridge()
    for _, point in ipairs(Config.Agents.points) do
        AddMarker(agentMarkers, vec3(point.x, point.y, point.z), Lang.house.marker_agency, openAgentMenu,
            'fa-solid fa-briefcase')
    end
end)

RegisterNetEvent('te_housing:contract:show', function(data)
    if type(data) ~= 'table' or not data.houseId or not data.contractType then return end

    SendToNui('ShowContract', {
        houseId      = data.houseId,
        contractType = data.contractType,
        buyer        = data.buyer or Lang.common.unknown,
        seller       = data.seller or Lang.common.unknown,
        date         = data.date or '',
    })
end)

-- The offer at the customer. Deliberately a menu and not a UI page: the customer should be able to sign
-- without a foreign form popping up.
RegisterNetEvent('te_housing:contract:offer', function(offer)
    if type(offer) ~= 'table' or not offer.houseId then return end

    local rented = offer.type == 'rented'

    -- Menu.Close() triggers onClose(false), and cancelling there is a refusal. Without the lock, signing would
    -- first send its own refusal and then the acceptance - the refusal reaches the server first.
    local answered = false

    local function respond(accepted)
        if answered then return end
        answered = true

        Menu.Close()
        TriggerServerEvent('te_housing:contract:respond', offer.houseId, accepted, offer.id)
    end

    local options = {
        { label = Lang.contract.offer_agent:format(offer.agentName), disabled = true },
    }

    if rented then
        options[#options + 1] = { label = Lang.contract.offer_kaution:format(TE.money(offer.kaution)), disabled = true }
        options[#options + 1] = { label = Lang.contract.offer_rentprice:format(TE.money(offer.rentPrice)), disabled = true }
        options[#options + 1] = { label = Lang.contract.offer_duration:format(offer.duration), disabled = true }
    else
        options[#options + 1] = { label = Lang.contract.offer_price:format(TE.money(offer.kaution)), disabled = true }
    end
    options[#options + 1] = { label = Lang.contract.offer_total:format(TE.money(offer.total)), disabled = true }

    options[#options + 1] = {
        label = Lang.contract.offer_accept,
        icon = 'Check',
        onSelect = function() respond(true) end,
    }
    options[#options + 1] = {
        label = Lang.contract.offer_decline,
        icon = 'X',
        onSelect = function() respond(false) end,
    }

    Menu.Open({
        id = 'te_housing_offer',
        title = rented and Lang.contract.offer_rent:format(offer.houseId)
            or Lang.contract.offer_buy:format(offer.houseId),
        options = options,
        onClose = function() respond(false) end,
    })
end)

RegisterNUICallback('housing/createRental', function(data, cb)
    if not data or not data.house or not data.target_id or data.type == 'undefined' then
        return cb(false)
    end

    TriggerServerEvent('te_housing:agent:prepare', tonumber(data.target_id), data.house, data.type)
    cb(true)
end)

RegisterNUICallback('housing/finishRental', function(data, cb)
    if not data or type(data.contract) ~= 'table' then return cb(false) end

    TriggerServerEvent('te_housing:agent:offer', data.contract)
    cb(true)
end)

RegisterNUICallback('housing/startViewing', function(data, cb)
    if not data or not data.house_id or not data.target_id then return cb(false) end

    SetDisplayAgent(false)
    TriggerServerEvent('te_housing:agent:viewing', tonumber(data.target_id), tostring(data.house_id),
        tonumber(data.minutes) or Config.Viewing.defaultMinutes, data.join == true)
    cb(true)
end)

RegisterNUICallback('housing/deleteRental', function(data, cb)
    if not data or not data.house_id then return cb(false) end

    local houseId = tostring(data.house_id)
    CreateThread(function()
        local L = Lang.creator
        if not OpenConfirm(L.ask_evict_title:format(houseId), L.ask_evict_resident, L.ask_evict_button, true) then
            return cb(false)
        end

        TriggerServerEvent('te_housing:agent:evict', houseId)
        Wait(250)
        cb(true)
    end)
end)

RegisterNUICallback('housing/extendRental', function(data, cb)
    if not data or not data.house_id or not data.days then return cb(false) end

    TriggerServerEvent('te_housing:agent:extend', tostring(data.house_id), tonumber(data.days))

    -- Fetch the list again afterwards, otherwise the old remaining term is still shown.
    CreateThread(function()
        Wait(350)

        local list = TE.callback.await('agent:list')
        if list and list.success then
            SendToNui('SetAgentData', {
                availableList = list.availableList,
                soldList      = list.soldList,
            })
        end

        cb(true)
    end)
end)

RegisterNUICallback('housing/deleteObject', function(data, cb)
    if not data or not data.house_id then return cb(false) end

    local houseId = tostring(data.house_id)
    CreateThread(function()
        local L = Lang.creator
        if not OpenConfirm(L.ask_delete_title:format(houseId), L.ask_delete, L.ask_delete_button, true) then
            return cb(false)
        end

        TriggerServerEvent('te_housing:agent:removeObject', houseId)
        Wait(250)
        cb(true)
    end)
end)

-- The interiors are in a Lua table; without sorting, the list would come out in a different order on every
-- call.
local function interiorIds()
    local ids = {}
    for id in pairs(Config.Interiors) do ids[#ids + 1] = id end
    table.sort(ids)

    -- After them the shells in the order of the config: first the empty ones, then the furnished ones. Shells
    -- whose model is not streamed are left out.
    for _, shell in ipairs(Config.Shells.usable()) do ids[#ids + 1] = shell.id end

    return ids
end

local openInteriorMenu

local function askInterior(houseId, interiorId)
    Menu.Open({
        id = 'te_housing_agent_interior_ask',
        title = Lang.agent.interior_ask:format(interiorId),
        options = {
            {
                label = Lang.agent.interior_yes,
                icon = 'Check',
                onSelect = function()
                    Menu.Close()
                    IsMenuOpen = false
                    TriggerServerEvent('te_housing:agent:interior', houseId, interiorId)
                end,
            },
            {
                label = Lang.agent.interior_no,
                icon = 'X',
                onSelect = function()
                    Menu.Close()
                    openInteriorMenu(houseId)
                end,
            },
        },
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

openInteriorMenu = function(houseId)
    local catalog = GetCatalog(houseId)
    if not catalog then return end

    local options = {}

    for _, id in ipairs(interiorIds()) do
        local shell = Config.Shells.find(id)
        local name = shell and shell.label or id

        options[#options + 1] = {
            label = id == catalog.interior_id
                and ('%s  -  %s'):format(name, Lang.agent.interior_now) or name,
            onSelect = function() askInterior(houseId, id) end,
        }
    end

    options[#options + 1] = { label = Lang.common.back, icon = 'ArrowLeft', onSelect = function()
        Menu.Close()
        IsMenuOpen = false
        openAgentMenu()
    end }

    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_agent_interior',
        title = Lang.agent.interior_title:format(houseId),
        options = options,
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

RegisterNUICallback('housing/changeInterior', function(data, cb)
    if not data or not data.house_id then return cb(false) end

    local houseId = tostring(data.house_id)
    if not GetCatalog(houseId) then return cb(false) end

    SetDisplayAgent(false)
    openInteriorMenu(houseId)
    cb(true)
end)

RegisterNUICallback('housing/closeContract', function(_, cb)
    if IsUIOpen then
        SetNuiFocus(false, false)
        SendToNui('ShowContract', false)
        SetDisplayAgent(false)
    end

    cb({})
end)

RegisterNUICallback('housing/requestContract', function(data, cb)
    if not data or not data.house_id then return cb(false) end

    local house = GetHouseOwner(data.house_id)
    if not house then return cb(false) end

    cb({
        houseid   = data.house_id,
        buyer     = house.ownerName or Lang.common.unknown,
        seller    = house.sellerName or Lang.common.unknown,
        date      = GetOwnerDate(house.keys),
        duration  = house.rent_date,
        kaution   = house.kaution,
        rentprice = house.rent_price,
    })
end)
