local cfg = Config.Halls

local layouts = {}
local canTool = false
local current = nil
local displays = {}
local displayPlates = {}
local driving = {}
local busy = false
local busySince = 0
local seatWanted = nil
local planOpen = false
local liftOpen = false
local invites = {}
local previewing = false

local function v3(p) return vector3(p.x, p.y, p.z) end

local function mayStart()
    if current then
        TriggerEvent('te_garage:notify', 'hall_inside', 'error')
        return false
    end
    if busy and GetGameTimer() - busySince < 20000 then
        TriggerEvent('te_garage:notify', 'hall_busy', 'info')
        return false
    end
    busy = false
    return true
end

local function notify(reason, kind)
    TriggerEvent('te_garage:notify', reason, kind or 'error')
end

local function fadeOut(ms)
    if IsScreenFadedOut() then return end
    DoScreenFadeOut(ms or cfg.fadeMs or 400)
    local deadline = GetGameTimer() + 3000 + (ms or 0)
    while not IsScreenFadedOut() and GetGameTimer() < deadline do Wait(0) end
end

local function fadeIn(ms)
    DoScreenFadeIn(ms or cfg.fadeMs or 400)
end

local function doorSound(kind)
    local s = cfg.sounds and cfg.sounds[kind]
    if not (s and s.name and s.set) then return end
    local ped = PlayerPedId()
    local at = GetOffsetFromEntityInWorldCoords(ped, 0.0, cfg.soundDistance or 12.0, 0.0)
    PlaySoundFromCoord(-1, s.name, at.x, at.y, at.z, s.set, false, 0, false)
end

local function pathClear(veh, distance)
    local lo, hi = GetModelDimensions(GetEntityModel(veh))
    local from = GetOffsetFromEntityInWorldCoords(veh, 0.0, hi.y + 0.2, 0.3)
    local to = GetOffsetFromEntityInWorldCoords(veh, 0.0, hi.y + 0.2 + distance, 0.3)
    local radius = math.max(0.5, (hi.x - lo.x) / 2)
    local probe = StartShapeTestCapsule(from.x, from.y, from.z, to.x, to.y, to.z, radius, 1 + 2 + 16, veh, 7)
    local state, hit = 1, 0
    local deadline = GetGameTimer() + 500
    while state == 1 and GetGameTimer() < deadline do
        state, hit = GetShapeTestResult(probe)
        if state == 1 then Wait(0) end
    end
    return state == 2 and hit == 0
end

local function rollAway(veh)
    local ped = PlayerPedId()
    if veh == 0 or not DoesEntityExist(veh) or GetPedInVehicleSeat(veh, -1) ~= ped then return end
    SetVehicleEngineOn(veh, true, true, false)
    CreateThread(function()
        local untilAt = GetGameTimer() + (cfg.driveFadeMs or 1400)
        SetVehicleHandbrake(veh, true)
        while DoesEntityExist(veh) and GetGameTimer() < untilAt do
            DisableControlAction(0, 71, true)
            DisableControlAction(0, 72, true)
            SetVehicleCurrentRpm(veh, 0.55)
            Wait(0)
        end
        if DoesEntityExist(veh) then SetVehicleHandbrake(veh, false) end
    end)
end

local function arrive(veh, running, started)
    local ped = PlayerPedId()
    local live = veh and running and cfg.keepEngine ~= false
    if veh then
        local deadline = GetGameTimer() + 4000
        while DoesEntityExist(veh) and GetVehiclePedIsIn(ped, false) ~= veh and GetGameTimer() < deadline do
            Wait(50)
        end
        if not DoesEntityExist(veh) then veh, live = nil, false end
    end
    if live then
        SetVehicleEngineOn(veh, true, true, false)
        Wait(cfg.engineIdleMs or 700)
    end
    local rest = started + (cfg.driveHoldMs or 3200) - GetGameTimer()
    if rest > 0 then Wait(rest) end
    doorSound('close')
    Wait(cfg.closeLeadMs or 900)
    if live and (cfg.rollSpeed or 0) > 0 and GetVehiclePedIsIn(ped, false) == veh
        and pathClear(veh, cfg.rollClear or 6.0) then
        SetVehicleForwardSpeed(veh, cfg.rollSpeed + 0.0)
    end
end



function HallMovePed(ped, x, y, z, w)
    local target = vector4(x, y, z, w or GetEntityHeading(ped))
    local moved = false
    CreateThread(function()
        Teleport(ped, target)
        moved = true
    end)
    local deadline = GetGameTimer() + 1500
    while not moved and GetGameTimer() < deadline do Wait(0) end
    if not moved then
        SetEntityCoords(ped, x, y, z, false, false, false, false)
        SetEntityHeading(ped, target.w)
    end
end

local function teleport(p)
    local ped = PlayerPedId()
    RequestCollisionAtCoord(p.x, p.y, p.z)
    HallMovePed(ped, p.x, p.y, p.z, p.w)
    local deadline = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < deadline do
        RequestCollisionAtCoord(p.x, p.y, p.z)
        Wait(25)
    end
end

local function besideGarage(garage)
    local c = garage.coords
    local s = garage.spawn and garage.spawn[1]
    if not s then return vector4(c.x, c.y, c.z, 0.0) end
    local dir = vector3(s.x - c.x, s.y - c.y, 0.0)
    local len = #dir
    if len < 0.1 then return vector4(c.x, c.y, c.z, 0.0) end
    dir = dir / len
    return vector4(c.x + dir.x * 1.5, c.y + dir.y * 1.5, c.z, GetHeadingFromVector_2d(dir.x, dir.y))
end

function HallLayout(hallKey)
    return layouts[hallKey]
end

function HallCanTool()
    return canTool
end

function HallInside()
    return current ~= nil
end

function HallOf(garageId, garage)
    if not cfg.enabled or not garage or (garage.kind ~= 'public' and garage.kind ~= 'job') then return nil end
    local key = garage.hall or (cfg.assign and cfg.assign[garageId])
    return key and layouts[key] or nil
end

local OFFICE_GETTERS = {
    office  = 'GetImportCEOGarage1Object',
    office2 = 'GetImportCEOGarage2Object',
    office3 = 'GetImportCEOGarage3Object',
    office4 = 'GetImportCEOGarage4Object',
}

function HallApplyIpl(ipl, floor, style)
    if not ipl or GetResourceState('bob74_ipl') ~= 'started' then return end
    pcall(function()
        if ipl == 'eclipse' then
            local g = exports.bob74_ipl:GetDrugWarsGarageObject()
            g.Style.Set(style and g.Style[style.shell] or g.Style.immaculate, false)
            g.Tint.SetColor(tonumber(style and style.tint) or g.Tint.white, false)
            g.Numbering.Set(g.Numbering['level' .. tostring(floor)] or g.Numbering.level1, true)
        elseif OFFICE_GETTERS[ipl] then
            local bob = exports.bob74_ipl
            local g = bob[OFFICE_GETTERS[ipl]](bob)
            local part = g.Part.Garage1
            g.Part.Load(part)
            g.Style.Set(part, style and g.Style[style.shell] or g.Style.concrete, false)
            g.Lighting.Set(part, g.Lighting['style' .. tostring(tonumber(style and style.tint) or 1)], false)
            local level = g.Numbering['Level' .. tostring(floor)] or g.Numbering.Level1
            g.Numbering.Set(part, level.style1, true)
        end
    end)
end

local function applyInterior(layout, floor, style)
    HallApplyIpl(layout.ipl, floor, style)

    local entry = layout.entry
    if entry then
        local interior = GetInteriorAtCoords(entry.x, entry.y, entry.z)
        if interior ~= 0 then
            PinInteriorInMemory(interior)
            local deadline = GetGameTimer() + 3000
            while not IsInteriorReady(interior) and GetGameTimer() < deadline do Wait(25) end
        end
    end
end

local function loadModel(hash)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then return false end
    RequestModel(hash)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(hash) and GetGameTimer() < deadline do Wait(10) end
    return HasModelLoaded(hash)
end

local function removeDisplay(slot)
    local veh = displays[slot]
    displays[slot] = nil
    if not veh then return end
    displayPlates[veh] = nil
    if DoesEntityExist(veh) then DeleteEntity(veh) end
end

local function clearDisplays()
    for slot in pairs(displays) do removeDisplay(slot) end
    displays = {}
end

local fitChecked = {}
local fitShift = {}

local function boundTest(veh, pos)
    SetEntityCoordsNoOffset(veh, pos.x, pos.y, pos.z + (cfg.fitLift or 0.3), false, false, false)
    local probe = StartShapeTestBound(veh, 1 + 16, 7)
    local state, hit, at = 1, false, nil
    local deadline = GetGameTimer() + 500
    while state == 1 and GetGameTimer() < deadline do
        state, hit, at = GetShapeTestResult(probe)
        if state == 1 then Wait(0) end
    end
    if state ~= 2 then return 'unknown' end
    return (hit == true or hit == 1) and 'hit' or 'free', at
end

local function shiftDisplay(veh, base, fwd, shift)
    local p = base + fwd * shift
    SetEntityCoordsNoOffset(veh, p.x, p.y, base.z, false, false, false)
end

local function fitsHere(veh)
    local c = GetEntityCoords(veh)
    local lo, hi = GetModelDimensions(GetEntityModel(veh))
    local size = hi - lo
    local fwd = GetEntityForwardVector(veh)
    local result, at = boundTest(veh, c)
    local shift = 0.0
    if result == 'hit' and at and DoesEntityExist(veh) then
        local rel = GetOffsetFromEntityGivenWorldCoords(veh, at.x, at.y, at.z)
        local dir = rel.y > 0.0 and -1.0 or 1.0
        local step, max = cfg.fitStep or 0.25, cfg.fitShift or 1.0
        local d = step
        while d <= max + 0.001 and DoesEntityExist(veh) do
            local r = boundTest(veh, c + fwd * (dir * d))
            if r == 'free' then
                result, shift = 'free', dir * d
                break
            end
            if r ~= 'hit' then break end
            d = d + step
        end
    end
    if DoesEntityExist(veh) then shiftDisplay(veh, c, fwd, shift) end
    return result, size, at, shift
end

local function modelOfEntry(entry)
    local ok, props = pcall(json.decode, entry.vehicle or '')
    local model = ok and type(props) == 'table' and props.model or nil
    if type(model) == 'string' then model = joaat(model) end
    return model
end

function HallTooBig(model)
    local max = cfg.maxVehicle
    if not max or not model or not IsModelInCdimage(model) then return false end
    local lo, hi = GetModelDimensions(model)
    local size = hi - lo
    return size.y > max.length or size.x > max.width or size.z > max.height
end

local refreshGen = 0

local function paintOf(veh)
    local c1, c2 = GetVehicleColours(veh)
    local out = ('%s/%s'):format(c1, c2)
    if GetIsVehiclePrimaryColourCustom(veh) then
        local r, g, b = GetVehicleCustomPrimaryColour(veh)
        out = out .. (' p%d,%d,%d'):format(r, g, b)
    end
    if GetIsVehicleSecondaryColourCustom(veh) then
        local r, g, b = GetVehicleCustomSecondaryColour(veh)
        out = out .. (' s%d,%d,%d'):format(r, g, b)
    end
    return out
end

local function wantedPaint(props)
    local function one(v) return type(v) == 'table' and ('rgb%s'):format(json.encode(v)) or tostring(v) end
    return ('%s/%s'):format(one(props.color1), one(props.color2))
end

local function watchPaint(veh, plate, props, what)
    CreateThread(function()
        local first = DoesEntityExist(veh) and paintOf(veh) or '-'
        Wait(2500)
        if not DoesEntityExist(veh) then return end
        GarageDbg(('Hall paint %s %s | target %s | immediately %s | after 2.5s %s'):format(
            what, plate, wantedPaint(props), first, paintOf(veh)))
    end)
end

local function spawnDisplay(entry, pos, gen)
    local ok, props = pcall(json.decode, entry.vehicle or '')
    if not ok or type(props) ~= 'table' then return 'props' end

    local model = props.model
    if type(model) == 'string' then model = joaat(model) end
    if not model then return 'no model' end
    if not loadModel(model) then
        return IsModelInCdimage(model) and ('model %s not loaded'):format(model) or ('model %s missing'):format(model)
    end
    if gen ~= refreshGen or not current then return 'outdated' end

    local veh = CreateVehicle(model, pos.x, pos.y, pos.z, pos.w or 0.0, false, false)
    SetModelAsNoLongerNeeded(model)
    if veh == 0 then return 'CreateVehicle 0' end

    SetEntityInvincible(veh, true)
    SetVehicleDoorsLocked(veh, 1)
    SetVehicleNeedsToBeHotwired(veh, false)
    SetVehicleEngineOn(veh, false, true, true)
    SetVehicleOnGroundProperly(veh)

    local visual = {}
    for k, v in pairs(props) do visual[k] = v end
    visual.plate = nil
    GarageApplyProps(veh, { props = visual, quiet = true })
    GarageApplyDamage(veh, props.damage)
    SetVehicleDirtLevel(veh, (tonumber(props.dirtLevel) or 0.0) + 0.0)
    SetVehicleNumberPlateText(veh, L('hall_preview_plate', entry.floor, entry.slot))
    displayPlates[veh] = entry.plate
    FreezeEntityPosition(veh, true)

    if gen ~= refreshGen or not current or displays[entry.slot] then
        displayPlates[veh] = nil
        DeleteEntity(veh)
        return displays[entry.slot] and 'slot taken twice' or 'outdated'
    end
    displays[entry.slot] = veh
    watchPaint(veh, entry.plate, props, 'display')
    return nil
end

local function refreshDisplays()
    refreshGen = refreshGen + 1
    local gen = refreshGen
    local sitting = GetVehiclePedIsIn(PlayerPedId(), false)
    local keepSlot, keepVeh, keepPlate
    for slot, veh in pairs(displays) do
        if veh == sitting then keepSlot, keepVeh = slot, veh end
    end
    if keepSlot then
        displays[keepSlot] = nil
        keepPlate = displayPlates[keepVeh]
    end

    clearDisplays()
    if not current then
        if keepVeh then
            displayPlates[keepVeh] = nil
            if DoesEntityExist(keepVeh) then DeleteEntity(keepVeh) end
        end
        return
    end

    local layout = current.layout
    local fits = {}
    local report = {}
    for _, entry in ipairs(current.slots) do
        local pos = entry.floor == current.floor and layout.slots[entry.slot]
        local m = modelOfEntry(entry)
        local tag = ('F%d S%02d %s [%s %s]'):format(entry.floor, entry.slot, entry.plate, tostring(m),
            m and GetDisplayNameFromVehicleModel(m) or '?')
        if not pos then
            report[#report + 1] = tag .. ': no slot in the layout'
        elseif keepVeh and entry.plate == keepPlate then
            displays[entry.slot] = keepVeh
            keepVeh = nil
            report[#report + 1] = tag .. ': ok (sitting in it)'
        else
            local why = spawnDisplay(entry, pos, gen)
            local veh = displays[entry.slot]
            report[#report + 1] = tag .. ': ' .. (why or ('ok @%.1f,%.1f'):format(pos.x, pos.y))
                .. (veh and (' is %s'):format(GetEntityModel(veh)) or '')
            local key = ('%s|%d|%d|%s'):format(entry.plate, entry.floor, entry.slot, current.hall)
            if veh and fitShift[key] then
                shiftDisplay(veh, GetEntityCoords(veh), GetEntityForwardVector(veh), fitShift[key])
            elseif veh and not fitChecked[key] and gen == refreshGen then
                fitChecked[key] = true
                local result, size, at, shift = fitsHere(veh)
                if result == 'free' and shift ~= 0.0 then fitShift[key] = shift end
                if current and current.mine then
                    fits[#fits + 1] = {
                        plate = entry.plate, floor = entry.floor, slot = entry.slot, result = result,
                        model = m and GetDisplayNameFromVehicleModel(m) or '?',
                        size = ('%.2f x %.2f x %.2f'):format(size.x, size.y, size.z),
                        at = at and ('%.1f,%.1f,%.1f'):format(at.x, at.y, at.z) or nil,
                        shift = shift,
                    }
                    if result == 'hit' and displays[entry.slot] == veh then
                        removeDisplay(entry.slot)
                    end
                end
            end
        end
    end
    if gen == refreshGen then
        GarageDbg(('Hall %s floor %d, layout %d slots, %d entries | %s'):format(
            current.hall, current.floor, #layout.slots, #current.slots, table.concat(report, ' | ')))
    end

    if keepVeh then
        displayPlates[keepVeh] = nil
        if DoesEntityExist(keepVeh) then DeleteEntity(keepVeh) end
    end

    if #fits > 0 and current and current.mine then
        TriggerServerEvent('te_garage:hall:fit', fits)
    end
end

local function occupied(slot)
    if not current then return true end
    for _, entry in ipairs(current.slots) do
        if entry.floor == current.floor and entry.slot == slot then return true end
    end
    return false
end

local POINT_MODEL = joaat('prop_cs_cardbox_01')
local markers = {}
local markerGen = 0

local function clearZones()
    markerGen = markerGen + 1
    for _, m in ipairs(markers) do
        if m.entity and DoesEntityExist(m.entity) then
            exports.te_bridge:removeTargetEntity(m.entity)
            DeleteEntity(m.entity)
        end
    end
    markers = {}
end

local function spawnMarkers(list, gen)
    RequestModel(POINT_MODEL)
    local deadline = GetGameTimer() + 5000
    while not HasModelLoaded(POINT_MODEL) and GetGameTimer() < deadline do Wait(10) end
    if gen ~= markerGen or not HasModelLoaded(POINT_MODEL) then return end
    local min, max = GetModelDimensions(POINT_MODEL)
    for _, m in ipairs(list) do
        local c = m.coords
        local obj = CreateObjectNoOffset(POINT_MODEL, c.x, c.y, c.z - (min.z + max.z) / 2, false, false, false)
        SetEntityAlpha(obj, 0, false)
        FreezeEntityPosition(obj, true)
        SetEntityInvincible(obj, true)
        SetEntityCollision(obj, true, true)
        m.entity = obj
        exports.te_bridge:addTargetEntity(obj, m.options)
    end
    SetModelAsNoLongerNeeded(POINT_MODEL)

    CreateThread(function()
        while gen == markerGen and current do
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            local pos = GetEntityCoords(ped)
            for _, m in ipairs(markers) do
                local c = m.coords
                if #(pos - c) < 15.0 then
                    DrawMarker(2, c.x, c.y, c.z, 0.0, 0.0, 0.0, 0.0, 180.0, 0.0,
                        0.2, 0.2, 0.2, 0, 182, 0, 160, false, true, 2, false, nil, nil, false)
                    if m.entity then
                        SetEntityNoCollisionEntity(m.entity, ped, true)
                        SetEntityNoCollisionEntity(ped, m.entity, true)
                        if veh ~= 0 then SetEntityNoCollisionEntity(veh, m.entity, true) end
                    end
                end
            end
            Wait(0)
        end
    end)
end

local function addPoint(list, point, options)
    if not point then return end
    local c = vector3(point.x, point.y, point.z + 0.5)
    for _, m in ipairs(list) do
        if #(m.coords - c) < 0.5 then
            for _, o in ipairs(options) do m.options[#m.options + 1] = o end
            return
        end
    end
    list[#list + 1] = { coords = c, options = options }
end

local leaveOnFoot, changeFloor, openPlan, openLift

local function createZones()
    clearZones()
    local layout = current.layout
    local list = {}

    local exit = layout.exit or layout.entry
    addPoint(list, exit, {
        {
            name = 'te_garage:hall:leave', label = L('target_hall_leave'), icon = 'fa-solid fa-door-open',
            distance = cfg.pointRadius or 1.5,
            canInteract = function() return not busy end,
            onSelect = function() leaveOnFoot(false) end,
        },
        {
            name = 'te_garage:hall:home', label = L('target_hall_home'), icon = 'fa-solid fa-house',
            distance = cfg.pointRadius or 1.5,
            canInteract = function() return not busy and current and current.home and current.mine end,
            onSelect = function() leaveOnFoot(true) end,
        },
    })

    local terminal = layout.terminal or exit
    if not current.showroom then
        addPoint(list, terminal, {
            {
                name = 'te_garage:hall:plan', label = L('target_hall_plan'), icon = 'fa-solid fa-sliders',
                distance = cfg.pointRadius or 1.5,
                canInteract = function() return not busy and current and current.mine end,
                onSelect = function() openPlan() end,
            },
        })
    end

    local lift = layout.lift or layout.terminal or exit
    if current.floors > 1 then
        addPoint(list, lift, {
            {
                name = 'te_garage:hall:lift', label = L('target_hall_lift'), icon = 'fa-solid fa-elevator',
                distance = cfg.pointRadius or 1.5,
                canInteract = function() return not busy and current ~= nil end,
                onSelect = function() openLift() end,
            },
        })
    end

    markers = list
    local gen = markerGen
    CreateThread(function() spawnMarkers(list, gen) end)
end

local function setCurrent(state, layout)
    current = {
        garageId = state.garageId, hall = state.hall, layout = layout,
        floors = state.floors or 1, mine = state.mine == true, owner = state.owner == true,
        shared = state.shared == true, style = state.style, home = state.home == true,
        houseId = state.houseId, deco = state.deco, floor = tonumber(state.floor) or 1, slots = state.slots or {},
        outside = state.outside, showroom = state.showroom == true,
    }
end

local function announce(entered)
    if entered and current then
        TriggerEvent('te_garage:hall:entered', {
            garageId = current.garageId, houseId = current.houseId, deco = current.deco,
            mine = current.owner, entry = current.layout.entry,
        })
    else
        TriggerEvent('te_garage:hall:left')
    end
end

local function closeHall()
    if liftOpen then
        liftOpen = false
        GarageNui.close({ action = 'hallLiftClose' })
    end
    if planOpen then
        planOpen = false
        previewing = false
        GarageNui.close({ action = 'hallPlanClose' })
    end
    local was = current ~= nil
    fitChecked = {}
    fitShift = {}
    clearDisplays()
    clearZones()
    current = nil
    driving = {}
    GarageHideText('hall')
    if was then announce(false) end
end

local function showroomLoop()
    local style = current and current.layout.style
    if not style or #style.shells == 0 or #style.tints == 0 then return end
    local look = { shell = 1, tint = 1 }
    local mine = current
    CreateThread(function()
        while current == mine do
            local text = L('text_showroom', style.shells[look.shell].label, style.tints[look.tint].label)
            GarageShowText('hall_peek', text)
            for _, k in ipairs({ 172, 173, 174, 175 }) do DisableControlAction(0, k, true) end
            local changed = true
            if IsDisabledControlJustReleased(0, 174) then
                look.shell = (look.shell - 2) % #style.shells + 1
            elseif IsDisabledControlJustReleased(0, 175) then
                look.shell = look.shell % #style.shells + 1
            elseif IsDisabledControlJustReleased(0, 172) then
                look.tint = look.tint % #style.tints + 1
            elseif IsDisabledControlJustReleased(0, 173) then
                look.tint = (look.tint - 2) % #style.tints + 1
            else
                changed = false
            end
            if changed then
                applyInterior(current.layout, current.floor,
                    { shell = style.shells[look.shell].key, tint = style.tints[look.tint].key })
            end
            Wait(0)
        end
        GarageHideText('hall_peek')
    end)
end

local function openHall(state, layout, at)
    fadeOut()
    teleport(at)
    setCurrent(state, layout)
    applyInterior(layout, current.floor, current.style)
    refreshDisplays()
    createZones()
    announce(true)
    if current.showroom then showroomLoop() end
end

RegisterNetEvent('te_garage:hall:state', function(state)
    if not current or type(state) ~= 'table' or state.garageId ~= current.garageId then return end
    current.slots = state.slots or {}
    local floorsChanged = state.floors and state.floors ~= current.floors
    current.floors = state.floors or current.floors
    if floorsChanged then createZones() end
    current.mine = state.mine == true
    current.owner = state.owner == true
    local styleChanged = json.encode(state.style or {}) ~= json.encode(current.style or {})
    current.style = state.style
    if styleChanged and not previewing then applyInterior(current.layout, current.floor, current.style) end
    refreshDisplays()
end)

function HallLayoutSlots(hallKey)
    local layout = layouts[hallKey]
    return layout and layout.slots and #layout.slots or 0
end

RegisterNetEvent('te_garage:hall:layouts', function(list)
    layouts = list or {}
    if current and layouts[current.hall] then current.layout = layouts[current.hall] end
end)

local function spawnPending(plate, slot)
    local p = promise.new()
    TE.callback.trigger('te_garage:hall:spawnPending', function(res) p:resolve(res) end,
        GarageKnownNativeType(plate))
    local res = Citizen.Await(p)
    if not res or not res.ok then
        notify(res and res.reason or 'spawn_failed')
        return nil
    end
    local veh = GarageHandleSpawn(res, slot)
    if veh then driving[res.netId] = (plate or ''):upper() end
    TriggerServerEvent('te_garage:hall:ready', res.netId)
    return veh
end

function HallEnter(garageId)
    if not mayStart() then return end
    busy = true
    busySince = GetGameTimer()
    TE.callback.trigger('te_garage:hall:enter', function(res)
        if not res or not res.ok then
            busy = false
            return notify(res and res.reason or 'hall_none')
        end
        openHall(res.state, res.layout, res.layout.entry)
        fadeIn()
        busy = false
    end, garageId)
end

local drivePick = nil

local function askDrive(garageId)
    TE.callback.trigger('te_garage:hall:drives', function(res)
        if not res or not res.ok then return notify(res and res.reason or 'hall_none') end
        local open = {}
        for _, f in ipairs(res.floors or {}) do
            if f.free > 0 then open[#open + 1] = f.floor end
        end
        if #open == 0 then return HallDriveIn(garageId, 0, 1) end
        if #(res.floors or {}) < 2 and #res.drives < 2 then return HallDriveIn(garageId, 0, open[1]) end
        drivePick = garageId
        GarageNui.open({ action = 'hallDrives', data = { hall = res.hall, floors = res.floors, drives = res.drives } }, {
            onTimeout = function() drivePick = nil end,
        })
    end, garageId)
end

RegisterNUICallback('hallDrivePick', function(body, cb)
    cb({})
    local garageId = drivePick
    drivePick = nil
    GarageNui.close()
    local index = tonumber(body and body.index)
    local floor = tonumber(body and body.floor)
    if garageId and index then HallDriveIn(garageId, index, floor or 1) end
end)

function HallDriveIn(garageId, drive, floor)
    if not mayStart() or drivePick then return end
    local ped = PlayerPedId()
    local veh = GetVehiclePedIsIn(ped, false)
    if veh == 0 or GetPedInVehicleSeat(veh, -1) ~= ped then return notify('not_in_vehicle') end
    if HallTooBig(GetEntityModel(veh)) then return notify('hall_too_big') end

    local waitReason = GarageParkBlocked(veh)
    if waitReason then return notify(waitReason, 'info') end

    if drive == nil then return askDrive(garageId) end

    busy = true
    busySince = GetGameTimer()
    local payload = GarageParkPayload(veh, garageId)
    payload.drive = drive > 0 and drive or nil
    payload.floor = floor or 1
    local running = GetIsVehicleEngineRunning(veh)
    local started = GetGameTimer()
    rollAway(veh)
    fadeOut(cfg.driveFadeMs)
    doorSound('open')

    TE.callback.trigger('te_garage:hall:driveIn', function(res)
        if not res or not res.ok then
            fadeIn()
            busy = false
            if not (res and res.notified) then notify(res and res.reason or 'hall_none') end
            return
        end

        if res.parkedOnly then
            fadeIn()
            busy = false
            return notify('hall_full_parked', 'info')
        end

        local arrival = res.arrival or res.layout.drive
        openHall(res.state, res.layout, arrival)
        arrive(spawnPending(res.plate, vector4(arrival.x, arrival.y, arrival.z, arrival.w)), running, started)
        fadeIn(cfg.driveFadeMs)
        busy = false
    end, payload)
end

local function slotNear(veh)
    if not current then return nil end
    local pos = GetEntityCoords(veh)
    local best, bestD
    for i, s in ipairs(current.layout.slots) do
        local d = #(pos - v3(s))
        if d <= (cfg.slotRadius or 2.5) and (not bestD or d < bestD) and not occupied(i) then
            best, bestD = i, d
        end
    end
    return best
end

local function takeSlot(slot)
    if busy or not current then return end
    local pos = current.layout.slots[slot]
    if not pos then return end
    local entry
    for _, e in ipairs(current.slots or {}) do
        if e.slot == slot and e.floor == current.floor then entry = e end
    end
    local shown = displays[slot]
    local shownAt = shown and DoesEntityExist(shown) and GetEntityCoords(shown) or nil
    busy = true
    busySince = GetGameTimer()
    fadeOut()

    TE.callback.trigger('te_garage:hall:take', function(res)
        if not res or not res.ok then
            removeDisplay(slot)
            refreshDisplays()
            fadeIn()
            busy = false
            return notify(res and res.reason or 'spawn_failed')
        end
        local seated = GetVehiclePedIsIn(PlayerPedId(), false)
        if seated ~= 0 and displays[slot] == seated then
            removeDisplay(slot)
        end
        local veh = GarageHandleSpawn(res, vector4(pos.x, pos.y, pos.z, pos.w))
        if veh then
            if shownAt and #(vector2(shownAt.x, shownAt.y) - vector2(pos.x, pos.y)) > 0.1
                and #(vector2(shownAt.x, shownAt.y) - vector2(pos.x, pos.y)) < 2.0
                and NetworkHasControlOfEntity(veh) then
                SetEntityCoordsNoOffset(veh, shownAt.x, shownAt.y, pos.z, false, false, false)
                SetEntityHeading(veh, pos.w or 0.0)
                SetVehicleOnGroundProperly(veh)
            end
            driving[res.netId] = (res.plate or ''):upper()
            local ok, props = pcall(json.decode, entry and entry.vehicle or '')
            watchPaint(veh, res.plate or '?', ok and type(props) == 'table' and props or {}, 'entered')
        end
        fadeIn()
        busy = false
    end, slot, nil)
end

local function parkInSlot(veh, slot)
    busy = true
    busySince = GetGameTimer()
    local deadline = GetGameTimer() + 8000
    while GarageParkBlocked(veh) and GetGameTimer() < deadline do Wait(250) end
    if not DoesEntityExist(veh) or not current then busy = false return end

    local payload = GarageParkPayload(veh, current.garageId)
    TE.callback.trigger('te_garage:hall:parkSlot', function(res)
        busy = false
        if res and res.ok then
            driving[payload.netId] = nil
            return notify('hall_parked', 'success')
        end
        if not (res and res.notified) then notify(res and res.reason or 'hall_slot_taken') end
    end, payload, slot)
end

local function driveOut(veh)
    local waitReason = GarageParkBlocked(veh)
    if waitReason then return notify(waitReason, 'info') end

    busy = true
    busySince = GetGameTimer()
    local payload = GarageParkPayload(veh, current.garageId)
    local running = GetIsVehicleEngineRunning(veh)
    local started = GetGameTimer()
    rollAway(veh)
    fadeOut(cfg.driveFadeMs)
    doorSound('open')

    TE.callback.trigger('te_garage:hall:driveOut', function(res)
        if not res or not res.ok then
            fadeIn()
            busy = false
            if not (res and res.notified) then notify(res and res.reason or 'hall_none') end
            return
        end

        local plate = payload.plate
        closeHall()
        local slot = vector4(res.slot.x, res.slot.y, res.slot.z, res.slot.w)
        teleport(slot)
        arrive(spawnPending(plate, slot), running, started)
        fadeIn(cfg.driveFadeMs)
        busy = false
    end, payload)
end

leaveOnFoot = function(toHouse)
    if busy or not current then return end
    busy = true
    busySince = GetGameTimer()
    local garage = GarageDef(current.garageId)
    fadeOut()
    TE.callback.trigger('te_garage:hall:leave', function(res)
        closeHall()
        if res and res.house then
            busy = false
            SetTimeout(4000, function() if IsScreenFadedOut() then fadeIn() end end)
            return
        end
        if garage then
            teleport(besideGarage(garage))
        elseif res and res.coords then
            teleport(vector4(res.coords.x, res.coords.y, res.coords.z, 0.0))
        end
        fadeIn()
        busy = false
    end, toHouse == true)
end

changeFloor = function(floor)
    if busy or not current then return end
    busy = true
    busySince = GetGameTimer()
    fadeOut()
    TE.callback.trigger('te_garage:hall:floor', function(res)
        if not (res and res.ok and current) then fadeIn() end
        if res and res.ok and current then
            current.floor = res.floor
            applyInterior(current.layout, res.floor, current.style)
            refreshDisplays()
            fadeIn()
        end
        busy = false
    end, floor)
end

local function vehicleName(model, nickname)
    if nickname and nickname ~= '' then return nickname end
    if type(model) == 'string' then model = joaat(model) end
    if not model then return L('vehicle_fallback') end
    local display = GetDisplayNameFromVehicleModel(model)
    local label = GetLabelText(display)
    if label and label ~= 'NULL' then return label end
    return (display and display ~= 'CARNOTFOUND') and display or L('vehicle_fallback')
end

local function planForUi(plan)
    local function named(list)
        for _, e in ipairs(list) do e.name = vehicleName(e.model, e.nickname) e.model = nil end
        return list
    end
    return {
        floors = plan.floors, slotCount = plan.slotCount, floor = current and current.floor or 1,
        title = current and (GarageDef(current.garageId) or {}).label or L('notify_title'),
        hall = current and current.layout.label or '',
        slots = named(plan.slots or {}), loose = named(plan.loose or {}),
        owner = plan.owner == true, shared = plan.shared == true,
        style = plan.style, styles = plan.styles, stylePrice = plan.stylePrice, payer = plan.payer,
        floorPrice = plan.floorPrice,
    }
end

local peeking = false

local function endPeek(reopen)
    if not peeking then return end
    peeking = false
    GarageHideText('hall_peek')
    if reopen and planOpen then
        GarageNui.open({ action = 'hallPlanShow' })
    end
end

local function closePlan()
    if not planOpen then return end
    endPeek(false)
    planOpen = false
    GarageNui.close({ action = 'hallPlanClose' })
    if previewing and current then
        previewing = false
        applyInterior(current.layout, current.floor, current.style)
    end
end

openPlan = function()
    if busy or not current or planOpen then return end
    TE.callback.trigger('te_garage:hall:plan', function(res)
        if not res or not res.ok then return notify(res and res.reason or 'hall_not_inside') end
        if not current then return end
        planOpen = true
        GarageNui.open({ action = 'hallPlan', data = planForUi(res.plan) }, { onTimeout = function() planOpen = false end })
    end)
end

RegisterNUICallback('hallArrange', function(body, cb)
    TE.callback.trigger('te_garage:hall:arrange', function(res)
        if not res or not res.ok then
            return cb({ ok = false, reason = res and res.reason or 'bad_input' })
        end
        cb({ ok = true, plan = planForUi(res.plan) })
    end, body.plate, body.floor, body.slot)
end)

RegisterNUICallback('hallPlanClose', function(_, cb)
    closePlan()
    cb({})
end)

RegisterNUICallback('hallStylePreview', function(body, cb)
    if current and current.layout.style then
        previewing = true
        applyInterior(current.layout, current.floor, { shell = body.shell, tint = tonumber(body.tint) })
    end
    cb({ ok = true })
end)

openLift = function()
    if busy or not current or liftOpen or planOpen then return end
    local counts = {}
    for _, e in ipairs(current.slots or {}) do counts[e.floor] = (counts[e.floor] or 0) + 1 end
    local list = {}
    for floor = 1, current.floors do list[tostring(floor)] = counts[floor] or 0 end
    liftOpen = true
    GarageNui.open({ action = 'hallLift', data = { floors = current.floors, current = current.floor, counts = list } }, {
        onTimeout = function() liftOpen = false end,
    })
end

RegisterNUICallback('hallLiftPick', function(body, cb)
    cb({})
    if not liftOpen then return end
    liftOpen = false
    GarageNui.close()
    local floor = tonumber(body and body.floor)
    if floor and current and floor ~= current.floor and floor >= 1 and floor <= current.floors then
        changeFloor(floor)
    end
end)

RegisterNUICallback('hallBuyFloor', function(_, cb)
    TE.callback.trigger('te_garage:hall:buyFloor', function(res)
        if not res or not res.ok then
            return cb({ ok = false, reason = res and res.reason or 'bad_input' })
        end
        cb({ ok = true, plan = planForUi(res.plan) })
    end)
end)

RegisterNUICallback('hallStylePeek', function(_, cb)
    cb({ ok = true })
    if not planOpen or peeking or not current then return end
    peeking = true
    GarageNui.close({ action = 'hallPlanPeek' })
    CreateThread(function()
        while peeking do
            if not current or not planOpen then
                endPeek(false)
                break
            end
            local mine = GarageShowText('hall_peek', L('text_style_peek'))
            if mine and IsControlJustReleased(0, 38) or IsControlJustReleased(0, 194) then
                endPeek(true)
                break
            end
            Wait(0)
        end
    end)
end)

RegisterNUICallback('hallStyleBuy', function(body, cb)
    TE.callback.trigger('te_garage:hall:buyStyle', function(res)
        if not res or not res.ok then
            return cb({ ok = false, reason = res and res.reason or 'bad_input' })
        end
        previewing = false
        if current then current.style = res.plan.style end
        cb({ ok = true, plan = planForUi(res.plan) })
    end, body.shell, body.tint)
end)

RegisterNUICallback('hallNearby', function(_, cb)
    TE.callback.trigger('te_garage:hall:nearby', function(res)
        cb(res or { ok = false })
    end)
end)

RegisterNUICallback('hallInvite', function(body, cb)
    TE.callback.trigger('te_garage:hall:invite', function(res)
        cb(res or { ok = false })
    end, body.id)
end)

RegisterNetEvent('te_garage:hall:open', function(state, layout)
    if current then return end
    busy = true
    busySince = GetGameTimer()
    openHall(state, layout, layout.entry)
    fadeIn()
    busy = false
end)

RegisterNetEvent('te_garage:hall:kicked', function(coords)
    if not current then return end
    local garage = GarageDef(current.garageId)
    fadeOut()
    closeHall()
    if garage then
        teleport(besideGarage(garage))
    elseif coords then
        teleport(vector4(coords.x, coords.y, coords.z, 0.0))
    end
    fadeIn()
    notify('hall_owner_left', 'info')
end)

RegisterNetEvent('te_garage:hall:invited', function(garageId, ownerName, ms)
    invites[garageId] = { name = ownerName, expires = GetGameTimer() + (tonumber(ms) or 120000) }
    NotifyTable({
        title = L('notify_title'), position = 'top', type = 'inform',
        description = L('notify_hall_invited', ownerName),
    })
end)

function HallInviteFor(garageId)
    local inv = invites[garageId]
    if not inv or inv.expires < GetGameTimer() then return nil end
    return inv.name
end

function HallVisit(garageId)
    if not mayStart() then return end
    busy = true
    busySince = GetGameTimer()
    TE.callback.trigger('te_garage:hall:visit', function(res)
        invites[garageId] = nil
        if not res or not res.ok then
            busy = false
            return notify(res and res.reason or 'hall_no_invite')
        end
        openHall(res.state, res.layout, res.layout.entry)
        fadeIn()
        busy = false
    end, garageId)
end

function HallCurrent()
    if not current then return nil end
    return {
        garageId = current.garageId, houseId = current.houseId, deco = current.deco,
        mine = current.owner, entry = current.layout.entry,
    }
end

RegisterNetEvent('te_garage:hall:follow', function(state, layout, at)
    if current then return end
    seatWanted = GetGameTimer() + 30000
    openHall(state, layout, at)
    SetTimeout(30000, function() if IsScreenFadedOut() then fadeIn() end end)
end)

RegisterNetEvent('te_garage:hall:followOut', function(coords)
    seatWanted = GetGameTimer() + 30000
    local garage = current and GarageDef(current.garageId)
    fadeOut()
    closeHall()
    if garage then
        teleport(besideGarage(garage))
    elseif coords then
        teleport(vector4(coords.x, coords.y, coords.z, 0.0))
    end
    SetTimeout(30000, function() if IsScreenFadedOut() then fadeIn() end end)
end)

RegisterNetEvent('te_garage:hall:seat', function(netId)
    if not seatWanted or GetGameTimer() > seatWanted then return end
    seatWanted = nil
    local deadline = GetGameTimer() + 10000
    local veh = 0
    while GetGameTimer() < deadline do
        if NetworkDoesEntityExistWithNetworkId(netId) then
            veh = NetworkGetEntityFromNetworkId(netId)
            if veh ~= 0 and DoesEntityExist(veh) then break end
        end
        Wait(100)
    end
    if veh ~= 0 and DoesEntityExist(veh) then
        local ped = PlayerPedId()
        local until_ = GetGameTimer() + 6000
        while not IsPedInVehicle(ped, veh, false) and GetGameTimer() < until_ do
            for seat = 0, GetVehicleMaxNumberOfPassengers(veh) - 1 do
                if IsVehicleSeatFree(veh, seat) then
                    SetPedIntoVehicle(ped, veh, seat)
                    break
                end
            end
            Wait(250)
        end
    end
    fadeIn()
end)

RegisterNetEvent('te_garage:hall:restore', function(coords)
    CreateThread(function()
        while not TE.isLoaded() do Wait(500) end
        Wait(3000)
        local ped = PlayerPedId()
        if GetEntityCoords(ped).z < -30.0 and not current then
            fadeOut()
            teleport(vector4(coords.x, coords.y, coords.z, 0.0))
            fadeIn()
        end
    end)
end)

CreateThread(function()
    local lastVeh = 0
    while true do
        local sleep = 500
        if current and not busy then
            sleep = 0
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            local layout = current.layout

            local displaySlot
            if veh ~= 0 then
                for slot, display in pairs(displays) do
                    if display == veh then displaySlot = slot break end
                end
            end

            if displaySlot and (not current.mine or GetPedInVehicleSeat(veh, -1) ~= ped) then
                TaskLeaveVehicle(ped, veh, 0)
            elseif displaySlot then
                takeSlot(displaySlot)
            elseif veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
                lastVeh = veh
                local atGate = false
                local vpos = GetEntityCoords(veh)
                for _, gate in ipairs(layout.gates or { layout.gate }) do
                    if #(vpos - v3(gate)) <= (cfg.gateRadius or 4.0) then atGate = true break end
                end
                if atGate then
                    if GarageShowText('hall', L('text_drive_out')) and IsControlJustReleased(0, Config.InteractKey) then
                        GarageHideText('hall')
                        driveOut(veh)
                    end
                else
                    GarageHideText('hall')
                end

                for i, s in ipairs(layout.slots) do
                    if not occupied(i) then
                        DrawMarker(27, s.x, s.y, s.z - 0.55, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                            3.0, 3.0, 1.0, 255, 255, 255, 60, false, false, 2, false, nil, nil, false)
                    end
                end
            else
                GarageHideText('hall')

                if lastVeh ~= 0 and DoesEntityExist(lastVeh) and veh == 0 then
                    local netId = NetworkGetEntityIsNetworked(lastVeh) and NetworkGetNetworkIdFromEntity(lastVeh)
                    local slot = netId and driving[netId] and slotNear(lastVeh)
                    if slot then
                        local target = lastVeh
                        CreateThread(function() parkInSlot(target, slot) end)
                    end
                end
                lastVeh = 0
            end
        else
            lastVeh = 0
        end
        Wait(sleep)
    end
end)

CreateThread(function()
    local m = Config.Marker
    while true do
        local sleep = 750
        local near

        if not current and not busy then
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)

            if veh ~= 0 and GetPedInVehicleSeat(veh, -1) == ped then
                local pc = GetEntityCoords(veh)
                for _, e in ipairs(GarageNearbyList()) do
                    local gate = e.garage.gate
                    local hall = gate and HallOf(e.id, e.garage)
                    if hall and hall.drive then
                        local d = #(pc - vector3(gate.x, gate.y, gate.z))
                        if d < (m.renderDistanceVehicle or 10.0) then
                            sleep = 0
                            DrawMarker(36, gate.x, gate.y, gate.z + 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                                1.0, 1.0, 1.0, m.color.r, m.color.g, m.color.b, m.color.a,
                                false, true, 2, false, nil, nil, false)
                        end
                        if d <= (Config.InteractDistanceVehicle or 6.0) then near = e end
                    end
                end
            end
        end

        if near then
            if GarageShowText('gate', L('text_drive_in')) and IsControlJustReleased(0, cfg.driveInKey) then
                GarageHideText('gate')
                HallDriveIn(near.id)
            end
        else
            GarageHideText('gate')
        end

        Wait(sleep)
    end
end)

local function refreshLayouts(after)
    TE.callback.trigger('te_garage:hall:layouts', function(res)
        layouts = res and res.layouts or {}
        canTool = res and res.tool == true
        if after then after() end
    end)
end

-- Opened from the admin hub of te_bridge or from te_staff: the right may have come after the last refresh.
RegisterNetEvent('te_garage:hall:openTool', function()
    refreshLayouts(HallToolOpenPicker)
end)

CreateThread(function()
    while not TE.isLoaded() do Wait(500) end
    refreshLayouts()
end)

AddEventHandler('te_bridge:playerLoaded', function()
    SetTimeout(1000, function() refreshLayouts() end)
end)

AddEventHandler('onResourceStop', function(res)
    if res ~= GetCurrentResourceName() then return end
    if not current then return end
    local garage = GarageDef(current.garageId)
    local out = garage and garage.coords or current.outside
    clearDisplays()
    if out then
        local ped = PlayerPedId()
        Teleport(ped, vector4(out.x, out.y, out.z, GetEntityHeading(ped)))
    end
    DoScreenFadeIn(0)
end)
