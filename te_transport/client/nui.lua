-- The route planner (NUI): stations, delivery point, test run.

-- Texts of the planner, from the locale files (data-text keys in html/index.html).
local UI_TEXTS = {
    'ui_locale', 'ui_badge', 'ui_title', 'ui_stations', 'ui_stations_hint', 'ui_delivery',
    'ui_delivery_hint', 'ui_test_run', 'ui_max_value', 'ui_confirm', 'ui_map_hint', 'ui_chance',
    'ui_delivery_point', 'ui_close',
}

-- Look of the planner (accent, font, corners, currency) from te_bridge: sent on open, and again when the
-- operator changes it while the planner is open. Older te_bridge versions have no theme; the page keeps its
-- defaults then.
-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(message) SendNUIMessage(message) SetNuiFocus(true, true) end,
    send = function(message) SendNUIMessage(message) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}

local plannerOpen = false

local function sendTheme()
    if TE.sendUiTheme then TE.sendUiTheme() end
end

if TE.onUiTheme then
    TE.onUiTheme(function()
        if plannerOpen then sendTheme() end
    end)
end

-- Without a map image of its own the planner shows the places as blips on the pause menu map: while it
-- is open and for PLANNER_BLIPS_MS after closing it (ESC closes the planner, then the map is looked at).
local PLANNER_BLIPS_MS = 120000
local plannerBlips = {}
local plannerGeneration = 0

local function removePlannerBlips()
    for _, blip in ipairs(plannerBlips) do RemoveBlip(blip) end
    plannerBlips = {}
end

local function addPlannerBlip(coords, sprite, colour, label)
    local blip = AddBlipForCoord(coords.x, coords.y, coords.z)
    SetBlipSprite(blip, sprite)
    SetBlipColour(blip, colour)
    SetBlipAsShortRange(blip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(label)
    EndTextCommandSetBlipName(blip)
    plannerBlips[#plannerBlips + 1] = blip
end

local function showPlannerBlips(stations)
    plannerGeneration = plannerGeneration + 1
    removePlannerBlips()
    for _, s in ipairs(stations) do addPlannerBlip(s.coords, 1, 5, s.label) end
    for _, p in ipairs(Config.DeliveryPoints) do addPlannerBlip(p.coords, 108, 2, p.label) end
end

---@param stations TransportStation[]
function OpenRouteBuilder(stations)
    local payload = {}
    for _, s in ipairs(stations) do
        payload[#payload + 1] = {
            id = s.id,
            label = s.label,
            chance = s.chance,
            x = s.coords.x,
            y = s.coords.y,
        }
    end

    -- The value follows the NUMBER of stations with a case, not which ones (config.lua). Sent as an
    -- array, levels[1] = level 0 (start value), levels[2] = level 1 …, for the preview of the value.
    local levels = {}
    for lvl = 0, Config.MaxLevel do
        levels[#levels + 1] = Config.Levels[lvl]
    end

    -- Delivery points come straight from the shared config, like the station blips.
    local deliveryPoints = {}
    for _, p in ipairs(Config.DeliveryPoints) do
        deliveryPoints[#deliveryPoints + 1] = {
            id = p.id,
            label = p.label,
            x = p.coords.x,
            y = p.coords.y,
        }
    end

    local texts = {}
    for _, key in ipairs(UI_TEXTS) do texts[key] = TE.locale(key) end

    local map = Config.Map or {}
    if not map.image then showPlannerBlips(stations) end

    plannerOpen = true
    nui.open({ action = 'open', stations = payload, levels = levels, deliveryPoints = deliveryPoints, texts = texts,
        map = { image = map.image, bounds = map.bounds } }, {
        onTimeout = function()
            plannerOpen = false
            removePlannerBlips()
        end,
    })
end

RegisterNUICallback('transport:confirmRoute', function(data, cb)
    plannerOpen = false
    removePlannerBlips()
    nui.close({ action = 'close' })
    cb({ ok = true })

    local orderedStationIds = data and data.stationIds or {}
    local deliveryPointId = data and data.deliveryPointId
    local testMode = data and data.testMode == true

    -- A test run may be confirmed without a station (no cargo); otherwise one station at least.
    if #orderedStationIds == 0 and not testMode then return end

    TriggerServerEvent('te_transport:server:startSession', orderedStationIds, deliveryPointId, testMode)
end)

RegisterNUICallback('transport:close', function(_, cb)
    plannerOpen = false
    local generation = plannerGeneration
    SetTimeout(PLANNER_BLIPS_MS, function()
        if generation == plannerGeneration then removePlannerBlips() end
    end)
    nui.close({ action = 'close' })
    cb({ ok = true })
end)
