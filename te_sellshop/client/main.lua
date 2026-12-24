-- Merchants on the client: local peds near the player, blips, a target entry per ped, the window.
-- The list arrives from the server (callback at start, event te_sellshop:merchants on every change); the client
-- never decides prices or rights.

local bridge = exports.te_bridge

local merchants = {}      -- public entries from the server
local spawned = {}        -- [id] = ped
local blips = {}          -- [id] = blip
local open = nil          -- { id, shop } while the window is open
local selling = false

local UI_KEYS = {
    "ui.close", "ui.search", "ui.price", "ui.owned", "ui.left", "ui.max", "ui.all", "ui.subtotal", "ui.pieces",
    "ui.total", "ui.account", "ui.selected", "ui.nothing_selected", "ui.sell", "ui.selling", "ui.not_owned",
    "ui.empty_search", "ui.account.cash", "ui.account.black", "ui.account.bank", "ui.less", "ui.more",
    "ui.summary", "ui.limit_left",
}

local function texts()
    local out = {}
    for _, key in ipairs(UI_KEYS) do out[key] = TE.locale(key) end
    return out
end

local function gameMinute()
    return GetClockHours() * 60 + GetClockMinutes()
end

local function message(code, ...)
    local key = "error." .. tostring(code)
    local text = TE.locale(key, ...)
    if text == key then text = TE.locale("error.generic") end
    return text
end

-- ---- window ----

local function sendTheme()
    if TE.sendUiTheme then TE.sendUiTheme() end
end

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(m) SendNUIMessage(m) SetNuiFocus(true, true) end,
    send = function(m) SendNUIMessage(m) end,
    close = function(m) SetNuiFocus(false, false) if m then SendNUIMessage(m) end end,
}

local function closeWindow()
    if not open then return end
    open = nil
    nui.close({ action = "close" })
end

local function showShop(shop)
    open = { id = shop.id, shop = shop }
    nui.open({ action = "open", shop = shop, texts = texts(), locale = Config.locale }, {
        onTimeout = function() open = nil end,
    })
end

local function openMerchant(id)
    if open or selling then return end
    local answer = TE.callback.await("te_sellshop:open", id, gameMinute())
    if type(answer) ~= "table" then return TE.notify(message("generic"), "error") end
    if not answer.ok then return TE.notify(message(answer.code), answer.code == "nothing_bought" and "info" or "error") end
    showShop(answer.shop)

    -- the window closes on death or when the player walks off; only while it is open
    CreateThread(function()
        local merchant
        for _, m in ipairs(merchants) do if m.id == id then merchant = m end end
        while open and open.id == id do
            local ped = PlayerPedId()
            if IsEntityDead(ped) then closeWindow() break end
            if merchant then
                local pos = GetEntityCoords(ped)
                local c = merchant.coords
                if #(pos - vector3(c.x, c.y, c.z)) > Config.serverDistance + 1.0 then closeWindow() break end
            end
            Wait(500)
        end
    end)
end

RegisterNUICallback("close", function(_, cb)
    if not selling then closeWindow() end
    cb({ ok = true })
end)

RegisterNUICallback("sell", function(data, cb)
    if not open or selling then return cb({ ok = false, code = "busy" }) end
    local id = open.id
    selling = true
    local prepared = TE.callback.await("te_sellshop:prepare", id, data and data.basket, data and data.shown, gameMinute())
    if type(prepared) ~= "table" or not prepared.ok then
        selling = false
        local code = type(prepared) == "table" and prepared.code or "generic"
        TE.notify(message(code), "error")
        return cb({ ok = false, code = code, message = message(code), shop = type(prepared) == "table" and prepared.shop or nil })
    end

    -- the bar of te_bridge runs instead of the window: focus goes back to the game for the animation
    SetNuiFocus(false, false)
    SendNUIMessage({ action = "suspend" })
    local finished = true
    if prepared.duration > 0 then
        local anim = Config.sellAnim
        finished = bridge:progress({
            duration = prepared.duration,
            label = TE.locale("progress.selling"),
            canCancel = true,
            disable = { move = true, car = true, combat = true },
            anim = type(anim) == "table" and anim or nil,
        }) == true
    end

    local answer
    if finished then
        answer = TE.callback.await("te_sellshop:sell", prepared.token)
    else
        TE.callback.await("te_sellshop:cancel", prepared.token)
        answer = { ok = false, code = "cancelled" }
    end
    selling = false
    if type(answer) ~= "table" then answer = { ok = false, code = "generic" } end

    if answer.ok then
        TE.notify(TE.locale("notify.sold", answer.count, TE.money(answer.paid), TE.locale("ui.account." .. answer.account)), "success")
    else
        TE.notify(message(answer.code), answer.code == "cancelled" and "info" or "error")
    end
    if open and open.id == id then
        if answer.shop then open.shop = answer.shop end
        SendNUIMessage({ action = "resume" })
        SetNuiFocus(true, true)
    end
    cb({ ok = answer.ok, code = answer.code, message = not answer.ok and message(answer.code) or nil,
        paid = answer.paid, shop = answer.shop })
end)

if TE.onUiTheme then
    TE.onUiTheme(function()
        if open then sendTheme() end
    end)
end

-- ---- peds, blips, targets ----

local function despawn(id)
    local ped = spawned[id]
    if not ped then return end
    spawned[id] = nil
    pcall(function() bridge:removeTargetEntity(ped) end)
    TE.ground.release(ped)
    if DoesEntityExist(ped) then DeleteEntity(ped) end
end

local function spawn(merchant)
    local list = merchants
    local model = TE.requestModel(merchant.ped.model)
    if not model then
        print(("^3[te_sellshop] ped model %s of %s not found^0"):format(merchant.ped.model, merchant.id))
        return
    end
    local c = merchant.coords
    local offset = tonumber(Config.pedHeightOffset) or 0.0
    local onGround = Config.pedGround ~= false
    local foot = (onGround and TE.ground.find(c.x, c.y, c.z) or c.z) + offset
    local ped = CreatePed(4, model, c.x, c.y, foot, c.h, false, false)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return end
    SetEntityHeading(ped, c.h)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    local hasAnim = merchant.ped.anim and TE.requestAnimDict(merchant.ped.anim.dict)
    if merchants ~= list then   -- replaced while the model or animation loaded
        DeleteEntity(ped)
        return
    end
    local function idle()
        if hasAnim then
            TaskPlayAnim(ped, merchant.ped.anim.dict, merchant.ped.anim.clip, 8.0, 8.0, -1, 1, 0.0, false, false, false)
        elseif merchant.ped.scenario then
            TaskStartScenarioInPlace(ped, merchant.ped.scenario, 0, true)
        end
    end
    idle()
    if onGround then
        TE.ground.stand(ped, { x = c.x, y = c.y, z = c.z, h = c.h, foot = foot, offset = offset, onMoved = idle })
    end
    spawned[merchant.id] = ped
    pcall(function()
        bridge:addTargetEntity(ped, { {
            name = "te_sellshop:" .. merchant.id,
            icon = "fa-solid fa-hand-holding-dollar",
            label = merchant.label,
            distance = Config.interactDistance,
            onSelect = function() openMerchant(merchant.id) end,
        } })
    end)
end

local function clearAll()
    for id in pairs(spawned) do despawn(id) end
    for id, blip in pairs(blips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
        blips[id] = nil
    end
end

local function placeBlips()
    for _, merchant in ipairs(merchants) do
        local b = merchant.blip
        if b then
            local blip = AddBlipForCoord(merchant.coords.x, merchant.coords.y, merchant.coords.z)
            SetBlipSprite(blip, b.sprite)
            SetBlipColour(blip, b.colour)
            SetBlipScale(blip, b.scale)
            SetBlipAsShortRange(blip, true)
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentSubstringPlayerName(b.label or merchant.label)
            EndTextCommandSetBlipName(blip)
            blips[merchant.id] = blip
        end
    end
end

local function setMerchants(list)
    closeWindow()
    clearAll()
    merchants = type(list) == "table" and list or {}
    placeBlips()
end

RegisterNetEvent("te_sellshop:merchants", function(list)
    setMerchants(list)
end)

-- Peds exist only near the player: the wait grows with the distance to the nearest merchant.
CreateThread(function()
    TE.waitForBridge()
    local answer = TE.callback.await("te_sellshop:merchants")
    if type(answer) == "table" and answer.ok then setMerchants(answer.merchants) end
    while true do
        local pos = GetEntityCoords(PlayerPedId())
        local nearest = math.huge
        for _, merchant in ipairs(merchants) do
            local c = merchant.coords
            local distance = #(pos - vector3(c.x, c.y, c.z))
            if distance < nearest then nearest = distance end
            if distance <= Config.spawnDistance and not spawned[merchant.id] then
                spawn(merchant)
            elseif distance > Config.spawnDistance + 10.0 and spawned[merchant.id] then
                despawn(merchant.id)
            end
        end
        local gap = nearest - Config.spawnDistance
        Wait(gap < 50 and 1000 or math.min(5000, math.floor(gap * 20)))
    end
end)

AddEventHandler("onResourceStop", function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if open then SetNuiFocus(false, false) end
    clearAll()
end)

--- The merchants in use, { { id, label, coords = { x, y, z, h } } }, for other resources. Read-only.
exports("Merchants", function()
    local list = {}
    for i, merchant in ipairs(merchants) do
        local c = merchant.coords
        list[i] = { id = merchant.id, label = merchant.label, coords = { x = c.x, y = c.y, z = c.z, h = c.h } }
    end
    return list
end)
