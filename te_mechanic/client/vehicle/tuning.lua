TuningFx = {}

-- What makes the tuning state visible on the vehicle: underglow, xenon and
-- suspension.
--
-- The state arrives as a state bag on the vehicle, not as a message to the
-- driver: a neon that only its owner sees glowing is no neon.
--
-- Taken over from te_tuner, including the quirks that were learned the hard
-- way there. They are written down as comments on the spot, because otherwise
-- each one gets learned twice.

local BAG = 'te_tuning'

local function config()
    return Config.Tuning or {}
end

local function valid(vehicle)
    return vehicle and vehicle ~= 0 and DoesEntityExist(vehicle)
end

local function stateOf(vehicle)
    local data = Entity(vehicle).state[BAG]
    return type(data) == 'table' and data or nil
end

-- ── Underglow ────────────────────────────────────────────────────────────

-- The running neon pattern. Up here and not with the patterns because
-- applyNeon needs to know it: a pattern drives the tubes while the neon is on,
-- and stops as soon as someone switches it off.
local animToken = 0
local animVehicle = nil
local animId = nil
local animColor = nil

--- Which vehicles this machine has already fitted with neon or xenon from the
--- tuning state.
---
--- Needed for removal: 'rgb = false' only means "all tubes off" if a neon from
--- the tuning state was lit here before. Otherwise EVERY vehicle without 'rgb'
--- switched its tubes off hard as soon as it had any tuning state at all, and
--- a car with ESP and underglow bought elsewhere (stored only in the vehicle
--- properties) lost its light on every entry.
local neonLit = {}
local xenonLit = {}

--- Stop the pattern WITHOUT reapplying the saved state. For applyNeon, which
--- sets the new state itself right away.
local function haltAnimation()
    animToken = animToken + 1
    animVehicle, animId, animColor = nil, nil, nil
end

local function applyNeon(vehicle, data)
    local state = data.rgb_state or {}
    local color = state.color or { r = 255, g = 255, b = 255 }
    local on = data.rgb == true and state.enabled == true

    -- A pattern is running: it drives the tubes while the neon is on. It only
    -- takes the colour from here; steps without their own colour glow in the
    -- current one. If the neon is switched off (or removed), the pattern ends
    -- here. Otherwise it would keep running and the switch in the vehicle menu
    -- would do nothing while a pattern runs.
    if animVehicle == vehicle then
        if on then
            animColor = color
            return
        end

        haltAnimation()
    end

    if not data.rgb then
        -- Only switch off what was switched on here before (see neonLit).
        if neonLit[vehicle] then
            for index = 0, 3 do
                SetVehicleNeonLightEnabled(vehicle, index, false)
            end
            neonLit[vehicle] = nil
        end
        return
    end

    neonLit[vehicle] = true

    SetVehicleNeonLightsColour(vehicle, color.r, color.g, color.b)

    local zones = state.zones or {}

    SetVehicleNeonLightEnabled(vehicle, 0, on and zones.left == true)
    SetVehicleNeonLightEnabled(vehicle, 1, on and zones.right == true)
    SetVehicleNeonLightEnabled(vehicle, 2, on and zones.front == true)
    SetVehicleNeonLightEnabled(vehicle, 3, on and zones.rear == true)
end

-- ── Xenon ────────────────────────────────────────────────────────────────

-- SetVehicleHeadlightsColour, not SetVehicleXenonLightColor: the second name
-- exists in some native lists but has no effect here. te_tuner ended up on
-- the same path.
--
-- A freely mixed xenon colour is cleared before setting the index
-- (ClearVehicleXenonLightsCustomColor, like 'applyXenonIndexColor' in
-- te_tuner): it sits ON TOP of the index, and a car that ever got one would
-- otherwise show every chosen colour in that same old one.
local function applyXenon(vehicle, data)
    local state = data.xenon_state or {}

    -- Not installed means: touch nothing. Mod slot 22 is set below by this
    -- code itself, and without this check the client would install xenon for
    -- anyone who flipped 'enabled' in the vehicle menu.
    --
    -- The one exception is removal: if this machine set the xenon just before,
    -- the headlights come out again now.
    if not state.installed then
        if xenonLit[vehicle] then
            SetVehicleModKit(vehicle, 0)
            ClearVehicleXenonLightsCustomColor(vehicle)
            SetVehicleHeadlightsColour(vehicle, 255)
            ToggleVehicleMod(vehicle, 22, false)
            xenonLit[vehicle] = nil
        end
        return
    end

    xenonLit[vehicle] = true
    SetVehicleModKit(vehicle, 0)

    -- Off means: normal light. Using the factory colour (255) instead could not
    -- be told apart from the colour 'Standard', and the switch looked as if it
    -- did nothing.
    if not state.enabled then
        ToggleVehicleMod(vehicle, 22, false)
        return
    end

    ToggleVehicleMod(vehicle, 22, true)
    ClearVehicleXenonLightsCustomColor(vehicle)
    SetVehicleHeadlightsColour(vehicle, state.color or 255)
end

-- ── Suspension ───────────────────────────────────────────────────────────

-- Wheel stancing makes no sense for these classes and looks broken.
local NOT_STANCEABLE = {
    [8] = true,   -- motorcycles
    [13] = true,  -- bicycles
    [14] = true,  -- boats
    [15] = true,  -- helicopters
    [16] = true,  -- planes
    [21] = true,  -- trains
}

--- 1.0 is a known bad value for SetVehicleWheelXOffset: the wheel disappears.
--- Just next to it does the same without the bug.
---
--- The magnitude counts, not the sign: -1.0 is the same bad value. Checking
--- only 'math.abs(value - 1.0)' would catch +1.0 alone and leave the
--- 'or -1.01' branch unreachable. It matters with a range of ±1.2: the editor
--- writes the NEGATED slider value to the left wheel of each axle
--- (client/vehicle/editor.lua), so a slider at exactly 1.00 would make the
--- left front wheel disappear.
local function safeOffset(value)
    if math.abs(math.abs(value) - 1.0) < 0.005 then
        return value > 0 and 1.01 or -1.01
    end

    return value
end

--- The camber of an axle: the value is stored once in the profile (left
--- wheel), the right wheel gets it mirrored. Otherwise both wheels tilt in the
--- same direction and the car stands crooked instead of wide.
local CAMBER_AXLES = {
    { key = 'wheelrotationfront', slot = '0', left = 0, right = 1 },
    { key = 'wheelrotationrear',  slot = '2', left = 2, right = 3 },
}

local function camberOf(stancer, axle)
    local source = stancer[axle.key]
    return type(source) == 'table' and tonumber(source[axle.slot]) or nil
end

--- Wheel offset and camber. GTA pulls both back on every physics step, so both
--- must be reapplied every frame (hold loop).
---
--- Camber does not go through the handling (fCamberFront/Rear): many add-on
--- handlings lack those fields, the native only reports "No such field" and
--- the editor slider does nothing. Wheel rotation around the longitudinal
--- axis exists on every vehicle with wheels.
---
--- 'force' is the editor: it also sets 0, so a slider pulled back to stock
--- also moves the wheel back there. In normal operation 0 means "not
--- adjusted" and is left alone.
---
--- Wheels that are currently taken off are always left alone: they are
--- adjusted on purpose (pushed to the axle centre and laid flat,
--- client/work/wheels.lua), and reapplying would bolt the wheel back onto the
--- car while the mechanic is holding it.
local function inWork(vehicle, wheel)
    return Wheels ~= nil and Wheels.isDetached ~= nil
        and Wheels.isDetached(vehicle, wheel)
end

local function applyOffsets(vehicle, stancer, force)
    for _, axle in ipairs({
        { source = stancer.wheeloffsetfront, from = 0, to = 1 },
        { source = stancer.wheeloffsetrear,  from = 2, to = 3 },
    }) do
        if type(axle.source) == 'table' then
            for wheel = axle.from, axle.to do
                local value = tonumber(axle.source[tostring(wheel)])

                if value and math.abs(value) > 0.001 and not inWork(vehicle, wheel) then
                    SetVehicleWheelXOffset(vehicle, wheel, safeOffset(value))
                end
            end
        end
    end

    for _, axle in ipairs(CAMBER_AXLES) do
        local value = camberOf(stancer, axle)

        if value and (force or math.abs(value) > 0.001) then
            if not inWork(vehicle, axle.left) then
                SetVehicleWheelYRotation(vehicle, axle.left, value)
            end
            if not inWork(vehicle, axle.right) then
                SetVehicleWheelYRotation(vehicle, axle.right, -value)
            end
        end
    end
end

--- Set everything on the suspension that stays in place after one pass.
---
--- Returns whether the vehicle's wheel system was ready. For someone else's
--- car that was just streamed in it often is not yet: then height and offset
--- are set but width and size are not, and the caller must try again shortly.
---
--- 'preview' is the editor. Two differences from installing:
---   - It also sets stock values (height 0, width/size 1.0). In normal
---     operation those mean "not adjusted" and are left alone; in the editor
---     that meant a slider pulled back towards stock moved nothing on the car.
---   - It does not mount rims. Width and size only work with tuning rims; the
---     editor locks both sliders with a hint instead of bolting different rims
---     onto the customer's car unasked while dragging.
local function applyStancer(vehicle, data, preview)
    local stancer = data.stancer and data.stancer_profile or nil
    if not stancer then return false end
    if NOT_STANCEABLE[GetVehicleClass(vehicle)] then return false end

    -- Set first, THEN read the state: someone else's vehicle that was just
    -- streamed in would otherwise wrongly report a missing mod kit.
    SetVehicleModKit(vehicle, 0)

    -- Some add-on models are so broken that GTA builds neither a mod kit nor a
    -- wheel system for them. Height and offset still mostly work.
    -- Deliberately NOT remembered per model: while streaming, a wheel briefly
    -- looks broken and is fine seconds later.
    local broken = GetVehicleModKit(vehicle) == 65535 or GetVehicleWheelSize(vehicle) <= 0.001
    local ready = false

    local width = tonumber(stancer.wheelwidth) or 1.0
    local size = tonumber(stancer.wheelsize) or 1.0
    local changed = math.abs(width - 1.0) > 0.001 or math.abs(size - 1.0) > 0.001

    if not broken then
        if preview then
            -- Only with rims that are already fitted (see above).
            if GetVehicleMod(vehicle, 23) >= 0 then
                SetVehicleWheelWidth(vehicle, width)
                SetVehicleWheelSize(vehicle, size)
            end
            ready = true
        elseif not changed then
            -- Nothing adjusted: nothing to mount.
            ready = true
        elseif GetVehicleMod(vehicle, 23) >= 0 then
            if math.abs(width - 1.0) > 0.001 then SetVehicleWheelWidth(vehicle, width) end
            if math.abs(size - 1.0) > 0.001 then SetVehicleWheelSize(vehicle, size) end

            ready = true
        end
    end

    local height = tonumber(stancer.height) or 0.0
    if preview or math.abs(height) > 0.001 then
        -- Inverted sign: a positive value in the editor means higher.
        SetVehicleSuspensionHeight(vehicle, -height)
    end

    applyOffsets(vehicle, stancer, preview)

    return ready
end

--- What this vehicle's wheels allow for width and size.
---
---   'ok'     Tuning rims fitted, both sliders work.
---   'stock'  Stock rims: the sliders only work with tuning rims.
---   'none'   The model's wheel system is broken; nothing ever works there.
function TuningFx.wheelSupport(vehicle)
    if not valid(vehicle) or NOT_STANCEABLE[GetVehicleClass(vehicle)] then return 'none' end

    SetVehicleModKit(vehicle, 0)

    if GetVehicleModKit(vehicle) == 65535 or GetVehicleWheelSize(vehicle) <= 0.001 then
        return 'none'
    end

    return GetVehicleMod(vehicle, 23) >= 0 and 'ok' or 'stock'
end

local function anyWheelInWork(vehicle)
    for wheel = 0, 3 do
        if inWork(vehicle, wheel) then return true end
    end
    return false
end

local function remountRims(vehicle)
    local front = GetVehicleMod(vehicle, 23)
    if front < 0 then return false end

    local wheelType = GetVehicleWheelType(vehicle)
    local letters = GetVehicleModVariation(vehicle, 23)

    SetVehicleMod(vehicle, 23, -1, false)
    SetVehicleWheelType(vehicle, wheelType)
    SetVehicleMod(vehicle, 23, front, letters)
    return true
end

local stockCache = {}

function TuningFx.stockWheels(vehicle)
    if TuningFx.wheelSupport(vehicle) ~= 'ok' or anyWheelInWork(vehicle) then return nil end

    local key = ('%d|%d|%d'):format(GetEntityModel(vehicle), GetVehicleWheelType(vehicle),
        GetVehicleMod(vehicle, 23))
    if stockCache[key] then return stockCache[key] end

    local width, size = GetVehicleWheelWidth(vehicle), GetVehicleWheelSize(vehicle)
    if not remountRims(vehicle) then return nil end

    local stock = {
        wheelwidth = GetVehicleWheelWidth(vehicle) + 0.0,
        wheelsize = GetVehicleWheelSize(vehicle) + 0.0,
    }

    SetVehicleWheelWidth(vehicle, width)
    SetVehicleWheelSize(vehicle, size)

    if stock.wheelwidth <= 0.001 or stock.wheelsize <= 0.001 then return nil end

    stockCache[key] = stock
    return stock
end

--- Put a suspension back to stock visually.
---
--- Physics pulls the wheel offsets back by itself as soon as nobody reapplies
--- them, camber too. Width, size and height do not: they stay until someone
--- resets them. Without this, a car looks as before after the suspension is
--- removed until the next respawn, although the customer paid for it.
local function resetStancer(vehicle)
    if not valid(vehicle) then return end
    if NOT_STANCEABLE[GetVehicleClass(vehicle)] then return end

    SetVehicleModKit(vehicle, 0)

    -- Wheels that are currently taken off are left alone; otherwise a wheel
    -- would stand upright on the car again mid-task while the mechanic holds it.
    --
    -- So that they still return to stock, their REMEMBERED initial value is
    -- neutralised. Otherwise 'putWheelBack' would bolt the old stance offset back
    -- on right after, and the car would stand on three stock wheels and one
    -- stanced one until the next respawn, because no second 'resetStancer'
    -- comes: the vehicle is already out of 'held' by then.
    if Wheels and Wheels.neutralise then Wheels.neutralise(vehicle) end

    for wheel = 0, 3 do
        if not inWork(vehicle, wheel) then
            SetVehicleWheelXOffset(vehicle, wheel, 0.0)
        end
    end

    SetVehicleSuspensionHeight(vehicle, 0.0)

    if GetVehicleMod(vehicle, 23) >= 0 then
        if not anyWheelInWork(vehicle) then remountRims(vehicle) end
    elseif GetVehicleWheelSize(vehicle) > 0.001 then
        SetVehicleWheelWidth(vehicle, 1.0)
        SetVehicleWheelSize(vehicle, 1.0)
    end

    for wheel = 0, 3 do
        if not inWork(vehicle, wheel) then
            SetVehicleWheelYRotation(vehicle, wheel, 0.0)
        end
    end
end

-- ── Keeping the suspension in place ──────────────────────────────────────
--
-- This is the only place in the whole script with real running costs, and it
-- is split into three parts because the three parts differ in cost
-- (rule 8.4):
--
--   Scan     Which vehicles in range have a suspension at all? Iterating all
--            vehicles is expensive but changes slowly, so it runs every two
--            seconds, with a distance filter and an upper limit.
--
--   Hold     Only wheel offset and camber, which GTA pulls back on every
--            physics step. Cheap per vehicle but must run every frame, so it
--            only gets the vehicles from the scan and sleeps when there are
--            none.
--
--   Set      Width, size, height. Expensive, but stays in place after one
--            pass, so it only runs when a vehicle has newly arrived or its
--            profile has changed.
--
-- Without this split, a car meet with twenty lowered cars costs frames per
-- second on EVERY machine nearby, even for those who drive none of them.

local held = {}         -- entity -> { profile, signature, pending, tries }
local previews = {}     -- entity -> profile, from the editor; ignores range
local holding = false
local scanning = false

local function stanceConfig()
    return config().stance or {}
end

--- How to tell that something changed on the suspension that is NOT reapplied
--- every frame. If only a wheel offset or the camber changes, the hold loop is
--- enough and the expensive pass is skipped.
---
--- Camber is not part of it: like the wheel offset it is set every frame
--- (applyOffsets); the expensive pass has nothing to do with it.
local function signatureOf(profile)
    return ('%s|%s|%s'):format(
        tostring(profile.wheelwidth), tostring(profile.wheelsize),
        tostring(profile.height))
end

local function holdLoop()
    if holding then return end
    holding = true

    CreateThread(function()
        local interval = stanceConfig().holdIntervalMs or 0

        while next(held) or next(previews) do
            for vehicle, entry in pairs(held) do
                if valid(vehicle) then
                    -- Distant vehicles less often. 'every' comes from the scan and is 1
                    -- for everything in full range.
                    entry.tick = (entry.tick or 0) + 1

                    if entry.tick >= (entry.every or 1) then
                        entry.tick = 0
                        applyOffsets(vehicle, entry.profile)
                    end
                else
                    held[vehicle] = nil
                end
            end

            for vehicle, profile in pairs(previews) do
                if valid(vehicle) then
                    applyOffsets(vehicle, profile, true)
                else
                    previews[vehicle] = nil
                end
            end

            Wait(interval)
        end

        holding = false
    end)
end

--- The expensive pass, for the vehicles that need it.
---
--- Someone else's vehicle that was just streamed in often does not take it
--- yet; its wheel system simply is not loaded. Then it stays marked and is
--- retried shortly, until it takes effect or the attempts run out.
local function fullLoop()
    CreateThread(function()
        local settings = stanceConfig()

        while true do
            -- Nothing marked: sleep long instead of running over an empty table
            -- every half second (rule 8.1).
            if next(held) == nil then
                Wait(1000)
                goto continue
            end

            local retry = false

            for vehicle, entry in pairs(held) do
                if not valid(vehicle) then
                    held[vehicle] = nil
                elseif entry.pending then
                    local ok = applyStancer(vehicle,
                        { stancer = true, stancer_profile = entry.profile })

                    entry.tries = (entry.tries or 0) + 1

                    if ok or entry.tries >= (settings.maxTries or 40) then
                        entry.pending = false
                    else
                        retry = true
                    end
                end
            end

            Wait(retry and (settings.retryIntervalMs or 150) or 500)

            ::continue::
        end
    end)
end

--- Add a vehicle to the hold list or refresh it.
local function track(vehicle, profile, every)
    local signature = signatureOf(profile)
    local entry = held[vehicle]

    if entry and entry.signature == signature then
        entry.profile = profile
        if every then entry.every = every end
        return
    end

    held[vehicle] = {
        profile = profile,
        signature = signature,
        pending = true,
        tries = 0,
        -- How often this vehicle may be skipped before it is due again. Comes
        -- from the distance, see scanLoop.
        every = (entry and entry.every) or 1,
        tick = 0,
    }
end

local function wheelsDrifted(vehicle, profile)
    if GetVehicleMod(vehicle, 23) < 0 or GetVehicleWheelSize(vehicle) <= 0.001 then return false end

    local width = tonumber(profile.wheelwidth) or 1.0
    local size = tonumber(profile.wheelsize) or 1.0

    if math.abs(width - 1.0) > 0.001 and math.abs(GetVehicleWheelWidth(vehicle) - width) > 0.01 then
        return true
    end

    return math.abs(size - 1.0) > 0.001 and math.abs(GetVehicleWheelSize(vehicle) - size) > 0.01
end

--- The scan. It is the reason a car meet stays affordable: distance filter,
--- upper limit, and the state bag as a pre-filter; a vehicle without a
--- suspension is not touched at all.
local function scanLoop()
    if scanning then return end
    scanning = true

    CreateThread(function()
        while true do
            local settings = stanceConfig()
            Wait(settings.scanIntervalMs or 2000)

            if config().enabled then
                local origin = GetEntityCoords(PlayerPedId())
                local range = settings.range or 50.0
                local limit = settings.maxVehicles or 12

                -- Collect first, then sort by distance: the upper limit should serve
                -- the NEAREST vehicles, not those the vehicle pool happens to list
                -- first.
                local candidates = {}

                for _, vehicle in ipairs(GetGamePool('CVehicle')) do
                    if valid(vehicle) and not NOT_STANCEABLE[GetVehicleClass(vehicle)] then
                        local distance = #(origin - GetEntityCoords(vehicle))

                        if distance <= range then
                            local data = stateOf(vehicle)
                            local profile = data and data.stancer and data.stancer_profile

                            if profile then
                                candidates[#candidates + 1] =
                                    { vehicle = vehicle, distance = distance, profile = profile }
                            end
                        end
                    end
                end

                table.sort(candidates, function(a, b) return a.distance < b.distance end)

                local seen = {}

                local fullRate = settings.fullRateRange or range

                for index = 1, math.min(#candidates, limit) do
                    local candidate = candidates[index]
                    seen[candidate.vehicle] = true

                    -- Near: every pass. Further away: every second one. Even further:
                    -- every fourth. The difference is no longer visible there, but it
                    -- still saves work.
                    local every = 1
                    if candidate.distance > fullRate * 2 then
                        every = 4
                    elseif candidate.distance > fullRate then
                        every = 2
                    end

                    track(candidate.vehicle, candidate.profile, every)

                    local entry = held[candidate.vehicle]
                    if entry and not entry.pending and not previews[candidate.vehicle]
                        and wheelsDrifted(candidate.vehicle, entry.profile) then
                        entry.pending = true
                        entry.tries = 0
                    end
                end

                -- Whoever drops out is released. It is only reset if its suspension
                -- is really gone; on a mere distance exit the car would otherwise
                -- flicker as soon as someone moves at the edge of the range.
                for vehicle in pairs(held) do
                    if not seen[vehicle] then
                        if valid(vehicle) then
                            local data = stateOf(vehicle)
                            if not (data and data.stancer and data.stancer_profile) then
                                resetStancer(vehicle)
                            end
                        end

                        held[vehicle] = nil
                    end
                end

                if next(held) then holdLoop() end
            end

            -- Clean up the removal tracking lists: vehicle handles are reused,
            -- and a stale entry would otherwise switch off the light of someone
            -- else's car.
            for vehicle in pairs(neonLit) do
                if not valid(vehicle) then neonLit[vehicle] = nil end
            end
            for vehicle in pairs(xenonLit) do
                if not valid(vehicle) then xenonLit[vehicle] = nil end
            end

            -- For the same reason the taken-off wheels (client/work/wheels.lua):
            -- an entry that survived a runtime error would make the hold loop
            -- skip a wheel of someone else's car forever.
            if Wheels and Wheels.sweep then Wheels.sweep() end
        end
    end)

    fullLoop()
end

--- Reapply width, size, camber and height on the next pass even though the
--- profile has not changed.
---
--- Needed after NOS and drift mode: power, boost and drift natives reset
--- GTA's wheel system, and the expensive pass only ran on a signature change,
--- so the car stood at stock height afterwards.
function TuningFx.reapply(vehicle)
    local entry = vehicle and held[vehicle]
    if not entry then return end

    entry.pending = true
    entry.tries = 0
end

--- Show a suspension without saving it. The difference from installing: stock
--- values are set here too, otherwise pulling a slider back to stock moves
--- nothing (see applyStancer).
---
--- The preview lives next to the hold list, not in it: it belongs to the
--- editor, applies only on this machine and must not be cleared by the upper
--- limit or the scan.
function TuningFx.previewStancer(vehicle, profile)
    if not valid(vehicle) or type(profile) ~= 'table' then return end

    applyStancer(vehicle, { stancer = true, stancer_profile = profile }, true)
    previews[vehicle] = profile
    holdLoop()
end

--- Hard-reset a state once without holding it. For the editor when leaving
--- without saving: width, size and height from the preview would otherwise
--- stay, because the hold loop does not touch them and the expensive pass
--- does not run for an unchanged profile.
function TuningFx.restoreStancer(vehicle, profile)
    if not valid(vehicle) or type(profile) ~= 'table' then return end

    applyStancer(vehicle, { stancer = true, stancer_profile = profile }, true)
end

--- End the preview. What is visible afterwards is again up to the state bag.
function TuningFx.stopPreview(vehicle)
    if not vehicle then
        previews = {}
        return
    end

    previews[vehicle] = nil
end

-- ── Neon patterns ────────────────────────────────────────────────────────
--
-- Taken over from te_tuner. They only run on the machine that starts them,
-- and only while the player sits in the vehicle: it is a gimmick at the
-- wheel, not a state anyone needs to save. Only the custom patterns
-- themselves are saved ('rgb_profiles.custom_presets').
--
-- Two formats, one runner:
--   fixed (Config.Tuning.neonAnimations)  { zones = 'all' | { 'left', ... }, wait }
--   custom (te_tuner, patterns 5-8)       { color, zones = { left = true, ... },
--                                           durationMs, pauseMs }

local ZONE_INDEX = { left = 0, right = 1, front = 2, rear = 3 }

--- Which pattern is running, or nil. For the display in the vehicle menu.
function TuningFx.currentNeonAnimation()
    return animVehicle and animId or nil
end

--- Stop the pattern and show what the saved state says.
function TuningFx.stopNeonAnimation()
    local vehicle = animVehicle
    haltAnimation()

    if valid(vehicle) then
        local data = stateOf(vehicle)
        if data then applyNeon(vehicle, data) end
    end
end

function TuningFx.neonAnimations()
    return config().neonAnimations or {}
end

local function patternLimits()
    local settings = config().neonPatterns or {}
    return settings.durationMs or { min = 50, max = 5000, default = 400 },
        settings.pauseMs or { min = 0, max = 5000, default = 0 }
end

local function ms(value, bounds)
    return math.floor(math.max(bounds.min, math.min(bounds.max,
        tonumber(value) or bounds.default)))
end

--- Bring a step into the shape the runner knows: which tubes (slot 0-3),
--- which colour (nil = the current one), how long on, how long paused.
local function normalizeStep(step)
    if type(step) ~= 'table' then return nil end

    local durations, pauses = patternLimits()
    local on = {}

    if step.zones == 'all' then
        on = { [0] = true, [1] = true, [2] = true, [3] = true }
    elseif type(step.zones) == 'table' then
        -- List ('left', 'rear') or switches ({ left = true }).
        for _, zone in ipairs(step.zones) do
            local slot = ZONE_INDEX[zone]
            if slot then on[slot] = true end
        end
        for zone, slot in pairs(ZONE_INDEX) do
            if step.zones[zone] == true then on[slot] = true end
        end
    end

    return {
        on = on,
        color = type(step.color) == 'table' and Tuning.neonColor(step.color) or nil,
        duration = ms(step.durationMs or step.wait, durations),
        pause = ms(step.pauseMs, pauses),
    }
end

--- The steps of a pattern: from the config, from the custom patterns on the
--- vehicle ('custom:5') or passed directly (preview in the editor).
local function patternSteps(data, id, pattern)
    local source = pattern

    if not source and type(id) == 'string' then
        local slot = id:match('^custom:(%d+)$')

        if slot then
            local presets = data.rgb_profiles and data.rgb_profiles.custom_presets
            source = type(presets) == 'table' and presets[slot] or nil
        else
            for _, entry in ipairs(TuningFx.neonAnimations()) do
                if entry.id == id then source = entry break end
            end
        end
    end

    if type(source) ~= 'table' or type(source.steps) ~= 'table' then return nil end

    local steps = {}
    for _, step in ipairs(source.steps) do
        local clean = normalizeStep(step)
        if clean then steps[#steps + 1] = clean end
    end

    return #steps > 0 and steps or nil
end

local function setZones(vehicle, on)
    for slot = 0, 3 do
        SetVehicleNeonLightEnabled(vehicle, slot, on[slot] == true)
    end
end

--- Start a pattern. 'id' is an id from Config.Tuning.neonAnimations or
--- 'custom:<slot>'; 'pattern' is a pattern that is not saved (yet), i.e. the
--- preview in the editor.
---
--- Returns whether it runs, and otherwise the reason: 'neon_off' means the
--- neon is switched off. A pattern does not switch it on; it must respect the
--- switch.
function TuningFx.startNeonAnimation(vehicle, id, pattern)
    TuningFx.stopNeonAnimation()

    if not config().enabled or not valid(vehicle) or not (id or pattern) then return false end

    local data = stateOf(vehicle)
    if not data or not data.rgb then return false end

    local state = data.rgb_state or {}
    if state.enabled ~= true then return false, 'neon_off' end

    local steps = patternSteps(data, id, pattern)
    if not steps then return false end

    animToken = animToken + 1
    animVehicle, animId = vehicle, id or 'preview'
    animColor = state.color or { r = 255, g = 255, b = 255 }

    local token = animToken

    CreateThread(function()
        local index = 1

        while token == animToken and valid(vehicle) and TE.cache.vehicle == vehicle do
            local step = steps[index]
            local color = step.color or animColor or { r = 255, g = 255, b = 255 }

            SetVehicleNeonLightsColour(vehicle, color.r, color.g, color.b)
            setZones(vehicle, step.on)

            Wait(step.duration)

            -- The pause: all tubes off. Only if this run is still current;
            -- otherwise it switches off the light of the saved state.
            if step.pause > 0 and token == animToken then
                setZones(vehicle, {})
                Wait(step.pause)
            end

            index = index % #steps + 1
        end

        -- Got out or moved on to another pattern: the saved state applies again. Only if this
        -- run is still the current one; otherwise it clears the pattern of the
        -- next one.
        if token == animToken then TuningFx.stopNeonAnimation() end
    end)

    return true
end

-- ── Applying ─────────────────────────────────────────────────────────────

local function applyAll(vehicle, data)
    applyNeon(vehicle, data)
    applyXenon(vehicle, data)

    -- The speedometer in te_hud: what is installed and what of it is on. All
    -- paths meet here: the state bag, entering, and the freshly confirmed state
    -- after a key press ('TuningFx.applyData'), which is a blink ahead of the
    -- bag. For anything that is not the player's own vehicle at the wheel,
    -- 'Condition.tuning' bails out by itself.
    if Condition and Condition.tuning then Condition.tuning(vehicle, data) end

    if data.stancer and data.stancer_profile then
        -- NOT applyStancer directly: that is the expensive pass with mod kit,
        -- rim check and handling probes. 'track' remembers the profile and only
        -- marks it for setting when something really changed; fullLoop does
        -- the rest.
        --
        -- Otherwise the expensive path would run on EVERY bag update, and there
        -- is one for every tuning change on every vehicle nearby.
        track(vehicle, data.stancer_profile)
        holdLoop()
    else
        -- The suspension is gone: first out of the hold list, then visually
        -- back. The order matters, otherwise the hold loop puts everything back
        -- in the next frame.
        if held[vehicle] then
            held[vehicle] = nil
            resetStancer(vehicle)
        end
    end
end

--- Apply a state that is not in the state bag yet. Needed after a toggle in
--- the vehicle menu: the server has already returned the new state, but it is
--- only distributed a blink later.
function TuningFx.applyData(vehicle, data)
    if not config().enabled or not valid(vehicle) or type(data) ~= 'table' then return end

    applyAll(vehicle, data)
end

--- Bring everything the state says onto the vehicle.
function TuningFx.apply(vehicle)
    if not config().enabled or not valid(vehicle) then return end

    local data = stateOf(vehicle)
    if not data then return end

    applyAll(vehicle, data)
end

--- What is installed on this vehicle, for anything that asks.
function TuningFx.stateOf(vehicle)
    if not valid(vehicle) then return nil end

    return stateOf(vehicle)
end

AddStateBagChangeHandler(BAG, nil, function(bagName, _, value)
    if not config().enabled or type(value) ~= 'table' then return end
    if not bagName:find('^entity:') then return end

    -- The state can arrive before the vehicle is streamed in here.
    --
    -- The wait interval grows: if the car is not there after half a second, it
    -- is usually not nearby at all, and a quarter-second tick is not worth it.
    -- Otherwise each such thread would spin forty rounds, and with a workshop
    -- tuning several vehicles in a row they would pile up.
    local vehicle = GetEntityFromStateBagName(bagName)
    if valid(vehicle) then return TuningFx.applyData(vehicle, value) end

    CreateThread(function()
        local wait = 250

        for _ = 1, 8 do
            Wait(wait)

            local entity = GetEntityFromStateBagName(bagName)
            if valid(entity) then return TuningFx.apply(entity) end

            wait = math.min(wait * 2, 2000)
        end
    end)
end)

-- Check once more on entering. The bag is already there, but nothing has
-- changed, so no handler fires.
--
-- And only HERE is the server asked when there is no bag at all: the vehicle
-- someone sits in is one. Every streamed vehicle would be hundreds per
-- second, NPC traffic included; see server/vehicle/tuning.lua.
TE.onCache('vehicle', function(vehicle)
    if not config().enabled then return end

    TuningFx.stopNeonAnimation()

    if not vehicle then return end

    if stateOf(vehicle) then
        TuningFx.apply(vehicle)
        return
    end

    local netId = NetworkGetNetworkIdFromEntity(vehicle)
    if netId and netId ~= 0 then
        TriggerServerEvent('te_mechanic:requestTuning', netId)
    end
end)

--- What a vehicle that was just streamed in needs right away.
---
--- Someone else's car already carries its state in the bag, but nothing has
--- changed there, so no bag handler fires. Neon and xenon therefore have to be
--- set here; the suspension NOT, the scan picks it up on the next pass
--- (rule 8.4).
---
--- Public because there should be exactly ONE 'entityStreamIn' handler: the
--- event fires for every ped and object, not just vehicles, and two handlers
--- mean two type checks and two bag reads per streamed car. The indicator
--- hooks in as well, see client/vehicle/carmenu.lua.
function TuningFx.onStreamIn(entity)
    if not config().enabled then return end

    local data = stateOf(entity)
    if not data then return end

    applyNeon(entity, data)
    applyXenon(entity, data)
end

CreateThread(function()
    if config().enabled then scanLoop() end
end)
