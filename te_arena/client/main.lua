Arena = {
    inLobby = false,
    lobby = nil,
    nuiOpen = false,
}

local entrancePed, entranceBlip

local function notify(text, kind)
    exports.te_bridge:notify({ title = TE.locale('title'), text = text, kind = kind or 'info' })
end
Arena.notify = notify

local function teleport(c, cb)
    DoScreenFadeOut(300)
    while not IsScreenFadedOut() do Wait(10) end
    CreateThread(function()
        local ped = PlayerPedId()
        RequestCollisionAtCoord(c.x, c.y, c.z)
        SetEntityCoords(ped, c.x, c.y, c.z, false, false, false, false)
        SetEntityHeading(ped, c.w or 0.0)
        local deadline = GetGameTimer() + 5000
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < deadline do Wait(0) end
        Wait(250)
        DoScreenFadeIn(400)
        if cb then cb() end
    end)
end
Arena.teleport = teleport

function Arena.exitPoint()
    local c = Config.Entrance.coords
    local h = math.rad(c.w)
    return vector4(c.x - math.sin(h) * 1.6, c.y + math.cos(h) * 1.6, (Arena.entranceZ or (c.z - 1.0)) + 0.1, (c.w + 180.0) % 360.0)
end

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(message) SendNUIMessage(message) SetNuiFocus(true, true) end,
    send = function(message) SendNUIMessage(message) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}

function Arena.sendNui(action, data)
    SendNUIMessage({ action = action, data = data })
end

--- Opens a view with the focus; before the page has loaded it waits (te_bridge TE.nui).
function Arena.openNui(action, data)
    Arena.nuiOpen = true
    nui.open({ action = action, data = data }, { onTimeout = function() Arena.nuiOpen = false end })
end

function Arena.releaseNui()
    Arena.nuiOpen = false
    nui.close()
end

function Arena.openMenu()
    local res = TE.callback.await('te_arena:list')
    if not res then return notify(TE.locale('no_answer'), 'error') end
    Arena.canTest = TE.callback.await('te_arena:canTest') == true
    if Arena.inLobby and Arena.lobby then
        Arena.openNui('room', { lobby = Arena.lobby, me = GetPlayerServerId(PlayerId()), options = res.options, canTest = Arena.canTest })
    else
        res.canTest = Arena.canTest
        -- the room opens from this list on the answer of create/join, without another message
        res.me = GetPlayerServerId(PlayerId())
        Arena.openNui('browser', res)
    end
end

function Arena.closeMenu()
    Arena.releaseNui()
    Arena.sendNui('close', {})
end

RegisterNUICallback('close', function(_, cb)
    Arena.releaseNui()
    cb({ ok = true })
end)

RegisterNUICallback('refresh', function(_, cb)
    cb(TE.callback.await('te_arena:list') or {})
end)

RegisterNUICallback('create', function(data, cb)
    cb(TE.callback.await('te_arena:create', data) or { ok = false })
end)

RegisterNUICallback('join', function(data, cb)
    cb(TE.callback.await('te_arena:join', data) or { ok = false })
end)

RegisterNUICallback('leave', function(_, cb)
    cb(TE.callback.await('te_arena:leave') or { ok = false })
end)

RegisterNUICallback('team', function(data, cb)
    cb(TE.callback.await('te_arena:team', data.team) or { ok = false })
end)

RegisterNUICallback('ready', function(data, cb)
    cb(TE.callback.await('te_arena:ready', data.ready == true) or { ok = false })
end)

RegisterNUICallback('settings', function(data, cb)
    cb(TE.callback.await('te_arena:settings', data) or { ok = false })
end)

RegisterNUICallback('test', function(data, cb)
    cb(TE.callback.await('te_arena:test', data.state == true) or { ok = false })
end)

RegisterNUICallback('start', function(_, cb)
    local res = TE.callback.await('te_arena:start') or { ok = false }
    if res.ok then
        Arena.releaseNui()
    end
    cb(res)
end)

RegisterNUICallback('top', function(_, cb)
    cb(TE.callback.await('te_arena:top') or {})
end)

RegisterNetEvent('te_arena:enter', function(spawn)
    Arena.inLobby = true
    LocalPlayer.state:set('teShootingRange', true, true)
    LocalPlayer.state:set('teArena', true, true)
    teleport(spawn)
end)

RegisterNetEvent('te_arena:lobby', function(state)
    Arena.lobby = state
    if Arena.nuiOpen then
        nui.send({ action = 'lobby', data = { lobby = state, me = GetPlayerServerId(PlayerId()), canTest = Arena.canTest } })
    end
    nui.send({ action = 'hudLobby', data = state })
end)

-- stay: the player is somewhere else already and is not put back at the entrance
RegisterNetEvent('te_arena:exit', function(stay)
    Arena.matchCleanup(true)
    Arena.inLobby = false
    Arena.lobby = nil
    LocalPlayer.state:set('teShootingRange', false, true)
    LocalPlayer.state:set('teArena', false, true)
    if Arena.nuiOpen then Arena.closeMenu() end
    Arena.sendNui('hudHide', {})
    if not stay then teleport(Arena.exitPoint()) end
end)

local function arenaInterior()
    local o = Config.Arena.origin
    return GetInteriorAtCoords(o.x, o.y, o.z + 2.0)
end

local function insideArena()
    if Arena.inLobby then return true end
    local interior = GetInteriorFromEntity(PlayerPedId())
    return interior ~= 0 and interior == arenaInterior()
end

-- needs held inside the arena; te_bridge reports the changes (te_bridge:needsChanged), no polling. Set back only
-- after a drop of HOLD_SLACK points and at most every HOLD_REFILL_MS per need: the set comes back as a change.
local heldNeeds, heldSetAt = {}, {}
local HOLD_SLACK, HOLD_REFILL_MS = 1, 5000

-- changes = { hunger = 87.5, thirst = … }, only the needs that changed
AddEventHandler('te_bridge:needsChanged', function(changes)
    if type(changes) ~= 'table' or not next(heldNeeds) then return end
    local now = GetGameTimer()
    for name, current in pairs(changes) do
        local value = heldNeeds[name]
        current = tonumber(current)
        if value and current and current <= value - HOLD_SLACK
            and (not heldSetAt[name] or now - heldSetAt[name] >= HOLD_REFILL_MS) then
            heldSetAt[name] = now
            exports.te_bridge:setNeed(name, value)
        end
    end
end)

CreateThread(function()
    -- Inside the arena the HUD is hidden and hunger and thirst stand still (te_bridge areas hud and needs).
    -- After `restart te_bridge` this client may start te_arena before te_bridge (isHudHidden, getNeed).
    TE.waitForBridge()
    local inside, hidHud = false, false
    while true do
        local now = insideArena()
        if now and not inside then
            inside = true
            hidHud = Config.HideHud and not exports.te_bridge:isHudHidden()
            if hidHud then exports.te_bridge:setHudHidden(true) end
            heldNeeds, heldSetAt = {}, {}
            if Config.HoldNeeds then
                for _, name in ipairs({ 'hunger', 'thirst' }) do
                    local value = exports.te_bridge:getNeed(name)
                    if value then heldNeeds[name] = value end
                end
            end
        elseif not now and inside then
            inside = false
            if hidHud then exports.te_bridge:setHudHidden(false) end
            hidHud = false
            heldNeeds = {}
        end
        Wait(inside and 250 or 1000)
    end
end)

local function spawnEntrance()
    local c = Config.Entrance.coords
    local model = joaat(Config.Entrance.ped)
    if not TE.requestModel(model, 10000) then return end
    local z = c.z - 1.0
    Arena.entranceZ = z
    entrancePed = CreatePed(4, model, c.x, c.y, z, c.w, false, true)
    SetEntityInvincible(entrancePed, true)
    FreezeEntityPosition(entrancePed, true)
    SetBlockingOfNonTemporaryEvents(entrancePed, true)
    SetModelAsNoLongerNeeded(model)
    exports.te_bridge:addTargetEntity(entrancePed, {
        {
            name = 'te_arena_open',
            label = TE.locale('target_arena'),
            icon = 'fa-solid fa-bullseye',
            distance = 2.5,
            onSelect = function() Arena.openMenu() end,
        },
    })
end

local function removeEntrance()
    if entrancePed and DoesEntityExist(entrancePed) then
        exports.te_bridge:removeTargetEntity(entrancePed)
        DeleteEntity(entrancePed)
    end
    entrancePed = nil
end

CreateThread(function()
    TE.waitForBridge()
    AddTextEntry('WT_PAINTBALL', Config.WeaponLabel)
    local b = Config.Entrance.blip
    local c = Config.Entrance.coords
    entranceBlip = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(entranceBlip, b.sprite)
    SetBlipColour(entranceBlip, b.color)
    SetBlipScale(entranceBlip, b.scale)
    SetBlipAsShortRange(entranceBlip, true)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(b.label)
    EndTextCommandSetBlipName(entranceBlip)

    exports.te_bridge:addTargetPoint('terminal', Config.Arena.terminal, {
            {
                name = 'te_arena_terminal',
                label = TE.locale('target_lobby'),
                icon = 'fa-solid fa-people-group',
                canInteract = function() return Arena.inLobby and not Arena.inMatch end,
                onSelect = function() Arena.openMenu() end,
            },
            {
                name = 'te_arena_exit',
                label = TE.locale('target_leave'),
                icon = 'fa-solid fa-door-open',
                canInteract = function() return Arena.inLobby end,
                distance = 2.0,
                onSelect = function() TE.callback.await('te_arena:leave') end,
            },
    })

    while true do
        local near = #(GetEntityCoords(PlayerPedId()) - vector3(c.x, c.y, c.z)) < 80.0
        if near and not entrancePed then
            spawnEntrance()
        elseif not near and entrancePed then
            removeEntrance()
        end
        Wait(1500)
    end
end)

local function strandedCheck()
    if Arena.inLobby then return end
    local pos = GetEntityCoords(PlayerPedId())
    local o, h = Config.Arena.origin, Config.Arena.halfExtents
    if math.abs(pos.x - o.x) <= h.x + 6.0 and math.abs(pos.y - o.y) <= h.y + 6.0 and pos.z < o.z + h.z + 6.0 and pos.z > o.z - 6.0 then
        teleport(Arena.exitPoint())
    end
end

-- After a login (te_bridge client state) check whether the player stands inside the closed arena.
AddEventHandler('te_bridge:playerLoaded', function()
    SetTimeout(3000, strandedCheck)
end)

CreateThread(function()
    Wait(5000)
    if TE.isLoaded() then strandedCheck() end
end)

TE.command('paintball', function()
    if Arena.inLobby and not Arena.inMatch then Arena.openMenu() end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    removeEntrance()
    if entranceBlip then RemoveBlip(entranceBlip) end
    exports.te_bridge:removeTargetPoint('terminal')
    if Arena.inLobby then
        Arena.matchCleanup(true)
        LocalPlayer.state:set('teShootingRange', false, true)
        LocalPlayer.state:set('teArena', false, true)
        SetNuiFocus(false, false)
    end
end)

--- Texts for the NUI: English with the configured language over it (locales/<lang>.json).
function NuiTexts()
    local function read(lang)
        local raw = LoadResourceFile(GetCurrentResourceName(), ("locales/%s.json"):format(lang))
        local ok, data = pcall(json.decode, raw or "")
        return ok and type(data) == "table" and data or {}
    end
    local out = read("en")
    for key, value in pairs(read(Config.Locale or "en")) do out[key] = value end
    -- The page formats numbers and money in this language unless the UI theme names a number locale.
    out.ui_lang = Config.Locale or "en"
    return out
end

-- The page asks for its texts once it has loaded, so that is also when it can take the UI theme.
RegisterNUICallback("locale", function(_, cb)
    TE.sendUiTheme()
    cb(NuiTexts())
end)

-- Theme changes (panel or te_bridge Config.ui) while the page is loaded.
TE.onUiTheme(function() TE.sendUiTheme() end)
