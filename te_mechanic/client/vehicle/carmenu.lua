CarMenu = {}

-- The vehicle controls at the wheel, taken over from te_tuner.
--
-- There it was a separate tablet with its own UI. Here it is a panel of the
-- workshop UI like any other - one UI for everything to do with a vehicle.
--
-- What the menu shows depends on the vehicle: a motorbike has no doors, a
-- trailer no indicators, and a car without nitrous needs no button for it.
-- So everything is read from the vehicle on opening, not guessed.

local open = false
local vehicle = nil

-- Classes without real doors and without indicators.
local NO_DOORS = { [8] = true, [13] = true }
local NO_INDICATORS = {
    [8] = true, [13] = true, [14] = true, [15] = true, [16] = true,
    [19] = true, [21] = true,
}

local DOOR_BONES = { [0] = 'door_dside_f', [1] = 'door_pside_f',
                     [2] = 'door_dside_r', [3] = 'door_pside_r' }
local WINDOW_BONES = { [0] = 'window_lf', [1] = 'window_rf',
                       [2] = 'window_lr', [3] = 'window_rr' }
local DOOR_LABELS = { [0] = L('vehicle.door_fl'), [1] = L('vehicle.door_fr'),
                      [2] = L('vehicle.door_rl'), [3] = L('vehicle.door_rr') }

local function valid(entity)
    return entity and entity ~= 0 and DoesEntityExist(entity)
end

local function hasBone(entity, name)
    return name ~= nil and GetEntityBoneIndexByName(entity, name) ~= -1
end

local function isOpen(entity, door)
    return GetVehicleDoorAngleRatio(entity, door) > 0.1
end

--- Is the engine running?
---
--- On some vehicles BOTH answers of the game are wrong, in opposite ways:
---
--- * 'GetIsVehicleEngineRunning' reported 'false' throughout while the engine
---   ran. The button therefore always sent "on" and could never switch off.
--- * The RPM then stayed at 0.20 - the idle value - although the engine was
---   off. Used as a fallback that meant always "running", and the button could
---   no longer switch on.
---
--- So what WE switched last counts. That is the only value that does not have
--- to guess: we gave the command.
---
--- It is remembered only for the vehicle the player is sitting in. If he gets
--- out or changes car, the note is dropped and the game's answer applies again
--- - correct on entering, because GTA starts the engine by itself then.
local wantedEntity, wantedState = nil, nil

local function rememberEngine(entity, on)
    wantedEntity, wantedState = entity, on
end

local function forgetEngine()
    wantedEntity, wantedState = nil, nil
end

local function engineRunning(entity)
    if wantedEntity == entity and wantedState ~= nil then return wantedState end

    if GetIsVehicleEngineRunning(entity) == true then return true end

    return (GetVehicleCurrentRpm(entity) or 0.0) > 0.05
end

--- Are the lights on? The native returns three values, and the second is a
--- BOOLEAN, not 1 - comparing it with 1 never matched.
local function lightsOn(entity)
    local _, on = GetVehicleLightsState(entity)
    return on == true or on == 1
end

--- Doors and windows, but only those this model really has. A button for a
--- door the model does not have does nothing when pressed and looks like a
--- bug.
local function openings(entity)
    local class = GetVehicleClass(entity)
    local count = NO_DOORS[class] and 0 or GetNumberOfVehicleDoors(entity)

    local doors, windows = {}, {}

    for index = 0, math.min(count - 1, 3) do
        if hasBone(entity, DOOR_BONES[index]) then
            doors[#doors + 1] = {
                index = index,
                label = DOOR_LABELS[index],
                open = isOpen(entity, index),
            }

            if hasBone(entity, WINDOW_BONES[index]) then
                windows[#windows + 1] = {
                    index = index,
                    label = DOOR_LABELS[index],
                    open = not IsVehicleWindowIntact(entity, index),
                }
            end
        end
    end

    return doors, windows
end

local function seats(entity)
    local ped = PlayerPedId()
    local list = {}

    for index = -1, GetVehicleMaxNumberOfPassengers(entity) - 1 do
        local occupant = GetPedInVehicleSeat(entity, index)

        list[#list + 1] = {
            index = index,
            label = index == -1 and L('vehicle.seat_driver') or L('vehicle.seat', index + 1),
            occupied = occupant ~= 0,
            current = occupant == ped,
        }
    end

    return list
end

local function condition(entity)
    local function percent(value, of)
        return math.floor(math.max(0, math.min(100, (value / of) * 100.0)))
    end

    return {
        engine = percent(GetVehicleEngineHealth(entity), 1000.0),
        body = percent(GetVehicleBodyHealth(entity), 1000.0),
        fuel = math.floor(math.max(0, math.min(100, GetVehicleFuelLevel(entity)))),
    }
end

--- The last known tuning state. After a toggle it is already here while the
--- state bag is still on its way from the server - without it the bar showed
--- the state from BEFORE the click, and one had to press twice.
local tuningOverride = nil

--- May this player use the tuning editors? Only illegal tuners on duty
--- (Permissions.canTune). Neon, xenon and antilag are switched by any driver
--- himself - that does not depend on this.
function CarMenu.canTune()
    local data = { job = PlayerJob(), identifier = TE.getCharacterId() }
    return Permissions.canTune(data.job)
end

--- May this player switch his installed tuning OFF?
---
--- The decision is in Config.Tuning.customerMayDisable - including why. A
--- tuner on duty may still do everything, just like in the server check
--- (server/vehicle/tuning.lua, 'tuningSet'). Recolouring, tubes, saved
--- colours and patterns do not depend on this.
local function mayDisable()
    return Config.Tuning.customerMayDisable == true or CarMenu.canTune()
end

--- The xenon colours to choose from: the stock colour first, then the
--- game's thirteen. From the config and not from the UI, so the index the
--- server checks (Tuning.isXenonColor) and the colour field come from the
--- same list.
local function xenonColors()
    local list = {}

    if Config.XenonStandard then list[1] = Config.XenonStandard end

    for _, entry in ipairs((Config.ColorPresets or {}).xenon or {}) do
        list[#list + 1] = entry
    end

    return list
end

--- What the pattern editor needs to know: which slots, how many steps, and
--- the time limits. The server checks the same numbers when saving.
local function patternSettings()
    local settings = Config.Tuning.neonPatterns or {}

    return {
        slots = Tuning.neonPatternSlots(),
        maxSteps = settings.maxSteps or 24,
        durationMs = settings.durationMs,
        pauseMs = settings.pauseMs,
    }
end

local function driftEnabled()
    local esp = Config.Tuning.esp
    return esp ~= nil and esp.enabled == true and esp.drift ~= nil and esp.drift.enabled == true
end

local function payload(entity)
    local doors, windows = openings(entity)
    local class = GetVehicleClass(entity)
    -- NOT 'NO_INDICATORS[class] and nil or (...)' - in Lua that ALWAYS yields
    -- the right branch because nil is falsy. The exception list would have no
    -- effect, and a bicycle would show indicator buttons that do nothing.
    local indicators
    if not NO_INDICATORS[class] then
        indicators = Entity(entity).state.indicate or { false, false }
    end

    return {
        plate = Const.Plate(GetVehicleNumberPlateText(entity)),
        doors = doors,
        windows = windows,
        seats = seats(entity),
        hood = hasBone(entity, 'bonnet') and { open = isOpen(entity, 4) } or nil,
        trunk = hasBone(entity, 'boot') and { open = isOpen(entity, 5) } or nil,
        -- 'IsVehicleEngineOn' does not exist. Calling it returned nil, so the
        -- engine could only be switched on, never off.
        engineOn = engineRunning(entity),
        lightsOn = lightsOn(entity),
        indicators = indicators and { left = indicators[1] == true, right = indicators[2] == true } or nil,
        condition = condition(entity),
        tuning = tuningOverride or TuningFx.stateOf(entity),
        isDriver = GetPedInVehicleSeat(entity, -1) == PlayerPedId(),
        engineKey = 'G',
        -- The keys for antilag and underglow, like 'engineKey' the default
        -- binding from TE.command/TE.keybind (below in this file). The panel
        -- names them - otherwise nobody would find out.
        antilagKey = 'K',
        neonKey = 'U',
        -- The neon patterns. They are not saved and therefore are not part
        -- of the tuning state but next to it: the running pattern and the
        -- list of what exists.
        neonAnimations = TuningFx.neonAnimations(),
        neonAnimation = TuningFx.currentNeonAnimation(),
        neonPatterns = patternSettings(),
        xenonColors = xenonColors(),
        -- Whether antilag needs a control unit is decided by the config. The
        -- panel gets the answer so the rule is not written down twice.
        controlUnitRequired = Config.Tuning.controlUnitRequired == true,
        -- Whether the editors (suspension, exhaust, purge, backfires) are
        -- shown. The server checks the same when saving.
        canTune = CarMenu.canTune(),
        -- Whether the driver may also switch his lights and antilag OFF.
        -- Lives in the config so the rule is in one place - otherwise the
        -- panel locks the switches and says why.
        mayDisable = mayDisable(),
        -- The key for drift mode (ESP), like 'engineKey' the default binding
        -- from TE.keybind in handling.lua. Without drift mode nothing -
        -- then there is no key to name.
        driftKey = driftEnabled() and 'Shift' or nil,
    }
end

function CarMenu.isOpen()
    return open
end

--- Whoever gets out while the panel is open must not be left with a dead
--- cursor. The watcher runs ONLY while it is open - a half-second tick for a
--- panel that never opens is a wake-up for nothing.
local function watchOpen()
    CreateThread(function()
        while open do
            Wait(500)

            -- CarMenu.close takes the editor along: it belongs to the same
            -- vehicle and would otherwise keep camera and focus.
            if open and not CarMenu.vehicle() then CarMenu.close() end
        end
    end)
end

function CarMenu.close()
    if not open then return end

    -- An open editor belongs to this menu. Without this it stayed after
    -- getting out: editor camera on, focus gone, no way back.
    if TuneEditor and TuneEditor.isOpen() then TuneEditor.close() end

    open = false
    vehicle = nil

    Page.release()
    Page.send({ action = 'vehicleMenuClose' })
end

function CarMenu.open()
    if open then return CarMenu.close() end

    tuningOverride = nil

    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end

    local entity = GetVehiclePedIsIn(ped, false)
    if not valid(entity) then return end

    open = true
    vehicle = entity

    Page.focus()
    Page.send({ action = 'vehicleMenu', menu = payload(entity) })

    watchOpen()
end

--- Send the current state without closing the panel. After every action, so
--- the display does not claim the door is still shut.
function CarMenu.refresh()
    if not open or not valid(vehicle) then return end

    Page.send({ action = 'vehicleMenuUpdate', menu = payload(vehicle) })
end

--- Refresh again when something first has to MOVE.
---
--- Doors, hood and windows need their animation: right after
--- 'SetVehicleDoorOpen' the opening angle is still 0, and the panel would
--- show the hood as closed until the menu was reopened. A single follow-up is
--- not enough for every vehicle, a permanent loop would be waste.
local function refreshSoon()
    CreateThread(function()
        for _, delay in ipairs({ 150, 250, 500 }) do
            Wait(delay)
            if not open then return end
            CarMenu.refresh()
        end
    end)
end

--- The vehicle currently being operated - or nothing if the player got out.
--- Every action asks for it, none relies on the panel still matching the
--- vehicle.
function CarMenu.vehicle()
    if not open or not valid(vehicle) then return nil end

    local ped = PlayerPedId()
    if not IsPedInVehicle(ped, vehicle, false) then return nil end

    return vehicle
end

--- The engine is the one action nobody wants to open a menu for. So it also
--- works without - the same check, just without the detour.
Command('engine', { keymap = { description = L('keymap.engine'), key = 'G' } }, function()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end

    local entity = GetVehiclePedIsIn(ped, false)
    if not valid(entity) or GetPedInVehicleSeat(entity, -1) ~= ped then return end

    CarMenu.setEngine(entity, not engineRunning(entity))

    CarMenu.refresh()
end)

-- Close the menu when the resource stops.
AddEventHandler('onClientResourceStop', function(resource)
    if resource == GetCurrentResourceName() then CarMenu.close() end
end)


-- ── The actions ──────────────────────────────────────────────────────────
--
-- Each checks itself whether the vehicle is still there and the player still
-- sits in it. A panel that stays open while somebody gets out must not open
-- a door any more.

function CarMenu.door(index)
    local entity = CarMenu.vehicle()
    if not entity or type(index) ~= 'number' then return false end

    if isOpen(entity, index) then
        SetVehicleDoorShut(entity, index, false)
    else
        SetVehicleDoorOpen(entity, index, false, false)
    end

    CarMenu.refresh()
    refreshSoon()
    return true
end

--- A window does not open and close but rolls down and back up: GTA only
--- knows 'roll down' and 'roll up'. It is not broken by that.
function CarMenu.window(index)
    local entity = CarMenu.vehicle()
    if not entity or type(index) ~= 'number' then return false end

    if IsVehicleWindowIntact(entity, index) then
        RollDownWindow(entity, index)
    else
        RollUpWindow(entity, index)
    end

    CarMenu.refresh()
    refreshSoon()
    return true
end

--- Engine on or off.
---
--- Two things are not obvious here:
---
--- The THIRD argument must be 'true'. With 'false' a start or stop sequence
--- runs, and it aborts as soon as anything interferes - with the driver in
--- the seat practically always.
---
--- And the fourth argument alone is not enough: GTA turns the key back as
--- long as somebody sits at the wheel. So it is enforced for a short while -
--- until the driver accelerates himself, then he obviously wants to drive.
local engineToken = 0

function CarMenu.setEngine(entity, on)
    if not valid(entity) then return false end

    engineToken = engineToken + 1
    local token = engineToken

    local before = engineRunning(entity)

    rememberEngine(entity, on)
    SetVehicleEngineOn(entity, on, true, not on)

    CreateThread(function()
        local marks = { 0, 100, 500, 1500 }
        local seen = {}

        for index, delay in ipairs(marks) do
            Wait(delay - (marks[index - 1] or 0))
            if not valid(entity) then return end
            seen[#seen + 1] = ('%dms=%s'):format(delay,
                tostring(engineRunning(entity)))
        end

        -- Plate, netId and seat are included: a driver once reported a
        -- RUNNING engine while 'GetIsVehicleEngineRunning' read 'false' here
        -- throughout - then the button always sends "on" and can never switch
        -- off. Without these values one cannot tell whether we read the wrong
        -- vehicle or the native lies.
        local ped = PlayerPedId()

        Log.debug('Engine: wanted %s, before %s, after %s | rpm %.2f, plate %s, netId %s, '
            .. 'model %s, at wheel %s, in vehicle %s, driveable %s, engine %.0f, '
            .. 'tank %.0f, fuel %.1f, body %.0f, net owner %s, token %d',
            tostring(on), tostring(before), table.concat(seen, ' '),
            GetVehicleCurrentRpm(entity) or 0.0,
            tostring(Const.Plate(GetVehicleNumberPlateText(entity) or '')),
            tostring(VehToNet(entity)), tostring(GetEntityModel(entity)),
            tostring(GetPedInVehicleSeat(entity, -1) == ped),
            tostring(GetVehiclePedIsIn(ped, false) == entity),
            tostring(IsVehicleDriveable(entity, false)),
            GetVehicleEngineHealth(entity), GetVehiclePetrolTankHealth(entity),
            GetVehicleFuelLevel(entity), GetVehicleBodyHealth(entity),
            tostring(NetworkGetEntityOwner(entity) == PlayerId()), token)
    end)

    if on then return true end

    CreateThread(function()
        local deadline = GetGameTimer() + 3000

        while GetGameTimer() < deadline do
            if token ~= engineToken then return end
            if not valid(entity) then return end
            if IsControlPressed(0, 71) then return end

            if engineRunning(entity) then
                SetVehicleEngineOn(entity, false, true, true)
            end

            Wait(50)
        end
    end)

    return true
end

function CarMenu.engine()
    local entity = CarMenu.vehicle()

    if not entity then
        Log.debug('Engine: button pressed, but no vehicle (panel open %s)',
            tostring(open))
        return false
    end

    -- Only someone who could drive may switch the engine.
    if GetPedInVehicleSeat(entity, -1) ~= PlayerPedId() then
        Log.debug('Engine: button pressed, but player is not at the wheel')
        return false
    end

    CarMenu.setEngine(entity, not engineRunning(entity))

    CarMenu.refresh()
    return true
end

-- There is deliberately NO light switch.
--
-- 'SetVehicleLights' with 1 (forced off) or 2 (forced on) overrides the H key,
-- and the script never released it - so after one press the lights were
-- nailed for that vehicle for good.
--
-- The third state 0 ("as the game wants") does not work as a switch position:
-- at night the game turns the lights straight back on.
--
-- So lights are done with H, and te_mechanic never touches the headlights.

--- The indicator belongs to the vehicle, not the driver: whoever stands next
--- to it should see it blink too. Hence a state bag - the same name as
--- te_tuner, so other scripts listening to it keep working.
---
--- SETTING it is not enough. Somebody must also listen, otherwise the car
--- blinks only on the driver's machine - see the handler at the bottom of
--- this file.
local function switchIndicators(entity, side)
    if not valid(entity) then return false end

    local state = Entity(entity).state.indicate or { false, false }
    local left, right = state[1] == true, state[2] == true

    if side == 'left' then
        left, right = not left, false
    elseif side == 'right' then
        left, right = false, not right
    elseif side == 'hazard' then
        local on = not (left and right)
        left, right = on, on
    elseif side == 'off' then
        left, right = false, false
    else
        return false
    end

    Entity(entity).state:set('indicate', { left, right }, true)
    return true
end

function CarMenu.indicator(side)
    local entity = CarMenu.vehicle()
    if not entity then return false end

    if not switchIndicators(entity, side) then return false end

    CarMenu.refresh()
    return true
end

--- Indicating without a menu. Nobody opens a panel to turn - which is why the
--- keys sit directly on the arrow keys.
local function indicatorKey(side)
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end

    local entity = GetVehiclePedIsIn(ped, false)
    if not valid(entity) or GetPedInVehicleSeat(entity, -1) ~= ped then return end

    switchIndicators(entity, side)
    CarMenu.refresh()
end

-- Key-only commands (TE.keybind): fixed names, so a player's binding survives a change of language.
TE.keybind('indicator_left', { description = L('keymap.indicator_left'), key = 'LEFT', press = function() indicatorKey('left') end })
TE.keybind('indicator_right', { description = L('keymap.indicator_right'), key = 'RIGHT', press = function() indicatorKey('right') end })
TE.keybind('hazards', { description = L('keymap.hazards'), key = 'DOWN', press = function() indicatorKey('hazard') end })

function CarMenu.seat(index)
    local entity = CarMenu.vehicle()
    if not entity or type(index) ~= 'number' then return false end

    if GetPedInVehicleSeat(entity, index) ~= 0 then return false end

    TaskWarpPedIntoVehicle(PlayerPedId(), entity, index)
    Wait(200)

    CarMenu.refresh()
    return true
end

--- Everything that must be saved goes through the server: it holds the
--- state, writes it and distributes it to everybody nearby. A client setting
--- the state bag itself would lose it on the next entry.
---
--- On a given vehicle, not the one from the panel: the keys (antilag,
--- underglow) switch the same, just without the menu.
local function storeOn(entity, fields)
    if not valid(entity) or type(fields) ~= 'table' then return false end

    local plate = Const.Plate(GetVehicleNumberPlateText(entity))
    local response = TE.callback.await('te_mechanic:tuningSet', plate, fields)

    if type(response) ~= 'table' then return false end

    -- The server sends the new state along. Reading it from the state bag
    -- would be a race the display loses.
    CarMenu.syncTuning(response)

    return true
end

function CarMenu.store(fields)
    -- Without the vehicle menu, the car from the editor: a tuner coming via the
    -- target eye stands outside and has no menu open (client/vehicle/editor.lua).
    local entity = CarMenu.vehicle() or (TuneEditor and TuneEditor.vehicle())
    if not entity then return false end

    return storeOn(entity, fields)
end

--- Take over a freshly confirmed tuning state the menu did not trigger
--- itself. Used by nitrous: it writes the fill level while driving, and the
--- display should notice in case somebody has the panel open.
function CarMenu.syncTuning(data)
    if type(data) ~= 'table' then return end

    -- The override only holds until the state bag catches up. Without that
    -- expiry the panel never showed a change from another source (workshop,
    -- admin), because the remembered state always won.
    tuningOverride = data

    -- The vehicle from the panel - and if none is open, the one the player is
    -- sitting in. Without the second path everything that toggles without the
    -- menu (the keys below, NOS consumption) only took effect once the state
    -- bag caught up.
    local entity = CarMenu.vehicle() or (TuneEditor and TuneEditor.vehicle())

    if not entity then
        local ped = PlayerPedId()
        entity = IsPedInAnyVehicle(ped, false) and GetVehiclePedIsIn(ped, false) or nil
    end

    if valid(entity) then
        TuningFx.applyData(entity, data)
        CarMenu.refresh()
    end
end

-- ── Antilag and underglow by key ─────────────────────────────────────────
--
-- Both are switches needed while driving - and nobody opens a panel for a
-- switch. Like the engine (G) they work without the menu, along the same
-- path: 'te_mechanic:tuningSet'. The server checks the same as for the panel
-- switch - only the driver, only what is installed -; the checks here only
-- spare the player a rejection he cannot interpret.

--- The vehicle the player is driving, with its tuning state. Returning
--- nothing means a notification has already told him why.
local function atTheWheel()
    local ped = PlayerPedId()

    if not IsPedInAnyVehicle(ped, false) then
        Notify.warn('key.not_in_vehicle')
        return nil
    end

    local entity = GetVehiclePedIsIn(ped, false)
    if not valid(entity) then
        Notify.warn('key.not_in_vehicle')
        return nil
    end

    if GetPedInVehicleSeat(entity, -1) ~= ped then
        Notify.warn('key.driver_only')
        return nil
    end

    return entity, TuningFx.stateOf(entity) or {}
end

-- Against key bounce and auto-repeat: every press is a server call, and the
-- state is only settled afterwards. Same pattern as drift mode.
local lastToggle = 0

local function debounced()
    local now = GetGameTimer()
    if now - lastToggle < 400 then return false end

    lastToggle = now
    return true
end

local function toggleAntilag()
    local entity, data = atTheWheel()
    if not entity then return end

    if data.antilag ~= true then return Notify.warn('antilag.not_installed') end

    local on = not (data.antilag_enabled == true)

    -- The customer may not switch it off: the key says why instead of sending
    -- a server call the server rejects.
    if not on and not mayDisable() then return Notify.warn('antilag.locked') end

    -- Without a control unit antilag cannot be switched ON. Off is fine -
    -- the same rule as on the server, see TuningStore.
    if on and Config.Tuning.controlUnitRequired == true and data.controlunit ~= true then
        return Notify.warn('antilag.needs_controlunit')
    end

    if not storeOn(entity, { antilag_enabled = on }) then
        return Notify.error('antilag.toggle_failed')
    end

    Log.debug('Antilag by key %s (%s)', on and 'on' or 'off',
        Const.Plate(GetVehicleNumberPlateText(entity)))

    Notify.info(on and 'antilag.on' or 'antilag.off')
end

local function toggleNeon()
    local entity, data = atTheWheel()
    if not entity then return end

    if data.rgb ~= true then return Notify.warn('neon.not_installed') end

    local state = data.rgb_state or {}
    local on = not (state.enabled == true)

    -- As with antilag: the customer may switch it on, not off.
    if not on and not mayDisable() then return Notify.warn('neon.locked') end

    -- The whole state, only with the switch flipped: the server replaces
    -- 'rgb_state' as a whole, a single field would reset colour and tubes to
    -- their defaults.
    if not storeOn(entity, {
        rgb_state = { enabled = on, color = state.color, zones = state.zones },
    }) then
        return Notify.error('neon.toggle_failed')
    end

    Log.debug('Underglow by key %s (%s)', on and 'on' or 'off',
        Const.Plate(GetVehicleNumberPlateText(entity)))

    Notify.info(on and 'neon.on' or 'neon.off')
end

-- Key-only commands (TE.keybind, fixed names). The toggles run in a thread of
-- their own: both wait for the server's answer (TE.callback.await), and a key
-- command is no place to wait.
--
-- The keys: chosen as free because these are taken: LCONTROL (NOS), LMENU
-- (purge), LSHIFT (drift), X (vehicle menu), G (engine), arrow keys and arrow
-- down (indicators). Rebinding works like all others in the FiveM key bindings.
TE.keybind('teantilag', { description = L('keymap.antilag'), key = 'K', press = function()
    if debounced() then CreateThread(toggleAntilag) end
end })

TE.keybind('teneon', { description = L('keymap.neon'), key = 'U', press = function()
    if debounced() then CreateThread(toggleNeon) end
end })

-- ── Making indicators visible ────────────────────────────────────────────
--
-- Setting the state bag is not enough, somebody has to listen:
-- SetVehicleIndicatorLights only works locally - without this handler the car
-- blinks only on the driver's machine.
--
-- Applied for EVERY vehicle carrying the bag, including our own: then there
-- is only one path that turns the lamps on, and no second one can contradict
-- it.

local function applyIndicators(entity, value)
    if not valid(entity) or type(value) ~= 'table' then return end

    -- 1 is left, 0 is right. Looks swapped, but it is the native's order.
    SetVehicleIndicatorLights(entity, 1, value[1] == true)
    SetVehicleIndicatorLights(entity, 0, value[2] == true)
end

-- When a new tuning state comes from the server, the remembered one no
-- longer applies: otherwise the panel would never show a change from another
-- source (workshop, admin, a second mechanic).
AddStateBagChangeHandler('te_tuning', nil, function(bagName, _, value)
    if type(value) ~= 'table' or not open then return end

    if GetEntityFromStateBagName(bagName) == vehicle then
        tuningOverride = nil
        CarMenu.refresh()
    end
end)

AddStateBagChangeHandler('indicate', nil, function(bagName, _, value)
    local entity = GetEntityFromStateBagName(bagName)
    if not valid(entity) then return end

    applyIndicators(entity, value)

    -- The arrows in the te_hud speedometer. Only for the car the player drives
    -- himself - 'Condition.indicators' checks that.
    if Condition and Condition.indicators then Condition.indicators(entity, value) end
end)

-- A vehicle coming into range with the bag already set triggers no change
-- handler - nothing changed there.
--
-- There is exactly ONE 'entityStreamIn' handler in this resource, and it is
-- here: the event fires for every ped and every object, and two handlers would
-- mean two type checks and two bag reads per streamed car - hundreds per
-- second in NPC traffic.
AddEventHandler('entityStreamIn', function(entity)
    if GetEntityType(entity) ~= 2 then return end

    local value = Entity(entity).state.indicate
    if type(value) == 'table' then applyIndicators(entity, value) end

    TuningFx.onStreamIn(entity)
end)

-- Getting out leaves no indicator running. GTA switches it off anyway as soon
-- as nobody sits at the wheel - without the reset the bag claims the opposite
-- afterwards, and on getting back in nothing blinks although the menu shows
-- it.
TE.onCache('vehicle', function(current, previous)
    -- The remembered engine state only applies to the vehicle one sits in.
    -- On switching or getting out it is dropped, otherwise the next car would
    -- wrongly carry it on (see 'engineRunning').
    forgetEngine()

    if current or not previous then return end

    -- Only if really nobody sits at the wheel any more. On a seat change to
    -- the passenger seat the indicator keeps running.
    if valid(previous) and GetPedInVehicleSeat(previous, -1) == 0 then
        switchIndicators(previous, 'off')
    end
end)


-- ── Interface for the CarPlay ────────────────────────────────────────────
--
-- The vehicle menu (X) goes away; the driver operates underglow, xenon and
-- antilag through the CarPlay. The CarPlay is another resource and calls the
-- exports below. Description for its developers: CARPLAY_EXPORTS.md in this
-- resource's root folder.
--
-- Every export takes the same path as the menu switch: saving goes through
-- 'te_mechanic:tuningSet', and the server checks everything again there (only
-- the driver, only what is installed, switching off only with permission).
-- The checks here only give the CarPlay a reason it can show instead of a
-- silent 'false'.
--
-- The editors (suspension, exhaust, purge, backfires) are NOT included: they
-- are workshop work for illegal tuners and do not belong in the CarPlay.

--- The vehicle the player sits in, and whether he is at the wheel.
local function carplayVehicle()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return nil end

    local entity = GetVehiclePedIsIn(ped, false)
    if not valid(entity) then return nil end

    return entity, GetPedInVehicleSeat(entity, -1) == ped
end

--- Like 'carplayVehicle', but only for the driver - switching happens only at
--- the wheel. Second value: the tuning state, third: the reason for a no.
local function carplayDriver()
    local entity, isDriver = carplayVehicle()
    if not entity then return nil, nil, 'not_in_vehicle' end
    if not isDriver then return nil, nil, 'driver_only' end

    return entity, TuningFx.stateOf(entity) or {}
end

local function carplayRgb(data)
    return Tuning.hasRgb(data) or CarMenu.canTune()
end

local function carplayStore(entity, fields)
    if storeOn(entity, fields) then return true end
    return false, 'rejected'
end

--- The fixed patterns from the config, only id and name. The CarPlay does
--- not need the steps - playback happens here.
local function animationList()
    local list = {}

    for _, entry in ipairs(TuningFx.neonAnimations()) do
        list[#list + 1] = { id = entry.id, label = entry.label }
    end

    return list
end

--- The state of the vehicle the player sits in, prepared so the CarPlay can
--- show it directly. 'nil' if he sits in none.
local function carplayState()
    local entity, isDriver = carplayVehicle()
    if not entity then return nil end

    local data = TuningFx.stateOf(entity) or {}
    local neon = Tuning.neonState(data.rgb_state)
    local profiles = Tuning.neonProfiles(data.rgb_profiles)
    local xenon = Tuning.xenonState(data.xenon_state)

    return {
        plate = Const.Plate(GetVehicleNumberPlateText(entity)),
        isDriver = isDriver,
        mayDisable = mayDisable(),

        neon = {
            installed = data.rgb == true,
            rgb = data.rgb == true and carplayRgb(data),
            rgbNeedsControlUnit = Tuning.rgbDormant(data),
            enabled = neon.enabled,
            color = neon.color,
            zones = neon.zones,
            activeSlot = profiles.active,
            savedColors = profiles.profiles,
            animations = animationList(),
            patterns = profiles.custom_presets or {},
            patternSettings = patternSettings(),
            running = TuningFx.currentNeonAnimation(),
        },

        xenon = {
            installed = xenon.installed,
            enabled = xenon.enabled,
            color = xenon.color,
            colors = xenonColors(),
        },

        antilag = {
            installed = data.antilag == true,
            enabled = data.antilag_enabled == true,
            needsControlUnit = Config.Tuning.controlUnitRequired == true
                and data.controlunit ~= true,
        },
    }
end

exports('GetVehicleTuning', carplayState)

--- Switch neon, recolour, choose tubes. Everything optional:
--- { enabled = true, color = { r, g, b }, zones = { left, right, front, rear } }
exports('SetNeon', function(fields)
    if type(fields) ~= 'table' then return false, 'invalid' end

    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end
    if data.rgb ~= true then return false, 'not_installed' end

    local state = Tuning.neonState(data.rgb_state)
    local enabled = state.enabled
    if fields.enabled ~= nil then enabled = fields.enabled == true end

    local zones = state.zones
    if type(fields.zones) == 'table' then
        zones = {}
        for _, side in ipairs({ 'left', 'right', 'front', 'rear' }) do
            local wanted = fields.zones[side]
            if wanted == nil then wanted = state.zones[side] end
            zones[side] = wanted == true
        end
    end

    -- The same rule as on the server: what is on stays on - deselecting all
    -- tubes counts as switching off too.
    if state.enabled and not mayDisable() then
        if not enabled then return false, 'locked' end
        if not (zones.left or zones.right or zones.front or zones.rear) then
            return false, 'locked'
        end
    end

    local color = type(fields.color) == 'table' and Tuning.neonColor(fields.color) or state.color

    if not carplayRgb(data) then
        if type(fields.color) == 'table' or type(fields.zones) == 'table' then return false, 'needs_rgb' end
        color, zones = state.color, state.zones
    end

    return carplayStore(entity, {
        rgb_state = { enabled = enabled, color = color, zones = zones },
    })
end)

--- Apply a saved colour (slot 1 to Config.Tuning.neonProfiles) to the
--- neon.
exports('UseNeonColor', function(slot)
    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end
    if data.rgb ~= true then return false, 'not_installed' end
    if not carplayRgb(data) then return false, 'needs_rgb' end

    local profiles = Tuning.neonProfiles(data.rgb_profiles)
    local entry = profiles.profiles[tostring(slot)]
    if not entry then return false, 'invalid' end

    local state = Tuning.neonState(data.rgb_state)

    return carplayStore(entity, {
        rgb_profiles = { active = tonumber(slot), profiles = profiles.profiles,
                         custom_presets = profiles.custom_presets },
        rgb_state = { enabled = state.enabled, color = entry.color, zones = state.zones },
    })
end)

--- Save a colour in a slot. Without 'color' the one currently lit; 'label'
--- is optional (at most 24 characters).
exports('SaveNeonColor', function(slot, color, label)
    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end
    if data.rgb ~= true then return false, 'not_installed' end
    if not carplayRgb(data) then return false, 'needs_rgb' end

    local profiles = Tuning.neonProfiles(data.rgb_profiles)
    local key = tostring(slot)
    local entry = profiles.profiles[key]
    if not entry then return false, 'invalid' end

    profiles.profiles[key] = {
        label = type(label) == 'string' and label or entry.label,
        color = type(color) == 'table' and Tuning.neonColor(color)
            or Tuning.neonState(data.rgb_state).color,
    }

    return carplayStore(entity, {
        rgb_profiles = { active = tonumber(slot), profiles = profiles.profiles,
                         custom_presets = profiles.custom_presets },
    })
end)

--- Save a custom pattern in a slot (slots see 'neon.patternSettings.slots').
--- 'pattern' = { label, steps = { ... } }, format in CARPLAY_EXPORTS.md.
--- 'nil' as the pattern clears the slot.
exports('SaveNeonPattern', function(slot, pattern)
    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end
    if data.rgb ~= true then return false, 'not_installed' end
    if not carplayRgb(data) then return false, 'needs_rgb' end

    local key = tostring(slot)
    local known = false
    for _, entry in ipairs(Tuning.neonPatternSlots()) do
        if entry == key then known = true break end
    end
    if not known then return false, 'invalid' end

    local profiles = Tuning.neonProfiles(data.rgb_profiles)
    local presets = profiles.custom_presets or {}

    if pattern == nil then
        presets[key] = nil
    else
        local clean = Tuning.neonPattern(pattern, key)
        if not clean then return false, 'invalid' end
        presets[key] = clean
    end

    return carplayStore(entity, {
        rgb_profiles = { active = profiles.active, profiles = profiles.profiles,
                         custom_presets = presets },
    })
end)

--- Play a pattern: id from 'neon.animations' or 'custom:<slot>'. The same id
--- again or 'nil' stops it. Runs only on this machine and only while the neon
--- is on.
exports('PlayNeonAnimation', function(id)
    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end

    if id == nil or id == TuningFx.currentNeonAnimation() then
        TuningFx.stopNeonAnimation()
        CarMenu.refresh()
        return true
    end

    if type(id) ~= 'string' or #id > 32 then return false, 'invalid' end
    if not carplayRgb(data) then return false, 'needs_rgb' end

    local ok, why = TuningFx.startNeonAnimation(entity, id)
    CarMenu.refresh()

    if ok then return true end
    return false, why or 'invalid'
end)

exports('StopNeonAnimation', function()
    TuningFx.stopNeonAnimation()
    CarMenu.refresh()
    return true
end)

--- Preview a pattern without saving it (for a pattern editor in the
--- CarPlay). Checked as when saving.
exports('PreviewNeonPattern', function(pattern)
    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end
    if not carplayRgb(data) then return false, 'needs_rgb' end

    local clean = Tuning.neonPattern(pattern)
    if not clean then
        TuningFx.stopNeonAnimation()
        return false, 'invalid'
    end

    local ok, why = TuningFx.startNeonAnimation(entity, nil, clean)
    if ok then return true end
    return false, why or 'invalid'
end)

--- Switch and/or recolour xenon: { enabled = true, color = 3 }. Colours see
--- 'xenon.colors' (255 = stock colour).
exports('SetXenon', function(fields)
    if type(fields) ~= 'table' then return false, 'invalid' end

    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end

    local state = Tuning.xenonState(data.xenon_state)
    if not state.installed then return false, 'not_installed' end

    local enabled = state.enabled
    if fields.enabled ~= nil then enabled = fields.enabled == true end
    if state.enabled and not enabled and not mayDisable() then return false, 'locked' end

    local color = state.color
    if fields.color ~= nil then
        if not Tuning.isXenonColor(fields.color) then return false, 'invalid' end
        color = fields.color
    end

    return carplayStore(entity, {
        xenon_state = { installed = true, enabled = enabled, color = color },
    })
end)

exports('SetAntilag', function(on)
    local entity, data, reason = carplayDriver()
    if not entity then return false, reason end
    if data.antilag ~= true then return false, 'not_installed' end

    on = on == true

    if not on and data.antilag_enabled == true and not mayDisable() then
        return false, 'locked'
    end

    if on and Config.Tuning.controlUnitRequired == true and data.controlunit ~= true then
        return false, 'needs_controlunit'
    end

    return carplayStore(entity, { antilag_enabled = on })
end)

-- When the state of the vehicle the player sits in changes - through the
-- CarPlay, the U/K keys, the workshop or an admin - the CarPlay gets the new
-- state as an event. Then it does not have to ask.
AddStateBagChangeHandler('te_tuning', nil, function(bagName, _, value)
    if type(value) ~= 'table' or not TE.cache.vehicle then return end

    if GetEntityFromStateBagName(bagName) ~= TE.cache.vehicle then return end

    -- The bag is not yet written when the handler is called.
    SetTimeout(0, function()
        TriggerEvent('te_mechanic:tuningChanged', carplayState())
    end)
end)
