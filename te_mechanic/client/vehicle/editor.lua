TuneEditor = {}

local backToTablet = false

-- The four editors: suspension, exhaust, purge points and backfires.
--
-- They share the same frame because they ask the same question: you stand
-- around the vehicle, adjust something and immediately see the result. The
-- camera for that already exists - it is the same one that orbits the catalog.
--
--   'stancer'  Seven suspension values, visible immediately.
--   'exhaust'  A list of points on the exhaust where the backfires come out
--              later. One of them is selected and drawn as a marker.
--   'purge'    The same for the nozzles the nitrous blows off from. Several
--              are supported.
--   'burst'    What the salvo looks like: count, interval, size, RPM range.
--              No points, just four ranges - "Test" shows it on the car.
--
-- What is adjusted here is worth nothing yet: saving only happens at the push
-- of a button. Whoever leaves the editor leaves it without a trace.
--
-- Only illegal tuners on duty may use the editors (Permissions.canTune). The
-- server checks the same again on save.

local mode = nil
local vehicle = nil
local offsets = {}
local selected = 0
local stancer = nil
local original = nil     -- suspension at open, for leaving without saving
local burst = nil
local committed = false  -- saved: do not revert anything on close

local MODES = { stancer = true, exhaust = true, purge = true, burst = true }
local POINT_AXES = { x = true, y = true, z = true, rotX = true, rotY = true }

-- How far a point may stick out beyond the body (metres). A tailpipe does
-- stick out a bit past the rear sometimes, but never half a metre.
local POINT_MARGIN = 0.5

local function valid(entity)
    return entity and entity ~= 0 and DoesEntityExist(entity)
end

local function config()
    return Config.Tuning or {}
end

local function plateOf(entity)
    return valid(entity) and Const.Plate(GetVehicleNumberPlateText(entity)) or '?'
end

local function isPoints()
    return mode == 'exhaust' or mode == 'purge'
end

local function maxPoints()
    return mode == 'purge' and Tuning.MAX_PURGE_POINTS or Tuning.MAX_EXHAUST_POINTS
end

-- ── Points ──────────────────────────────────────────────────────────────

--- Where a new point starts: at the rear of the vehicle, just above the
--- ground. From there you push it to the pipe instead of searching from nowhere.
local function defaultOffset(entity)
    local min = GetModelDimensions(GetEntityModel(entity))

    return {
        x = 0.0,
        y = min.y + 0.15,
        z = min.z + 0.35,
        rotX = 0.0,
        rotY = 0.0,
    }
end

--- How far the sliders of a point reach: the model's dimensions plus a
--- margin. A slider over ±8 m would be unusable for a tailpipe - a
--- centimetre would then be less than a pixel.
local function pointBounds(entity)
    local min, max = GetModelDimensions(GetEntityModel(entity))
    local limit = Tuning.MAX_POINT_OFFSET or 8.0

    local function axis(low, high)
        return {
            min = math.max(-limit, low - POINT_MARGIN),
            max = math.min(limit, high + POINT_MARGIN),
        }
    end

    return {
        x = axis(min.x, max.x),
        y = axis(min.y, max.y),
        z = axis(min.z, max.z),
        rot = { min = -180.0, max = 180.0 },
    }
end

local bounds = nil

local function copyOffset(source)
    return {
        x = source.x + 0.0, y = source.y + 0.0, z = source.z + 0.0,
        rotX = (source.rotX or 0.0) + 0.0, rotY = (source.rotY or 0.0) + 0.0,
    }
end

local function worldOf(entity, offset)
    return GetOffsetFromEntityInWorldCoords(entity, offset.x, offset.y, offset.z)
end

--- The sign of the pitch: GTA rotates THE OTHER WAY than the right-hand rule
--- suggests.
---
--- '-math.sin(pitch)' is the rotation you compute when tilting (0,-1,0) about
--- the +X axis - and at a pitch of 90° it points DOWN. The real particle goes
--- UP at the same value. Line and jet would be mirrored at the horizontal.
---
--- THE LINE IS CORRECTED, NOT 'ptfxRotation'. The two share the mapping, but
--- existing exhaust profiles were tuned to the REAL effect, not to the line -
--- a sign change when applying would turn every existing profile upside down.
--- No stored value changes here, only the display tells the truth.
local PITCH_SIGN = 1.0

--- Where the flame (or the purge jet) points at a point - as a direction in
--- the vehicle's axis system.
---
--- Without angles it points BACKWARDS: that is how GTA places a particle
--- started with all zeros. On top of that come the two stored angles - the
--- pitch about the transverse axis, the yaw about the vertical axis. The same
--- mapping as when applying (client/vehicle/effects.lua, 'ptfxRotation'), only
--- with the pitch sign from 'PITCH_SIGN'.
local function directionOf(offset)
    local pitch = math.rad(offset.rotX or 0.0)
    local yaw = math.rad(offset.rotY or 0.0)

    -- (0, -1, 0), tilted about the transverse axis ...
    local y, z = -math.cos(pitch), PITCH_SIGN * math.sin(pitch)

    -- ... and then rotated about the vertical axis.
    return -y * math.sin(yaw), y * math.cos(yaw), z
end

-- How long the direction line is (metres). The selected point gets the full
-- length - with eight tailpipes there would otherwise be a hedgehog at the
-- rear, and you would see nothing at exactly the point you are adjusting.
local ARROW_ACTIVE = 0.45
local ARROW_IDLE = 0.15

-- One draw loop per open. Without the token, closing and quickly reopening
-- would run two of them and draw every point twice.
local markerToken = 0

local function drawMarkers()
    markerToken = markerToken + 1
    local token = markerToken

    CreateThread(function()
        while token == markerToken and isPoints() and valid(vehicle) do
            for index, offset in ipairs(offsets) do
                local coords = worldOf(vehicle, offset)
                local active = index - 1 == selected

                local red = active and 0 or 230
                local green = active and 182 or 190
                local blue = active and 0 or 60

                DrawMarker(28,
                    coords.x, coords.y, coords.z,
                    0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    0.06, 0.06, 0.06,
                    red, green, blue,
                    active and 220 or 120,
                    false, false, 2, false, nil, nil, false)

                -- The direction line. The sphere says WHERE the flame comes
                -- out - where it points would otherwise be shown nowhere, and
                -- a slider without visible effect looks like a broken slider.
                local dx, dy, dz = directionOf(offset)
                local length = active and ARROW_ACTIVE or ARROW_IDLE

                local tip = worldOf(vehicle, {
                    x = offset.x + dx * length,
                    y = offset.y + dy * length,
                    z = offset.z + dz * length,
                })

                DrawLine(coords.x, coords.y, coords.z, tip.x, tip.y, tip.z,
                    red, green, blue, active and 255 or 140)

                -- A tip at the end: a line alone shows an axis, not front and
                -- back.
                DrawMarker(28,
                    tip.x, tip.y, tip.z,
                    0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
                    active and 0.03 or 0.015, active and 0.03 or 0.015,
                    active and 0.03 or 0.015,
                    red, green, blue,
                    active and 220 or 110,
                    false, false, 2, false, nil, nil, false)
            end

            Wait(0)
        end
    end)
end

-- ── Suspension ──────────────────────────────────────────────────────────

--- The state the vehicle has RIGHT NOW - not the saved one. Whoever opens the
--- editor should continue where their car stands.
---
--- Camber comes from the wheel rotation, not from the handling (see
--- client/vehicle/tuning.lua, applyOffsets). The format in the profile stays
--- the same - one value per axle, at the left wheel.
local function readStancer(entity)
    local saved = TuningFx.stateOf(entity) or {}
    local profile = saved.stancer_profile or {}

    return {
        -- The unlocks come from the saved profile, not from the vehicle: the
        -- car itself does not say what was paid for.
        unlocked = (profile.unlocked or {}),
        wheeloffsetfront = {
            ['0'] = GetVehicleWheelXOffset(entity, 0) + 0.0,
            ['1'] = GetVehicleWheelXOffset(entity, 1) + 0.0,
        },
        wheeloffsetrear = {
            ['2'] = GetVehicleWheelXOffset(entity, 2) + 0.0,
            ['3'] = GetVehicleWheelXOffset(entity, 3) + 0.0,
        },
        wheelrotationfront = {
            ['0'] = GetVehicleWheelYRotation(entity, 0) + 0.0,
        },
        wheelrotationrear = {
            ['2'] = GetVehicleWheelYRotation(entity, 2) + 0.0,
        },
        wheelwidth = GetVehicleWheelWidth(entity) + 0.0,
        wheelsize = GetVehicleWheelSize(entity) + 0.0,
        height = tonumber(profile.height) or 0.0,
        stock = TuningFx.stockWheels(entity),
    }
end

local function copyStancer(source)
    return json.decode(json.encode(source))
end

--- Track width is ONE slider per axle, not one per wheel: a car whose left
--- wheel sits further out than the right is not a suspension setup but an
--- accident.
local FIELDS = {
    height = function(value) return { height = value } end,
    wheelwidth = function(value) return { wheelwidth = value } end,
    wheelsize = function(value) return { wheelsize = value } end,
    offsetfront = function(value)
        return { wheeloffsetfront = { ['0'] = -value, ['1'] = value } }
    end,
    offsetrear = function(value)
        return { wheeloffsetrear = { ['2'] = -value, ['3'] = value } }
    end,
    camberfront = function(value) return { wheelrotationfront = { ['0'] = value } } end,
    camberrear = function(value) return { wheelrotationrear = { ['2'] = value } } end,
}

-- ── The editor ──────────────────────────────────────────────────────────

local function stancerLimits()
    local limits = config().limits or {}
    local wheels = Tuning.wheelLimits(stancer and stancer.stock)

    return {
        height = limits.height,
        wheelOffset = limits.wheelOffset,
        wheelRotation = limits.wheelRotation,
        wheelWidth = wheels.wheelWidth,
        wheelSize = wheels.wheelSize,
    }
end

local function burstLimits()
    local limits = config().limits or {}

    return {
        pops = limits.burstPops,
        delay = limits.burstDelayMs,
        jitter = limits.burstJitter,
        rpm = limits.burstRpm,
    }
end

local function state()
    if mode == 'stancer' then
        return {
            mode = mode,
            stancer = stancer,
            limits = stancerLimits(),
            -- Which sliders this vehicle has at all. Whoever only bought the
            -- tyre profile only sees its two.
            unlocked = stancer and stancer.unlocked or {},
            -- Whether width and size can take effect here: 'ok', 'stock'
            -- (stock rims, slider locked with a hint) or 'none' (the model's
            -- wheel system is broken, slider hidden).
            wheels = TuningFx.wheelSupport(vehicle),
        }
    end

    if mode == 'burst' then
        return { mode = mode, burst = burst, limits = burstLimits() }
    end

    return {
        mode = mode,
        offsets = offsets,
        selected = selected,
        bounds = bounds,
        maxPoints = maxPoints(),
    }
end

function TuneEditor.push()
    if not mode then return end

    Page.send({ action = 'tuneEditor', editor = state() })
end

function TuneEditor.isOpen()
    return mode ~= nil
end

--- The vehicle in the open editor. Saving goes through it even when the
--- editor came via the target eye and no vehicle menu is open
--- (CarMenu.store).
function TuneEditor.vehicle()
    return mode ~= nil and valid(vehicle) and vehicle or nil
end

function TuneEditor.open(which, entity)
    if not valid(entity) or not MODES[which] then return false end

    -- The UI only shows the entries to tuners. It is checked here anyway: an
    -- editor that opens and then may not save is worse than one that does not
    -- open at all.
    if not CarMenu.canTune() then
        Log.debug('Editor %s refused (%s): not a tuner on duty', tostring(which), plateOf(entity))
        return false
    end

    local saved = TuningFx.stateOf(entity) or {}

    mode = which
    vehicle = entity
    selected = 0
    committed = false
    offsets, stancer, original, burst, bounds = {}, nil, nil, nil, nil

    if which == 'stancer' then
        stancer = readStancer(entity)

        -- Without a single unlock there is nothing to adjust.
        if not Tuning.hasStancerParts(stancer) then
            mode, vehicle, stancer = nil, nil, nil
            return false
        end

        original = copyStancer(stancer)
    elseif which == 'burst' then
        burst = Tuning.burstConfig(saved.burst_config)
    elseif which == 'purge' then
        -- The list applies; a single point from old rows becomes a list with
        -- one entry (Tuning.purgeOffsets).
        for _, entry in ipairs(Tuning.purgeOffsets(saved.purge_offsets)
            or Tuning.purgeOffsets(saved.purge_offset) or {}) do
            offsets[#offsets + 1] = copyOffset(entry)
        end
    else
        local profile = saved.exhaust_profile
        for _, entry in ipairs(profile and profile.offsets or {}) do
            offsets[#offsets + 1] = copyOffset(entry)
        end
    end

    if isPoints() then
        if #offsets == 0 then offsets = { defaultOffset(entity) } end
        bounds = pointBounds(entity)
    end

    -- The same camera as in the catalog: you walk around the car and look at
    -- what you are adjusting.
    Orbit.start(entity)

    -- The starting view depends on the subject: exhaust, purge and backfires
    -- sit at the rear, and from the front you simply cannot see them.
    if which ~= 'stancer' then Orbit.focus('rear') end
    if isPoints() then drawMarkers() end
    TuneEditor.push()

    Log.debug('Editor %s opened (%s)', which, plateOf(entity))
    return true
end

function TuneEditor.close()
    if not mode then return end

    local was, entity, saved = mode, vehicle, committed

    -- Back to the saved state: what was adjusted here was a preview, not an
    -- order.
    --
    -- Unregister the preview first, then apply. The other way round, the hold
    -- loop sets the slider values again in the next frame.
    if mode == 'stancer' and valid(vehicle) then
        TuningFx.stopPreview(vehicle)

        -- Without saving: hard-reset the state from opening once. Nobody holds
        -- width, size and height - they would otherwise stay at the last
        -- slider value until the next respawn.
        --
        -- Not after saving: CarMenu.store has already applied the new state,
        -- the state bag still lags behind - an 'apply' from it would briefly
        -- reset the old suspension.
        if not committed then
            if original then TuningFx.restoreStancer(vehicle, original) end
            TuningFx.apply(vehicle)
        end
    end

    mode, vehicle, stancer, original, burst, bounds = nil, nil, nil, nil, nil, nil
    offsets, selected, committed = {}, 0, false

    Orbit.stop()
    Page.send({ action = 'tuneEditorClose' })

    -- Opened via the target eye, there is no vehicle menu underneath that
    -- still needs the mouse cursor (openFromTarget below).
    if not CarMenu.isOpen() then Page.release() end

    Log.debug('Editor %s closed (%s, %s)', was, plateOf(entity),
        saved and 'saved' or 'without saving')

    if backToTablet then
        backToTablet = false
        TriggerEvent('te_mechanic:tunerDone')
    end
end

--- After a successful save: closing should then revert nothing, the new
--- state is the saved one.
function TuneEditor.commit()
    committed = mode ~= nil
end

--- A suspension value. Applied immediately so you see the difference while
--- dragging.
---
--- No push: the UI holds the value itself. A round trip through Lua per
--- slider step would make the slider jump under the mouse.
function TuneEditor.setField(field, value)
    if mode ~= 'stancer' or not valid(vehicle) then return false end

    local build = FIELDS[field]
    if not build or type(value) ~= 'number' then return false end

    -- The server checks this again. It is here anyway so a locked slider does
    -- not move at all instead of silently jumping back on save.
    if not Tuning.stancerAllows(stancer, field) then return false end

    for key, entry in pairs(build(value)) do
        stancer[key] = entry
    end

    TuningFx.previewStancer(vehicle, stancer)
    return true
end

function TuneEditor.selectPoint(index)
    if not isPoints() or type(index) ~= 'number' or not offsets[index + 1] then return false end

    selected = index
    return true
end

local function appendPoint(point)
    if #offsets >= maxPoints() then return false end

    offsets[#offsets + 1] = point
    selected = #offsets - 1

    TuneEditor.push()
    return true
end

function TuneEditor.addPoint()
    if not isPoints() or not valid(vehicle) then return false end

    return appendPoint(defaultOffset(vehicle))
end

function TuneEditor.copyPoint()
    if not isPoints() then return false end

    local source = offsets[selected + 1]
    if not source then return false end

    -- Slightly offset, otherwise the copy lies invisibly inside the original.
    local point = copyOffset(source)
    point.x = point.x + 0.1

    return appendPoint(point)
end

--- The counterpart on the other side: twin pipe left, twin pipe right.
--- Mirrored at the longitudinal axis - X flips, and so does the sideways
--- rotation, otherwise the right pipe blows to the left.
function TuneEditor.mirrorPoint()
    if not isPoints() then return false end

    local source = offsets[selected + 1]
    if not source then return false end

    local point = copyOffset(source)
    point.x = -point.x
    point.rotY = -point.rotY

    return appendPoint(point)
end

function TuneEditor.removePoint()
    if not isPoints() or #offsets <= 1 then return false end

    table.remove(offsets, selected + 1)
    selected = math.max(0, math.min(selected, #offsets - 1))

    TuneEditor.push()
    return true
end

--- Move or rotate a point. The axes are those of the VEHICLE: X to the right,
--- Y forward, Z up - no matter how the car stands.
---
--- Relative, for everything that still thinks in steps. The sliders use
--- setPoint.
function TuneEditor.movePoint(axis, delta)
    if not isPoints() then return false end

    local offset = offsets[selected + 1]
    if not offset or type(delta) ~= 'number' then return false end
    if not POINT_AXES[axis] then return false end

    return TuneEditor.setPoint(selected, axis, offset[axis] + delta, true)
end

--- Set a point to a value - absolute, as the slider shows it.
---
--- Clamped to the limits from 'state()': the UI knows them, but what comes
--- through the callback is a claim.
function TuneEditor.setPoint(index, axis, value, push)
    if not isPoints() or not bounds then return false end
    if type(index) ~= 'number' or type(value) ~= 'number' then return false end
    if not POINT_AXES[axis] then return false end

    local offset = offsets[index + 1]
    if not offset then return false end

    local range = (axis == 'rotX' or axis == 'rotY') and bounds.rot or bounds[axis]
    offset[axis] = math.max(range.min, math.min(range.max, value + 0.0))

    if push then TuneEditor.push() end
    return true
end

--- The salvo as it currently stands in the editor. Normalised as on the
--- server - a minimum above its maximum never arrives here.
function TuneEditor.setBurst(raw)
    if mode ~= 'burst' or type(raw) ~= 'table' then return false end

    burst = Tuning.burstConfig(raw)
    return true
end

--- What should be saved, in the form the server accepts.
function TuneEditor.result()
    if not mode then return nil end

    if mode == 'stancer' then return { stancer_profile = stancer } end
    if mode == 'burst' then return { burst_config = burst } end

    -- What is saved, including angles: the first question with "the editor
    -- does nothing" is whether the value gets this far at all.
    local first = offsets[1] or {}
    Log.debug('Editor %s saves %d point(s), first %.2f/%.2f/%.2f, '
        .. 'pitch %.0f°, yaw %.0f°',
        mode, #offsets, first.x or 0.0, first.y or 0.0, first.z or 0.0,
        first.rotX or 0.0, first.rotY or 0.0)

    -- The list. The server derives 'purge_offset' (the first point) from it
    -- itself - if it came alone, the server would discard the list.
    if mode == 'purge' then return { purge_offsets = offsets } end

    -- The index as it is - including -1 for the stock exhaust.
    --
    -- Not 'math.max(0, index)': a car without an exhaust mod would get a 0 in
    -- the profile, and when applying, the effect compares the index with the
    -- fitted one again: 0 is not -1, the whole profile would be skipped. Saved,
    -- but never effective.
    local index = valid(vehicle) and GetVehicleMod(vehicle, 4) or -1

    return {
        exhaust_profile = { exhaust_mod_index = index, offsets = offsets },
    }
end

--- Which editor is currently open, for the log on save.
function TuneEditor.mode()
    return mode
end

--- Show once what is being adjusted here. Not for the suspension: you see
--- that all the time anyway.
function TuneEditor.preview()
    if not mode or mode == 'stancer' or not valid(vehicle) then return false end

    if mode == 'burst' then
        return TuningEffects.testBurst(vehicle, burst) == true
    end

    if mode == 'purge' then
        TuningEffects.purgeAt(vehicle, offsets)
        return true
    end

    TuningEffects.flamesAt(vehicle, offsets, 1.0)
    return true
end

local TUNER_EDITORS = {
    { mode = 'stancer', feature = 'stancer', label = L('tuning.module_stancer'), place = 'workshop' },
    { mode = 'purge',   feature = 'nos',     label = L('tuning.editor_purge'),   place = 'workshop' },
    { mode = 'burst',   feature = 'antilag', label = L('tuning.module_antilag'), place = 'mobile' },
    { mode = 'exhaust', feature = 'antilag', label = L('tuning.editor_exhaust'), place = 'mobile' },
}

local MODULES = {
    { feature = 'controlunit', label = L('tuning.module_controlunit') },
    { feature = 'antilag',     label = L('tuning.module_antilag') },
    { feature = 'esp',         label = L('tuning.module_esp') },
    { feature = 'nos',         label = L('tuning.module_nos') },
    { feature = 'rgb',         label = L('tuning.module_rgb') },
    { feature = 'rgb_control', label = L('tuning.module_rgb_control') },
    { feature = 'stancer',     label = L('tuning.module_stancer') },
    { feature = 'xenon',       label = L('tuning.module_xenon') },
}

local function seatedVehicle()
    local entity = GetVehiclePedIsIn(PlayerPedId(), false)
    if entity == 0 or not valid(entity) then return nil end
    return entity
end

local function tunerAtShop(entity)
    local data = { job = PlayerJob(), identifier = TE.getCharacterId() }
    local job = data.job
    return job ~= nil and Tuning.atWorkshop(job.name, GetEntityCoords(entity)) == true
end

local function placeReason(place, atShop, saved)
    if place == 'workshop' and not atShop then return 'workshop_only' end
    if place == 'mobile' and not atShop and saved.controlunit ~= true then return 'needs_controlunit' end
    return nil
end

local function editorReason(entry, saved, atShop)
    if saved[entry.feature] ~= true then return 'not_installed' end
    if entry.mode == 'stancer' then
        local profile = saved.stancer_profile or {}
        if not Tuning.hasStancerParts({ unlocked = profile.unlocked or {} }) then return 'not_installed' end
    end
    return placeReason(entry.place, atShop, saved)
end

local function moduleInstalled(feature, saved)
    if feature == 'xenon' then return Tuning.xenonState(saved.xenon_state).installed == true end
    if feature == 'rgb_control' then return saved.rgb == true and saved.rgb_control == true end
    return saved[feature] == true
end

local MOBILE = {
    { service = 'antilag', feature = 'antilag', kind = 'antilag', label = L('tuning.module_antilag') },
    { service = 'esp',     feature = 'esp',     kind = 'esp',     label = L('tuning.module_esp') },
}

local function mobileState(plate, saved)
    local response = TE.callback.await('te_mechanic:mobileSteps', plate)
    local steps = type(response) == 'table' and type(response.steps) == 'table' and response.steps or {}
    local counts = type(response) == 'table' and type(response.counts) == 'table' and response.counts or {}

    for _, step in ipairs(steps) do
        step.have = counts[step.kind] or 0
        step.ok = step.have > 0 and saved.controlunit == true
        step.reason = saved.controlunit ~= true and 'needs_controlunit' or (step.have == 0 and 'no_module' or nil)
    end

    local offers = {}
    for _, entry in ipairs(MOBILE) do
        local reason = nil
        if saved[entry.feature] == true then reason = 'installed'
        elseif saved.controlunit ~= true then reason = 'needs_controlunit'
        elseif #steps > 0 then reason = 'order_open' end
        offers[#offers + 1] = { service = entry.service, label = entry.label, kind = entry.kind,
            have = counts[entry.kind] or 0, ok = reason == nil, reason = reason }
    end

    return { steps = steps, offers = offers }
end

exports('TunerVehicle', function()
    if not CarMenu.canTune() then return { tuner = false } end

    local entity = seatedVehicle()
    if not entity then return { tuner = true, reason = 'not_in_vehicle' } end

    local saved = TuningFx.stateOf(entity) or {}
    local atShop = tunerAtShop(entity)
    local model = GetEntityModel(entity)
    local display = GetDisplayNameFromVehicleModel(model)
    local label = GetLabelText(display)
    if not label or label == 'NULL' then label = display end

    local modules = {}
    for _, entry in ipairs(MODULES) do
        modules[#modules + 1] = { id = entry.feature, label = entry.label,
            installed = moduleInstalled(entry.feature, saved) }
    end

    local editors = {}
    for _, entry in ipairs(TUNER_EDITORS) do
        local reason = editorReason(entry, saved, atShop)
        editors[#editors + 1] = { mode = entry.mode, label = entry.label, place = entry.place,
            ok = reason == nil, reason = reason }
    end

    local neon = Tuning.neonState(saved.rgb_state)
    local neonReason = saved.rgb ~= true and 'not_installed' or placeReason('mobile', atShop, saved)

    return {
        tuner = true,
        atWorkshop = atShop,
        vehicle = {
            plate = Const.Plate(GetVehicleNumberPlateText(entity)),
            model = display and display:lower() or nil,
            label = label,
        },
        modules = modules,
        editors = editors,
        neon = {
            installed = saved.rgb == true,
            rgb = Tuning.hasRgb(saved),
            color = neon.color,
            ok = neonReason == nil,
            reason = neonReason,
        },
        mobile = mobileState(Const.Plate(GetVehicleNumberPlateText(entity)), saved),
    }
end)

exports('TunerNearby', function()
    if not CarMenu.canTune() then return {} end
    local response = TE.callback.await('te_mechanic:nearbyPlayers')
    local list = {}
    for _, entry in ipairs(type(response) == 'table' and response.players or {}) do
        if not entry.isSelf then
            list[#list + 1] = { source = entry.source, name = entry.name, distance = entry.distance }
        end
    end
    return list
end)

exports('TunerOffer', function(services, target)
    if not CarMenu.canTune() then return false, 'general.no_permission' end
    if type(services) ~= 'table' or #services == 0 or type(target) ~= 'number' then return false, 'general.internal_error' end

    local response = TE.callback.await('te_mechanic:mobileOffer', { services = services, target = target })
    if type(response) ~= 'table' or not response.ok then
        local reason = type(response) == 'table' and response.reason or 'general.internal_error'
        Notify.error(reason)
        return false, reason
    end

    Notify.success('estimate.sent', response.estimate.receiver, Money(response.estimate.total))
    return true
end)

local installing = false

exports('TunerInstall', function(orderId, index)
    if installing then return false, 'busy' end
    if not CarMenu.canTune() then return false, 'general.no_permission' end
    if type(orderId) ~= 'number' or type(index) ~= 'number' then return false, 'general.internal_error' end

    local entity = seatedVehicle()
    if not entity then
        Notify.error('mobile.not_seated')
        return false, 'mobile.not_seated'
    end

    installing = true
    CreateThread(function()
        local finished = Progress.run({
            duration = Config.Tuning.mobileInstallMs or 10000,
            label = L('mobile.installing'),
            disable = { car = true, combat = true },
            cancel = true,
        })

        if finished and seatedVehicle() == entity then
            local result = TE.callback.await('te_mechanic:mobileInstall', orderId, index)
            if type(result) == 'table' and result.ok then
                Notify.success('mobile.installed', result.step or '')
            else
                Notify.error(type(result) == 'table' and result.reason or 'general.internal_error')
            end
        end

        installing = false
        TriggerEvent('te_mechanic:tunerDone')
    end)

    return true
end)

exports('OpenTunerEditor', function(which)
    local entity = seatedVehicle()
    if not entity then return false, 'not_in_vehicle' end
    if not CarMenu.canTune() then return false, 'no_permission' end
    if TuneEditor.isOpen() then return false, 'busy' end

    local entry = nil
    for _, candidate in ipairs(TUNER_EDITORS) do
        if candidate.mode == which then entry = candidate end
    end
    if not entry then return false, 'invalid' end

    local reason = editorReason(entry, TuningFx.stateOf(entity) or {}, tunerAtShop(entity))
    if reason then return false, reason end

    if not TuneEditor.open(which, entity) then
        Notify.error('general.no_permission')
        return false, 'failed'
    end

    backToTablet = true
    Page.focus()
    return true
end)

exports('SetTunerNeonColor', function(color)
    local entity = seatedVehicle()
    if not entity then return false, 'not_in_vehicle' end
    if not CarMenu.canTune() then return false, 'no_permission' end
    if type(color) ~= 'table' then return false, 'invalid' end

    local saved = TuningFx.stateOf(entity) or {}
    if saved.rgb ~= true then return false, 'not_installed' end

    local reason = placeReason('mobile', tunerAtShop(entity), saved)
    if reason then return false, reason end

    local neon = Tuning.neonState(saved.rgb_state)
    neon.color = Tuning.neonColor(color)

    local response = TE.callback.await('te_mechanic:tuningSet',
        Const.Plate(GetVehicleNumberPlateText(entity)), { rgb_state = neon })
    if type(response) ~= 'table' then return false, 'rejected' end

    CarMenu.syncTuning(response)
    return true
end)
