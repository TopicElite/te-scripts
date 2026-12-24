local cfg = Config.Halls

local MODES = {
    { key = 'slots', label = L('tool_mode_slots'), list = 'slots' },
    { key = 'entry', label = L('tool_mode_entry') },
    { key = 'drive', label = L('tool_mode_drive'), list = 'drives' },
    { key = 'gate',  label = L('tool_mode_gate'), list = 'gates' },
    { key = 'exit',  label = L('tool_mode_exit') },
    { key = 'lift',  label = L('tool_mode_lift') },
    { key = 'terminal', label = L('tool_mode_terminal') },
}

local KEY_SET, KEY_REMOVE, KEY_MODE, KEY_SAVE, KEY_CANCEL = 38, 73, 47, 191, 194
local KEY_SHELL_PREV, KEY_SHELL_NEXT, KEY_TINT_NEXT, KEY_TINT_PREV = 174, 175, 172, 173
local KEY_FLOOR_UP, KEY_FLOOR_DOWN = 10, 11
local KEY_NAME = 74

local active = nil
local naming = nil

local function copyPoint(p)
    return p and { x = p.x, y = p.y, z = p.z, w = p.w or 0.0, label = p.label } or nil
end

local function drawText3D(x, y, z, text)
    SetDrawOrigin(x, y, z, 0)
    SetTextScale(0.0, 0.32)
    SetTextFont(4)
    SetTextCentre(true)
    SetTextOutline()
    SetTextColour(255, 255, 255, 230)
    BeginTextCommandDisplayText('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayText(0.0, 0.0)
    ClearDrawOrigin()
end

local function currentPosition()
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    local ent = veh ~= 0 and veh or ped
    local c = GetEntityCoords(ent)
    local z = c.z
    if veh == 0 then z = z - 0.98 + 0.5 end
    return { x = c.x, y = c.y, z = z, w = GetEntityHeading(ent) }
end

local function helpText()
    local mode = MODES[active.mode]
    local data = active.data
    local lines = {
        L('tool_help_mode', mode.label),
        L('tool_help_counts', #data.slots, #data.drives, #data.gates),
        mode.list and L('tool_help_add') or L('tool_help_set'),
        mode.list and L('tool_help_remove_last') or L('tool_help_remove_point'),
        L('tool_help_next_mode'),
    }
    if mode.key == 'drive' and #data.drives > 0 then
        lines[#lines + 1] = L('tool_help_name_drive')
    end
    local style = active.style
    if style then
        lines[#lines + 1] = L('tool_help_shell', style.shells[style.shell].label)
        lines[#lines + 1] = L('tool_help_tint', style.tints[style.tint].label)
    end
    if active.floors > 1 then
        lines[#lines + 1] = L('tool_help_floor', active.floor, active.floors)
    end
    lines[#lines + 1] = L('tool_help_save')
    lines[#lines + 1] = L('tool_help_cancel')
    return table.concat(lines, '  \n')
end

local function applyPreview()
    local style = active.style
    local look = style and { shell = style.shells[style.shell].key, tint = style.tints[style.tint].key } or nil
    HallApplyIpl(active.ipl, active.floor, look)
end

local function cycle(i, n, step)
    return (i - 1 + step) % n + 1
end

local function leaveTool(save)
    if not active then return end
    local hallKey, data = active.hall, active.data
    active = nil
    GarageHideText('hall')

    local function out()
        TE.callback.trigger('te_garage:hall:toolLeave', function(res)
            DoScreenFadeOut(300)
            while not IsScreenFadedOut() do Wait(0) end
            local back = res and res.back
            if back then SetEntityCoords(PlayerPedId(), back.x, back.y, back.z, false, false, false, false) end
            DoScreenFadeIn(300)
        end)
    end

    if not save then return out() end

    TE.callback.trigger('te_garage:hall:toolSave', function(res)
        TriggerEvent('te_garage:notify', res and res.ok and 'hall_tool_saved' or (res and res.reason or 'db_error'),
            res and res.ok and 'success' or 'error')
        out()
    end, hallKey, data)
end

local function toolLoop()
    CreateThread(function()
        while active do
            local data = active.data
            local mode = MODES[active.mode]

            for i, s in ipairs(data.slots) do
                DrawMarker(27, s.x, s.y, s.z - 0.45, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 3.0, 3.0, 1.0,
                    255, 255, 255, 90, false, false, 2, false, nil, nil, false)
                local fx, fy = s.x + math.sin(-math.rad(s.w or 0.0)) * 2.0, s.y + math.cos(-math.rad(s.w or 0.0)) * 2.0
                DrawLine(s.x, s.y, s.z + 0.1, fx, fy, s.z + 0.1, 255, 255, 255, 200)
                drawText3D(s.x, s.y, s.z + 0.6, ('P%02d'):format(i))
            end

            for _, m in ipairs(MODES) do
                if m.list ~= 'slots' then
                    local points = m.list and data[m.list] or { data[m.key] }
                    for i, p in ipairs(points) do
                        DrawMarker(1, p.x, p.y, p.z - 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 0.6,
                            80, 200, 120, 120, false, false, 2, false, nil, nil, false)
                        local text = m.list and ('%s %d'):format(m.label, i) or m.label
                        if p.label then text = ('%s: %s'):format(text, p.label) end
                        drawText3D(p.x, p.y, p.z + 0.4, text)
                    end
                end
            end

            local mine = GarageShowText('hall', helpText())

            DisableControlAction(0, KEY_REMOVE, true)
            DisableControlAction(0, KEY_MODE, true)
            DisableControlAction(0, KEY_NAME, true)
            for _, k in ipairs({ KEY_SHELL_PREV, KEY_SHELL_NEXT, KEY_TINT_NEXT, KEY_TINT_PREV, KEY_FLOOR_UP, KEY_FLOOR_DOWN }) do
                DisableControlAction(0, k, true)
            end

            local style = active.style
            if style and IsDisabledControlJustReleased(0, KEY_SHELL_PREV) then
                style.shell = cycle(style.shell, #style.shells, -1)
                applyPreview()
            elseif style and IsDisabledControlJustReleased(0, KEY_SHELL_NEXT) then
                style.shell = cycle(style.shell, #style.shells, 1)
                applyPreview()
            elseif style and IsDisabledControlJustReleased(0, KEY_TINT_NEXT) then
                style.tint = cycle(style.tint, #style.tints, 1)
                applyPreview()
            elseif style and IsDisabledControlJustReleased(0, KEY_TINT_PREV) then
                style.tint = cycle(style.tint, #style.tints, -1)
                applyPreview()
            elseif active.floors > 1 and IsDisabledControlJustReleased(0, KEY_FLOOR_UP) then
                active.floor = cycle(active.floor, active.floors, 1)
                applyPreview()
            elseif active.floors > 1 and IsDisabledControlJustReleased(0, KEY_FLOOR_DOWN) then
                active.floor = cycle(active.floor, active.floors, -1)
                applyPreview()
            elseif mine and IsControlJustReleased(0, KEY_SET) then
                local pos = currentPosition()
                if mode.list then
                    data[mode.list][#data[mode.list] + 1] = pos
                else
                    data[mode.key] = pos
                end
            elseif IsDisabledControlJustReleased(0, KEY_REMOVE) then
                if mode.list then
                    data[mode.list][#data[mode.list]] = nil
                else
                    data[mode.key] = nil
                end
            elseif mode.key == 'drive' and not naming and IsDisabledControlJustReleased(0, KEY_NAME) then
                local pos = currentPosition()
                local best, bestDist
                for i, p in ipairs(data.drives) do
                    local d = #(vector3(pos.x, pos.y, pos.z) - vector3(p.x, p.y, p.z))
                    if not bestDist or d < bestDist then best, bestDist = i, d end
                end
                if best then
                    naming = best
                    GarageNui.open({ action = 'hallName', data = {
                        title = L('tool_name_drive_title'), sub = L('hall_drive_default', best),
                        fallback = L('hall_drive_default', best), value = data.drives[best].label or '',
                    } }, { onTimeout = function() naming = nil end })
                end
            elseif IsDisabledControlJustReleased(0, KEY_MODE) then
                active.mode = active.mode % #MODES + 1
            elseif IsControlJustReleased(0, KEY_SAVE) then
                leaveTool(true)
            elseif IsControlJustReleased(0, KEY_CANCEL) then
                leaveTool(false)
            end

            Wait(0)
        end
    end)
end

function HallToolStart(hallKey)
    if active or HallInside() or not HallCanTool() then return end

    TE.callback.trigger('te_garage:hall:toolEnter', function(res)
        if not res or not res.ok then
            return TriggerEvent('te_garage:notify', res and res.reason or 'no_permission', 'error')
        end

        local layout = res.layout
        local data = {}
        for _, m in ipairs(MODES) do
            if m.list then
                data[m.list] = {}
                local src = layout[m.list] or (layout[m.key] and { layout[m.key] }) or {}
                for _, p in ipairs(src) do data[m.list][#data[m.list] + 1] = copyPoint(p) end
            else
                data[m.key] = copyPoint(layout[m.key])
            end
        end

        DoScreenFadeOut(300)
        while not IsScreenFadedOut() do Wait(0) end
        local entry = layout.entry
        RequestCollisionAtCoord(entry.x, entry.y, entry.z)
        local ped = PlayerPedId()
        FreezeEntityPosition(ped, true)
        SetEntityCoords(ped, entry.x, entry.y, entry.z, false, false, false, false)
        HallApplyIpl(layout.ipl, 1, nil)
        local deadline = GetGameTimer() + 5000
        while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < deadline do Wait(50) end
        Wait(300)
        FreezeEntityPosition(ped, false)
        DoScreenFadeIn(300)

        local def = cfg.types[hallKey] or {}
        local style = def.style and #def.style.shells > 0 and #def.style.tints > 0
            and { shells = def.style.shells, tints = def.style.tints, shell = 1, tint = 1 } or nil
        active = { hall = hallKey, data = data, mode = 1, ipl = layout.ipl, floor = 1, floors = layout.floors or 1, style = style }
        toolLoop()
    end, hallKey)
end

RegisterNUICallback('hallNameSave', function(body, cb)
    cb({})
    local index = naming
    naming = nil
    GarageNui.close()
    if not active or not index or not active.data.drives[index] or type(body) ~= 'table' or body.name == nil then return end
    local name = tostring(body.name):sub(1, 32)
    active.data.drives[index].label = name ~= '' and name or nil
end)

local picking = false

function HallToolOpenPicker()
    if picking or active or HallInside() or not HallCanTool() then return end
    local list = {}
    for key, def in pairs(cfg.types) do
        if type(def.use) == 'table' and next(def.use) then
            local uses = {}
            if def.use.public then uses[#uses + 1] = L('tool_use_public') end
            if def.use.job then uses[#uses + 1] = L('tool_use_job') end
            if def.use.house then uses[#uses + 1] = L('tool_use_house') end
            list[#list + 1] = {
                key = key, label = def.label, floors = def.floors or 1, slots = HallLayoutSlots(key),
                use = table.concat(uses, ', '),
            }
        end
    end
    table.sort(list, function(a, b) return a.label < b.label end)
    picking = true
    GarageNui.open({ action = 'hallToolPick', data = list }, { onTimeout = function() picking = false end })
end

RegisterNUICallback('hallToolPick', function(body, cb)
    cb({})
    if not picking then return end
    picking = false
    GarageNui.close()
    local key = body and body.key
    if key and cfg.types[key] then HallToolStart(key) end
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if picking or naming then
        picking, naming = false, nil
        GarageNui.close()
    end
    if not active then return end
    active = nil
    GarageHideText('hall')
end)
