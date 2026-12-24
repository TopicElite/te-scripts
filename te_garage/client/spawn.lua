-- Client-side spawn handling.
--
-- Vehicles are created SERVER SIDE with CreateVehicleServerSetter. The
-- client then prepares them: plate, tuning, condition.
--
-- The order in there is not arbitrary:
--
--   1. make invisible and freeze
--   2. put the player IN -> forces entity control
--   3. place on the ground
--   4. properties, health, visible damage
--   5. release, make visible
--
-- Why step 2 comes before everything else:
--   Without entity control SetVehicleNumberPlateText and the mod natives
--   only write into the local copy of the entity. They report no error, and
--   reading back returns the wanted value – from the same local copy.
--   Nothing is synced, and on the next sync with the server the random value
--   from the spawn returns. The vehicle then carries a foreign plate, has no
--   DB row any more and cannot be stored by its owner.
--
--   NetworkRequestControlOfEntity alone is not enough for that: under load
--   the request failed in a large share of cases, sometimes after many
--   attempts over a full three seconds. An occupant forces the migration
--   reliably – with the seat-in at this point the failures dropped to zero.
--
-- Why step 1 includes freezing:
--   The Z coordinate in garages.lua is a recorded ped position and is
--   typically about 0.4 m too high (worst case over 1 m). Without a freeze
--   the vehicle falls while we wait for control and crashes despite the
--   ground correction afterwards.
--
-- Health problem:
--   The framework's SetVehicleProperties sets engineHealth/bodyHealth from
--   the stored props. If the values are missing there or 0, the vehicle
--   comes out broken. So these fields are removed from the props before
--   applying (stripHealthFromProps) and set afterwards from the DB columns,
--   which are more reliable.

-----------------------------------------------------------------------
-- Slot check
-----------------------------------------------------------------------
--- Positions of all vehicles in the world, collected once.
--- Not per parking slot: a garage with ten slots would query the whole
--- vehicle pool ten times, although nothing moves in between.
local function collectVehiclePositions()
    local pool = GetGamePool('CVehicle')
    local out, n = {}, 0
    for i = 1, #pool do
        local veh = pool[i]
        if DoesEntityExist(veh) then
            n = n + 1
            out[n] = GetEntityCoords(veh)
        end
    end
    return out, n
end

local function slotRadius(garageType)
    if garageType == 'air' then return Config.SpawnSlotRadiusAir end
    return Config.SpawnSlotRadius
end

local function isSlotFree(slot, positions, count, radius)
    local r2 = radius * radius
    local zT = Config.SpawnCheckZ
    local sx, sy, sz = slot.x, slot.y, slot.z

    for i = 1, count do
        local p = positions[i]
        local dx, dy, dz = p.x - sx, p.y - sy, p.z - sz
        if (dx*dx + dy*dy) < r2 and math.abs(dz) < zT then
            return false
        end
    end
    return true
end

local function findFreeSpawnIndex(spawnpoints, garageType)
    local positions, count = collectVehiclePositions()
    local radius = slotRadius(garageType)
    for i, slot in ipairs(spawnpoints) do
        if isSlotFree(slot, positions, count, radius) then
            return i
        end
    end
    return nil
end

function HasFreeSpawn(garage)
    if not garage or not garage.spawn or #garage.spawn == 0 then return false end
    return findFreeSpawnIndex(garage.spawn, garage.type) ~= nil
end

--- First free spawn slot as vector4, or nil.
--- Used by client/preview.lua: the preview should not stick into a vehicle
--- that is really standing there.
function GarageFindFreeSlot(garage)
    if not garage or not garage.spawn or #garage.spawn == 0 then return nil end
    local i = findFreeSpawnIndex(garage.spawn, garage.type)
    return i and garage.spawn[i] or nil
end

-----------------------------------------------------------------------
-- Clean up the properties before they go to the framework:
--   * health/fuel fields — we set them separately from the DB columns,
--     which are more current and reliable than the state in the props.
--   * our own extra fields (vehicleType, damage) — the framework does not
--     know them, they are evaluated elsewhere.
-----------------------------------------------------------------------
local function stripHealthFromProps(props)
    if type(props) ~= 'table' then return props end
    local cleaned = {}
    for k, v in pairs(props) do cleaned[k] = v end
    cleaned.engineHealth = nil
    cleaned.bodyHealth   = nil
    cleaned.tankHealth   = nil
    cleaned.fuelLevel    = nil
    cleaned.dirtLevel    = nil
    cleaned.vehicleType  = nil
    cleaned.damage       = nil
    return cleaned
end

-----------------------------------------------------------------------
-- Wait for ownership and apply health robustly.
-- We loop until NetworkHasControlOfEntity or the value sticks.
-----------------------------------------------------------------------
--- Tells te_mechanic's damage watcher that WE changed the body - and that
--- it was no accident.
---
--- Without this message taking a vehicle out created engine damage out of
--- nothing:
---
---   1. The garage spawns the vehicle INTACT, body 1000.
---   2. It puts the player in right away to force network ownership - i.e.
---      BEFORE applying the stored health.
---   3. The watcher in te_mechanic (client/vehicle/damage.lua, 'resetFor')
---      remembers lastBody = 1000 at that moment.
---   4. Now we lower to the stored value, and its next pass reads the
---      difference as a fresh crash.
---   5. 'transferToEngine' amplifies it with Config.Crash and takes a
---      multiple of it from the ENGINE.
---
--- The result was engine damage right after taking out and "after the
--- repair the same repair is due again".
---
--- IMPORTANT - no 'Wait' between setting and this call. The watcher runs
--- every 100 ms and can only get in between at a wait point; without a Wait
--- it never sees the intermediate state. That is why the message sits right
--- after the setters and not at the end of the function.
---
--- And on EVERY attempt, not only the successful one: the loop below waits
--- 50 ms between passes, but a failed attempt has already changed the body.
local function reportBaseline(veh)
    if not DoesEntityExist(veh) then return end

    TriggerEvent('te_garage:healthRestored', {
        vehicle = veh,
        netId   = NetworkGetNetworkIdFromEntity(veh),
        body    = GetVehicleBodyHealth(veh),
        engine  = GetVehicleEngineHealth(veh),
    })
end

local function applyHealthWithRetry(veh, engine, body, deadline, tank, dirt)
    local attempts = 0
    local start = GetGameTimer()
    while GetGameTimer() < deadline do
        attempts = attempts + 1
        if DoesEntityExist(veh) then
            if not NetworkHasControlOfEntity(veh) then
                NetworkRequestControlOfEntity(veh)
            end
            if NetworkHasControlOfEntity(veh) then
                -- IMPORTANT: repair first (freshly spawned car -> clean
                -- starting state), THEN set the stored damage values.
                -- SetVehicleFixed would otherwise reset engine/body to 1000
                -- and the damage would get lost when taking out.
                SetVehicleFixed(veh)
                SetVehicleDeformationFixed(veh)
                SetVehicleEngineHealth(veh, engine + 0.0)
                SetVehicleBodyHealth(veh,   body   + 0.0)
                SetVehiclePetrolTankHealth(veh, (tank or 1000.0) + 0.0)
                -- Dirt belongs here and not in the props: the framework sets
                -- it, but 'SetVehicleFixed' above washes the car again. After
                -- the repair is the right moment.
                if dirt then SetVehicleDirtLevel(veh, dirt + 0.0) end

                -- Still in the same frame, see above.
                reportBaseline(veh)

                local gotEng  = GetVehicleEngineHealth(veh)
                local gotBody = GetVehicleBodyHealth(veh)
                if math.abs(gotEng - engine) < 5.0 and math.abs(gotBody - body) < 5.0 then
                    -- One line per take-out, not per attempt: the wait loop
                    -- would write 40 lines in two seconds and blow the
                    -- player's log budget – exactly in the cases one wants
                    -- to read afterwards.
                    GarageDbg(('unpark health ok | attempts=%d duration=%dms eng=%s body=%s'):format(
                        attempts, GetGameTimer() - start, tostring(gotEng), tostring(gotBody)))
                    return true
                end
            end
        end
        Wait(50)
    end

    GarageDbg(('unpark health TIMEOUT | attempts=%d duration=%dms ownership=%s wanted eng=%s body=%s'):format(
        attempts, GetGameTimer() - start,
        tostring(DoesEntityExist(veh) and NetworkHasControlOfEntity(veh) or false),
        tostring(engine), tostring(body)))
    return false
end

-- Extras and a legacy livery the stored props leave out are rolled by the game each time the vehicle is created, and
-- only a client knows which ones a model has. The first roll is kept per plate for this session, so the preview and
-- the vehicle taken out after it look the same; parking stores it (Garage.MergeParkProps fills missing values in).
local rolledLook = {}

local function keepRolledLook(veh, plate, props)
    if type(plate) ~= 'string' or plate == '' or type(props) ~= 'table' then return end
    local livery = tonumber(props.modLivery)
    local needExtras = props.extras == nil
    local needLivery = (livery == nil or livery < 0) and GetVehicleLiveryCount(veh) > 0
    if not needExtras and not needLivery then return end

    local key = plate:gsub('^%s+', ''):gsub('%s+$', ''):upper()
    local kept = rolledLook[key]
    if kept then
        if needExtras and kept.extras then
            for id, on in pairs(kept.extras) do
                if DoesExtraExist(veh, id) then SetVehicleExtra(veh, id, not on) end
            end
        end
        if needLivery and kept.livery and kept.livery >= 0 then SetVehicleLivery(veh, kept.livery) end
        return
    end

    kept = {}
    if needExtras then
        kept.extras = {}
        for id = 0, 20 do
            if DoesExtraExist(veh, id) then kept.extras[id] = IsVehicleExtraTurnedOn(veh, id) == true end
        end
    end
    if needLivery then kept.livery = GetVehicleLivery(veh) end
    rolledLook[key] = kept
end

-----------------------------------------------------------------------
-- Apply properties, without the health fields.
-- SetVehicleProperties makes an ownership request internally.
-- data.lookPlate: the plate the look belongs to when props carry none (preview).
-----------------------------------------------------------------------
local function applyProps(veh, data)
    if not data.props or next(data.props) == nil then return end

    local toApply = stripHealthFromProps(data.props)

    -- Do not pass a negative livery at all.
    --
    -- ESX only checks `if props.modLivery then`, and -1 is truthy in Lua. It
    -- then calls SetVehicleLivery(v, -1) – an invalid index GTA answers with
    -- a random variation. That is how liveries change on vehicles whose
    -- record (still) holds -1. Leaving the field out keeps the livery
    -- untouched instead of rolling the dice.
    if type(toApply.modLivery) == 'number' and toApply.modLivery < 0 then
        toApply.modLivery = nil
    end

    -- Pass toggles as real booleans.
    --
    -- In the database "on" for these fields is stored as the NUMBER 1, not
    -- as 'true'. ESX passes these values to 'ToggleVehicleMod' differently:
    -- 'modSmokeEnabled' is converted first ("props.modSmokeEnabled and true
    -- or false"), 'modTurbo' and 'modXenon' go through raw - so a native that
    -- expects a boolean gets a number.
    --
    -- Instead of finding out whether the native accepts the number, we clean
    -- it up here - the same treatment ESX gives the tyre smoke. Costs nothing
    -- and removes an unknown from debugging: the turbo was by far the most
    -- frequently lost upgrade.
    for _, field in ipairs({ 'modTurbo', 'modXenon', 'modSmokeEnabled',
                            'modBulletProofTires' }) do
        local value = toApply[field]
        if value ~= nil then
            toApply[field] = value ~= false and value ~= 0
        end
    end

    exports.te_bridge:setVehicleProperties(veh, toApply)

    -- ESX only calls SetVehicleColours if color1 AND color2 are numbers. With
    -- a custom mixed secondary colour (table) the call is skipped and the
    -- primary colour stays without effect in the mod slot - visible only with
    -- chameleon paint, which is set exclusively this way.
    -- Remember what this vehicle received.
    --
    -- Needed for the recheck further down: on entering it can only be said
    -- whether something is missing if it is known what should be there.
    -- Stored by plate and not by netId - handles and netIds are recycled,
    -- the plate is not.
    local plateText = (toApply.plate or (data and data.plate) or '')
        :gsub('^%s+', ''):gsub('%s+$', '')
    if plateText ~= '' then
        GarageRememberProps(plateText, toApply)

        -- Check right after setting whether it worked.
        --
        -- Together with the check on entering (client/utils.lua) this
        -- separates the two possible causes: if a difference shows here
        -- already, setting did not work. If it only shows on entering,
        -- something removed the parts later.
        --
        -- The wait is not cosmetic: 'SetVehicleProperties' requests network
        -- ownership internally, and that can still jump in the first seconds
        -- after the spawn.
        CreateThread(function()
            Wait(1500)
            if not DoesEntityExist(veh) then return end

            -- Without network ownership this measurement is WORTHLESS.
            --
            -- 'GetVehicleMod' then reads the local copy - exactly what
            -- 'applyProps' just wrote, without it ever going over the wire.
            -- The measurement confirms itself, and the all-clear came in
            -- exactly the case that matters. The entry check in
            -- client/utils.lua skips this case too.
            --
            -- Instead of giving up right away we wait: the follow-up thread
            -- further down gets ownership later and applies the properties
            -- again. If it comes, the measurement is worth something from
            -- then on; if not, we say so instead of reassuring.
            local hadToWait = not NetworkHasControlOfEntity(veh)
            local waitUntil = GetGameTimer() + 8000
            while not NetworkHasControlOfEntity(veh) and GetGameTimer() < waitUntil do
                Wait(500)
                -- Handles are recycled. Without this check we would measure
                -- a FOREIGN vehicle after waiting and blame its missing parts
                -- on this plate.
                if not DoesEntityExist(veh) then return end
                local current = (GetVehicleNumberPlateText(veh) or '')
                    :gsub('^%s+', ''):gsub('%s+$', '')
                if current:lower() ~= plateText:lower() then return end
            end

            if not NetworkHasControlOfEntity(veh) then
                GarageDbg(('unpark NOT MEASURABLE | plate=[%s] | no network ownership after 8s')
                    :format(plateText))
                return
            end

            -- Do not measure right after ownership arrived late.
            --
            -- The follow-up thread below applies 'applyLoadout' again at
            -- exactly this moment (it polls every 100ms). Reading in between
            -- sees a half applied state and reports a difference that
            -- resolves itself a second later - a false alarm with a state bag
            -- repair in tow.
            if hadToWait then Wait(1500) end
            if not DoesEntityExist(veh) then return end

            local diff = GarageModDiff(veh, toApply)
            if #diff == 0 then
                GarageDbg(('unpark ok | plate=[%s] | parts in place%s')
                    :format(plateText, hadToWait and ' (ownership arrived late)' or ''))
            else
                GarageDbg(('unpark DIFFERS | plate=[%s] | %s | ownership=%s'):format(
                    plateText, table.concat(diff, ','),
                    tostring(NetworkHasControlOfEntity(veh))))

                -- Not only log: the server sets up the same repair as for a
                -- wrong colour. What gets applied it takes from the
                -- database - we only report THAT something is missing.
                TriggerServerEvent('te_garage:spawnProblem', 'mods', {
                    netId  = NetworkGetNetworkIdFromEntity(veh),
                    plate  = plateText,
                    missing  = table.concat(diff, ','),
                })
            end
        end)
    end

    if type(toApply.color1) == 'number' and type(toApply.color2) == 'table' then
        local _, secondary = GetVehicleColours(veh)

        if type(toApply.paintType1) == 'number' then
            local pearl = GetVehicleExtraColours(veh)
            SetVehicleModColor_1(veh, toApply.paintType1, toApply.color1,
                toApply.pearlescentColor or pearl)
        end

        SetVehicleColours(veh, toApply.color1, secondary)
        SetVehicleCustomSecondaryColour(veh, toApply.color2[1],
            toApply.color2[2], toApply.color2[3])
    end

    -- AND THE REVERSE CASE: primary colour custom mixed, secondary from the
    -- palette. The more frequent one.
    --
    -- ESX sets the secondary colour like this (es_extended/client/functions.lua):
    --
    --     if type(props.color2) == 'number' then
    --         SetVehicleModColor_2(vehicle, props.paintType2, props.color2)
    --         if type(props.color1) == 'number' then
    --             SetVehicleColours(vehicle, props.color1, props.color2)
    --
    -- The second call is the clean way, and it depends on the PRIMARY
    -- colour. If that is custom mixed, it is skipped, and only
    -- 'SetVehicleModColor_2(veh, paintType2, index)' remains. With the
    -- 'paintType2' most vehicles carry (7), the wanted palette colour does not
    -- come out: e.g. blue (index 140) was stored and green came out. Set as
    -- RGB it worked - because ESX then does not use the index at all.
    --
    -- Vehicles with a custom mixed primary colour changed colour from store
    -- to store far more often than those with a palette primary colour.
    --
    -- The order is mandatory: 'SetVehicleColours' sets BOTH palette indices,
    -- the primary colour too. So the custom primary colour must be applied
    -- again AFTERWARDS - otherwise we swap a wrong secondary colour for a
    -- wrong primary colour.
    if type(toApply.color1) == 'table' and type(toApply.color2) == 'number' then
        local primary = GetVehicleColours(veh)

        SetVehicleColours(veh, primary or 0, toApply.color2)
        SetVehicleCustomPrimaryColour(veh, toApply.color1[1],
            toApply.color1[2], toApply.color1[3])
    end

    -- AND THE THIRD CASE: primary colour from the palette, secondary colour
    -- NOT stored at all.
    --
    -- ESX ties 'SetVehicleColours' to the condition that BOTH colours are
    -- numbers. If 'color2' is empty, only
    --
    --     SetVehicleModColor_1(vehicle, paintType1, color1, pearl)
    --
    -- remains, and that call only hits the paint slot. Which colour comes out
    -- depends on the paint type: an index the chosen paint type does not
    -- know silently becomes another one. te_mechanic measured exactly that
    -- and therefore ALWAYS makes both calls (client/vehicle/install.lua):
    -- "'SetVehicleModColor_1' alone set the slot without the paint changing."
    -- Seen with matte paint index 152: right after painting, wrong after
    -- every take-out (actual c1=4/5, c2=12).
    --
    -- The secondary colour stays as it is: the database has none, so there
    -- is no wish we could fulfil - but 'SetVehicleColours' needs both
    -- arguments. Hence the actual value read (the 12 above), and not a 0
    -- that would repaint the back of the car.
    if type(toApply.color1) == 'number' and toApply.color2 == nil then
        local _, secondary = GetVehicleColours(veh)

        SetVehicleColours(veh, toApply.color1, secondary or 0)
    end

    -- Measure what is really on the vehicle.
    --
    -- Otherwise two errors look the same in the log: "the value never
    -- arrived" and "the value arrived and is displayed differently". This
    -- line separates them.
    if not data.quiet then
        local actualP, actualS = GetVehicleColours(veh)
        local targetP = type(toApply.color1) == 'table' and 'rgb' or tostring(toApply.color1)
        local targetS = type(toApply.color2) == 'table' and 'rgb' or tostring(toApply.color2)

        GarageDbg(('unpark paint | plate=[%s] | target c1=%s c2=%s pt2=%s | actual c1=%s c2=%s')
            :format(plateText, targetP, targetS, tostring(toApply.paintType2),
                    tostring(actualP), tostring(actualS)))
    end

    -- Pearlescent LAST, with the native it belongs to.
    --
    -- The pearlescent is the first extra colour. Several calls above touch
    -- it on the side - 'SetVehicleModColor_1' takes it as fourth argument,
    -- 'SetVehicleColours' and the custom colour natives reset the extra
    -- colours. Whoever sets it before sets it in vain.
    --
    -- Symptom: the database kept the right value, the client reported a
    -- default value (10) when storing again, the merge rejected it every
    -- time. So saving was not wrong, applying was.
    --
    -- ox_lib does exactly the same (resource/vehicleProperties/client.lua):
    -- 'SetVehicleExtraColours' is the last colour call there, after
    -- 'SetVehicleModColor_1' already got the pearlescent. The duplication is
    -- deliberate, not an oversight.
    if type(toApply.pearlescentColor) == 'number' then
        local _, wheelColour = GetVehicleExtraColours(veh)
        SetVehicleExtraColours(veh,
            toApply.pearlescentColor,
            tonumber(toApply.wheelColor) or wheelColour)
    end

    -- Read back the livery right after applying.
    --
    -- For vehicles that look different after every take-out although the
    -- bought livery is stored correctly: this shows where it tips over on the
    -- way to the vehicle.
    --
    -- Log both counting schemes: GTA keeps liveries in two ways - the old ones
    -- through 'GetVehicleLivery', newer ones as mod 48. Which one applies for
    -- this model only the comparison shows. ONLY measure, do not reapply: a
    -- repair on suspicion once produced over a thousand false reports a day.
    if toApply.modLivery ~= nil and not data.quiet then
        GarageDbg(('unpark livery | plate=[%s] | target=%s actual=%s mod48=%s count=%s')
            :format(tostring(toApply.plate or data.plate),
                tostring(toApply.modLivery),
                tostring(GetVehicleLivery(veh)),
                tostring(GetVehicleMod(veh, 48)),
                tostring(GetVehicleLiveryCount(veh))))
    end

    keepRolledLook(veh, data.lookPlate or data.props.plate or data.plate, data.props)
end

-- The preview (client/preview.lua) shows the same vehicle, only locally,
-- and therefore needs the same two corrections: the negative livery that
-- ESX would otherwise randomize, and the primary colour ESX does not set
-- with a custom mixed secondary colour. A second block for it would be a
-- second place to forget them - that is how chameleon paint disappeared
-- from the preview.
GarageApplyProps = applyProps

--- The four values that must be set AFTER 'SetVehicleFixed'.
---
--- engine and body come from their own DB columns (more current than the
--- props), tank and dirt from the props. All four belong together because
--- 'SetVehicleFixed' resets them together - whoever sets them before sets
--- them in vain.
---
--- 0 is a valid value (engine dead/body wrecked), not a "data missing"
--- marker. Only nil/negative/non-numeric falls back, otherwise a vehicle
--- stored broken would come out intact.
local function healthFromData(data)
    local engine = tonumber(data.engine)
    local body   = tonumber(data.body)
    if not engine or engine < 0 then engine = 1000.0 end
    if not body   or body   < 0 then body   = 1000.0 end

    local props = type(data.props) == 'table' and data.props or {}

    local tank = tonumber(props.tankHealth)
    if not tank or tank < 0 then tank = 1000.0 end

    -- Dirt may be missing: then the spawn value stays, as before.
    local dirt = tonumber(props.dirtLevel)
    if dirt then dirt = math.max(0.0, math.min(15.0, dirt)) end

    return engine, body, tank, dirt
end

-----------------------------------------------------------------------
-- Guard against handle recycling.
--
-- Delayed threads (visibility fallback, ownership follow-up) hold the entity
-- handle for several seconds. If the vehicle is deleted in the meantime
-- (fast store/take out, admin command), GTA hands the handle number to a new
-- vehicle – DoesEntityExist(veh) then still reports true, just for a foreign
-- vehicle.
--
-- Server side this is guarded by resolving again through the NetId
-- (server/spawn.lua). Here we check the reverse direction: the handle must
-- still give the same NetId we started with. A recycled vehicle is either
-- not networked (any more) or carries another NetId – both fail here instead
-- of overwriting colour/tuning of a foreign vehicle.
-----------------------------------------------------------------------
local function entityMatchesNetId(veh, netId)
    return DoesEntityExist(veh) and NetworkGetNetworkIdFromEntity(veh) == netId
end

-----------------------------------------------------------------------
-- Store lock while preparing.
--
-- Whoever stores again right after taking out would otherwise get the
-- vehicle back repaired and refuelled. The reason is in the file header:
-- the player already sits in the vehicle BEFORE properties, condition and
-- fuel are set - and storing then reads the factory state (engine/body
-- 1000, full tank).
--
-- As long as a netId is listed here, ParkCurrentVehicle refuses. The
-- deadline is only the safety net in case a path misses removing it - it
-- lies one second behind the budget, like the visibility fallback.
--
-- The server checks the same again strictly (server/main.lua, store
-- guard), so we tell it when preparation is done.
-----------------------------------------------------------------------
local preparing = {}

-- Store cooldown after taking out: whether prepared or not, no storing
-- before it expires. The server checks the same deadline again
-- (server/main.lua, store cooldown).
local takenOutAt = {}

local function startPreparing(netId)
    preparing[netId] = GetGameTimer() + Config.UnparkTotalMs + 1000
    takenOutAt[netId] = GetGameTimer()
end

--- Was this vehicle taken out less than Config.ParkCooldownMs ago?
function GarageInParkCooldown(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    if not NetworkGetEntityIsNetworked(veh) then return false end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    local since = takenOutAt[netId]
    if not since then return false end

    if GetGameTimer() - since >= (Config.ParkCooldownMs or 5000) then
        takenOutAt[netId] = nil
        return false
    end
    return true
end

--- 'withOwnership': only then is the state on the vehicle the one everyone
--- sees, and only then may the server trust the client again.
local function finishPreparing(netId, plate, withOwnership)
    if not preparing[netId] then return end
    preparing[netId] = nil

    if withOwnership then
        TriggerServerEvent('te_garage:prepared', netId, plate)
    end
end

--- Is this vehicle still being prepared?
function GarageIsBeingPrepared(veh)
    if not veh or veh == 0 or not DoesEntityExist(veh) then return false end
    if not NetworkGetEntityIsNetworked(veh) then return false end

    local netId = NetworkGetNetworkIdFromEntity(veh)
    local untilTime = preparing[netId]
    if not untilTime then return false end

    if GetGameTimer() > untilTime then
        preparing[netId] = nil
        return false
    end
    return true
end

--- Everything that needs entity control in one pass – for the follow-up
--- thread, if control only arrives after the main flow.
local function applyLoadout(veh, data, deadline)
    applyProps(veh, data)

    local engine, body, tank, dirt = healthFromData(data)
    local ok = applyHealthWithRetry(veh, engine, body, deadline, tank, dirt)

    GarageApplyDamage(veh, data.props and data.props.damage)
    return ok
end

-----------------------------------------------------------------------
-- Apply properties + health + fuel
-----------------------------------------------------------------------
local function applyDataToServerSpawnedVehicle(netId, data, slot)
    -- Wait until the server-created entity has arrived at the client.
    local waitStart = GetGameTimer()
    local timeout = waitStart + math.max(5000, Config.UnparkTotalMs or 0)
    local veh = 0
    while GetGameTimer() < timeout do
        if NetworkDoesEntityExistWithNetworkId(netId) then
            veh = NetworkGetEntityFromNetworkId(netId)
            if veh ~= 0 and DoesEntityExist(veh) then break end
        end
        Wait(50)
    end
    if veh == 0 or not DoesEntityExist(veh) then
        local plateText = (data.plate or ''):gsub('^%s+', ''):gsub('%s+$', '')
        GarageDbg(('spawn never arrived | netId=%s plate=[%s] after %d ms')
            :format(tostring(netId), plateText, GetGameTimer() - waitStart))
        TriggerServerEvent('te_garage:spawnProblem', 'arrival', {
            netId = netId, plate = data.plate,
        })
        return nil
    end

    -- From here on the player can sit in the vehicle (SetPedIntoVehicle
    -- further down) - and from here on he must not store it.
    startPreparing(netId)

    -- Trigger collision at the target as early as possible: until we
    -- actually place it below, a few hundred milliseconds pass anyway through
    -- the ownership wait and props, which are used here for loading.
    --
    -- On a flat street collision is practically always there (the player
    -- walked there). On roof helipads not necessarily: the ped needs little
    -- to stand, but the vehicle streaming of the roof can lag behind. Without
    -- loaded collision SetVehicleOnGroundProperly further down simply does
    -- nothing, the vehicle stays on the raw server Z coordinate and falls
    -- through non-existent ground when unfrozen – the "in the ground"/"wrong
    -- position" symptom.
    if slot then
        RequestCollisionAtCoord(slot.x, slot.y, slot.z)
    end

    -- One budget for the whole preparation instead of several independent
    -- timeouts: with separate ones, the health part could give up while the
    -- follow-up thread still runs – if ownership arrives in between,
    -- condition and damage never reach the vehicle.
    local readyBy = GetGameTimer() + Config.UnparkTotalMs

    -- Invisible first, then prepare, then show.
    --
    -- Otherwise the player sees the vehicle brand new for about a second and
    -- then breaking before his eyes: windows shatter, doors fall off.
    -- SetEntityVisible only works locally – players nearby only see the
    -- finished state anyway, because the damage is set client side before
    -- anyone looks.
    SetEntityVisible(veh, false, false)

    -- Hold it immediately so the vehicle does not fall while we wait for
    -- ownership.
    --
    -- The server places the entity at the Z coordinate from garages.lua,
    -- which is a recorded ped position – easily a metre too high. Until
    -- ownership arrives a few hundred milliseconds can pass, and in that time
    -- the vehicle falls and builds up downward speed. The ground correction
    -- then places it correctly, but the speed remains and slams it into the
    -- ground – that is the bounce and the needless damage.
    FreezeEntityPosition(veh, true)

    -- Safety net: if anything below aborts (native error, timeout), the
    -- vehicle would otherwise stay invisible or frozen for good. The thread
    -- runs independently and cleans up if needed. One second after the
    -- budget – before that it would be faster than the follow-up and show a
    -- half prepared vehicle.
    CreateThread(function()
        Wait(Config.UnparkTotalMs + 1000)
        if entityMatchesNetId(veh, netId) then
            if not IsEntityVisible(veh) then
                GarageDbg('Visibility fallback applied')
                SetEntityVisible(veh, true, false)
            end
            if IsEntityPositionFrozen(veh) then
                GarageDbg('Freeze fallback applied')
                FreezeEntityPosition(veh, false)
            end
        end
    end)

    -- Force ownership BEFORE the properties are set.
    --
    -- NetworkRequestControlOfEntity alone is not enough under load: the
    -- request often failed, sometimes after many attempts over a full 3
    -- seconds.
    --
    -- And that has consequences: without control SetVehicleNumberPlateText
    -- only writes into the local copy of the entity. Reading back reads the
    -- same copy and reports "OK" although nothing was synced. On the next
    -- sync with the server the random plate from the spawn returns – and the
    -- owner can no longer store the vehicle, because no DB row exists for
    -- that plate.
    --
    -- An occupant forces the migration reliably. So we put the player in
    -- here instead of at the end.
    local ownStart = GetGameTimer()
    local ped = PlayerPedId()

    -- First attempt on the invisible vehicle: if that works, the player does
    -- not see the car brand new and then breaking (the reason entering
    -- otherwise has to wait until the end).
    SetPedIntoVehicle(ped, veh, -1)

    local visibleEarly = false
    local ownDeadline = math.min(GetGameTimer() + Config.UnparkOwnershipMs, readyBy)
    while not NetworkHasControlOfEntity(veh) and GetGameTimer() < ownDeadline do
        NetworkRequestControlOfEntity(veh)

        -- After 750ms without success: make visible and seat again. That is
        -- the path we know works. A short flash is better than a vehicle the
        -- owner can no longer store.
        if not visibleEarly and GetGameTimer() - ownStart > 750 then
            visibleEarly = true
            SetEntityVisible(veh, true, false)
            SetPedIntoVehicle(ped, veh, -1)
        end

        Wait(25)
    end

    -- Place cleanly on the ground.
    --
    -- CreateVehicleServerSetter has no ground detection: the server has no
    -- collision data and places the entity exactly at the Z coordinate from
    -- the garage config. That comes from a recording and means the ground –
    -- but a vehicle's centre is above it. Result: the vehicle floats slightly
    -- and falls, or it is stuck in the ground and pushed out by physics. With
    -- a heli that shows as a bounce, and both cost needless damage.
    --
    -- This must happen BEFORE the health values, so residual landing damage
    -- is overwritten again by applyHealthWithRetry. It needs entity control,
    -- which is why it can only happen here.

    -- Wait for loaded collision before placing. Without it
    -- SetVehicleOnGroundProperly finds no ground and does nothing – usually
    -- enough time has passed since the top through the ownership wait and
    -- props, this is only the remaining safeguard.
    if slot then
        local colDeadline = math.min(GetGameTimer() + 2000, readyBy)
        while not HasCollisionLoadedAroundEntity(veh) and GetGameTimer() < colDeadline do
            Wait(25)
        end
    end

    -- Release briefly for placing: SetVehicleOnGroundProperly needs physics,
    -- it does nothing on a frozen entity.
    FreezeEntityPosition(veh, false)
    SetVehicleOnGroundProperly(veh)

    -- And hold still again right away. Without zeroing the velocity the
    -- momentum from the wait would remain and the vehicle would slam into
    -- the ground despite the correct height.
    --
    -- Angular velocity belongs to it too: without it a vehicle keeps a spin
    -- from the fall or a collision, and helis in particular (narrow skids
    -- instead of wheels, little roll stability) tip over when physics
    -- unfreezes instead of standing still.
    SetEntityVelocity(veh, 0.0, 0.0, 0.0)
    SetEntityAngularVelocity(veh, 0.0, 0.0, 0.0)
    SetVehicleOnGroundProperly(veh)
    FreezeEntityPosition(veh, true)

    -- Cross-check: if collision was still not there after the wait,
    -- SetVehicleOnGroundProperly does nothing and the vehicle stays/falls on
    -- the raw server coordinate – the case where it is stuck in the ground or
    -- (because collision streams in after all and physics moves it) ends up
    -- at a completely wrong position. If the position is too far from the
    -- configured slot, a hard reset to the recording is more reliable than
    -- any further collision timeout.
    if slot then
        local pos = GetEntityCoords(veh)
        if #(pos - vector3(slot.x, slot.y, slot.z)) > 5.0 then
            GarageDbg(('Position fallback applied (collision loaded too late) | netId=%s | slot=%.1f,%.1f,%.1f | actual=%.1f,%.1f,%.1f')
                :format(tostring(netId), slot.x, slot.y, slot.z, pos.x, pos.y, pos.z))
            SetEntityCoords(veh, slot.x, slot.y, slot.z, false, false, false, false)
            SetEntityHeading(veh, slot.w)
            SetEntityVelocity(veh, 0.0, 0.0, 0.0)
            SetEntityAngularVelocity(veh, 0.0, 0.0, 0.0)
        end
    end




    GarageDbg(('spawn netId=%s plate=%s server: fuel=%s engine=%s body=%s'):format(
        tostring(netId), tostring(data.plate),
        tostring(data.fuel), tostring(data.engine), tostring(data.body)))
    GarageDbg(('props keys: %s'):format(
        (function()
            if not data.props then return 'nil' end
            local out = {}
            for k in pairs(data.props) do out[#out+1] = tostring(k) end
            return table.concat(out, ',')
        end)()
    ))

    -- Apply properties WITHOUT the health fields.
    -- SetVehicleProperties makes an ownership request internally, so this
    -- runs through cleanly.
    applyProps(veh, data)

    -- Record right after whether control really existed.
    --
    -- ownership=false happens on a small share of all take-outs, across many
    -- players and models – not an isolated case. Without control
    -- SetVehicleProperties (colour, tuning, livery) only writes into the
    -- local copy, exactly as described for the plate above. The difference:
    -- applyHealthWithRetry has its OWN retry loop and often heals itself
    -- within the ownership window – colour/tuning do not, applyProps runs
    -- only once here. Without this flag the follow-up thread below would
    -- depend only on the health result: if health heals itself (the usual
    -- case), the wrong colour/tuning stays for good, because applyProps never
    -- ran again.
    local propsWithoutControl = not NetworkHasControlOfEntity(veh)

    -- Cross-check the plate: always a debug line, the problem event only on
    -- error.
    --
    -- Without this check a silent failure looked exactly like success.
    do
        local wanted = (data.plate or ''):gsub('^%s+', ''):gsub('%s+$', '')
        local got    = (GetVehicleNumberPlateText(veh) or ''):gsub('^%s+', ''):gsub('%s+$', '')

        -- Record the success case too: only the comparison over several
        -- spawns shows whether a failure depends on a certain model, a
        -- garage or ownership.
        GarageDbg(('plate-check netId=%s target=[%s] actual=[%s] ownership=%s'):format(
            tostring(netId), wanted, got,
            tostring(NetworkHasControlOfEntity(veh) and true or false)))

        if wanted ~= '' and got:lower() ~= wanted:lower() then
            TriggerServerEvent('te_garage:spawnProblem', 'plate', {
                netId = netId, expected = wanted, actual = got,
                ownership = NetworkHasControlOfEntity(veh),
            })
        end
    end

    -- Only a short window in the main flow: the player should not wait in
    -- front of an invisible vehicle. If control stays away, the follow-up
    -- thread below takes the rest of the budget.
    local engine, body, tank, dirt = healthFromData(data)
    local prepared = applyHealthWithRetry(veh, engine, body,
        math.min(GetGameTimer() + Config.UnparkOwnershipMs, readyBy),
        tank, dirt)

    -- Visible damage LAST: applyHealthWithRetry calls SetVehicleFixed, which
    -- also repairs windows, doors and tyres. If this came before, the
    -- smashed windscreen would be intact again after taking out.
    GarageApplyDamage(veh, data.props and data.props.damage)

    -- Safety net: ownership did not arrive despite entering.
    --
    -- Then properties, condition and damage only landed locally and are
    -- overwritten on the next sync. Instead of leaving the vehicle like that
    -- – wrong plate, not storable – we keep trying and prepare it again as
    -- soon as control is there. A permanent error becomes a delayed success.
    --
    -- "not prepared" alone is not enough: applyHealthWithRetry often heals
    -- itself through its own loop, even if applyProps() above ran without
    -- control. propsWithoutControl additionally catches exactly this case.
    if not prepared or propsWithoutControl then
        if propsWithoutControl and prepared then
            GarageDbg(('props set without control, health ok though | netId=%s – reapplying props'):format(tostring(netId)))
        end

        local wanted = (data.plate or ''):gsub('^%s+', ''):gsub('%s+$', '')

        CreateThread(function()
            while GetGameTimer() < readyBy do
                -- Not only check existence: a recycled handle exists too, but
                -- belongs to another vehicle. Without this check applyLoadout
                -- would overwrite its colour/tuning instead of just ending.
                if not entityMatchesNetId(veh, netId) then return end

                if NetworkHasControlOfEntity(veh) then
                    applyLoadout(veh, data, readyBy)

                    -- Now everything is in place, with ownership: storing allowed again.
                    finishPreparing(netId, wanted, true)

                    -- AND TELL THE OTHERS.
                    --
                    -- The flow above fires 'vehicleSpawned' even when control
                    -- stayed away - the plate is then only in the local copy.
                    -- te_mechanic looks for it on the vehicle for two seconds,
                    -- does not find it and gives up; without workshop key,
                    -- paint protection and tuning state.
                    --
                    -- This thread heals the case afterwards (budget
                    -- Config.UnparkTotalMs, 12 s) and then tells the others,
                    -- otherwise the car is fine but stays without a key.
                    --
                    -- Firing a second time is harmless: te_mechanic is built
                    -- against double execution (server/vehicle/lifecycle.lua,
                    -- 'spawning'), and a second key is the same key.
                    GarageDbg(('Control obtained late, reporting again | netId=%s plate=[%s]')
                        :format(tostring(netId), wanted))

                    TriggerEvent('te_garage:vehicleSpawned', {
                        plate = wanted,
                        netId = netId,
                        vehicle = veh,
                        garageId = data.garageId,
                    })
                    return
                end

                NetworkRequestControlOfEntity(veh)
                Wait(100)
            end

            -- No control until the end of the budget: something is really
            -- wrong here, it gets reported. The success case stays silent.
            --
            -- The lock is lifted, but the server gets NO 'prepared': it
            -- puts the vehicle back into the garage anyway.
            finishPreparing(netId, wanted, false)

            TriggerServerEvent('te_garage:spawnProblem', 'ownership', {
                netId = netId, plate = wanted,
            })
        end)
    end

    -- Only here, after props, health and damage are in place. Other scripts
    -- (te_mechanic: wear, handling, workshop key) put their values on top.
    -- If the event fires earlier, SetVehicleFixed overwrites them again – and
    -- a Wait() to sit it out would be exactly the bug that returns with every
    -- server lag.
    TriggerEvent('te_garage:vehicleSpawned', {
        plate = (data.props and data.props.plate or ''):gsub('^%s+', ''):gsub('%s+$', ''),
        netId = NetworkGetNetworkIdFromEntity(veh),
        vehicle = veh,
        garageId = data.garageId,
    })

    -- Fully prepared: release, make visible, get in.
    --
    -- Releasing the brake belongs at the end, after height, properties,
    -- health and damage are in place. Before that the vehicle would start
    -- falling again, and we would have saved the ground correction for nothing.
    SetEntityVelocity(veh, 0.0, 0.0, 0.0)
    FreezeEntityPosition(veh, false)
    SetEntityVisible(veh, true, false)
    SetPedIntoVehicle(PlayerPedId(), veh, -1)

    -- Fuel level LAST, and on BOTH paths.
    --
    -- Otherwise the tank never arrives as stored:
    --
    --   * stripHealthFromProps removes `fuelLevel` from the props so the
    --     framework does not set the state from an outdated value. But then
    --     NOBODY sets the native level any more – the vehicle keeps the one
    --     GTA assigned on spawn, practically full.
    --   * Setting only the state bag is not enough. Every resource that writes the
    --     native level back into the state bag (ox_fuel does exactly that)
    --     overwrites our value with "full" again.
    --   * And when storing, ParkCurrentVehicle reads
    --     `state.fuel or GetVehicleFuelLevel(veh)`. If the fallback applies,
    --     the never set native level lands in the DB – 100 again. The circle
    --     closes: the real consumption gets lost every time.
    --
    -- So set both. And after entering, not before: ox_fuel initializes the
    -- tank when a player takes over the vehicle – if we set it before, that
    -- initialization wins.
    local fuel = tonumber(data.fuel)
    if not fuel or fuel < 0 then fuel = 100.0 end
    if fuel > 100 then fuel = 100.0 end

    -- The fuel script of the server through te_bridge (area `fuel`; native without one).
    exports.te_bridge:setFuel(veh, fuel + 0.0)

    GarageDbg(('fuel set | netId=%s target=%s native=%s'):format(
        tostring(netId), tostring(fuel), tostring(GetVehicleFuelLevel(veh))))

    -- Storing allowed again - but only if everything sits with ownership.
    -- Otherwise the follow-up thread above is still running, and it releases
    -- as soon as it has reapplied the properties (or at the end of the budget).
    if prepared and not propsWithoutControl then
        finishPreparing(netId, (data.plate or ''):gsub('^%s+', ''):gsub('%s+$', ''), true)
    end

    return veh
end

--- Evaluates the server's answer to a spawn request.
--- 'slot' is the vector4 the client chose for the request itself (the same
--- value the server used for spawning) – needed for the collision request
--- and the position cross-check.
local function handleSpawnResponse(res, slot)
    if not res or not res.ok then
        TriggerEvent('te_garage:notify', res and res.reason or 'spawn_failed', 'error')
        return
    end
    return applyDataToServerSpawnedVehicle(res.netId, res, slot)
end

GarageHandleSpawn = handleSpawnResponse

-----------------------------------------------------------------------
-- One take-out at a time.
--
-- The three request functions below all hang on an NUI click, and the panel
-- only closes while the click is already on its way. A double click
-- therefore sent two requests for the same plate. The atomic status change
-- on the server catches that (the second ends in 'already_out'), but the
-- player saw an error message for an action that just succeeded.
--
-- The lock only covers the window that matters: from the click to the
-- server's answer. After that the vehicle exists (or not), and a second
-- request ends in 'already_active' or 'already_out' anyway – no lock needed
-- for that.
--
-- The deadline is only the safety net for an answer that never comes. It
-- must not depend on the preparation budget: with UnparkTotalMs + 3s the
-- player would be locked for 15 seconds after a SUCCESSFUL take-out,
-- although he has long been sitting in the car and maybe wants the next one.
local UNPARK_LOCK_MS = 10000
local unparkBusyUntil = 0
local unparkSeq     = 0

--- Returns nil if one is already running – otherwise the token the caller
--- uses to release its own lock again.
local function acquireUnparkLock()
    if GetGameTimer() < unparkBusyUntil then
        TriggerEvent('te_garage:notify', 'unpark_busy', 'info')
        return nil
    end
    unparkBusyUntil = GetGameTimer() + UNPARK_LOCK_MS
    unparkSeq = unparkSeq + 1
    return unparkSeq
end

--- Releases the lock as soon as the server answered – in BOTH directions.
---
--- Only its OWN: if a request runs into the deadline and the player starts a
--- new one, the late answer of the old one must not clear the new one's lock.
--- That is what the token is for.
local function releaseUnparkLock(token)
    if token ~= unparkSeq then return end
    unparkBusyUntil = 0
end

-----------------------------------------------------------------------
-- UNPARK flow
-----------------------------------------------------------------------
function RequestUnpark(garageId, plate)
    local garage = GarageDef(garageId)
    if not garage then
        TriggerEvent('te_garage:notify', 'no_access', 'error')
        return
    end
    local slotIndex = findFreeSpawnIndex(garage.spawn, garage.type)
    if not slotIndex then
        TriggerEvent('te_garage:notify', 'slots_full', 'error')
        return
    end
    local slot = garage.spawn[slotIndex]

    local token = acquireUnparkLock()
    if not token then return end

    -- Last argument: the native type determined from the model, so the
    -- server does not have to trust the stored one (client/utils.lua).
    TE.callback.trigger('te_garage:spawnRequest', function(res)
        -- In both cases: the server answered, the window for a double click
        -- is closed.
        releaseUnparkLock(token)

        if not res or not res.ok then
            TriggerEvent('te_garage:notify', res and res.reason or 'spawn_failed', 'error')
            return
        end
        handleSpawnResponse(res, slot)
    end, garageId, plate, slotIndex, GarageKnownNativeType(plate))
end

-----------------------------------------------------------------------
-- IMPOUND RELEASE flow: pre-check + spawn request
-----------------------------------------------------------------------
function RequestImpoundRelease(garageId, plate)
    local garage = GarageDef(garageId)
    if not garage then
        TriggerEvent('te_garage:notify', 'no_access', 'error')
        return
    end
    local slotIndex = findFreeSpawnIndex(garage.spawn, garage.type)
    if not slotIndex then
        TriggerEvent('te_garage:notify', 'slots_full', 'error')
        return
    end
    local slot = garage.spawn[slotIndex]

    local token = acquireUnparkLock()
    if not token then return end

    TE.callback.trigger('te_garage:impoundReleasePrepare', function(prep)
        if not prep or not prep.ok then
            releaseUnparkLock(token)
            TriggerEvent('te_garage:notify', prep and prep.reason or 'spawn_failed', 'error')
            return
        end
        TE.callback.trigger('te_garage:spawnRequest', function(res)
            releaseUnparkLock(token)

            if not res or not res.ok then
                TriggerEvent('te_garage:notify', res and res.reason or 'spawn_failed', 'error')
                return
            end
            NotifyTable({
                title       = L('notify_title_impound'),
                description = L('notify_released_paid', prep.fee or 0),
                type        = 'success', position = 'top',
            })
            handleSpawnResponse(res, slot)
        end, garageId, plate, slotIndex, GarageKnownNativeType(plate))
    end, garageId, plate)
end

-----------------------------------------------------------------------
-- OFFICER: take an impounded vehicle out of the lot (impound management)
--
-- No release: no fee, no deadline, the record stays. The vehicle is still
-- impounded and just standing outside right now.
-----------------------------------------------------------------------
function RequestImpoundCopUnpark(garageId, plate)
    local garage = GarageDef(garageId)
    if not garage then
        TriggerEvent('te_garage:notify', 'no_access', 'error')
        return
    end
    local slotIndex = findFreeSpawnIndex(garage.spawn, garage.type)
    if not slotIndex then
        TriggerEvent('te_garage:notify', 'slots_full', 'error')
        return
    end
    local slot = garage.spawn[slotIndex]

    local token = acquireUnparkLock()
    if not token then return end

    TE.callback.trigger('te_garage:impoundCopUnpark', function(res)
        releaseUnparkLock(token)

        if not res or not res.ok then
            TriggerEvent('te_garage:notify', res and res.reason or 'spawn_failed', 'error')
            return
        end
        handleSpawnResponse(res, slot)
    end, garageId, plate, slotIndex, GarageKnownNativeType(plate))
end

-----------------------------------------------------------------------
-- PARK: store the current vehicle
-----------------------------------------------------------------------
--- Returns false if nothing was sent at all.
---
--- The export ParkVehicle (client/api.lua) passes this on.
---
--- `true` means "sent", not "stored": whether the server accepts the
--- vehicle it decides (ownership, type, garage kind) and reports it through
--- 'te_garage:notify' or 'te_garage:parked'.
function ParkCurrentVehicle(garageId)
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then
        TriggerEvent('te_garage:notify', 'not_in_vehicle', 'error')
        return false
    end
    local veh = GetVehiclePedIsIn(ped, false)
    if GetPedInVehicleSeat(veh, -1) ~= ped then
        TriggerEvent('te_garage:notify', 'not_in_vehicle', 'error')
        return false
    end

    -- Vehicle of another resource (state bag garageForeign): not ours to
    -- store.
    if GarageIsForeign(veh) then
        TriggerEvent('te_garage:notify', 'park_foreign', 'info')
        return false
    end

    local blocked = GarageParkBlocked(veh)
    if blocked then
        TriggerEvent('te_garage:notify', blocked, 'info')
        return false
    end

    TriggerServerEvent('te_garage:park', GarageParkPayload(veh, garageId))
    return true
end

function GarageIsForeign(veh)
    return veh ~= 0 and DoesEntityExist(veh) and Entity(veh).state.garageForeign == true
end

function GarageParkBlocked(veh)
    if GarageInParkCooldown(veh) then return 'park_cooldown' end
    if GarageIsBeingPrepared(veh) then return 'park_preparing' end
    return nil
end

function GarageParkPayload(veh, garageId)
    -- Set the mod kit, as a precaution - not out of proven need.
    --
    -- The documentation requires it for WRITING ("Set modKit to 0 if you
    -- plan to call SET_VEHICLE_MOD", cfxnatives.dev), not for reading, and
    -- neither ox_lib nor ESX call it before reading.
    --
    -- Since the props are merged instead of replaced when storing
    -- (Garage.MergeParkProps), a wrong measurement here does no harm: the mod
    -- fields from the client are rejected anyway. But it would clutter the
    -- log - every store would report dozens of rejected fields, and the real
    -- cases would drown in them. One line is cheaper than a useless log.
    SetVehicleModKit(veh, 0)

    -- Roll the windows up BEFORE reading.
    --
    -- The state is recorded twice: by us as 'props.damage'
    -- (GarageCaptureDamage) and by the framework's vehicle properties as
    -- 'windowStatus'. Our own capture runs later, after the framework has
    -- already read. Since 'windowStatus' is in PARK_CLIENT_FIELDS, a
    -- rolled-down state would go into the database, and taking out would
    -- smash exactly these windows.
    GarageRollWindowsUp(veh)

    local props  = exports.te_bridge:getVehicleProperties(veh)

    -- Fill in the livery ESX loses when reading.
    --
    -- ESX reads like this:
    --     if GetVehicleMod(v,48) == -1 and GetVehicleLivery(v) ~= 0 then
    --         modLivery = GetVehicleLivery(v)
    --     end
    --
    -- Vehicles with legacy liveries always have -1 in mod 48. If their
    -- livery is 0 – the first one, a perfectly valid value – the condition
    -- does not apply and -1 is stored. On the next take-out ESX turns that
    -- into SetVehicleLivery(v, -1), and an invalid index makes GTA roll a
    -- variation from the carvariations. That is the random cycling.
    --
    -- We correct this here when saving instead of in the framework: the call
    -- sits in a core resource every vehicle spawn on the server uses.
    if (props.modLivery == nil or props.modLivery < 0)
        and GetVehicleLiveryCount(veh) > 0 then
        local legacy = GetVehicleLivery(veh)
        if legacy and legacy >= 0 then
            props.modLivery = legacy
        end
    end

    -- Fuel level: state bag first, native level as fallback.
    --
    -- The order is right – ox_fuel keeps the level in the state bag, so that
    -- is the more precise source. What matters is that the fallback finds a
    -- sensible value at all: since the native level is set too when taking
    -- out (see above), it does. Before, it always held GTA's spawn value, and
    -- an empty tank was saved as full.
    --
    -- Type check, because a state bag can contain anything: if something
    -- other than a number arrives, the native level is the better answer than
    -- a value the server then normalizes to 100.
    local fuel = tonumber(Entity(veh).state.fuel)
    if not fuel then fuel = GetVehicleFuelLevel(veh) end

    local engine = GetVehicleEngineHealth(veh)
    local body   = GetVehicleBodyHealth(veh)

    props.vehicleType = GarageVehicleNativeType(veh)
    -- Visible damage (windows/doors/tyres) goes into the props and thus into
    -- the DB. See GarageCaptureDamage in client/utils.lua.
    props.damage      = GarageCaptureDamage(veh)

    -- Before sending, while the entity still exists. Other scripts
    -- (te_mechanic: mileage) save their state here – afterwards the vehicle
    -- is gone and the last trip with it.
    TriggerEvent('te_garage:vehicleParked', {
        plate = (props.plate or ''):gsub('^%s+', ''):gsub('%s+$', ''),
        netId = NetworkGetNetworkIdFromEntity(veh),
        vehicle = veh,
        garageId = garageId,
    })

    return {
        garageId = garageId,
        plate    = (props.plate or ''):gsub('^%s+', ''):gsub('%s+$', ''),
        netId    = NetworkGetNetworkIdFromEntity(veh),
        -- Readable spawn name ("sultan") for the search in the impound
        -- management. Only available here: the server cannot translate the
        -- joaat hash from the props back.
        modelName = (GarageMetaFromModel(GetEntityModel(veh))),
        props    = props,
        fuel     = fuel,
        engine   = engine,
        body     = body,
    }
end

-----------------------------------------------------------------------
-- REAPPLY APPEARANCE
--
-- Counterpart to verifyAppearance in server/spawn.lua and the parts report
-- ('spawnProblem' 'mods'): a difference was found, and the server sets the
-- replicated state bag 'te_garage:apply'.
--
-- Only a client can set it: for mods and livery there are no server-side
-- setters, only getters. The bag goes to everyone in scope, and whoever
-- owns the entity right now reapplies.
--
-- Why not only the player who took it out: he may long be no owner any more
-- (walked away, streaming change) or not there at all. The case where the
-- appearance gets lost is the same one where ownership moved.
-----------------------------------------------------------------------
--- How many repair threads may run at once, and which netIds are being
--- processed right now.
---
--- Both needed because the server sets the bag per vehicle up to four times
--- two seconds apart and EVERY client in scope reacts. Without a cap a
--- fleet-wide restart starts dozens of threads for every bystander, all
--- waiting up to five seconds for the entity and then polling ownership ten
--- times.
---
--- The netId marker also prevents two attempts for the SAME vehicle from
--- overlapping – they carry the same props anyway, double work gains nothing.
local APPLY_MAX_THREADS = 10
local applyThreads = 0
local applyActive  = {}

AddStateBagChangeHandler('te_garage:apply', nil, function(bagName, _, value)
    if type(value) ~= 'table' then return end

    local netId = tonumber(value.netId)
    if not netId or type(value.props) ~= 'table' then return end

    if applyActive[netId] then return end
    if applyThreads >= APPLY_MAX_THREADS then return end

    -- Bring it into the shape applyProps expects.
    local data = { props = value.props, plate = value.plate }

    applyActive[netId] = true
    applyThreads = applyThreads + 1

    CreateThread(function()
        -- From here on EVERY return path must release both counters.
        local function done()
            applyActive[netId] = nil
            applyThreads = applyThreads - 1
        end

        -- Wait for the entity: the bag can arrive before this client has
        -- streamed the vehicle.
        local deadline = GetGameTimer() + 5000
        while not NetworkDoesEntityExistWithNetworkId(netId) and GetGameTimer() < deadline do
            Wait(100)
        end

        local veh = NetworkDoesEntityExistWithNetworkId(netId)
            and NetworkGetEntityFromNetworkId(netId)
        if not veh or veh == 0 or not DoesEntityExist(veh) then return done() end

        -- Only the owner sets. Without ownership the mod natives write only
        -- into the local copy – and still report success when read back. This
        -- silent failure is the reason we are here at all.
        --
        -- Several attempts, because ownership can jump in the first seconds
        -- after the spawn. Whoever never gets it does nothing: another client
        -- has the bag as well and takes over then.
        for _ = 1, 10 do
            if not entityMatchesNetId(veh, netId) then return done() end

            if NetworkGetEntityOwner(veh) == PlayerId() then
                GarageDbg(('appearance reapplied (attempt %s) | netId=%s plate=%s'):format(
                    tostring(value.attempt), tostring(netId), tostring(data.plate)))

                applyProps(veh, data)

                -- The plate belongs in the same write: it lives in the same
                -- sync node as colour and mods. Pushed separately it would
                -- report the node again from the local state and could
                -- overwrite what we just set.
                if type(data.plate) == 'string' and data.plate ~= '' then
                    SetVehicleNumberPlateText(veh, data.plate)
                end

                -- Visible damage is not part of the appearance node, but
                -- SetVehicleProperties repairs it too.
                GarageApplyDamage(veh, data.props.damage)
                return done()
            end

            Wait(400)
        end

        -- Never got ownership: another client has it and takes over.
        done()
    end)
end)

RegisterNetEvent('te_garage:parked', function(plate)
    NotifyTable({
        title       = L('notify_title'),
        description = L('notify_parked'),
        type        = 'success', position = 'top',
    })
end)
