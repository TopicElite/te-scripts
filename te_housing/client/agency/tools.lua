-- Everything there is a command for, also without the command: two entries in the eye (target) that exist
-- everywhere.
--
--   "Furnish"      for residents as soon as they stand in the house, on the plot or at the door of a house
--                  they may furnish
--   "Agent tools"  only for the agent job (Config.Agents.job from toolsMinGrade): create a house, plot,
--                  points, retrofit, delete. Whoever is also an admin sees burglary locks and handing out
--                  furnishing as well
--
-- The commands themselves stay; the menu entries call them. So every action takes exactly one path through
-- the checks, no matter how it is triggered.

local EYE_BUILD = 'te_housing:eye:build'
local EYE_TOOLS = 'te_housing:eye:tools'

-- What the server last said about this player: { manage, admin }
local rights = { manage = false, admin = false }

local function refreshRights()
    CreateThread(function()
        local ok, answer = pcall(TE.callback.await, 'tools:rights')

        rights = (ok and type(answer) == 'table') and answer or { manage = false, admin = false }
    end)
end

-- The server only knows the player once the character is loaded; after that the answer only changes with the
-- job.
FW.OnPlayerLoaded(refreshRights)
FW.OnJobChange(refreshRights)
refreshRights()

--- The command line with the name the command answers to (English name → the name in use, see TE.commandName).
local function commandLine(command)
    local word, rest = command:match('^(%S+)(.*)$')
    return TE.commandName(word) .. rest
end

--- Closes the menu and then runs the command: the commands refuse while a menu is open.
local function run(command)
    Menu.Close()
    IsMenuOpen = false

    SetTimeout(100, function() ExecuteCommand(commandLine(command)) end)
end

--- Asks for an input and then runs the command with it.
local function runWith(title, label, command)
    Menu.Close()
    IsMenuOpen = false

    CreateThread(function()
        local value = OpenInputSingle(title, label, '')
        if not value or value == '' then return end

        -- Only characters that occur in a house number or a model name: the input becomes part of a command
        -- line.
        value = value:gsub('[^%w_ %-]', '')
        if value ~= '' then ExecuteCommand(commandLine(command) .. ' ' .. value) end
    end)
end

local function inShell()
    return InsideHouse and CurrHouse and CurrHouse.shell_spawn ~= nil
        and Config.Shells.find(CurrHouse.interior_id) ~= nil
end

--- List of all shells from Config.Shells. Whoever picks one is put into it and can set its points right
--- there; "Done" leads back.
local function openShellList()
    local options = {}

    for _, shell in ipairs(Config.Shells.usable()) do
        options[#options + 1] = {
            label = shell.label,
            description = shell.id,
            arrow = true,
            onSelect = function()
                Menu.Close()
                IsMenuOpen = false

                CreateThread(function() WalkShell(shell.id) end)
            end,
        }
    end

    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_tools_shells',
        title = Lang.tools.shells,
        options = options,
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

local function openTools()
    local L = Lang.tools
    local options = {
        { label = L.create, description = L.create_hint, onSelect = function() run('createhouse') end },
    }

    if InsideHouse and CurrHouse then
        if inShell() then
            options[#options + 1] = { label = L.shell_points, description = L.shell_points_hint,
                onSelect = function() run('shellpoints') end }
        elseif Config.Interiors[CurrHouse.interior_id] then
            options[#options + 1] = { label = L.show_points, description = L.show_points_hint,
                onSelect = function() run('showhousepoints ' .. CurrHouse.interior_id) end }
        end

        options[#options + 1] = { label = L.hide_points, onSelect = function() run('showhousepoints') end }
    else
        -- Shells do not stand anywhere in the world: they are only built when someone goes inside. For viewing,
        -- this entry puts the agent into any one of them.
        options[#options + 1] = { label = L.shells, description = L.shells_hint, arrow = true, onSelect = openShellList }
        options[#options + 1] = { label = L.plot, description = L.plot_hint, onSelect = function() run('houseplot') end }
        options[#options + 1] = { label = L.show_plots, onSelect = function() run('showhouseplots') end }
    end

    options[#options + 1] = { label = L.retrofit, description = L.retrofit_hint, onSelect = function() run('fixhousepoints') end }
    options[#options + 1] = { label = L.delete, description = L.delete_hint, onSelect = function()
        runWith(L.delete, L.house_number, 'deletehouse')
    end }

    options[#options + 1] = { label = L.evict, description = L.evict_hint, onSelect = function()
        runWith(L.evict, L.house_number, 'evicthouse')
    end }

    if rights.admin then
        options[#options + 1] = { label = L.locks, description = L.locks_hint, onSelect = function() run('houserobreset') end }
        options[#options + 1] = { label = L.lock_lift, onSelect = function()
            runWith(L.lock_lift, L.house_number, 'houserobreset')
        end }
        options[#options + 1] = { label = L.give, description = L.give_hint, onSelect = function()
            runWith(L.give, L.give_label, 'givehouseprop')
        end }
    end

    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_tools',
        title = L.title,
        walk = true,
        options = options,
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

-- The houses this player may furnish. Recomputed with every house state, so the eye does not go through every
-- house of the server when looking at something.
local mine = {}

local function refreshMine()
    mine = {}

    for houseId in pairs(OwnedHouses) do
        -- Only as a resident: otherwise an employee of the real estate office would have every house here.
        if MayBuildAsResident(houseId) then mine[#mine + 1] = houseId end
    end
end

RegisterNetEvent('te_housing:houses:owned', function()
    -- client/core/main.lua comes before this file and has already replaced OwnedHouses.
    refreshMine()
end)

FW.OnPlayerLoaded(function() SetTimeout(2000, refreshMine) end)

--- Is the player standing where they may furnish?
local function buildableHere()
    if IsMenuOpen or IsUIOpen or Builder.IsOpen() then return false end

    if InsideHouse then
        return CurrHouse ~= nil and MayBuildHouse(CurrHouse.house_id)
    end

    if #mine == 0 then return false end

    local coords = GetEntityCoords(PlayerPedId())

    for i = 1, #mine do
        local houseId = mine[i]
        local enter = AllHouses[houseId] and AllHouses[houseId].enter

        if enter and #(coords - vec3(enter.x, enter.y, enter.z)) <= Config.Camera.radius then return true end
        if InHousePlot(houseId, coords.x, coords.y, coords.z) then return true end
    end

    return false
end

-- Both entries go into the radial menu of te_hud (an own script, optional); the commands work without it.
local function build()
    if not buildableHere() then
        return Notify({ description = Lang.tools.not_here, type = 'error' })
    end
    CreateThread(Builder.OpenHere)
end

local function tools()
    if not rights.manage then return Notify({ description = Lang.common.no_permission, type = 'error' }) end
    if IsMenuOpen or IsUIOpen or Builder.IsOpen() then return end
    openTools()
end

local function addRadial()
    if GetResourceState('te_hud') ~= 'started' then return end
    pcall(function()
        exports.te_hud:AddRadialItem({ id = EYE_BUILD, icon = 'couch', label = Lang.tools.eye_build, action = build })
        exports.te_hud:AddRadialItem({ id = EYE_TOOLS, icon = 'screwdriver-wrench', label = Lang.tools.eye_tools,
            job = Config.Agents.job, action = tools })
    end)
end

addRadial()
AddEventHandler('onClientResourceStart', function(resource)
    if resource == 'te_hud' then addRadial() end
end)

-- legacy: the older keys build/tools of Config.Commands (the English name is the key now)
TE.command('housebuild', { legacy = Config.Commands.build }, build)
TE.command('housetools', { legacy = Config.Commands.tools }, tools)

-- /deletehouse and /evicthouse are final: the server asks back who really wants that, with the resident by name.
RegisterNetEvent('te_housing:remove:ask', function(houseId, action, resident)
    if type(houseId) ~= 'string' then return end

    CreateThread(function()
        local L = Lang.creator
        local text = action == 'evict' and L.ask_evict:format(resident)
            or (resident and L.ask_delete_taken:format(resident) or L.ask_delete)
        local agreed = OpenConfirm((action == 'evict' and L.ask_evict_title or L.ask_delete_title):format(houseId), text,
            action == 'evict' and L.ask_evict_button or L.ask_delete_button, true)

        TriggerServerEvent('te_housing:remove:confirm', houseId, agreed)
    end)
end)
