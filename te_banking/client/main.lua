-- Branches (employee behind the counter with a target, or a target point; blip), ATMs (target on the models), the
-- bank window and the player picker (state of keypad and window: client/window.lua). Branches and ATMs follow
-- GlobalState.teBanking, so a new settings revision rebuilds them without a restart; an open window stays open. The
-- server decides whether the bank opens (te_banking:client:opened).

local bridge = exports.te_bridge
local window = BankWindow.new()
local windowEvent
local blips = {}
local tellers = {}   -- [branch id] = ped
local tellerSpots = {}   -- [branch id] = { x, y, z, h } of the spawned ped
local current = nil

local function settings() return GlobalState.teBanking end

-- ---- window ----

-- client/window.lua says what is open; te_bridge's TE.nui only holds message and focus back until the page has loaded.
local function show(message)
    TE.nui.send({ action = "locale", locale = Config.locale })
    TE.nui.open(message, { onTimeout = function() windowEvent("pageFailed") end })
end

local steps = {
    showBank = function()
        show({ action = "open" })
    end,
    showKeypad = function(lockedMinutes)
        show({ action = "keypad", lockedMinutes = lockedMinutes })
    end,
    hide = function()
        TE.nui.close({ action = "close" })
    end,
    tellServer = function() TriggerServerEvent("te_banking:server:close") end,
    hideForPicker = function()
        TE.nui.close({ action = "hide" })
    end,
    showAfterPicker = function()
        TE.nui.open({ action = "show" })
    end,
}

local watching = false

--- Closes keypad and window when the player dies; runs only while one of them is open.
local function watchDeath()
    if watching then return end
    watching = true
    CreateThread(function()
        while BankWindow.busy(window) do
            if IsEntityDead(TE.cache.ped or PlayerPedId()) then windowEvent("died") end
            Wait(500)
        end
        watching = false
    end)
end

--- Every change of keypad and window goes through here (client/window.lua decides). Returns whether it did anything.
function windowEvent(event, arg)
    -- a window that waits for the page has no focus yet and is not lost
    local list = BankWindow.on(window, event, GetGameTimer(), IsNuiFocused() or not TE.nui.isReady())
    for _, step in ipairs(list) do steps[step](arg) end
    if BankWindow.busy(window) then watchDeath() end
    return #list > 0
end

TE.onUiTheme(function() if BankWindow.busy(window) then TE.sendUiTheme() end end)

RegisterNetEvent("te_banking:client:opened", function() windowEvent("opened") end)
RegisterNetEvent("te_banking:client:forceClose", function() windowEvent("forced") end)
RegisterNetEvent("te_banking:client:changed", function()
    if window.mode == "bank" then TE.nui.send({ action = "changed" }) end
end)

local function busy()
    windowEvent("checkLost")
    return BankWindow.busy(window) or IsNuiFocused() or IsPauseMenuActive()
end

-- ---- branches ----

local function openBranch(id)
    if busy() then return end
    if not TE.callback.await("te_banking:openBranch", id) then TE.notify(TE.locale("err_too_far"), "error") end
end

-- ---- ATMs ----

local function atmAnimation()
    local ped = TE.cache.ped or PlayerPedId()
    local dict = TE.requestAnimDict("anim@amb@prop_human_atm@interior@male@enter")
    if not dict then return end
    TaskPlayAnim(ped, dict, "enter", 8.0, -8.0, 2200, 0, 0.0, false, false, false)
    Wait(2200)
    RemoveAnimDict(dict)
end

local atmCoords = nil

local function openAtm(entity)
    if busy() then return end
    local c = GetEntityCoords(entity)
    atmCoords = { x = c.x, y = c.y, z = c.z }
    local state = TE.callback.await("te_banking:atm", atmCoords)
    if not state or not state.ok then
        TE.notify(TE.locale("err_" .. tostring(state and state.error or "failed")), "error")
        return
    end
    if state.open then
        atmAnimation()
        return
    end
    windowEvent("askPin", state.lockedMinutes)
end

RegisterNUICallback("pin", function(data, cb)
    local result = TE.callback.await("te_banking:atmPin", atmCoords, type(data) == "table" and tostring(data.pin or "") or "")
    cb(result or { ok = false, error = "failed" })
    if result and result.ok then
        windowEvent("pinAccepted")
        atmAnimation()
    end
end)

RegisterNUICallback("keypadClose", function(_, cb)
    cb({})
    windowEvent("keypadClosed")
end)

-- ---- build from the settings ----

local function removeTellers()
    for id, ped in pairs(tellers) do
        pcall(function() bridge:removeTargetEntity(ped) end)
        TE.ground.release(ped)
        if DoesEntityExist(ped) then DeleteEntity(ped) end
        tellers[id] = nil
    end
    tellerSpots = {}
end

--- The tellers for other resources: { [branch id] = { entity, x, y, z, h } }. te_transport puts its delivery
--- options on these peds instead of a second ped at the same counter.
local function tellerList()
    local list = {}
    for id, ped in pairs(tellers) do
        local t = tellerSpots[id]
        if t and DoesEntityExist(ped) then list[id] = { entity = ped, x = t.x, y = t.y, z = t.z, h = t.h } end
    end
    return list
end

--- The employee behind the counter; nil when the model is missing (the branch then gets a point).
local function spawnTeller(branch, look)
    local t = branch.teller
    local model = TE.requestModel(look.model)
    if not model then
        print(("^3[te_banking] teller model %s not found, %s gets a target point^0"):format(look.model, branch.id))
        return nil
    end
    -- all branches are built at once, mostly far away: TE.ground.stand corrects the height once the player is near
    local foot = TE.ground.find(t.x, t.y, t.z)
    local ped = CreatePed(4, model, t.x, t.y, foot, t.h, false, false)
    SetModelAsNoLongerNeeded(model)
    if not ped or ped == 0 then return nil end
    SetEntityHeading(ped, t.h)
    FreezeEntityPosition(ped, true)
    SetEntityInvincible(ped, true)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetPedCanRagdoll(ped, false)
    SetPedFleeAttributes(ped, 0, false)
    local function idle()
        if look.scenario ~= "" then TaskStartScenarioInPlace(ped, look.scenario, 0, true) end
    end
    idle()
    TE.ground.stand(ped, { x = t.x, y = t.y, z = t.z, h = t.h, foot = foot, onMoved = idle })
    return ped
end

local function clear()
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    blips = {}
    removeTellers()
    pcall(function() bridge:removeTargetPoints("branch:") end)
    pcall(function() bridge:removeTargetModels("atm") end)
end

local function build(s)
    clear()
    current = s
    if type(s) ~= "table" then return end
    local blip = s.blip or {}
    local categoryId = math.tointeger(tonumber(blip.categoryId))
    if categoryId and type(blip.category) == "string" and blip.category ~= "" then
        AddTextEntry(("BLIP_CAT_%d"):format(categoryId), blip.category)
    end
    local look = s.teller or { enabled = false }
    for _, branch in ipairs(s.branches or {}) do
        local c = branch.coords
        local b = AddBlipForCoord(c.x, c.y, c.z)
        SetBlipSprite(b, blip.sprite or 108)
        SetBlipColour(b, blip.colour or 2)
        SetBlipScale(b, blip.scale or 0.7)
        SetBlipAsShortRange(b, true)
        if categoryId then SetBlipCategory(b, categoryId) end
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentSubstringPlayerName(blip.name == "bank" and (s.bankName or "Bank") or branch.label)
        EndTextCommandSetBlipName(b)
        blips[#blips + 1] = b
        local options = { {
            name = "te_banking:branch",
            icon = "fas fa-building-columns",
            label = TE.locale("target_branch", branch.label),
            distance = branch.radius or 2.0,
            onSelect = function() openBranch(branch.id) end,
        } }
        local ped = look.enabled and branch.teller and spawnTeller(branch, look) or nil
        if ped then
            tellers[branch.id] = ped
            tellerSpots[branch.id] = { x = branch.teller.x, y = branch.teller.y, z = branch.teller.z, h = branch.teller.h }
            -- the employee stands behind the counter; the customer reaches over it
            options[1].distance = (branch.radius or 2.0) + 1.0
            bridge:addTargetEntity(ped, options)
        else
            -- counter height: a point on the floor sits at the customer's feet
            bridge:addTargetPoint("branch:" .. branch.id, vector3(c.x, c.y, c.z + 1.0), options)
        end
    end
    local atm = s.atm or {}
    if atm.models and #atm.models > 0 then
        bridge:addTargetModels("atm", atm.models, { {
            name = "te_banking:atm",
            icon = "fas fa-credit-card",
            label = TE.locale("target_atm"),
            distance = atm.range or 1.5,
            onSelect = function(entity) openAtm(entity) end,
        } })
    end
end

--- Builds and then tells other resources which tellers stand now (also when none): an event, no polling. One build
--- at a time, because it waits for the ped model: the start thread and the state bag can ask at the same moment, and two builds side by side leave a second set of employees that nobody removes or puts on the floor.
local nextSettings, building = nil, false
local function rebuild(s)
    nextSettings = { s }
    if building then return end
    building = true
    while nextSettings do
        local wanted = nextSettings[1]
        nextSettings = nil
        local ok, err = pcall(build, wanted)
        if not ok then print(("^1[te_banking] building the branches failed: %s^0"):format(tostring(err))) end
    end
    building = false
    TriggerEvent("te_banking:tellers", tellerList())
end

AddStateBagChangeHandler("teBanking", "global", function(_, _, value)
    -- a new revision: rebuild points and blips, an open window keeps running
    SetTimeout(0, function() rebuild(value) end)
end)

CreateThread(function()
    if not TE.waitForBridge() then return end
    rebuild(settings())
end)

AddEventHandler("onClientResourceStart", function(name)
    if name == "te_bridge" then SetTimeout(1000, function() rebuild(current or settings()) end) end
end)

AddEventHandler("onResourceStop", function(name)
    if name ~= GetCurrentResourceName() then return end
    for _, blip in ipairs(blips) do RemoveBlip(blip) end
    removeTellers()
    if BankWindow.busy(window) then SetNuiFocus(false, false) end
end)

-- ---- NUI ----

RegisterNUICallback("action", function(data, cb)
    if type(data) ~= "table" or type(data.name) ~= "string" then return cb({ ok = false, error = "unknown" }) end
    cb(TE.callback.await("te_banking:action", data.name, data.payload) or { ok = false, error = "failed" })
end)

RegisterNUICallback("close", function(_, cb)
    cb({})
    windowEvent("closed")
end)

-- ---- player picker ----

local KEY_CONFIRM, KEY_CANCEL, KEY_PAUSE = 38, 177, 200   -- E, Backspace, Escape

--- The player in front: within range, nearest to the line of sight.
local function candidates(range)
    local own = TE.cache.ped or PlayerPedId()
    local origin = GetEntityCoords(own)
    local camRot = GetGameplayCamRot(2)
    local yaw = math.rad(camRot.z)
    local forward = vector2(-math.sin(yaw), math.cos(yaw))
    local list, best, bestScore = {}, nil, nil
    for _, player in ipairs(GetActivePlayers()) do
        local ped = GetPlayerPed(player)
        if ped ~= own and DoesEntityExist(ped) then
            local pos = GetEntityCoords(ped)
            local d = #(pos - origin)
            if d <= range then
                local dir = vector2(pos.x - origin.x, pos.y - origin.y)
                local len = #dir
                local dot = len > 0 and (dir.x * forward.x + dir.y * forward.y) / len or 1
                local score = dot - d / (range * 4)
                list[#list + 1] = { ped = ped, server = GetPlayerServerId(player), pos = pos }
                if not bestScore or score > bestScore then best, bestScore = #list, score end
            end
        end
    end
    return list, best
end

local function pick()
    local range = tonumber(Config.pickerRange) or 5.0
    TE.notify(TE.locale("picker_help"), "info")
    local chosen, searching = nil, true
    TE.prompt.show('pick', nil, { priority = 50 })   -- E takes the player, not the counter behind him
    -- the window may be closed from outside meanwhile (death, server)
    while searching and window.picking do
        local list, best = candidates(range)
        for i, c in ipairs(list) do
            local marked = i == best
            DrawMarker(2, c.pos.x, c.pos.y, c.pos.z + 1.15, 0.0, 0.0, 0.0, 180.0, 0.0, 0.0, 0.2, 0.2, 0.2,
                marked and 120 or 220, marked and 220 or 220, marked and 140 or 220, marked and 230 or 120,
                false, true, 2, false, nil, nil, false)
        end
        DisableControlAction(0, KEY_PAUSE, true)
        if IsControlJustPressed(0, KEY_CONFIRM) and best then
            chosen = list[best].server
            searching = false
        elseif IsControlJustPressed(0, KEY_CANCEL) or IsDisabledControlJustPressed(0, KEY_PAUSE) then
            searching = false
        end
        Wait(0)
    end
    TE.prompt.hide('pick')
    local result = { ok = false, error = "cancelled" }
    if chosen then result = TE.callback.await("te_banking:action", "pick", { target = chosen }) or result end
    windowEvent("pickEnded")
    return result
end

RegisterNUICallback("pick", function(_, cb)
    if not windowEvent("pickStarted") then return cb({ ok = false, error = "busy" }) end
    cb(pick())
end)

exports("IsOpen", function() return window.mode == "bank" end)
--- All tellers standing now, { [branch id] = { entity, x, y, z, h } }; changes come as the event te_banking:tellers.
exports("Tellers", tellerList)
--- The branches of the settings in use, { { id, label, coords = { x, y, z }, teller = { x, y, z, h }, radius } };
--- coords is where the customer stands. Read-only copy.
exports("Branches", function()
    local s = settings()
    local list = {}
    for i, b in ipairs(type(s) == "table" and s.branches or {}) do
        local c, t = b.coords, b.teller
        list[i] = { id = b.id, label = b.label, radius = b.radius, coords = { x = c.x, y = c.y, z = c.z },
            teller = t and { x = t.x, y = t.y, z = t.z, h = t.h } or nil }
    end
    return list
end)
--- The teller ped of one branch, nil without one.
exports("TellerPed", function(branchId)
    local ped = tellers[branchId]
    return ped and DoesEntityExist(ped) and ped or nil
end)
--- Opens the bank window from another client script: at a branch in reach, or after the server's AllowClientOpen.
exports("OpenBank", function()
    if busy() then return false end
    local ok = TE.callback.await("te_banking:openClient") == true
    if not ok then TE.notify(TE.locale("err_too_far"), "error") end
    return ok
end)
