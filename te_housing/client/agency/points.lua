-- Two tools for interiors in the config: read off the line for a point at your own position, and look at the
-- points of an interior in the game.
--
-- Permission as in the creator - the server is asked, there is no rule of its own here. What is read off counts
-- for newly created objects: an existing house lives with the copy it was created with. Only plant, power and
-- damage are added at start to objects that do not have them yet (Config.Upkeep.retrofit).
--
-- The points lie in the interior. To read them off or look at them you therefore stand in a house with exactly
-- this interior, for a shell in your own.
--
-- English names of the two commands (an operator renames them in Config.Commands). Both depend on
-- Housing.MayManage, like /fixhousepoints.

local READ_COMMAND = 'gethousepoint'
local SHOW_COMMAND = 'showhousepoints'

local checkMarkers = {}
local labels = {}
local drawing = false

-- The points in the order they have in the config. The exit carries the heading, loot spots and defect spots
-- are lists.
local pointForms = {
    { name = 'door',     form = 'vector4' },
    { name = 'wardrobe', form = 'vector3' },
    { name = 'menu',     form = 'vector3' },
    { name = 'robbery',  form = 'list' },
    { name = 'plant',    form = 'vector3' },
    { name = 'power',    form = 'vector3' },
    { name = 'damage',   form = 'list' },
}

local function pointForm(name)
    for _, row in ipairs(pointForms) do
        if row.name == name then return row.form end
    end

    return nil
end

local function pointNames()
    local names = {}
    for i = 1, #pointForms do names[i] = pointForms[i].name end

    return table.concat(names, ', ')
end

--- The line as it stands in Interiors of the config - indented and with four decimals, so it can be pasted
--- without rework.
local function configLine(name, form)
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)

    if form == 'list' then
        return ('                { x = %.4f, y = %.4f, z = %.4f },'):format(coords.x, coords.y, coords.z)
    end

    if form == 'vector4' then
        return ('            %s = { x = %.4f, y = %.4f, z = %.4f, w = %.4f },')
            :format(name, coords.x, coords.y, coords.z, GetEntityHeading(ped))
    end

    return ('            %s = { x = %.4f, y = %.4f, z = %.4f },'):format(name, coords.x, coords.y, coords.z)
end

local function drawLabel(coords, text)
    SetTextScale(0.32, 0.32)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextColour(255, 255, 255, 215)
    SetTextOutline()

    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    SetDrawOrigin(coords.x, coords.y, coords.z + 0.5, 0)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

--- The name tags are drawn by a thread of their own: a check marker has no target option, and all names should
--- show at the same time here.
local function startDrawing()
    if drawing then return end
    drawing = true

    CreateThread(function()
        while #labels > 0 do
            local here = GetEntityCoords(PlayerPedId())
            local near = false

            for i = 1, #labels do
                local label = labels[i]

                if #(here - label.coords) < Config.Marker.drawDistance then
                    drawLabel(label.coords, label.text)
                    near = true
                end
            end

            Wait(near and 0 or 500)
        end

        drawing = false
    end)
end

--- Also runs from LeaveHouse: the markers lie on interior coordinates and would otherwise show up again in the
--- next house with the same interior.
function ClearPointMarkers()
    ClearMarkers(checkMarkers)

    for i = #labels, 1, -1 do labels[i] = nil end
end

local function addPoint(point, text)
    local cfg = Config.Marker
    local coords = vec3(point.x, point.y, point.z)

    checkMarkers[#checkMarkers + 1] = World.Marker({
        coords   = coords,
        type     = cfg.type,
        size     = cfg.size,
        height   = cfg.height,
        -- Own colour and no target option: there is nothing to operate at a check marker, it should not look
        -- like an upkeep point.
        color    = { r = 90, g = 150, b = 255, a = cfg.alpha },
        zOffset  = 0.0,
        distance = cfg.drawDistance,
    })

    labels[#labels + 1] = { coords = coords, text = text }
end

local function showInterior(id)
    local cfg = Config.Interiors[id]
    if not cfg then
        return Notify({ description = Lang.creator.check_unknown:format(id), type = 'error' })
    end

    for _, row in ipairs(pointForms) do
        local value = cfg[row.name]

        if row.form == 'list' then
            for index, point in ipairs(value or {}) do
                addPoint(point, ('%s %d'):format(row.name, index))
            end
        elseif value then
            addPoint(value, row.name)
        end
    end

    startDrawing()

    Notify({ description = Lang.creator.check_shown:format(#checkMarkers, id), type = 'success' })
end

-- The cooldown comes before asking the server: both commands are registered unrestricted, the gate is the
-- callback - without the cooldown every key press of any player costs a round trip.
TE.command(READ_COMMAND, function(_, args)
    if not Security.Cooldown('te_housing:points', 1000) then return end

    local name = args[1] and tostring(args[1]):lower()

    CreateThread(function()
        if not TE.callback.await('creator:may') then
            return Notify({ description = Lang.common.no_permission, type = 'error' })
        end

        local form = name and pointForm(name)
        if not form then
            return Notify({
                description = Lang.creator.read_usage:format(TE.commandName(READ_COMMAND), pointNames()),
                type = 'error',
            })
        end

        print(configLine(name, form))

        local done = form == 'list' and Lang.creator.read_done_list or Lang.creator.read_done
        Notify({ description = done:format(name), type = 'success' })
    end)
end)

TE.command(SHOW_COMMAND, function(_, args)
    if not Security.Cooldown('te_housing:points', 1000) then return end

    local id = args[1] and tostring(args[1])

    CreateThread(function()
        if not TE.callback.await('creator:may') then
            return Notify({ description = Lang.common.no_permission, type = 'error' })
        end

        local had = #checkMarkers > 0
        ClearPointMarkers()

        if id then return showInterior(id) end

        if had then
            return Notify({ description = Lang.creator.check_cleared, type = 'info' })
        end

        Notify({ description = Lang.creator.check_usage:format(TE.commandName(SHOW_COMMAND)), type = 'error' })
    end)
end)

-- ---------------------------------------------------------------- Shells

-- /shellpoints: walk through the loot spots, power meter and defect spots of a shell in the game. You stand in
-- a house with this shell for it; what is set here counts for every house with it (server/agency/shells.lua).
-- The points lie in the room as markers meanwhile.
local SHELL_COMMAND = 'shellpoints'

local openShellPoints

-- Runs once the menu of the shell points is really closed. Set while a shell is walked from the creator: then
-- it goes back there.
local afterShellPoints = nil

local function shellPointsClosed()
    IsMenuOpen = false
    ClearPointMarkers()

    local after = afterShellPoints
    afterShellPoints = nil

    if after then after() end
end

local function shellAct(kind, action)
    CreateThread(function()
        TE.callback.await('shells:point', kind, action)
        openShellPoints()
    end)
end

openShellPoints = function()
    local view = TE.callback.await('shells:view')

    ClearPointMarkers()

    if not view then
        Menu.Close()
        Notify({ description = Lang.shells.not_in_shell, type = 'error' })
        return shellPointsClosed()
    end

    for index, point in ipairs(view.robbery) do addPoint(point, ('%s %d'):format(Lang.shells.robbery, index)) end
    for index, point in ipairs(view.damage) do addPoint(point, ('%s %d'):format(Lang.shells.damage, index)) end
    if view.power then addPoint(view.power, Lang.shells.power) end
    addPoint(view.door, Lang.shells.door)

    startDrawing()

    local L = Lang.shells
    local options = {
        { label = L.hint },
        { label = view.doorSet and L.move_door or L.set_door, description = not view.doorSet and L.set_door_hint or nil,
            onSelect = function() shellAct('door', 'add') end },
        { label = L.add_robbery:format(#view.robbery, view.max.robbery), onSelect = function() shellAct('robbery', 'add') end },
        { label = L.add_damage:format(#view.damage, view.max.damage), onSelect = function() shellAct('damage', 'add') end },
        { label = view.power and L.move_power or L.set_power, onSelect = function() shellAct('power', 'add') end },
    }

    if #view.robbery > 0 then
        options[#options + 1] = { label = L.undo_robbery, icon = 'RotateCcw', onSelect = function() shellAct('robbery', 'remove') end }
    end

    if #view.damage > 0 then
        options[#options + 1] = { label = L.undo_damage, icon = 'RotateCcw', onSelect = function() shellAct('damage', 'remove') end }
    end

    if view.doorSet then
        options[#options + 1] = { label = L.undo_door, icon = 'RotateCcw', onSelect = function() shellAct('door', 'remove') end }
    end

    if view.power then
        options[#options + 1] = { label = L.undo_power, icon = 'RotateCcw', onSelect = function() shellAct('power', 'remove') end }
    end

    options[#options + 1] = { label = L.close, icon = 'Check', onSelect = function() Menu.Close() end }

    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_shellpoints',
        walk = true,
        title = L.menu_title:format(view.label),
        options = options,
        onClose = function()
            if Menu.IsOpen() then return end
            shellPointsClosed()
        end,
    })
end

-- The shell currently walked without a house: where to go back to afterwards.
local walk = nil

local function leaveWalk()
    local run = walk
    if not run then return end

    walk = nil

    local ped = PlayerPedId()

    DoScreenFadeOut(250)
    Wait(300)

    RemoveShell()
    SetEntityCoords(ped, run.back.x, run.back.y, run.back.z, false, false, false, false)
    TriggerServerEvent('te_housing:shells:walkEnd')

    Wait(300)
    DoScreenFadeIn(250)

    if run.onDone then run.onDone() end
end

--- Walks a shell from Config.Shells without a house that has it: builds it below the agent, puts them inside
--- and opens the menu for its points. Once the menu is closed, the agent goes back to where they were before
--- and onDone runs.
function WalkShell(id, onDone)
    if walk or InsideHouse then return onDone and onDone() end

    local plan = TE.callback.await('shells:walk', id)
    if not plan then return onDone and onDone() end

    walk = { back = plan.back, onDone = onDone }

    DoScreenFadeOut(250)
    Wait(300)

    local built, reason = SpawnShell({ interior_id = id, shell_spawn = plan.spawn })
    if not built then
        NotifyShellFailed(reason)
        DoScreenFadeIn(250)
        return leaveWalk()
    end

    local ped = PlayerPedId()

    SetEntityCoords(ped, plan.door.x, plan.door.y, plan.door.z, false, false, false, false)
    SetEntityHeading(ped, plan.door.h or 0.0)

    -- Without waiting for the collision the ped falls through the floor of the shell.
    local giveUp = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < giveUp do Wait(50) end

    DoScreenFadeIn(250)

    afterShellPoints = leaveWalk
    openShellPoints()
end

TE.command(SHELL_COMMAND, function()
    if not Security.Cooldown('te_housing:points', 1000) then return end

    CreateThread(function()
        if not TE.callback.await('creator:may') then
            return Notify({ description = Lang.common.no_permission, type = 'error' })
        end

        openShellPoints()
    end)
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= RES then return end

    ClearPointMarkers()

    -- Whoever is walking a shell right now would otherwise stand under the map without a floor.
    if walk then
        SetEntityCoords(PlayerPedId(), walk.back.x, walk.back.y, walk.back.z, false, false, false, false)
        DoScreenFadeIn(0)
    end
end)
