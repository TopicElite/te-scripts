-- Burglary: open the front door, bypass the alarm system, get in, search the loot spots. Plus the
-- two kinds of blip - one for the emergency services, one for the owner - and the traces the
-- emergency services secure at the house.
--
-- The server hands out the games (a round with number, game and settings). They are played via
-- Games.Play, and the result always goes back - even when lost, otherwise the round would stay
-- open on the server.

-- Sideways distance of the traces marker from the front door. The house marker stands on the door
-- itself, and two markers on one spot could not be told apart.
local TRACE_OFFSET = 1.2

local activeRobbery = nil
local lootMarkers = {}

-- houseId -> true: houses with fresh traces. Stays empty except for the emergency jobs.
local traceHouses = {}
local traceMarkers = {}

-- point index -> marker and point index -> kind. The kinds arrive with the start of the burglary,
-- after that the server only talks about the index - without the mapping there would be no telling
-- which marker is meant.
local spotMarkers = {}
local spotKinds = {}

-- houseId -> { icon, radius }
local robberyBlips = {}
local ownerBlips = {}

local function clearBlips(store, houseId)
    local entry = store[houseId]
    if not entry then return end

    store[houseId] = nil
    entry.icon:Remove()
    entry.radius:Remove()
end

local function setBlips(store, houseId, coords, cfg, label, flashing)
    clearBlips(store, houseId)
    if not coords then return end

    local radius = World.Blip({
        coords = vec3(coords.x, coords.y, coords.z),
        radius = cfg.radius,
        color  = cfg.colour,
        alpha  = cfg.radiusAlpha,
    })

    local icon = World.Blip({
        coords     = vec3(coords.x, coords.y, coords.z),
        sprite     = cfg.sprite,
        color      = cfg.colour,
        scale      = cfg.scale,
        shortRange = false,
        label      = label,
    })

    -- A flashing blip is not in the spec, that is what the handle is for.
    if flashing then
        SetBlipFlashes(icon.blip, true)
    end

    store[houseId] = { icon = icon, radius = radius }
end

RegisterNetEvent('te_housing:robbery:blip', function(data)
    if type(data) ~= 'table' or not data.houseid then return end

    if not data.state then
        return clearBlips(robberyBlips, data.houseid)
    end

    setBlips(robberyBlips, data.houseid, data.coords, Config.Robbery.blip,
        Lang.robbery.dispatch_title, false)
end)

RegisterNetEvent('te_housing:robbery:ownerBlip', function(data)
    if type(data) ~= 'table' or not data.houseid then return end

    if not data.state then
        return clearBlips(ownerBlips, data.houseid)
    end

    setBlips(ownerBlips, data.houseid, data.coords, Config.Robbery.ownerBlip,
        Lang.house.blip_robbery, true)
end)

local function spotSpec(kind)
    for _, spec in ipairs(Config.Robbery.spots) do
        if spec.kind == kind then return spec end
    end

    return nil
end

--- What the marker says. A kind without its own text falls back to the old prompt, so a new line
--- in the config is not left without a caption.
local function spotPrompt(kind)
    return Lang.robbery['marker_' .. kind] or Lang.house.marker_loot
end

local function clearLootMarkers()
    ClearMarkers(lootMarkers)
    spotMarkers = {}
end

--- A spot that has been handed out. Its kind goes too, otherwise the marker would be back on the
--- next entry and do nothing when pressed. The marker sits in two tables: ClearMarkers runs over
--- the list, the server over the index.
local function dropSpot(index)
    local handle = spotMarkers[index]
    if not handle then return end

    spotMarkers[index] = nil
    spotKinds[index] = nil
    handle:Remove()

    for i = #lootMarkers, 1, -1 do
        if lootMarkers[i] == handle then table.remove(lootMarkers, i) end
    end
end

--- The markers in the interior, one for every spot that is still open. After pressing it stays
--- until the server hands out the spot; a second press in the meantime bounces off its cooldown.
local function buildLootMarkers(houseId)
    clearLootMarkers()

    local interior = GetInterior(houseId)
    if not interior or not interior.robbery then return end

    for index, point in ipairs(interior.robbery) do
        local kind = spotKinds[index]

        if kind then
            spotMarkers[index] = AddMarker(lootMarkers, vec3(point.x, point.y, point.z),
                spotPrompt(kind), function()
                    local ok, reason = CanInteract()
                    if not ok then
                        return Notify({ description = reason, type = 'error' })
                    end

                    TriggerServerEvent('te_housing:robbery:spot', houseId, index)
                end, 'fa-solid fa-magnifying-glass')
        end
    end
end

--- The point in front of the front door where the burglar stands for door and alarm system.
local function atDoor(house)
    return vec3(house.enter.x, house.enter.y, house.enter.z)
end

-- The front door. How easily it opens the server has already worked into the round - risk and
-- condition of the house are not available here.
RegisterNetEvent('te_housing:robbery:door', function(houseId, round)
    if type(houseId) ~= 'string' or type(round) ~= 'table' then return end

    local house = GetCatalog(houseId)
    if not house or not house.enter then return end

    CreateThread(function()
        Notify({ description = Lang.robbery.picking, type = 'info' })

        local result = Games.Play(round, {
            title  = Lang.robbery.door_title,
            anchor = atDoor(house),
            leash  = Config.Marker.drawDistance,
            anim   = Config.Robbery.door.anim,
        })

        -- The score goes along: on the server it scales the loot, success is decided there.
        TriggerServerEvent('te_housing:robbery:doorDone', houseId, round.id,
            { won = result.won, score = result.score })
    end)
end)

-- The alarm system at the door. When lost, the server triggers the alarm and still lets the
-- player in.
RegisterNetEvent('te_housing:robbery:panel', function(houseId, round)
    if type(houseId) ~= 'string' or type(round) ~= 'table' then return end

    local house = GetCatalog(houseId)
    if not house or not house.enter then return end

    CreateThread(function()
        Notify({ description = Lang.robbery.panel, type = 'info' })

        local result = Games.Play(round, {
            title  = Lang.robbery.panel_title,
            anchor = atDoor(house),
            leash  = Config.Marker.drawDistance,
            anim   = Config.Robbery.alarm.anim,
        })

        TriggerServerEvent('te_housing:robbery:panelDone', houseId, round.id,
            { won = result.won, score = result.score })
    end)
end)

-- From here on the door is open. The server has settled the door and, if any, the alarm system
-- before it sends this.
RegisterNetEvent('te_housing:robbery:started', function(houseId, kinds)
    if type(houseId) ~= 'string' or type(kinds) ~= 'table' then return end

    activeRobbery = houseId
    ViewingReturn = nil

    spotKinds = kinds

    -- Went in while the game at the alarm system was still running: the server only ends it on
    -- entering, a second EnterHouse would just teleport once more.
    if InsideHouse and CurrHouse and CurrHouse.house_id == houseId then
        return buildLootMarkers(houseId)
    end

    EnterHouse(houseId)
end)

-- The loot spots only appear once the server has allowed entering.
RegisterNetEvent('te_housing:house:entered', function(houseId)
    if activeRobbery ~= houseId then return end

    SetTimeout(500, function()
        if activeRobbery == houseId then buildLootMarkers(houseId) end
    end)
end)

-- The server has handed out the spot and sends the round with it. The marker goes away with that:
-- there is no second go at the same spot.
RegisterNetEvent('te_housing:robbery:spotStart', function(houseId, index, kind, round)
    if type(houseId) ~= 'string' or type(index) ~= 'number' or type(round) ~= 'table' then return end

    local spec = spotSpec(kind)
    local interior = GetInterior(houseId)
    local point = spec and interior and interior.robbery and interior.robbery[index]
    if not point then return end

    dropSpot(index)

    CreateThread(function()
        local ped = PlayerPedId()
        local pos = GetEntityCoords(ped)

        SetEntityHeading(ped, GetHeadingFromVector_2d(point.x - pos.x, point.y - pos.y))

        local result = Games.Play(round, {
            title  = spotPrompt(kind),
            anchor = vec3(point.x, point.y, point.z),
            leash  = Config.Marker.drawDistance,
            anim   = spec.anim,
        })

        -- The spot is gone either way, the server handed it out with the round.
        if not result.won and result.why ~= 'stopped' then
            Notify({ description = Lang.robbery.spot_failed, type = 'error' })
        end

        TriggerServerEvent('te_housing:robbery:spotDone', round.id, { won = result.won, score = result.score })
    end)
end)

-- The server did not settle the spot after all - too far away or too late. It is available
-- again.
RegisterNetEvent('te_housing:robbery:spotFree', function(houseId, index, kind)
    if activeRobbery ~= houseId or type(index) ~= 'number' or type(kind) ~= 'string' then return end

    spotKinds[index] = kind
    buildLootMarkers(houseId)
end)

RegisterNetEvent('te_housing:robbery:stopped', function()
    activeRobbery = nil

    -- A running game at a loot spot is of no use any more, the server no longer accepts the
    -- result. Without the abort the ped stays in the animation until the end.
    Games.Stop('stopped')

    clearLootMarkers()
    spotKinds = {}

    -- The robbery stash may still be open.
    exports.te_bridge:closeInventory()
end)

local function tracePoint(enter)
    local rad = math.rad(enter.h or 0.0)

    return vec3(enter.x + math.cos(rad) * TRACE_OFFSET, enter.y + math.sin(rad) * TRACE_OFFSET, enter.z)
end

--- What a trace reveals, as one line below the time.
local function traceFacts(trace)
    local facts = {}

    facts[#facts + 1] = trace.alarm and Lang.robbery['trace_alarm_' .. trace.alarm] or Lang.robbery.trace_no_alarm

    if trace.panel == true then
        facts[#facts + 1] = Lang.robbery.trace_panel_won
    end

    facts[#facts + 1] = Lang.robbery.trace_noise:format(trace.noise or 0)

    local spots = trace.spots or {}
    if #spots > 0 then
        facts[#facts + 1] = Lang.robbery.trace_spots:format(#spots, table.concat(spots, ', '))
    else
        facts[#facts + 1] = Lang.robbery.trace_no_spots
    end

    if trace.fingerprint then
        facts[#facts + 1] = Lang.robbery.trace_print:format(trace.fingerprint)
    end

    return table.concat(facts, ', ')
end

local function showTraces(houseId, traces)
    local options = {}

    for i, trace in ipairs(traces) do
        options[i] = { label = TE.date(trace.at), description = traceFacts(trace) }
    end

    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_traces',
        title = Lang.robbery.traces_title:format(houseId),
        options = options,
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

local buildTraceMarkers
local hideTracesInside

local function secureTraces(houseId)
    local ok, reason = CanInteract()
    if not ok then
        return Notify({ description = reason, type = 'error' })
    end

    CreateThread(function()
        local done = Progress({
            label    = Lang.robbery.traces_progress,
            duration = Config.Robbery.traces.duration,
            disable  = { move = true, car = true, combat = true, sprint = true },
            anim     = { dict = 'amb@medic@standing@kneel@base', clip = 'base', flags = 1 },
        })

        if not done then return end

        local traces = TE.callback.await('robbery:traces', houseId)
        if not traces then
            return Notify({ description = Lang.common.too_far, type = 'error' })
        end

        -- Expired since the marker appeared. Then it should not be there any more either.
        if #traces == 0 then
            traceHouses[houseId] = nil
            buildTraceMarkers()
            return Notify({ description = Lang.robbery.traces_none, type = 'info' })
        end

        showTraces(houseId, traces)
    end)
end

buildTraceMarkers = function()
    ClearMarkers(traceMarkers)

    -- If something is added while in the interior, only leaving sets it up.
    if InsideHouse then return hideTracesInside() end

    for houseId in pairs(traceHouses) do
        local house = GetCatalog(houseId)

        if house and house.enter then
            AddMarker(traceMarkers, tracePoint(house.enter), Lang.robbery.marker_traces,
                function() secureTraces(houseId) end, 'fa-solid fa-fingerprint')
        end
    end
end

--- The job is only pre-filtered here so that not every player asks on login. The server decides,
--- only it knows the duty status.
local function onRobberyJob()
    local job = FW.GetJob()
    return job and Util.contains(Config.Robbery.jobs, job.name)
end

--- Without an answer (timeout, rate limit) the markers stay as they are.
local function loadTraceHouses()
    local houses = {}

    if onRobberyJob() then
        local list = TE.callback.await('robbery:traceHouses')
        if not list then return end

        for _, houseId in ipairs(list) do
            houses[houseId] = true
        end
    end

    traceHouses = houses
    buildTraceMarkers()
end

--- The traces markers stand outside and have no business in the interior. RefreshMarkers does not
--- know them, and LeaveHouse reports nowhere - so wait until the player is in front of the door
--- again.
hideTracesInside = function()
    if not next(traceHouses) then return end

    CreateThread(function()
        local waited = 0
        while not InsideHouse and waited < 10000 do
            Wait(250)
            waited = waited + 250
        end

        if not InsideHouse then return end

        ClearMarkers(traceMarkers)

        while InsideHouse do
            Wait(1000)
        end

        buildTraceMarkers()
    end)
end

RegisterNetEvent('te_housing:house:entered', hideTracesInside)
RegisterNetEvent('te_housing:house:restore', hideTracesInside)

RegisterNetEvent('te_housing:robbery:trace', function(houseId)
    if type(houseId) ~= 'string' then return end

    traceHouses[houseId] = true
    buildTraceMarkers()
end)

-- The house list can change, and after a restart it only comes on request. It goes to everyone;
-- only those who can see traces at all need to ask. A job change away from the police is cleared
-- up by OnJobChange.
RegisterNetEvent('te_housing:houses:catalog', function()
    if not onRobberyJob() then return end
    CreateThread(loadTraceHouses)
end)

FW.OnJobChange(function()
    CreateThread(loadTraceHouses)
end)

FW.OnPlayerLoaded(function()
    CreateThread(loadTraceHouses)
end)

-- If the thread dies with the resource, it never gets to ClearPedTasks.
AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    ClearPedTasks(PlayerPedId())
end)

-- The server closes the inventory of a player (a tenant who is kicked out while the stash is open).