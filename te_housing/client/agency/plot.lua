-- The plot of a house on the client: the tool the agent draws it with, and the check whether the player is
-- standing in one right now.
--
-- It is drawn while walking: the agent walks the border and sets a point at every corner. The menu stays open
-- meanwhile (walk), the border stands as a line and a wall in the world.
--
-- Other files learn who is standing in a plot or close to it through the local event
-- 'te_housing:plot:presence' (houseId, 'inside' | 'near' | nil).

PlotEditor = {}

local cfg = Config.Plot

-- ------------------------------------------------------------------ Drawing

local function wall(a, b, low, high, r, g, bl, alpha)
    -- Both sides: DrawPoly only draws the front side of a triangle.
    DrawPoly(a.x, a.y, low, b.x, b.y, low, b.x, b.y, high, r, g, bl, alpha)
    DrawPoly(a.x, a.y, low, b.x, b.y, high, a.x, a.y, high, r, g, bl, alpha)
    DrawPoly(b.x, b.y, low, a.x, a.y, low, a.x, a.y, high, r, g, bl, alpha)
    DrawPoly(b.x, b.y, low, a.x, a.y, high, b.x, b.y, high, r, g, bl, alpha)
end

--- Draws a polygon for one frame: edges at ground height and at head height, plus a translucent wall.
--- closed = false leaves the last edge open.
local function drawOutline(points, closed, r, g, bl)
    local count = #points
    local last = closed and count or count - 1

    for i = 1, last do
        local a, b = points[i], points[i % count + 1]

        DrawLine(a.x, a.y, a.z, b.x, b.y, b.z, r, g, bl, 255)
        DrawLine(a.x, a.y, a.z + 2.0, b.x, b.y, b.z + 2.0, r, g, bl, 160)
        wall(a, b, math.min(a.z, b.z) - 1.0, math.max(a.z, b.z) + 2.0, r, g, bl, 45)
    end

    for i = 1, count do
        local p = points[i]
        DrawLine(p.x, p.y, p.z - 1.0, p.x, p.y, p.z + 2.0, r, g, bl, 255)
    end
end

-- The colours of the border: red as long as it cannot be saved like this, green when it can. Yellow marks the
-- corner nearest to the agent, and the edge that would cross another one.
local RED = { 225, 55, 45 }
local GREEN = { 120, 220, 120 }
local YELLOW = { 245, 200, 60 }

--- Number of a corner above the post.
local function drawNumber(p, text, color)
    SetTextScale(0.4, 0.4)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextColour(color[1], color[2], color[3], 255)
    SetTextOutline()

    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    SetDrawOrigin(p.x, p.y, p.z + 2.25, 0)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

--- The corner nearest to this spot: its number, or nil without points.
local function nearestPoint(points, x, y)
    local best, bestDist

    for i = 1, #points do
        local dx, dy = points[i].x - x, points[i].y - y
        local dist = dx * dx + dy * dy

        if not bestDist or dist < bestDist then best, bestDist = i, dist end
    end

    return best
end

-- ------------------------------------------------------------------ Tool

-- The current draft: { points, title, anchor, existing, onSave, onClear, onClose }
local session = nil

local function feet()
    local coords = GetEntityCoords(PlayerPedId())

    -- GetEntityCoords is the middle of the body; the border should lie on the ground.
    return { x = coords.x + 0.0, y = coords.y + 0.0, z = coords.z - 0.95 }
end

--- What is still wrong with the draft, as text - or nil when it can be saved.
local function problem(points)
    local L = Lang.plot

    if #points < cfg.minPoints then return L.too_few:format(cfg.minPoints) end
    if Geometry.SelfCrossing(points) then return L.crossing end

    local area = Geometry.Area(points)
    if area < cfg.minArea then return L.too_small end
    if area > cfg.maxArea then return L.too_big:format(cfg.maxArea) end

    return nil
end

local draw

local function close()
    local ended = session
    session = nil

    Menu.Close()
    IsMenuOpen = false

    if ended and ended.onClose then ended.onClose() end
end

draw = function()
    if not session then return end

    local L = Lang.plot
    local points = session.points
    local issue = problem(points)
    local options = {}

    options[#options + 1] = {
        label = #points >= cfg.minPoints
            and L.info:format(#points, math.floor(Geometry.Area(points) + 0.5))
            or L.info_start:format(#points, cfg.minPoints),
        description = issue or L.info_ok,
    }

    options[#options + 1] = {
        label = L.add,
        description = L.add_hint,
        disabled = #points >= cfg.maxPoints,
        onSelect = function()
            local p = feet()
            local anchor = session.anchor

            if anchor and math.sqrt((p.x - anchor.x) ^ 2 + (p.y - anchor.y) ^ 2) > cfg.maxReach then
                Notify({ description = L.too_far:format(cfg.maxReach), type = 'error' })
            elseif Geometry.WouldCross(points, p.x, p.y) then
                Notify({ description = L.crossing, type = 'error' })
            else
                points[#points + 1] = p
            end

            draw()
        end,
    }

    -- Every corner can be removed, not only the last one: the one the agent is standing at. Which one that is
    -- is shown by the yellow mark in the world.
    options[#options + 1] = {
        label = L.remove_near,
        description = L.remove_near_hint,
        disabled = #points == 0,
        onSelect = function()
            local here = feet()
            local index = nearestPoint(points, here.x, here.y)

            if index then
                table.remove(points, index)
                Notify({ description = L.removed_point:format(index), type = 'info' })
            end

            draw()
        end,
    }

    options[#options + 1] = {
        label = L.undo,
        disabled = #points == 0,
        onSelect = function()
            points[#points] = nil
            draw()
        end,
    }

    options[#options + 1] = {
        label = L.restart,
        disabled = #points == 0,
        onSelect = function()
            session.points = {}
            draw()
        end,
    }

    options[#options + 1] = {
        label = L.save,
        icon = 'Check',
        disabled = issue ~= nil,
        onSelect = function()
            local done, result = session.onSave, session.points
            close()
            done(result)
        end,
    }

    if session.existing and session.onClear then
        options[#options + 1] = {
            label = L.remove,
            icon = 'X',
            onSelect = function()
                local clear = session.onClear
                close()
                clear()
            end,
        }
    end

    options[#options + 1] = { label = Lang.common.back, icon = 'ArrowLeft', onSelect = close }

    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_plot',
        walk = true,
        title = session.title,
        options = options,
        onClose = function()
            if Menu.IsOpen() then return end

            -- Closed with Escape: the draft is discarded with it.
            local ended = session
            session = nil
            IsMenuOpen = false

            if ended and ended.onClose then ended.onClose() end
        end,
    })
end

--- Opens the tool.
---
---   title    heading of the menu
---   points   existing corners to start with (optional)
---   anchor   entrance of the house: no point lies further than Config.Plot.maxReach from it
---   onSave   function(points) - the agent has saved
---   onClear  function() - the agent has removed the existing plot (optional)
---   onClose  function() - the tool is closed, no matter how (optional)
function PlotEditor.Open(opts)
    if session then return end

    local points = {}
    for i, p in ipairs(opts.points or {}) do
        points[i] = { x = p.x + 0.0, y = p.y + 0.0, z = p.z + 0.0 }
    end

    session = {
        points   = points,
        title    = opts.title,
        anchor   = opts.anchor,
        existing = #points > 0,
        onSave   = opts.onSave,
        onClear  = opts.onClear,
        onClose  = opts.onClose,
    }

    local mine = session

    CreateThread(function()
        while session == mine do
            local list = mine.points

            if session ~= mine then break end

            if #list > 0 then
                local ok = #list >= cfg.minPoints and problem(list) == nil
                local here = feet()
                local last = list[#list]

                -- Green when it could be saved like this, red otherwise.
                local color = ok and GREEN or RED

                drawOutline(list, ok, color[1], color[2], color[3])

                -- The edge the next point would draw: yellow when it crosses another one and therefore does not
                -- work.
                local edge = Geometry.WouldCross(list, here.x, here.y) and YELLOW or RED

                DrawLine(last.x, last.y, last.z + 0.1, here.x, here.y, here.z + 0.1, edge[1], edge[2], edge[3], 255)

                -- Numbers at the corners; the nearest one is yellow and carries a higher post - that is the one
                -- "Remove the corner here" takes.
                local near = nearestPoint(list, here.x, here.y)

                for i = 1, #list do
                    local p = list[i]

                    if i == near then
                        DrawLine(p.x, p.y, p.z - 1.0, p.x, p.y, p.z + 2.6, YELLOW[1], YELLOW[2], YELLOW[3], 255)
                        DrawLine(p.x + 0.03, p.y, p.z - 1.0, p.x + 0.03, p.y, p.z + 2.6, YELLOW[1], YELLOW[2], YELLOW[3], 255)
                        DrawLine(p.x, p.y + 0.03, p.z - 1.0, p.x, p.y + 0.03, p.z + 2.6, YELLOW[1], YELLOW[2], YELLOW[3], 255)
                    end

                    drawNumber(p, tostring(i), i == near and YELLOW or color)
                end
            end

            Wait(0)
        end
    end)

    draw()
end

function PlotEditor.IsOpen()
    return session ~= nil
end

-- ------------------------------------------------------------ existing houses

--- The agent draws or changes the plot of an existing house. Checked and saved on the server.
function EditHousePlot(houseId)
    houseId = tostring(houseId)

    local house = GetCatalog(houseId)
    if not house or not house.enter then
        return Notify({ description = Lang.common.no_house, type = 'error' })
    end

    local ok, reason = CanInteract()
    if not ok then
        return Notify({ description = reason, type = 'error' })
    end

    local coords = GetEntityCoords(PlayerPedId())
    if #(coords - vec3(house.enter.x, house.enter.y, house.enter.z)) > cfg.maxReach then
        return Notify({ description = Lang.plot.go_there:format(houseId), type = 'error' })
    end

    PlotEditor.Open({
        title   = Lang.plot.title:format(houseId),
        points  = house.plot and house.plot.points,
        anchor  = house.enter,
        onSave  = function(points) TriggerServerEvent('te_housing:plot:save', houseId, points) end,
        onClear = function() TriggerServerEvent('te_housing:plot:clear', houseId) end,
    })
end

-- For the blueprint app: the agent opens the drawing there at the object. Whether they may is checked by the
-- server on saving.
exports('EditHousePlot', EditHousePlot)

--- The nearest house whose entrance is in reach, or nil.
local function nearestHouse()
    local coords = GetEntityCoords(PlayerPedId())
    local best, bestDist = nil, cfg.maxReach

    for houseId, house in pairs(AllHouses) do
        if house.enter then
            local dist = #(coords - vec3(house.enter.x, house.enter.y, house.enter.z))
            if dist < bestDist then best, bestDist = houseId, dist end
        end
    end

    return best
end

-- Without a house number the nearest house counts. Permission as in the creator: the server is asked, the
-- command itself is registered open.
TE.command('houseplot', function(_, args)
    if not Security.Cooldown('te_housing:plotcmd', 1000) then return end

    local houseId = args[1] and tostring(args[1])

    CreateThread(function()
        if not TE.callback.await('creator:may') then
            return Notify({ description = Lang.common.no_permission, type = 'error' })
        end

        houseId = houseId or nearestHouse()
        if not houseId then
            return Notify({ description = Lang.plot.usage:format(TE.commandName('houseplot')), type = 'error' })
        end

        EditHousePlot(houseId)
    end)
end)

-- ------------------------------------------------------------------ Presence

-- All plots as a list, with the circle for the pre-check.
local plots = {}

-- houseId -> 'inside' | 'near'
local presence = {}

-- Agents can have the borders nearby shown.
local showAll = false

local function rebuild()
    plots = {}

    for houseId, house in pairs(AllHouses) do
        local plot = house.plot

        if type(plot) == 'table' and type(plot.points) == 'table' and #plot.points >= 3 then
            local cx, cy, radius = Geometry.Circle(plot.points)

            plots[#plots + 1] = {
                houseId = houseId,
                points  = plot.points,
                minZ    = plot.minZ,
                maxZ    = plot.maxZ,
                cx = cx, cy = cy, radius = radius,
            }
        end
    end
end

--- 'inside', 'near' or nil for this house.
function PlotPresence(houseId)
    return presence[houseId]
end

--- Does the spot lie in the plot of this house? margin extends it by that many metres.
function InHousePlot(houseId, x, y, z, margin)
    local house = AllHouses[houseId]
    local plot = house and house.plot
    if type(plot) ~= 'table' or not plot.points then return false end

    if z < plot.minZ or z > plot.maxZ then return false end

    if margin and margin > 0 then return Geometry.Distance(plot.points, x, y) <= margin end

    return Geometry.Inside(plot.points, x, y)
end

local function setPresence(houseId, state)
    if presence[houseId] == state then return end

    presence[houseId] = state
    TriggerEvent('te_housing:plot:presence', houseId, state)
end

RegisterNetEvent('te_housing:houses:catalog', function()
    -- client/core/main.lua comes before this file and has already replaced AllHouses.
    rebuild()

    -- A deleted or removed plot signs off.
    for houseId in pairs(presence) do
        local house = AllHouses[houseId]
        if not house or not house.plot then setPresence(houseId, nil) end
    end
end)

CreateThread(function()
    while true do
        local wait = 1000

        if #plots > 0 and not InsideHouse then
            local coords = GetEntityCoords(PlayerPedId())
            local margin = cfg.margin
            local nearPlot = false

            for i = 1, #plots do
                local plot = plots[i]
                local dx, dy = coords.x - plot.cx, coords.y - plot.cy
                local reach = plot.radius + margin
                local state = nil

                -- First the circle, then the polygon: for almost all houses it ends here.
                if dx * dx + dy * dy <= reach * reach and coords.z >= plot.minZ and coords.z <= plot.maxZ then
                    nearPlot = true

                    if Geometry.Inside(plot.points, coords.x, coords.y) then
                        state = 'inside'
                    elseif margin > 0 and Geometry.Distance(plot.points, coords.x, coords.y) <= margin then
                        state = 'near'
                    end
                end

                setPresence(plot.houseId, state)
            end

            if nearPlot then wait = 400 end
        elseif InsideHouse then
            for houseId in pairs(presence) do setPresence(houseId, nil) end
        end

        Wait(wait)
    end
end)

TE.command('showhouseplots', function()
    CreateThread(function()
        if not showAll and not TE.callback.await('creator:may') then
            return Notify({ description = Lang.common.no_permission, type = 'error' })
        end

        showAll = not showAll
        Notify({ description = showAll and Lang.plot.show_on or Lang.plot.show_off, type = 'info' })

        if not showAll then return end

        while showAll do
            local coords = GetEntityCoords(PlayerPedId())
            local drawn = false

            for i = 1, #plots do
                local plot = plots[i]
                local dx, dy = coords.x - plot.cx, coords.y - plot.cy
                local reach = plot.radius + 80.0

                if dx * dx + dy * dy <= reach * reach then
                    drawn = true

                    if presence[plot.houseId] == 'inside' then
                        drawOutline(plot.points, true, 120, 220, 120)
                    else
                        drawOutline(plot.points, true, RED[1], RED[2], RED[3])
                    end
                end
            end

            Wait(drawn and 0 or 500)
        end
    end)
end)
