Condition = {}

-- The vehicle condition at the wheel.
--
-- The data is already on the client when getting in:
-- 'client/vehicle/handling.lua' fetches it via 'te_mechanic:vehicleWear' to
-- set the driving behaviour and then throws it away. Here it is kept and
-- passed on.
--
-- NO second server call. One callback per entry is enough, and two would be
-- two chances to drift apart.
--
-- NOTHING IS DRAWN HERE. The data goes to the central HUD
-- ('exports.te_hud:SetMech'), together with what the speedometer wants to
-- know from the tuning: nitrous, antilag, underglow, drift mode. The
-- indicators go via 'SetVeh'.
--
-- te_hud is optional: without it nothing is shown and nothing is logged above debug.
local HUD = Safe.Optional('te_hud')

local current = nil
local watching = false

-- The value the server reported when getting in. What has been added since is
-- counted by 'client/vehicle/mileage.lua'.
local baseMileage = nil

-- ── What te_hud currently has from us ────────────────────────────────────
--
-- 'SetMech(fields)' MERGES. A field that is nil here never arrives over there,
-- and exactly that is needed in two places: 'antilag = nil' and 'neon = nil'
-- mean "not installed". If one of them is removed while driving, it cannot be
-- withdrawn on its own. Then everything is cleared and the whole state is sent
-- again; that is why it is kept here once more.

-- The state over there, field by field. nil means: te_hud has nothing from us.
local shown = nil

-- The vehicle 'shown' belongs to.
local shownVehicle = nil

-- The vehicle the player sits in AT THE WHEEL. Only for it do the
-- speedometer fields go out (nitrous, antilag, neon, drift, indicators).
local driving = nil

-- Whether an indicator is currently set over there, so that on exit something
-- is only withdrawn when something was set.
local indicating = false

local CONDITION_FIELDS = { 'plate', 'km', 'wear', 'inspection' }
local SPEEDO_FIELDS = { 'nos', 'antilag', 'drift', 'neon' }

local function config()
    return Config.VehicleHud or {}
end

--- Pushes fields over. 'dropped' are fields that should disappear over there;
--- see above, that only works by clearing and resending.
local function send(fields, dropped)
    shown = shown or {}

    for key, value in pairs(fields) do shown[key] = value end

    if not dropped or #dropped == 0 then
        Safe.ExportVoid(HUD, 'SetMech', fields)
        return
    end

    for _, key in ipairs(dropped) do shown[key] = nil end

    Safe.ExportVoid(HUD, 'SetMech', false)

    if next(shown) then
        Safe.ExportVoid(HUD, 'SetMech', shown)
    else
        shown = nil
        shownVehicle = nil
    end
end

local function indicatorsOff()
    if not indicating then return end

    indicating = false
    Safe.ExportVoid(HUD, 'SetVeh', { indL = false, indR = false })
end

--- Everything gone: got out, or the car is a different one.
local function leave()
    current = nil
    baseMileage = nil
    driving = nil
    shownVehicle = nil

    if shown then
        shown = nil
        Safe.ExportVoid(HUD, 'SetMech', false)
    end

    indicatorsOff()
end

--- From now on this vehicle applies. If something from another one was still
--- shown over there, it goes first; otherwise the new car carries the old
--- one's plate until (and if) its own data arrives.
local function claim(vehicle)
    if shown and shownVehicle ~= vehicle then leave() end

    shownVehicle = vehicle
end

local function isDriver(vehicle)
    return vehicle and vehicle ~= 0 and DoesEntityExist(vehicle)
        and GetPedInVehicleSeat(vehicle, -1) == PlayerPedId()
end

--- The state name for a wear value.
---
--- Same thresholds as on the server ('Wear.stateOf'), because they live in
--- Config.Wear, which is shared. Two tables with the same numbers drift
--- apart sooner or later.
local function stateOf(percent)
    local states = Config.Wear.states or {}

    if percent >= (states.failed or 100) then return 'failed' end
    if percent >= (states.critical or 85) then return 'critical' end
    if percent >= (states.worn or 60) then return 'worn' end

    return 'optimal'
end

local RANK = { optimal = 0, worn = 1, critical = 2, failed = 3 }

--- The parts that need attention, worst first.
local function entriesFrom(wear)
    local threshold = RANK[config().showFrom or 'worn'] or 1
    local entries = {}

    for _, group in ipairs({ Config.Wear.serviceParts, Config.Wear.coreParts }) do
        for part, definition in pairs(group or {}) do
            local percent = math.min(100, math.floor(tonumber(wear[part]) or 0))
            local state = stateOf(percent)

            if (RANK[state] or 0) >= threshold then
                entries[#entries + 1] = {
                    part = part,
                    label = definition.label,
                    -- Shown is the REMAINING LIFE, not the wear: "Engine 18 %"
                    -- reads as bad, "wear 82 %" has to be turned around first.
                    -- Same direction as in the service book (ConditionList.jsx).
                    percent = 100 - percent,
                    state = state,
                }
            end
        end
    end

    table.sort(entries, function(a, b) return a.percent < b.percent end)

    -- At most four, even if the config allows more: the speedometer in
    -- te_hud has no more slots.
    local limit = math.min(config().maxEntries or 4, 4)
    while #entries > limit do table.remove(entries) end

    return entries
end

-- ── Translating for te_hud ───────────────────────────────────────────────

-- te_hud knows two levels, this resource three. 'failed' and 'critical' are
-- the same red over there.
local HUD_STATE = { worn = 'warn', critical = 'crit', failed = 'crit' }

local function wearFor(entries)
    local list = {}

    for index, entry in ipairs(entries) do
        list[index] = {
            part = entry.part,
            label = entry.label,
            percent = entry.percent,
            state = HUD_STATE[entry.state] or 'warn',
        }
    end

    return list
end

--- The inspection sticker only gets a sign when it is missing, expired or
--- expiring soon. Everything else is 'false', explicitly, so that an earlier
--- sign disappears over there again.
local function inspectionFor(inspection)
    if type(inspection) ~= 'table' then return false end

    local days = tonumber(inspection.days)

    if inspection.none then return { state = 'none' } end
    if inspection.expired then return { state = 'expired', days = days } end
    if inspection.expiringSoon then return { state = 'soon', days = days } end

    return false
end

--- Kilometres with ONE decimal from metres.
---
--- Mileage is stored in METRES everywhere (the mileage column of the vehicle
--- table, filled by 'Db.addMileage' with the parameter 'meters'). It is only
--- converted here, at the edge to the display; a metre value shown with "km"
--- behind it looks like thousands of kilometres driven in minutes.
---
--- Truncated, not rounded: an odometer rolls over when the distance is
--- complete, not halfway.
local function kmOf(meters)
    return math.floor(meters / 100) / 10
end

local function conditionFields()
    return {
        plate = current.plate,
        km = current.mileage and kmOf(current.mileage) or nil,
        wear = wearFor(current.entries),
        inspection = inspectionFor(current.inspection),
    }
end

--- The condition goes away, the speedometer fields stay, if there are any.
function Condition.clear()
    if not current then return end

    current = nil
    baseMileage = nil

    if shown then send({}, CONDITION_FIELDS) end
end

--- Keep, hand to te_hud, pass on.
function Condition.set(plate, response)
    -- The answer comes after a server call. Whoever has got out in the
    -- meantime gets nothing shown.
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)
    if vehicle == 0 then return end

    -- After a resource restart there is no entry the speedometer fields could
    -- hang on ('lib.onCache' only reports changes). This call still comes
    -- then; see 'onClientResourceStart' in client/vehicle/handling.lua.
    if driving ~= vehicle then Condition.adopt(vehicle) end

    if not config().enabled then return end
    if type(response) ~= 'table' or type(response.wear) ~= 'table' then
        return Condition.clear()
    end

    claim(vehicle)

    baseMileage = config().showMileage ~= false and tonumber(response.mileage) or nil

    -- The record for 'GetCurrentVehicleCondition': metres, the sticker as the
    -- server reports it, and the parts with this resource's three state names,
    -- without placement fields (position, offset, iconPosition, iconOffset).
    current = {
        plate = plate,
        mileage = baseMileage,
        inspection = config().showInspection ~= false and response.inspection or nil,
        entries = entriesFrom(response.wear),
    }

    send(conditionFields())
    Condition.watch()
end

--- Only the parts anew, everything else stays.
---
--- For when the condition changes WHILE driving: an accident damages core
--- parts (server/modules/repair.lua), and the display would otherwise keep
--- showing the state from getting in.
function Condition.updateWear(wear)
    if not current or type(wear) ~= 'table' then return end

    current.entries = entriesFrom(wear)
    send({ wear = wearFor(current.entries) })
end

--- Got out means gone.
---
--- Via a small loop and not a game event: a vehicle can also disappear while
--- you sit in it (despawn, restart), and then no exit event comes. The loop
--- ONLY runs while something is shown.
---
--- It also carries the mileage. Getting out is also reported by
--- 'lib.onCache' (below); whichever comes first cleans up, the other finds
--- nothing left.
function Condition.watch()
    if watching then return end
    watching = true

    CreateThread(function()
        while current do
            if not IsPedInAnyVehicle(PlayerPedId(), false) then
                leave()
                break
            end

            -- EVERYTHING in METRES, on both sides of the addition.
            --
            -- 'baseMileage' comes from the database (the mileage column of the
            -- vehicle table, filled by 'Db.addMileage' with the parameter
            -- 'meters'), so it is a metre value; dividing the session metres by
            -- 1000 here would add kilometres to metres.
            --
            -- The division belongs to the display, not the calculation: 'kmOf'
            -- only divides when pushing out.
            --
            -- Only report every 100 metres: te_hud shows one decimal, and that is
            -- exactly how often it changes. A message every half second for a
            -- number that barely moves would be work for nothing. (A whole
            -- kilometre here would freeze the decimal over there and make the
            -- number jump once per kilometre.)
            if baseMileage then
                local driven = baseMileage + Mileage.sessionMeters(current.plate)

                if math.floor(driven / 100) ~= math.floor((current.mileage or 0) / 100) then
                    current.mileage = driven
                    send({ km = kmOf(driven) })
                end
            end

            Wait(500)
        end

        watching = false
    end)
end

-- ── What the speedometer wants to know from the tuning ───────────────────
--
-- None of this asks by itself. Each function is called from the place where
-- the value changes anyway: the state bag handler for 'te_tuning'
-- (client/vehicle/tuning.lua, effects.lua), the running boost (effects.lua),
-- the drift mode (handling.lua), the indicator bag (carmenu.lua). There is no
-- loop of its own for this.
--
-- Everything only for the vehicle the player sits in AT THE WHEEL. The handlers
-- over there run for every vehicle nearby, so the check lives here, once, and
-- not at every call site.

local function tuningEnabled()
    return Config.Tuning and Config.Tuning.enabled == true
end

local function percentOf(level)
    return math.max(0, math.min(100, math.floor((tonumber(level) or 0.0) + 0.5)))
end

--- Installed and on/off, from a tuning state.
---
--- 'data' is the state that applies RIGHT NOW. It is passed in and not read
--- from the state bag, because a bag handler runs BEFORE the new value is in
--- the bag; reading there gets the old one. Without 'data' (getting in, seat
--- change) nothing has changed, and then the bag is correct.
function Condition.tuning(vehicle, data)
    if not tuningEnabled() or not isDriver(vehicle) then return end

    if type(data) ~= 'table' then data = TuningFx.stateOf(vehicle) or {} end

    claim(vehicle)
    driving = vehicle

    -- 'false' means: no nitrous installed. The fill level comes from
    -- 'TuningEffects.nosLevel' and not from 'data.nos_level': during and after
    -- a boost only the local intermediate value there knows what is really
    -- left in the bottle (see 'nosCache' in effects.lua).
    local nos = false
    if data.nos then nos = percentOf(TuningEffects.nosLevel(vehicle, data)) end

    -- nil means: not installed. Antilag without control unit does not run, even
    -- if the switch is on; the same rule as 'antilagActive' in effects.lua, and
    -- the speedometer should not show "on" where nothing bangs.
    local antilag = nil
    if data.antilag == true then
        antilag = data.antilag_enabled == true
            and not (Config.Tuning.controlUnitRequired == true and data.controlunit ~= true)
    end

    local neon = nil
    if data.rgb == true then
        neon = type(data.rgb_state) == 'table' and data.rgb_state.enabled == true
    end

    local values = {
        nos = nos,
        antilag = antilag,
        neon = neon,
        drift = Handling.isDrifting(vehicle) == true,
    }

    -- Only what changed. The bag handler fires on EVERY tuning change, even a
    -- new neon colour; the speedometer does not need to hear about that.
    local fields, dropped, changed = {}, {}, false

    for _, key in ipairs(SPEEDO_FIELDS) do
        local value = values[key]
        local before = shown and shown[key]

        if value == nil then
            if before ~= nil then dropped[#dropped + 1] = key end
        elseif value ~= before then
            fields[key] = value
            changed = true
        end
    end

    if changed or #dropped > 0 then send(fields, dropped) end
end

--- The fill level during a boost.
---
--- Called from the boost loop, so EVERY FRAME. Something only goes out when the
--- whole percent changes; at 12 % consumption per second that is twelve calls
--- instead of sixty and more.
function Condition.nos(vehicle, level)
    if not shown or vehicle ~= driving then return end

    -- 'false' stays 'false': without nitrous installed there is no level.
    if shown.nos == nil or shown.nos == false then return end

    local percent = percentOf(level)
    if shown.nos == percent then return end

    send({ nos = percent })
end

--- Drift mode on or off.
---
--- The watcher in handling.lua also switches it off AFTER getting out (up to a
--- quarter second later). By then everything is cleared here, and a
--- 'drift = false' would create a new, otherwise empty record over there; hence
--- the check on 'driving'.
function Condition.drift(vehicle, on)
    if not shown or vehicle ~= driving then return end
    if shown.drift == on then return end

    send({ drift = on == true })
end

--- The indicators, from the state bag 'indicate' ({ left, right }).
function Condition.indicators(vehicle, value)
    if not isDriver(vehicle) then return end

    local left = type(value) == 'table' and value[1] == true
    local right = type(value) == 'table' and value[2] == true

    indicating = left or right
    Safe.ExportVoid(HUD, 'SetVeh', { indL = left, indR = right })
end

--- Arrived at the wheel: send everything over once.
function Condition.adopt(vehicle)
    if not isDriver(vehicle) then return end

    Condition.tuning(vehicle)
    Condition.indicators(vehicle, Entity(vehicle).state.indicate)
end

-- Getting in and out.
--
-- 'client/vehicle/tuning.lua' hangs on the same event and already calls
-- 'Condition.tuning' itself (via 'applyAll'), but only when the car carries a
-- tuning state. A stock car needs the fields too ("no nitrous", "drift off"),
-- so here once more for all. Nothing is sent twice: 'Condition.tuning'
-- compares with what is shown over there.
--
-- The vehicle comes from the event and NOT from 'TE.cache.vehicle': the cache
-- is filled by a second handler on the same event, and which of them runs
-- first is not guaranteed.
TE.onCache('vehicle', function(vehicle)
    if not vehicle then return leave() end

    claim(vehicle)
    Condition.adopt(vehicle)
end)

-- Seat change in the same car. There is no getting in for that, and without
-- this handler the passenger would keep the driver's speedometer after
-- sliding over, or the new driver would get none.
TE.onCache('seat', function(seat)
    local vehicle = GetVehiclePedIsIn(PlayerPedId(), false)

    -- Got out: the handler above reports that too. Which comes first does not
    -- matter; the second finds nothing left.
    if vehicle == 0 then return leave() end

    if seat == -1 then return Condition.adopt(vehicle) end

    if not driving then return end

    -- No longer at the wheel. The vehicle condition (plate, kilometres,
    -- wear) stays while he sits in the car.
    driving = nil
    indicatorsOff()

    if shown then send({}, SPEEDO_FIELDS) end
end)

-- The hook from 'client/vehicle/handling.lua'. The same event is open to other
-- resources; a HUD that wants to show the condition hooks in here and needs no
-- line in te_mechanic for it.
AddEventHandler('te_mechanic:vehicleCondition', function(plate, response)
    Condition.set(plate, response)
end)

--- What currently applies, or nothing. For other resources.
---
--- Deliberately a different name from the similarly named SERVER export
--- (server/vehicle/inspection.lua): that one returns the stored record for a
--- plate, this one the condition of the vehicle the player is sitting in.
exports('GetCurrentVehicleCondition', function()
    return current
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    -- Guarded: when te_hud is stopped, it takes this resource down as a
    -- dependent, and then nobody over there accepts the call. That is not an
    -- error that belongs in the log.
    pcall(leave)
end)
