-- Creator. Collects the details of a new object and sends them to the server at the end. The draft stays until
-- the house is created or everything is reset: it is stored on the agent's computer with every change and so
-- survives a closed window as well as a restart of the resource or the game.
--
-- It is operated through one large window (html/public/js/creator.js) with everything at a glance: basic
-- data, location at the house, interior. Whoever wants to set a spot in the world clicks it - the window shrinks
-- to a bar, the mouse belongs to the game again, you walk there and confirm with Enter. Then the window is back.
-- The points to set in the interior are dropped entirely when the interior is a flat from the config or a shell
-- from the list.

local DRAFT_KEY = 'te_housing:creator:draft'

--- The stored draft, or an empty one.
local function recall()
    local raw = GetResourceKvpString(DRAFT_KEY)
    if not raw or raw == '' then return {} end

    local ok, saved = pcall(json.decode, raw)

    return (ok and type(saved) == 'table') and saved or {}
end

local draft = recall()

--- Stores the draft. An empty one clears the entry.
local function remember()
    if next(draft) == nil then return DeleteResourceKvp(DRAFT_KEY) end

    SetResourceKvp(DRAFT_KEY, json.encode(draft))
end

local openCreator

local L = Lang.creator

local RISKS = {
    { value = 'low',    label = L.risk_low },
    { value = 'medium', label = L.risk_medium },
    { value = 'high',   label = L.risk_high },
}

local function here(withHeading)
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)

    local point = { x = coords.x, y = coords.y, z = coords.z }
    if withHeading then point.h = GetEntityHeading(ped) end

    return point
end

--- What the chosen interior is called in the list.
local function interiorLabel()
    if not draft.interior_id then return nil end

    local shell = Config.Shells.find(draft.interior_id)
    if draft.auto_shell and shell then return shell.label end

    return draft.interior_id
end

--- Does this interior need points from the agent? A shell from the list does not.
local function needsPoints()
    return draft.interior_id ~= nil and not draft.auto_shell
end

--- What is still missing for creating, as a list of names.
local function open_items()
    local missing = {}

    if not draft.house_id then missing[#missing + 1] = L.house_id end
    if not draft.risk then missing[#missing + 1] = L.risk end
    if not draft.image then missing[#missing + 1] = L.image end
    if not draft.enter then missing[#missing + 1] = L.enter end
    if not draft.interior_id then missing[#missing + 1] = L.interior end

    if needsPoints() then
        if not draft.door then missing[#missing + 1] = L.door end
        if not draft.wardrobe then missing[#missing + 1] = L.wardrobe end
        if not draft.menu then missing[#missing + 1] = L.house_menu end
        if draft.is_shell and not draft.shell_spawn then missing[#missing + 1] = L.shell_spawn end
    end

    return missing
end

local function summary()
    local set = {}

    if draft.house_id then set[#set + 1] = ('%s %s'):format(L.house_id, draft.house_id) end
    if draft.interior_id then set[#set + 1] = interiorLabel() end
    if draft.enter then set[#set + 1] = L.enter end
    if draft.plot then set[#set + 1] = L.plot_count:format(#draft.plot) end

    return set
end

--- Takes over the points of a flat from Config.Interiors. false if it is not there.
local function loadInterior(id)
    local cfg = Config.Interiors[id]
    if not cfg then return false end

    draft.door     = { x = cfg.door.x, y = cfg.door.y, z = cfg.door.z, h = cfg.door.w }
    draft.wardrobe = { x = cfg.wardrobe.x, y = cfg.wardrobe.y, z = cfg.wardrobe.z }
    draft.menu     = { x = cfg.menu.x, y = cfg.menu.y, z = cfg.menu.z }
    draft.robbery  = {}
    draft.damage   = {}

    -- The power meter is optional, the config does not have it for every interior.
    -- There is no fixed plant: what the residents put up is looked after.
    draft.plant = nil
    draft.power = cfg.power and { x = cfg.power.x, y = cfg.power.y, z = cfg.power.z } or nil

    for _, point in ipairs(cfg.robbery or {}) do
        draft.robbery[#draft.robbery + 1] = { x = point.x, y = point.y, z = point.z }
    end

    for _, point in ipairs(cfg.damage or {}) do
        draft.damage[#draft.damage + 1] = { x = point.x, y = point.y, z = point.z }
    end

    return true
end

--- Forgets what belonged to the previous interior.
local function clearInterior()
    draft.interior_id, draft.auto_shell, draft.is_shell, draft.custom = nil, nil, nil, nil
    draft.shell_spawn, draft.shell_rot = nil, nil
    draft.door, draft.wardrobe, draft.menu, draft.power = nil, nil, nil, nil
    draft.robbery, draft.damage = {}, {}
end

local opened = false

-- Is setting a spot running right now? Every new round counts up so an old loop ends.
local capture = 0

local send = SendToNui

--- The draft as the window shows it. Every path that changes something passes here - which is why the draft
--- is also stored at this point.
local function view()
    remember()

    local rot = draft.shell_rot

    return {
        houseId  = draft.house_id,
        risk     = draft.risk,
        image    = draft.image,
        enter    = draft.enter ~= nil,
        garage   = draft.garage ~= nil,
        plot     = draft.plot and #draft.plot or 0,
        interior = draft.interior_id and {
            id = draft.interior_id, label = interiorLabel(),
            auto = draft.auto_shell == true, custom = draft.custom == true, shell = draft.is_shell == true,
        } or nil,
        needsPoints = needsPoints(),
        points = {
            door = draft.door ~= nil, wardrobe = draft.wardrobe ~= nil, menu = draft.menu ~= nil,
            shell_spawn = draft.shell_spawn ~= nil, power = draft.power ~= nil,
            shellRot = rot and ('%.0f, %.0f, %.0f'):format(rot.x, rot.y, rot.z) or '0, 0, 0',
            robbery = #(draft.robbery or {}), damage = #(draft.damage or {}),
        },
        missing = open_items(),
    }
end

local function refresh()
    if opened then send('creator:state', view()) end
end

local function focus(on)
    if on then return TakeNuiFocus(false) end

    DropNuiFocus()
    SetNuiFocusKeepInput(false)
end

local function shut()
    if not opened then return end

    opened = false
    capture = capture + 1

    send('creator:close')
    focus(false)
    IsMenuOpen = false
end

OnNuiTimeout(shut)

local function show()
    IsMenuOpen = true
    opened = true

    local flats = {}
    for id in pairs(Config.Interiors) do flats[#flats + 1] = id end
    table.sort(flats)

    local empty, furnished = {}, {}

    for _, shell in ipairs(Config.Shells.usable()) do
        local list = shell.furnished and furnished or empty
        list[#list + 1] = { id = shell.id, label = shell.name or shell.label }
    end

    local data = view()
    data.lists = { empty = empty, furnished = furnished, flats = flats }
    data.risks = RISKS

    send('creator:open', data)
    focus(true)
end

openCreator = show

-- The spots that can be set in the world: name in the draft, text of the bar, whether the heading belongs to
-- it, and whether it is a list that grows with every Enter.
local SPOTS = {
    enter       = { label = L.enter, heading = true },
    garage      = { label = L.garage, heading = true },
    door        = { label = L.door, heading = true },
    wardrobe    = { label = L.wardrobe },
    menu        = { label = L.house_menu },
    shell_spawn = { label = L.shell_spawn },
    power       = { label = L.power },
    robbery     = { label = L.robbery_one, list = true },
    damage      = { label = L.damage_one, list = true },
}

--- The window becomes the bar, the player walks to the spot. Enter sets it, Backspace cancels or ends a list.
local function startCapture(field)
    local spot = SPOTS[field]
    if not spot or not opened then return end

    capture = capture + 1
    local run = capture

    focus(false)
    send('creator:mini', { label = spot.label, list = spot.list == true,
        count = spot.list and #(draft[field] or {}) or nil })

    CreateThread(function()
        -- The click that led here should not land as a punch right away.
        Wait(200)

        while capture == run and opened do
            -- Enter and Backspace belong to the creator for the duration.
            DisableControlAction(0, 191, true)
            DisableControlAction(0, 201, true)
            DisableControlAction(0, 177, true)
            DisableControlAction(0, 200, true)

            if IsDisabledControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then
                if spot.list then
                    draft[field] = draft[field] or {}
                    draft[field][#draft[field] + 1] = here(false)
                    send('creator:mini', { label = spot.label, list = true, count = #draft[field] })
                else
                    draft[field] = here(spot.heading == true)
                    break
                end
            elseif IsDisabledControlJustPressed(0, 177) or IsDisabledControlJustPressed(0, 200) then
                break
            end

            Wait(0)
        end

        if capture ~= run or not opened then return end

        capture = capture + 1
        send('creator:state', view())
        send('creator:full')
        focus(true)
    end)
end

local function submit()
    local missing = open_items()

    if #missing > 0 then
        return Notify({ description = L.still_open:format(table.concat(missing, ', ')), type = 'error' })
    end

    TriggerServerEvent('te_housing:creator:create', draft)

    draft = {}
    remember()
    shut()
end

-- ------------------------------------------------------------- UI

local function on(name, handler)
    RegisterNUICallback('creator/' .. name, function(data, cb)
        cb({})
        if opened then handler(data or {}) end
    end)
end

on('close', shut)
on('submit', submit)
on('capture', function(data) startCapture(data.field) end)

on('reset', function()
    draft = {}
    Notify({ description = L.reset_done, type = 'info' })
    refresh()
end)

-- House number, risk, image and the rotation of an own shell.
on('field', function(data)
    local value = type(data.value) == 'string' and data.value or ''

    if data.name == 'house_id' then
        if value == '' then
            draft.house_id = nil
        elseif value:match('^[1-9]%d*$') and #value <= 9 then
            draft.house_id = tonumber(value)
        elseif data.final then
            -- Reported only once the field is left, not on every key press.
            Notify({ description = L.need_id, type = 'error' })
        end
    elseif data.name == 'image' then
        draft.image = value ~= '' and value or nil
    elseif data.name == 'risk' then
        for _, risk in ipairs(RISKS) do
            if risk.value == value then draft.risk = value end
        end
    elseif data.name == 'shell_rot' then
        local x, y, z = value:match('([^,]+)%s*,%s*([^,]+)%s*,%s*([^,]+)')

        if x and tonumber(x) and tonumber(y) and tonumber(z) then
            draft.shell_rot = { x = tonumber(x) + 0.0, y = tonumber(y) + 0.0, z = tonumber(z) + 0.0 }
        elseif data.final then
            Notify({ description = L.need_number, type = 'error' })
        end
    end

    refresh()
end)

-- kind: 'shell' (from the list), 'flat' (flat from the config), 'customFlat' or 'customShell' (own name, the
-- agent sets the points themselves).
on('interior', function(data)
    local id = type(data.id) == 'string' and data.id:gsub('^%s+', ''):gsub('%s+$', '') or ''
    if id == '' then return end

    if data.kind == 'shell' then
        if not Config.Shells.available(Config.Shells.find(id)) then return end
        clearInterior()
        draft.interior_id, draft.auto_shell = id, true
    elseif data.kind == 'flat' then
        clearInterior()
        draft.interior_id = id
        if not loadInterior(id) then draft.custom = true end
    elseif data.kind == 'customFlat' then
        clearInterior()
        draft.interior_id, draft.custom = id, true
        -- If the name is in the config after all, the points come from there.
        if loadInterior(id) then draft.custom = nil end
    elseif data.kind == 'customShell' then
        clearInterior()
        draft.interior_id, draft.custom, draft.is_shell = id, true, true
    end

    refresh()
end)

-- Take something away again: garage, power meter, plot or the last point of a list.
on('remove', function(data)
    local field = data.field

    if field == 'garage' or field == 'power' or field == 'plot' then
        draft[field] = nil
    elseif (field == 'robbery' or field == 'damage') and draft[field] and #draft[field] > 0 then
        table.remove(draft[field])
    end

    refresh()
end)

-- Walk the chosen shell and set its exit, the loot spots, the power meter and the defect spots on the way. That
-- counts for the shell, not for this one house; afterwards this window is back.
on('walk', function()
    if not draft.auto_shell or not Config.Shells.find(draft.interior_id) then return end

    local id = draft.interior_id

    opened = false
    send('creator:close')
    focus(false)
    IsMenuOpen = false

    CreateThread(function()
        WalkShell(id, function() show() end)
    end)
end)

-- The plot is walked, not set at one spot: its own tool opens for that, and afterwards this window is back.
on('plot', function()
    if not draft.enter then
        return Notify({ description = L.plot_needs_enter, type = 'error' })
    end

    opened = false
    send('creator:close')
    focus(false)

    PlotEditor.Open({
        title   = Lang.plot.title_new,
        points  = draft.plot,
        anchor  = draft.enter,
        onSave  = function(points) draft.plot = points end,
        onClear = function() draft.plot = nil end,
        onClose = function() show() end,
    })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == RES and opened then SetNuiFocus(false, false) end
end)

TE.command('createhouse', { legacy = Config.Commands.create }, function()
    if IsMenuOpen or IsUIOpen then
        return Notify({ description = Lang.common.busy_menu, type = 'error' })
    end

    -- The permission lies with the server. Without this question the menu would be open to everyone and would
    -- only be refused on submit.
    CreateThread(function()
        if not TE.callback.await('creator:may') then
            return Notify({ description = Lang.common.no_permission, type = 'error' })
        end

        local saved = summary()
        if #saved > 0 then
            Notify({ description = Lang.creator.saved:format(table.concat(saved, ', ')), type = 'info' })
        end

        openCreator()
    end)
end)
