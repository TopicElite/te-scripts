--- Radial menu of te_hud (key Z by default).
---
--- The built-in entries are in client/radial/items.lua; other scripts add their own with AddRadialItem and take them away
--- with RemoveRadialItem. It is drawn on the radial surface (web/src/surfaces/Radial.jsx), its answers arrive
--- here through te_hud:surface (compared by our own id).
---
--- Costs: nothing while closed. While open a loop blocks shooting and turning the camera.

local isOpen    = false
local surfaceId = nil
local current   = nil   -- the list on display (already filtered by job)
local title     = nil
local history   = {}    -- { list, title, option } per level above

local extra      = {}   -- id -> entry from AddRadialItem
local extraOrder = {}   -- ids in order
local extraOwner = {}   -- id -> Resource

-- ---------------------------------------------------------------------------
-- Entries
-- ---------------------------------------------------------------------------

local function jobName()
    local job = TE.getJob()
    return job and job.name
end

--- 'job' = 'police' | { 'police', 'ambulance' } | { police = 0 }
local function allowed(item, job)
    local need = item.job
    if need == nil then return true end
    if type(need) == 'string' then return need == job end
    if type(need) ~= 'table' or not job then return false end
    if need[job] ~= nil then return true end
    for _, name in pairs(need) do
        if name == job then return true end
    end
    return false
end

local function filter(list)
    local job = jobName()
    local out = {}
    for i = 1, #(list or {}) do
        local item = list[i]
        if type(item) == 'table' and allowed(item, job) then out[#out + 1] = item end
    end
    return out
end

--- Built-in entries in their order; a 'slot' takes the entry with the same id from AddRadialItem (that way the
--- police computer stays at the front as before). All remaining entries of other scripts go to the end.
local function rootList()
    local list, placed = {}, {}
    for i = 1, #Config.Radial.items do
        local item = Config.Radial.items[i]
        if item.slot then
            local id = tostring(item.id)
            if extra[id] then
                list[#list + 1] = extra[id]
                placed[id] = true
            end
        else
            list[#list + 1] = item
        end
    end
    for i = 1, #extraOrder do
        local id = extraOrder[i]
        if not placed[id] then list[#list + 1] = extra[id] end
    end
    return filter(list)
end

-- ---------------------------------------------------------------------------
-- Display
-- ---------------------------------------------------------------------------

local function show(list, name, sub, option)
    current, title = list, name

    local props = {}
    for i = 1, #list do
        local item = list[i]
        props[i] = {
            label = item.label,
            icon = item.icon,
            description = item.description,
            menu = item.submenu ~= nil,
        }
    end

    surfaceId = Hud.surfaceOpen('radial', {
        items = props,
        sub = sub and true or false,
        option = option or false,
        title = name,
    })
end

local function close()
    if not isOpen then return end

    isOpen = false
    current, title, surfaceId = nil, nil, nil
    history = {}

    Hud.surfaceClose('radial')
    Hud.focus('radial', false)
end

local function run(item)
    local action = item.action
    -- stg-radialmenu called action(parent, self); scripts written for it expect that.
    if action then
        local ok, err = pcall(action, nil, item)
        if not ok then print(('[te_hud] radial menu, %s: %s'):format(tostring(item.id), err)) end
    elseif item.event then
        TriggerEvent(item.event, item.args)
    elseif item.serverEvent then
        TriggerServerEvent(item.serverEvent, item.args)
    elseif item.command then
        ExecuteCommand(item.command)
    end
end

local function open()
    if isOpen then return close() end
    if not Hud.loaded or IsPauseMenuActive() or Hud.hasFocus() or IsNuiFocused() then return end

    local list = rootList()
    if #list == 0 then return end

    isOpen = true
    history = {}
    show(list, TE.locale('radial_title'), false)

    Hud.focus('radial', true, true, Config.Radial.canWalk)
    SetCursorLocation(0.5, 0.5)

    CreateThread(function()
        local playerId = PlayerId()
        while isOpen do
            DisablePlayerFiring(playerId, true)
            DisableControlAction(0, 1, true)    -- camera left/right
            DisableControlAction(0, 2, true)    -- camera up/down
            DisableControlAction(0, 142, true)  -- melee
            DisableControlAction(2, 199, true)  -- pause menu (P)
            DisableControlAction(2, 200, true)  -- pause menu (ESC)
            Wait(0)
        end
    end)
end

local function click(index)
    local item = current and current[index + 1]
    if not item then return end

    if item.submenu then
        history[#history + 1] = { list = current, title = title, option = index }
        show(filter(item.submenu), item.label, true)
        return
    end

    if not item.keepOpen then close() end
    run(item)
end

local function back()
    local last = table.remove(history)
    if not last then return close() end
    show(last.list, last.title, #history > 0, last.option)
end

AddEventHandler('te_hud:surface', function(name, event, value, id)
    if name ~= 'radial' or not isOpen or id ~= surfaceId then return end

    if event == 'click' then
        if type(value) == 'number' then click(math.floor(value)) end
    elseif event == 'back' then
        back()
    elseif event == 'close' then
        -- The window is closed already (surfaces.lua, TERMINAL).
        surfaceId = nil
        close()
    end
end)

-- Key. One press opens, the next closes. The command name is no chat command for players (TE.keybind, never
-- translated); 'radialmenu' could still be taken by stg-radialmenu.
TE.keybind('teradial', { description = TE.locale('key_radial'), key = Config.Radial.key, press = open })

-- Death, logout, pause menu: close.
Hud.on('loaded', function(loaded)
    if not loaded then close() end
end)

-- ---------------------------------------------------------------------------
-- Entries of other resources
-- ---------------------------------------------------------------------------

--- One entry or a list. The same id replaces.
local function addItem(items)
    if type(items) ~= 'table' then return false end
    if items.id ~= nil then items = { items } end

    local owner = GetInvokingResource()
    for i = 1, #items do
        local item = items[i]
        if type(item) == 'table' and item.id ~= nil then
            local id = tostring(item.id)
            if not extra[id] then extraOrder[#extraOrder + 1] = id end
            extra[id], extraOwner[id] = item, owner
        end
    end

    -- Open in the main menu: show it right away.
    if isOpen and #history == 0 then show(rootList(), TE.locale('radial_title'), false) end
    return true
end

local function removeItem(id)
    id = id ~= nil and tostring(id) or nil
    if not id or not extra[id] then return false end

    extra[id], extraOwner[id] = nil, nil
    for i = #extraOrder, 1, -1 do
        if extraOrder[i] == id then table.remove(extraOrder, i) end
    end

    if isOpen and #history == 0 then
        local list = rootList()
        if #list == 0 then close() else show(list, TE.locale('radial_title'), false) end
    end
    return true
end

exports('AddRadialItem', addItem)
exports('RemoveRadialItem', removeItem)
exports('CloseRadial', close)
exports('IsRadialOpen', function() return isOpen end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then return close() end

    for id, owner in pairs(extraOwner) do
        if owner == resource then removeItem(id) end
    end
end)
