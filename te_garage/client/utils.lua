-- ---- te_bridge helpers (framework-neutral) ----

-- The job in the garage's layout, built once and kept until te_bridge reports a change (TE.getJob reads
-- te_bridge's cache, the events below drop ours). Shared by the nearby list, blips, keys and the NUI.
local playerJob = false   -- false = not built yet; nil = no job

local function dropPlayerJob() playerJob = false end
AddEventHandler('te_bridge:jobChanged', dropPlayerJob)
AddEventHandler('te_bridge:playerLoaded', dropPlayerJob)
AddEventHandler('te_bridge:playerUnloaded', dropPlayerJob)

--- Job of the own character in the layout the garage reads (name, grade, grade_name, label, boss).
--- The same table until the job changes: read it, never change it.
function PlayerJob()
    if playerJob ~= false then return playerJob end
    local job = TE.getJob()
    if not job then
        -- not cached: before the character is loaded there is no event that would drop it
        return nil
    end
    playerJob = {
        name = job.name, label = job.label, grade = tonumber(job.grade) or 0,
        grade_name = job.gradeName, grade_label = job.gradeLabel, boss = job.boss == true,
    }
    return playerJob
end

--- Moves a ped (and what it drives) to coords; vector4 also sets the heading. Waits for the ground.
function Teleport(ped, coords)
    RequestCollisionAtCoord(coords.x, coords.y, coords.z)
    SetEntityCoords(ped, coords.x, coords.y, coords.z, false, false, false, false)
    if coords.w then SetEntityHeading(ped, coords.w) end
    local deadline = GetGameTimer() + 3000
    while not HasCollisionLoadedAroundEntity(ped) and GetGameTimer() < deadline do Wait(0) end
end

local NOTIFY_KINDS = { inform = 'info', info = 'info', success = 'success', error = 'error', warning = 'warning' }

--- A message in the layout of the old notify tables ({ title, description, type }) through te_bridge.
function NotifyTable(data)
    TE.notify(data.description or data.text or '', NOTIFY_KINDS[data.type] or 'info', data.title)
end

CurrentGarage = nil

-- Garages another resource registered with us at runtime (house garages
-- from te_housing). They are not in the config, so the client fetches them
-- from the server on open and keeps them here – spawn slots and preview
-- need the definition locally.
local dynamicGarages = {}

--- Definition of a garage, whatever the source.
--- Use it wherever any garage_id can arrive; `Config.Garages[id]` alone does
--- not know the registered ones.
function GarageDef(id)
    if id == nil then return nil end
    return Config.Garages[id] or dynamicGarages[id]
end

function GarageCacheDef(id, def)
    if type(id) ~= 'string' or type(def) ~= 'table' then return nil end
    -- Across the resource boundary coordinates arrive as tables, not as
    -- vector3/vector4 – normalize first, then keep.
    local clean = GarageNormalizeDef(def)
    if not clean then return nil end
    clean.kind = def.kind or clean.kind
    dynamicGarages[id] = clean
    return clean
end

-- Notify texts: the server and the client send a key (e.g. 'cant_remove_owner'),
-- the text is locales/<lang>.json under 'notify_<key>'. Unknown keys are shown
-- as they are, so a reason from another resource is not lost.
local function notifyText(key)
    local localeKey = 'notify_' .. tostring(key)
    local text = L(localeKey)
    if text == localeKey then return tostring(key) end
    return text
end

-- Notify wrapper.
-- kind: 'success' | 'error' | 'info' | 'warning' | 'inform'
local function mapKind(kind)
    if kind == 'success' then return 'success' end
    if kind == 'error'   then return 'error'   end
    if kind == 'warning' then return 'warning' end
    return 'inform'
end

RegisterNetEvent('te_garage:notify', function(key, kind)
    local msg = notifyText(key)
    NotifyTable({
        title       = L('notify_title'),
        description = msg,
        type        = mapKind(kind),
        position    = 'top',
    })
end)

-- Besides the local print also to the server, so the line ends up in the
-- server log instead of only in the player's F8 console. The budget against
-- abuse sits on the server side (server/log.lua).
--
-- Only in debug mode, like the print: the lines come from every client the
-- vehicle is in scope for, not only from the player taking it out.
local dbgToServer = not Config.Log or not Config.Log.client
    or Config.Log.client.enabled ~= false

function GarageDbg(...)
    if not Config.Debug then return end
    print('[te_garage]', ...)
    if not dbgToServer then return end

    local n = select('#', ...)
    if n == 0 then return end

    local parts = {}
    for i = 1, n do parts[i] = tostring((select(i, ...))) end
    TriggerServerEvent('te_garage:clientLog', table.concat(parts, ' '))
end

-- ── Shared TextUI ────────────────────────────────────────────────────
--
-- The text UI is global, there is exactly ONE. Several places in this
-- resource use it: the garage marker (client/main.lua), the hotwire hint in
-- the vehicle (client/keys.lua) and the halls. A separate "is it visible
-- right now?" flag per place breaks as soon as a vehicle without a key
-- stands in a garage: the key hint overwrites the garage display, and its
-- hideKeyText() also hides the garage display when getting out, which
-- main.lua still considers visible and does not set again.
--
-- So there is one shared owner. Whoever shows last gets it; whoever lets
-- go only hides it if he holds it. And because the callers show again from
-- their tick every time, the other one gets it back on its next pass.
-- Priority instead of "whoever comes last".
--
-- Without a priority the two fight: the garage tick runs every frame, the
-- key thread every 250 ms, and both want to show as soon as a player without
-- a key sits in a vehicle next to a garage marker. Every switch is a new
-- show call – it flickers visibly and sends an NUI message sixty times a
-- second.
--
-- The key hint wins: whoever cannot start the engine has a more urgent
-- problem than whether he could store the car here.
local TEXT_PRIO = { garage = 1, gate = 1, house = 1, keys = 2, hall = 3, hall_peek = 4 }

local textOwner, textMsg = nil, nil

--- Returns whether te_garage may react to its keys now (te_bridge TE.prompt: one hint and one owner of the key for all
--- resources). Every loop that reads E or G next to its hint asks this first.
function GarageShowText(owner, msg)
    -- A lower priority does not push out a higher one.
    if not (textOwner and textOwner ~= owner
        and (TEXT_PRIO[owner] or 0) < (TEXT_PRIO[textOwner] or 0)) then
        textOwner, textMsg = owner, msg
    end
    return TE.prompt.show('hint', textMsg)
end

function GarageHideText(owner)
    if textOwner ~= owner then return end
    TE.prompt.hide('hint')
    textOwner, textMsg = nil, nil
end

-- ── Vehicle metadata for the NUI (image + display) ──────────────────
-- The framework stores the model as joaat hash (not reversible). From the
-- hash we get client side:
--   spawnName   -> for the image URL          (e.g. "asbo")
--   displayName -> readable name              (e.g. "Asbo")
--   make        -> manufacturer               (e.g. "Maxwell")
--- Metadata directly from a model hash.
function GarageMetaFromModel(modelHash)
    if type(modelHash) ~= 'number' or modelHash == 0 then return nil, nil, nil end

    local gameName = GetDisplayNameFromVehicleModel(modelHash)   -- label key, e.g. "ASBO"
    if not gameName or gameName == '' or gameName == 'CARNOTFOUND' or gameName == 'NULL' then
        return nil, nil, nil
    end

    local spawnName = gameName:lower()                   -- "asbo" (image URL)

    local displayName = GetLabelText(gameName)           -- "Asbo"
    if not displayName or displayName == '' or displayName == 'NULL' then
        displayName = gameName
    end

    local make = nil
    local makeKey = GetMakeNameFromVehicleModel(modelHash)   -- label key, e.g. "MAXWELL"
    if makeKey and makeKey ~= '' then
        make = GetLabelText(makeKey)
        if not make or make == '' or make == 'NULL' then make = nil end
    end

    return spawnName, displayName, make
end

function GarageVehicleMeta(vehicleJson)
    if type(vehicleJson) ~= 'string' then return nil, nil, nil end
    local ok, props = pcall(json.decode, vehicleJson)
    if not ok or type(props) ~= 'table' then return nil, nil, nil end

    local m = props.model
    if type(m) == 'string' then m = joaat(m) end   -- fleet creation: plain name -> hash
    return GarageMetaFromModel(m)
end

-- Native type per plate, determined from the model of the stored props.
--
-- Goes to the server when taking out (see 'GarageKnownNativeType'). The
-- `vehicleType` stored there can be wrong, and then it stays wrong: a plane
-- stored as 'heli' comes out of the garage as a Buzzard, on storing the
-- model no longer matches the row, and the server keeps the old type. If
-- the type is missing, the server also guesses 'heli' for air garages. Only
-- the client can decide from the model.
local nativeTypeByPlate = {}

local function nativeTypeFromJson(vehicleJson)
    if type(vehicleJson) ~= 'string' then return nil end
    local ok, props = pcall(json.decode, vehicleJson)
    if not ok or type(props) ~= 'table' then return nil end

    local m = props.model
    if type(m) == 'string' then m = joaat(m) end
    if type(m) ~= 'number' or m == 0 then return nil end
    if not IsModelInCdimage(m) then return nil end

    return GarageNativeTypeFromModel(m)
end

--- Native type for the plate from the last shown list, otherwise nil.
function GarageKnownNativeType(plate)
    return nativeTypeByPlate[plate]
end

-- Attaches the NUI metadata to every vehicle of a server response.
-- `fleet` tells the UI that the vehicle belongs to the faction – the
-- restrictions on renaming and transferring depend on it.
function GarageWithSpawnNames(res)
    if type(res) == 'table' and type(res.vehicles) == 'table' then
        for _, v in ipairs(res.vehicles) do
            if type(v) == 'table' then
                local spawnName, displayName, make = GarageVehicleMeta(v.vehicle)
                v.spawnName   = spawnName
                v.displayName = displayName
                v.make        = make
                v.fleet       = type(v.owner) == 'string' and v.owner:sub(1, 4) == 'job:' or false

                if v.plate then
                    nativeTypeByPlate[v.plate] = nativeTypeFromJson(v.vehicle)
                end
            end
        end
    end
    return res
end

--- Vehicle type ('car' | 'boat' | 'air') from the stored props.
--- Only the client can do that: resolving the model hash to the vehicle kind
--- lives in the game natives.
function GarageVehicleTypeFromJson(vehicleJson)
    if type(vehicleJson) ~= 'string' then return nil end
    local ok, props = pcall(json.decode, vehicleJson)
    if not ok or type(props) ~= 'table' then return nil end

    local m = props.model
    if type(m) == 'string' then m = joaat(m) end
    if type(m) ~= 'number' or m == 0 then return nil end
    if not IsModelInCdimage(m) then return nil end

    return GarageTypeFromModel(m)
end

--- Reports gaps in the vehicle table back to the server.
---
--- Two things only the client can contribute, because both depend on the
--- model hash and the matching natives exist only in the game:
---
---   * `model_name` – the readable spawn name the impound management
---     searches by. It is empty for legacy vehicles.
---
---   * `type` – ESX creates bought vehicles with 'vehicle'. That is its
---     default value and does not say whether the thing drives, swims or
---     flies. Garages filter by exactly that, so we fill in the real type; a
---     wrongly sorted boat thus moves into the boat garage by itself.
---
--- Both come up when displaying anyway and cost nothing extra. The server
--- only writes into empty or undetermined fields.
--- Plates already reported this session.
---
--- The report ran on every open, list refresh, tab switch and page or search
--- input of the impound management – each time with the same vehicles. The
--- server only writes into empty fields anyway, so the repetitions were pure
--- load: a server event plus up to 100 UPDATEs per call, in the worst case
--- per typed character in the search.
---
--- Only a session cache: if something goes wrong, it is open again on the
--- next connect. That is enough, because the stock heals itself as soon as a
--- report gets through once.
local reportedMeta = {}

-- Own budget, matched to the server side (server/main.lua: 6 calls per
-- 10 s).
--
-- Without it the stock does NOT heal itself, but the opposite: the server
-- drops the WHOLE event from the seventh call in the window on, while the
-- client considers its plates reported. When paging quickly through the
-- impound management, the vehicles from page seven on would be excluded from
-- the report for the rest of the session – `model_name` would stay empty, a
-- wrongly typed boat would stay in the car garage.
--
-- Whoever is over budget does not send at all and remembers nothing either:
-- the next call in the next window catches up.
local META_MAX_CALLS = 6
local META_WINDOW_MS = 10000
local metaWindowStart, metaUsed = 0, 0

function GarageReportVehicleMeta(res)
    if type(res) ~= 'table' or type(res.vehicles) ~= 'table' then return end

    local now = GetGameTimer()
    if now - metaWindowStart >= META_WINDOW_MS then
        metaWindowStart, metaUsed = now, 0
    end
    if metaUsed >= META_MAX_CALLS then return end

    local out, count = {}, 0
    for _, v in ipairs(res.vehicles) do
        -- The server processes at most 100 entries per event and drops the
        -- rest. So the same limit here, so we do not tick off as reported
        -- what never arrives over there.
        if count >= 100 then break end

        if type(v) == 'table' and v.plate and not reportedMeta[v.plate] then
            local entry

            local storedName = v.model_name
            if v.spawnName and (storedName == nil or storedName == '') then
                entry = { model = v.spawnName }
            end

            if v.type == nil or v.type == '' or v.type == 'vehicle' then
                local real = GarageVehicleTypeFromJson(v.vehicle)
                if real then
                    entry = entry or {}
                    entry.vtype = real
                end
            end

            if entry then
                out[v.plate] = entry
                count = count + 1
            end
        end
    end

    if count > 0 then
        metaUsed = metaUsed + 1
        TriggerServerEvent('te_garage:reportVehicleMeta', out)

        -- Tick off only AFTER sending, and only what went along.
        for plate in pairs(out) do reportedMeta[plate] = true end
    end
end

-- ── Native vehicle type for CreateVehicleServerSetter ────────────────
-- The server native needs the REAL entity type of the model
-- (automobile/bike/boat/...). Our garage.type 'car' covers cars AND
-- motorbikes/quads. If a bike is spawned as 'automobile', OneSync discards
-- the server object → tracking breaks → storing no longer deletes the
-- entity. So: determine the type client side on the real entity and persist
-- it in the props when storing.
function GarageNativeTypeFromModel(model)
    if IsThisModelABike(model) or IsThisModelABicycle(model) then
        return 'bike'
    elseif IsThisModelABoat(model) or IsThisModelAJetski(model) then
        return 'boat'
    elseif IsThisModelAHeli(model) then
        return 'heli'
    elseif IsThisModelAPlane(model) then
        return 'plane'
    elseif IsThisModelATrain(model) then
        return 'train'
    end
    -- cars, quads, trailers → 'automobile'
    return 'automobile'
end

function GarageVehicleNativeType(veh)
    return GarageNativeTypeFromModel(GetEntityModel(veh))
end

-- ── Model resolution for the fleet management ───────────────────────
-- The admin types a spawn name ("police3"). Before it becomes a DB row we
-- check here whether the model exists at all – otherwise a vehicle ends up
-- in the garage that only throws 'bad_model' when taken out. This check is
-- not possible server side, because the model natives only exist on the
-- client.
--
-- Also returns the native type, so a motorbike in a 'car' garage is spawned
-- correctly from the start.
function GarageResolveModel(modelName)
    if type(modelName) ~= 'string' then return { ok = false, reason = 'unknown_model' } end
    modelName = modelName:lower():gsub('%s+', '')
    if modelName == '' then return { ok = false, reason = 'unknown_model' } end

    local hash = joaat(modelName)
    if not IsModelInCdimage(hash) or not IsModelAVehicle(hash) then
        return { ok = false, reason = 'unknown_model' }
    end

    local spawnName, displayName, make = GarageMetaFromModel(hash)
    return {
        ok          = true,
        model       = modelName,
        spawnName   = spawnName or modelName,
        displayName = displayName,
        make        = make,
        vehicleType = GarageNativeTypeFromModel(hash),
        garageType  = GarageTypeFromModel(hash),
    }
end

-- ── Visible damage: windows, doors, tyres ───────────────────────────
--
-- engine/body only cover the numbers. A broken windscreen, a torn-off door
-- or a flat tyre live in their own natives and are otherwise lost when
-- taking out – SetVehicleFixed repairs them too.
--
-- We capture the state ourselves here instead of relying on the
-- framework's GetVehicleProperties: depending on the version it does not
-- contain windowsBroken/doorsBroken/tyreBurst at all.
--
-- Indices (GTA standard):
--   windows 0-7, 6 = windscreen, 7 = rear window
--   doors   0-5, 4 = bonnet, 5 = boot
--   tyres   0-7

local WINDOW_MAX = 7
local DOOR_MAX   = 5
local TYRE_MAX   = 7

-- Windows are rolled up before capturing.
--
-- 'IsVehicleWindowIntact' is not "whole or broken" but "glass sits in the
-- frame or not". A rolled-down window reports 'false' just like a shattered
-- one – and GarageApplyDamage turns every entry into a 'SmashVehicleWindow'
-- when taking out. Whoever parked his car with an open window got it back
-- with a smashed window, which then stayed stored.
--
-- The two cases cannot be told apart: no native separates "rolled down"
-- from "broken", and 'RollUpWindow' resets both. So we make the state
-- unambiguous instead of guessing – when storing, all windows are up.
--
-- The price: a REALLY broken window does not survive storing, it
-- is intact after taking out. That is the deliberately chosen side of the
-- trade – a free glazier is more harmless than a garage door that smashes
-- windows.
--- Global, not local: rolling up must happen BEFORE reading the props, not
--- only during our own damage capture.
---
--- The framework's vehicle properties record the window state a second time
--- as 'windowStatus', read in ParkCurrentVehicle BEFORE
--- 'GarageCaptureDamage'. Since 'windowStatus' is in PARK_CLIENT_FIELDS, the
--- rolled-down state went into the database again - and taking out smashes
--- every window stored as not intact.
---
--- So rolling up happens early and the capture afterwards.
function GarageRollWindowsUp(veh)
    if not DoesEntityExist(veh) then return end

    for i = 0, WINDOW_MAX do
        RollUpWindow(veh, i)
    end
end

local rollWindowsUp = GarageRollWindowsUp

function GarageCaptureDamage(veh)
    local windows, doors, tyres = {}, {}, {}

    -- No reading after rolling up: 'RollUpWindow' is FIX_VEHICLE_WINDOW in
    -- the native reference and repairs the window. The list would always be
    -- empty afterwards anyway – and if the native needed a frame, exactly
    -- the old bug would be back. 'windows' stays as an empty list so the
    -- format of the stored props stays the same.
    rollWindowsUp(veh)

    for i = 0, DOOR_MAX do
        if IsVehicleDoorDamaged(veh, i) then doors[#doors+1] = i end
    end
    for i = 0, TYRE_MAX do
        if IsVehicleTyreBurst(veh, i, false) then
            -- true = completely gone (on the rim), false = just flat
            tyres[#tyres+1] = { index = i, onRim = IsVehicleTyreBurst(veh, i, true) }
        end
    end

    return { windows = windows, doors = doors, tyres = tyres }
end

--- Must run AFTER SetVehicleFixed, otherwise the fix repairs everything away.
function GarageApplyDamage(veh, damage)
    if type(damage) ~= 'table' then return end

    for _, i in ipairs(damage.windows or {}) do
        SmashVehicleWindow(veh, tonumber(i))
    end
    for _, i in ipairs(damage.doors or {}) do
        -- deleteDoor = true: the door is gone without creating a physics
        -- prop. With false, EVERY take-out would drop another
        -- door/bonnet/boot lid next to the vehicle and leave it there –
        -- although it was knocked off somewhere else entirely.
        SetVehicleDoorBroken(veh, tonumber(i), true)
    end

    local tyres = damage.tyres or {}
    if #tyres > 0 then
        -- Without this the game ignores SetVehicleTyreBurst on some models.
        --
        -- The switch is RESET afterwards. It is the same one that turns off
        -- bulletproof tyres: the framework sets it to false from
        -- 'modBulletProofTires', and this function runs afterwards. Without
        -- the reset every take-out of a vehicle with at least one flat tyre
        -- silently removed the bought bulletproof tyres.
        local couldBurst = GetVehicleTyresCanBurst(veh)

        SetVehicleTyresCanBurst(veh, true)
        for _, t in ipairs(tyres) do
            SetVehicleTyreBurst(veh, tonumber(t.index), t.onRim == true, 1000.0)
        end

        -- Only reset if it was off before. Leaving the normal case (on)
        -- untouched saves a native call per take-out.
        if couldBurst == false then
            SetVehicleTyresCanBurst(veh, false)
        end
    end
end

-- ── Garage category of a model ──────────────────────────────────────
-- Maps a model to our three garage.type values. Needed in two places: for
-- the impound default fee and when creating fleet vehicles (does the model
-- fit into this garage at all?). Everything that is no boat/heli/plane –
-- bikes and quads too – counts as 'car'.
function GarageTypeFromModel(model)
    if IsThisModelABoat(model) or IsThisModelAJetski(model) then
        return 'boat'
    elseif IsThisModelAHeli(model) or IsThisModelAPlane(model) then
        return 'air'
    end
    return 'car'
end

function GarageVehicleFeeType(veh)
    return GarageTypeFromModel(GetEntityModel(veh))
end

-- ── Are the parts really on the vehicle? ────────────────────────────
--
-- A long-standing report: "I get out and back in, and the car suddenly
-- drives slower." The existing check (verifyAppearance in server/spawn.lua)
-- only looks at plate and paint - exactly not at what you notice when
-- driving.
--
-- These fields determine how a car drives. A difference here means setting
-- did not work or something reset it later.
local DRIVING_MODS = {
    { field = 'modEngine',       name = 'Engine' },
    { field = 'modTransmission', name = 'Transmission' },
    { field = 'modBrakes',       name = 'Brakes' },
    { field = 'modSuspension',   name = 'Suspension' },
    { field = 'modArmor',        name = 'Armour' },
    { field = 'modTurbo',        name = 'Turbo',  toggle = 18 },
}

--- What the record requires against what is on the vehicle.
---
--- Returns a list of readable differences, empty if everything is in place.
---
--- 'SetVehicleModKit' before it for caution and consistency: the docs
--- require it for writing, not for reading (cfxnatives.dev,
--- SET_VEHICLE_MOD_KIT), and it costs nothing.
---
--- Important when reading the output: 'GET_VEHICLE_MOD' returns -1 if the
--- part is STOCK. A reported -1 therefore means "nothing fitted on the
--- vehicle", not "could not be read".
--- (Entry keys: `field` = props field, `toggle` = toggle mod index.)
function GarageModDiff(veh, props)
    if not DoesEntityExist(veh) or type(props) ~= 'table' then return {} end

    SetVehicleModKit(veh, 0)

    local diff = {}

    for _, entry in ipairs(DRIVING_MODS) do
        local target = props[entry.field]
        if target ~= nil then
            local actual
            if entry.toggle then
                actual = IsToggleModOn(veh, entry.toggle) and true or false
                target = target ~= false and target ~= 0
            else
                actual = GetVehicleMod(veh, ({
                    modEngine = 11, modTransmission = 13, modBrakes = 12,
                    modSuspension = 15, modArmor = 16,
                })[entry.field])
            end

            -- Only report what is MISSING on the vehicle.
            --
            -- The other direction - the car has a part the remembered state
            -- does not know - is no loss but an outdated memo: if the
            -- workshop fits something after taking out, te_mechanic writes
            -- that into the database itself, but the copy this client kept
            -- when taking out knows nothing of it. Those made up most of the
            -- reported differences - false alarms that covered the real
            -- cases.
            local missing = (actual == -1 or actual == false or actual == nil)
                and not (target == -1 or target == false or target == nil)

            if missing then
                diff[#diff + 1] = ('%s(target=%s actual=%s)')
                    :format(entry.name, tostring(target), tostring(actual))
            end
        end
    end

    return diff
end

--- What the garage last applied to a vehicle.
---
--- By plate, because entity handles and netIds are recycled. The cap keeps
--- the memo from growing without limit on a long-running client - a player
--- does not handle more than a few dozen vehicles in a session anyway.
local rememberedProps, rememberedOrder = {}, {}
local REMEMBER_MAX = 40

function GarageRememberProps(plate, props)
    if type(plate) ~= 'string' or plate == '' or type(props) ~= 'table' then return end

    if rememberedProps[plate] == nil then
        rememberedOrder[#rememberedOrder + 1] = plate
        if #rememberedOrder > REMEMBER_MAX then
            rememberedProps[table.remove(rememberedOrder, 1)] = nil
        end
    end

    rememberedProps[plate] = props
end

function GarageRememberedProps(plate)
    if type(plate) ~= 'string' then return nil end
    return rememberedProps[plate]
end

-- ── Vehicle change ──────────────────────────────────────────────────
--
-- Own detection instead of lib.onCache('vehicle'): on a server where
-- te_garage runs without an anti-cheat include that ox_lib itself loads,
-- the cache events never reached this resource - no engine block, no entry
-- check.
--
-- It asks the same thing ox_lib detects the change by (GetVehiclePedIsIn),
-- just at its own pace. One native every 250 ms.
--
-- cb(veh, previous): veh is the new vehicle or false, previous the one
-- before or false - like lib.onCache.
local vehicleChangeCbs = {}

function GarageOnVehicleChange(cb)
    vehicleChangeCbs[#vehicleChangeCbs + 1] = cb
end

CreateThread(function()
    -- Start at 0: whoever already sits in a vehicle at resource start gets
    -- the change reported on the first pass.
    local last = 0

    while true do
        local veh = GetVehiclePedIsIn(PlayerPedId(), false)

        if veh ~= last then
            local current, previous = veh ~= 0 and veh or false, last ~= 0 and last or false
            last = veh

            for i = 1, #vehicleChangeCbs do
                CreateThread(function() vehicleChangeCbs[i](current, previous) end)
            end
        end

        Wait(250)
    end
end)

-- ── Recheck on entering ─────────────────────────────────────────────
--
-- The long-standing report: "I get out and back in, and the car suddenly
-- drives slower." A check right after taking out would not see it - the
-- parts are probably still in place then. So it looks on ENTERING.
--
-- Only a log line, no intervention: first it must be proven WHAT gets lost
-- and when. Reapplying without that knowledge would be guessing.
--
-- 'ownership' is in the line because it is the first suspicion: without
-- network ownership the mod natives only write into the local copy and
-- still report success.
--
-- Runs on entering, triggered by GarageOnVehicleChange (above).
local function checkOnEnter(veh)
    local plate = (GetVehicleNumberPlateText(veh) or '')
        :gsub('^%s+', ''):gsub('%s+$', '')
    local props = GarageRememberedProps(plate)
    if not props then return end

    -- Do not measure without network ownership.
    --
    -- 'GetVehicleMod' then reads the local copy, which does not know the real
    -- state. The reported missing parts came exactly from entries without
    -- ownership - with ownership nothing was ever missing. A measurement
    -- that cannot be trusted does not belong in the log; it would only cover
    -- the real case.
    --
    -- Skipping still writes a line: otherwise one cannot tell whether the
    -- check did not run at all or never had ownership.
    if not NetworkHasControlOfEntity(veh) then
        GarageDbg(('enter not measured | plate=[%s] | no ownership'):format(plate))
        return
    end

    local diff = GarageModDiff(veh, props)
    if #diff == 0 then
        GarageDbg(('enter ok | plate=[%s] | parts in place'):format(plate))
    else
        GarageDbg(('enter DIFFERS | plate=[%s] | %s | ownership=%s'):format(
            plate, table.concat(diff, ','),
            tostring(NetworkHasControlOfEntity(veh))))
    end
end

-- Counts every vehicle change. A check still waiting recognizes by it that
-- the player got out or switched vehicles in the meantime.
local enterCount = 0

GarageOnVehicleChange(function(veh)
    enterCount = enterCount + 1
    if not veh then return end
    local myCount = enterCount

    -- GetVehiclePedIsIn reports the vehicle already during the enter
    -- animation. So wait until really seated.
    CreateThread(function()
        local untilTime = GetGameTimer() + 10000
        while not IsPedInVehicle(PlayerPedId(), veh, false) do
            if myCount ~= enterCount or GetGameTimer() > untilTime
                or not DoesEntityExist(veh) then
                return
            end
            Wait(100)
        end

        -- Ownership only moves to the new driver when getting in. Give it
        -- some time before measuring without it (and only noting that).
        untilTime = GetGameTimer() + 2000
        Wait(700)
        while not NetworkHasControlOfEntity(veh) and GetGameTimer() < untilTime do
            Wait(100)
        end

        if myCount ~= enterCount or not DoesEntityExist(veh)
            or GetVehiclePedIsIn(PlayerPedId(), false) ~= veh then
            return
        end
        checkOnEnter(veh)
    end)
end)

-- Window and focus of the page, kept until it has loaded (te_bridge TE.nui). te_bridge before 1.2.0 has none: messages
-- and focus go out at once.
GarageNui = TE.nui or {
    open = function(message) SendNUIMessage(message) SetNuiFocus(true, true) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}
