-- List menus in the own UI (html/public/js/te-menu.js), in the TE UI design.
--
--   Menu.Open({
--       id      = 'te_housing_house',
--       title   = 'House #12',
--       options = {
--           { label = 'Ring', description = '...', icon = 'Check', arrow = true,
--             disabled = false, onSelect = function() ... end },
--           { label = 'Entrance', value = 'set', ... },      -- value is shown on the right of the row
--           { section = 'Location' },                        -- subheading
--       },
--       onClose = function() ... end,
--       walk    = true,   -- the player can keep moving while the menu is open
--   })
--
-- The menus lie on a stack. An Open with an id that is already on the stack redraws that level and removes
-- everything above it; a new id puts a level on top. Menu.Back goes back one level, Menu.Close closes everything.
--
-- onClose runs when the level is really gone - not when it is only redrawn.

Menu = {}

local stack = {}

local function top()
    return stack[#stack]
end

-- With walk the game gets the keys too. The creator needs that: you have to be able to walk between two points
-- without closing the menu each time. Still blocked is what collides with the mouse cursor - camera, punching,
-- shooting - and the pause menu, which would otherwise open with every Escape.
local LOOK_AND_ATTACK = { 1, 2, 14, 15, 16, 17, 24, 25, 37, 68, 69, 70, 91, 92, 106, 140, 141, 142, 257, 263, 264 }
local PAUSE = { 199, 200 }

local walkRun = 0

local function setWalk(on)
    SetNuiFocusKeepInput(on)

    walkRun = walkRun + 1
    if not on then return end

    local run = walkRun

    CreateThread(function()
        while walkRun == run do
            for i = 1, #LOOK_AND_ATTACK do DisableControlAction(0, LOOK_AND_ATTACK[i], true) end
            for i = 1, #PAUSE do DisableControlAction(0, PAUSE[i], true) end
            Wait(0)
        end

        -- The key that closed the menu is still pressed for a few frames.
        local untilTime = GetGameTimer() + 300
        while GetGameTimer() < untilTime and walkRun == run + 1 do
            for i = 1, #PAUSE do DisableControlAction(0, PAUSE[i], true) end
            Wait(0)
        end
    end)
end

local function draw()
    local menu = top()
    if not menu then return end

    local options = {}

    for i, option in ipairs(menu.options or {}) do
        options[i] = {
            section     = option.section,
            value       = option.value,
            label       = option.label,
            description = option.description,
            icon        = option.icon,
            arrow       = option.arrow == true,
            disabled    = option.disabled == true or option.onSelect == nil,
            -- A row without a function is display only and should not look greyed out.
            static      = option.onSelect == nil and option.disabled ~= true,
        }
    end

    SendToNui('teMenu:open', {
        id      = menu.id,
        title   = menu.title,
        options = options,
        depth   = #stack,
    })
    TakeNuiFocus(menu.walk == true)
    setWalk(menu.walk == true)
end

local function hide()
    SendToNui('teMenu:close')
    setWalk(false)
    ReleaseNuiFocus()
end

function Menu.IsOpen()
    return #stack > 0
end

function Menu.Open(spec)
    for i = 1, #stack do
        if stack[i].id == spec.id then
            for _ = #stack, i, -1 do stack[#stack] = nil end
            break
        end
    end

    stack[#stack + 1] = spec
    draw()
end

--- One level back. If it was the last one, the menu is closed afterwards.
function Menu.Back()
    local menu = top()
    if not menu then return end

    stack[#stack] = nil

    if #stack > 0 then draw() else hide() end

    if menu.onClose then menu.onClose(true) end
end

function Menu.Close()
    if #stack == 0 then return end

    local closed = stack
    stack = {}
    hide()

    for i = #closed, 1, -1 do
        if closed[i].onClose then closed[i].onClose(false) end
    end
end

OnNuiTimeout(Menu.Close)

RegisterNUICallback('housing/menuSelect', function(data, cb)
    cb({})

    local menu = top()
    if not menu or not data or data.id ~= menu.id then return end

    local option = menu.options[tonumber(data.index)]
    if not option or option.disabled or not option.onSelect then return end

    option.onSelect()
end)

RegisterNUICallback('housing/menuBack', function(data, cb)
    cb({})

    local menu = top()
    if not menu or not data or data.id ~= menu.id then return end

    Menu.Back()
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    if #stack > 0 then SetNuiFocus(false, false) end
end)
