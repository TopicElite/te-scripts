TuningStore = {}

-- The tuning state of all vehicles, taken over from te_tuner.
--
-- Table, columns and contents stayed unchanged. That is why nothing has to be
-- migrated when switching - and why 'Config.Tuning.enabled' exists: as long
-- as te_tuner still runs, it keeps the same table in memory. Two writers
-- would be data loss by design, so nothing here touches it before the switch
-- is flipped.
--
-- Reads come from memory, writes always go to both. An order must not wait
-- for the database, but a server restart must not lose anything either.

local cache = {}
local loaded = false

-- 'purge_offset' is new: in te_tuner the client fired an event for it that
-- nobody received on the server - the point was gone after leaving the
-- vehicle. The schema creates the column if it is missing.
local COLUMNS = {
    'plate', 'controlunit', 'antilag', 'antilag_enabled', 'esp', 'nos',
    'nos_level', 'burst_config', 'rgb', 'rgb_enabled', 'rgb_profiles',
    'xenon_enabled', 'exhaust_profile', 'purge_offset', 'stancer', 'stancer_profile',
    'rgb_control',
}

local function tableName()
    return Config.Tuning.table or 'te_mechanic_tuning'
end

--- Writes only happen once startup is complete.
---
--- Without this check the cache would be empty on failure, and the first
--- write would put a row of defaults over the real tuning state. The cache is
--- the truth written from here - so an empty cache must never write.
---
--- 'loaded' belongs to it: if loading failed, the cache is empty, and every
--- write would put a row of defaults over the real state (ON DUPLICATE KEY
--- UPDATE writes all columns).
local function enabled()
    return Config.Tuning.enabled == true and Bootstrap.isReady() and loaded
end

--- Only an alias: 'Const.Plate'
--- normalises plates (upper case, trimmed) for everyone, including the
--- lower-case plates from the database.
local function plateOf(plate)
    return Const.Plate(plate)
end

-- A few columns started out as yes/no and carry JSON today. Old rows still
-- exist, so both are accepted.
local function decodeState(raw, fallback)
    if raw == nil or raw == '' or raw == 0 or raw == '0' then return fallback(nil) end

    if type(raw) == 'string' then
        local ok, decoded = pcall(json.decode, raw)
        if ok and type(decoded) == 'table' then return fallback(decoded) end
    elseif type(raw) == 'table' then
        return fallback(raw)
    end

    -- Legacy: only on/off was stored, colour and zones are lost.
    local state = fallback(nil)
    state.enabled = true
    return state
end

local function decodeJson(raw)
    if raw == nil or raw == '' then return nil end
    if type(raw) == 'table' then return raw end

    local ok, decoded = pcall(json.decode, raw)
    return ok and decoded or nil
end

local function toBool(value)
    if type(value) == 'boolean' then return value end
    if type(value) == 'number' then return value == 1 end
    if type(value) == 'string' then return value == '1' or value:lower() == 'true' end

    return false
end

local function fromRow(row)
    local stancer = toBool(row.stancer)

    return Tuning.sanitize({
        controlunit = toBool(row.controlunit),
        antilag = toBool(row.antilag),
        antilag_enabled = toBool(row.antilag_enabled),
        esp = toBool(row.esp),
        nos = toBool(row.nos),
        nos_level = tonumber(row.nos_level) or 0.0,
        burst_config = decodeJson(row.burst_config),
        rgb = toBool(row.rgb),
        rgb_control = toBool(row.rgb_control),
        rgb_state = decodeState(row.rgb_enabled, Tuning.neonState),
        rgb_profiles = decodeJson(row.rgb_profiles),
        xenon_state = decodeState(row.xenon_enabled, Tuning.xenonState),
        exhaust_profile = decodeJson(row.exhaust_profile),
        purge_offset = decodeJson(row.purge_offset),
        stancer = stancer,
        stancer_profile = stancer and decodeJson(row.stancer_profile) or nil,
    })
end

function TuningStore.load()
    -- NOT 'enabled()': loading happens in bootstrap.lua BEFORE
    -- 'ready = true', and 'enabled()' requires 'ready'. Loading would never
    -- run, the cache would stay empty - exactly the case 'enabled()' is
    -- meant to protect against.
    if Config.Tuning.enabled ~= true then return end

    local ok, rows = pcall(MySQL.query.await,
        ('SELECT %s FROM %s'):format(table.concat(COLUMNS, ', '), tableName()), {})

    if not ok then
        return Log.error('tuning data could not be loaded: %s', tostring(rows))
    end

    cache = {}
    local count, broken = 0, 0

    for _, row in ipairs(rows or {}) do
        local plate = plateOf(row.plate)

        if plate then
            -- Guarded individually: an error here would otherwise run out of
            -- the start handler, and 'ready' would never be set.
            local readOk, data = pcall(fromRow, row)

            if readOk then
                cache[plate] = data
                count = count + 1
            else
                broken = broken + 1
                Log.error('tuning row %s unreadable: %s', tostring(plate), tostring(data))
            end
        end
    end

    -- An unreadable row would be overwritten with defaults at the next
    -- write. Better not to write at all until it is repaired.
    if broken > 0 then
        return Log.error('%d tuning row(s) unreadable - tuning stays read-only', broken)
    end

    loaded = true
    Log.debug('%d tuned vehicles loaded', count)
end

--- Is the tuning state loaded? Nothing may be written before.
function TuningStore.isLoaded()
    return loaded
end

--- What is installed on this vehicle. Never nil: a car without a row is a car
--- without tuning, and that is a valid state.
function TuningStore.get(plate)
    local key = plateOf(plate)
    if not key then return Tuning.empty() end

    return cache[key] or Tuning.empty()
end

function TuningStore.isTuned(plate)
    local key = plateOf(plate)
    return key ~= nil and cache[key] ~= nil
end

--- JSON for the database, or the JSON null value.
---
--- NOT 'x and json.encode(x) or nil': a nil IN THE MIDDLE of the parameter
--- list tears a hole. '#params' is undefined afterwards, and oxmysql does not
--- get all 16 values - the write fails. Because it sits in a pcall and only
--- logs a warning while the cache already holds the new state, it would look
--- as if everything worked in game: neon and nitrous would work until the
--- next server restart and be gone afterwards.
---
--- 'null' is valid JSON, the column accepts it, and reading gives nil back.
local function jsonOrNull(value)
    return value ~= nil and json.encode(value) or 'null'
end

local function persist(plate, data)
    local stancerProfile = data.stancer and data.stancer_profile or nil

    local ok, err = pcall(MySQL.update.await, ([[
        INSERT INTO %s (%s) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ON DUPLICATE KEY UPDATE
            controlunit = VALUES(controlunit),
            antilag = VALUES(antilag),
            antilag_enabled = VALUES(antilag_enabled),
            esp = VALUES(esp),
            nos = VALUES(nos),
            nos_level = VALUES(nos_level),
            burst_config = VALUES(burst_config),
            rgb = VALUES(rgb),
            rgb_enabled = VALUES(rgb_enabled),
            rgb_profiles = VALUES(rgb_profiles),
            xenon_enabled = VALUES(xenon_enabled),
            exhaust_profile = VALUES(exhaust_profile),
            purge_offset = VALUES(purge_offset),
            stancer = VALUES(stancer),
            stancer_profile = VALUES(stancer_profile),
            rgb_control = VALUES(rgb_control)
    ]]):format(tableName(), table.concat(COLUMNS, ', ')), {
        plate,
        data.controlunit and 1 or 0,
        data.antilag and 1 or 0,
        data.antilag_enabled and 1 or 0,
        data.esp and 1 or 0,
        data.nos and 1 or 0,
        data.nos_level,
        json.encode(data.burst_config),
        data.rgb and 1 or 0,
        json.encode(data.rgb_state),
        json.encode(data.rgb_profiles),
        json.encode(data.xenon_state),
        jsonOrNull(data.exhaust_profile),
        -- The list, not the single point: old rows with an object silently
        -- become a list with one entry at the next save.
        jsonOrNull(data.purge_offsets),
        data.stancer and 1 or 0,
        jsonOrNull(stancerProfile),
        data.rgb_control and 1 or 0,
    })

    if not ok then
        Log.warn('tuning save failed for %s: %s', plate, tostring(err))
        return false
    end

    return true
end

--- Changes single fields. Everything else stays as it was - so the existing
--- state is read and not overwritten.
---
--- 'options.silent' skips publishing. That is meant for values only the
--- driver cares about - the nitrous level above all. Without this switch
--- every level sync would cost a pass over ALL vehicles of the server (the
--- search for the plate) plus re-setting the state bag, after which every
--- client nearby rebuilds the whole vehicle. Once per second, per boosting
--- player.
--- 'options.netId' saves the search for the vehicle, see TuningStore.publish.
function TuningStore.set(plate, fields, options)
    if not enabled() then return nil end

    local key = plateOf(plate)
    if not key or type(fields) ~= 'table' then return nil end

    local data = cache[key] or Tuning.empty()

    for field, value in pairs(fields) do
        data[field] = value
    end

    -- If only the single point comes (the first editor knows nothing
    -- else), it replaces the whole list. Otherwise the old list would win
    -- in 'sanitize', and saving in the editor would have no effect.
    if fields.purge_offset ~= nil and fields.purge_offsets == nil then
        data.purge_offsets = nil
    end

    data = Tuning.sanitize(data)

    -- Write first, then remember. The other way round the cache would hold a
    -- state the database never got - everything would look right in game
    -- until someone restarted the server.
    if not persist(key, data) then return nil end

    cache[key] = data

    if not (options and options.silent) then
        TuningStore.publish(key, data, options and options.netId or nil)
    end

    return data
end

--- What hangs on the vehicle is seen by everyone nearby - not just the
--- driver. Hence a state bag on the vehicle and not a message to a single
--- client: a neon only its owner sees glowing is no neon.
--- Attaches the state to the vehicle.
---
--- Pass 'netId' where available: without it ALL vehicles of the server have
--- to be searched, with 'GetVehicleNumberPlateText' per vehicle - and that on
--- every neon click, every xenon toggle, every suspension save.
function TuningStore.publish(plate, data, netId)
    if netId and TuningStore.publishTo(plate, netId) then return end

    local entity = TuningStore.entityFor(plate)
    if not entity then return end

    Entity(entity).state:set('te_tuning', data or TuningStore.get(plate), true)
end

--- The same state, but onto a specific vehicle instead of searching for the
--- plate. Called on spawn, where the NetId is available anyway - that saves
--- the pass over all vehicles on the map.
---
--- Only set for vehicles that are in the table at all. A bag full of zeros on
--- every car would be network traffic for nothing.
function TuningStore.publishTo(plate, netId)
    local key = plateOf(plate)
    if not key or not cache[key] then return false end
    if type(netId) ~= 'number' then return false end

    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return false end
    if plateOf(GetVehicleNumberPlateText(entity)) ~= key then return false end

    Entity(entity).state:set('te_tuning', cache[key], true)
    return true
end

function TuningStore.entityFor(plate)
    local key = plateOf(plate)
    if not key or type(GetAllVehicles) ~= 'function' then return nil end

    for _, entity in ipairs(GetAllVehicles()) do
        if plateOf(GetVehicleNumberPlateText(entity)) == key then return entity end
    end

    return nil
end

--- Installs or removes a service. 'feature' is a column from Tuning.Feature;
--- 'data' are the extra values that come with the install - the neon colour,
--- for example.
function TuningStore.install(plate, feature, data)
    local fields = { [feature] = true }

    for field, value in pairs(data or {}) do
        fields[field] = value
    end

    -- Freshly installed nitrous is full, otherwise the first use would grab
    -- at nothing.
    if feature == Tuning.Feature.NOS then fields.nos_level = 100.0 end

    -- Same as for neon: what was just installed is on. Whoever wants it off
    -- has it removed - the customer can no longer switch it off
    -- (Config.Tuning.customerMayDisable).
    if feature == Tuning.Feature.ANTILAG then fields.antilag_enabled = true end

    -- Neon that is installed but off would look like a bug.
    if feature == Tuning.Feature.NEON then
        local state = Tuning.neonState(fields.rgb_state or TuningStore.get(plate).rgb_state)
        state.enabled = true
        fields.rgb_state = state
    end

    return TuningStore.set(plate, fields) ~= nil
end

--- What a single module takes along when removed.
local function removalFields(feature)
    local fields = { [feature] = false }

    if feature == Tuning.Feature.NOS then fields.nos_level = 0.0 end
    if feature == Tuning.Feature.STANCER then fields.stancer_profile = nil end
    if feature == Tuning.Feature.ANTILAG then fields.antilag_enabled = false end

    -- The whole lighting: tubes, colour, on/off. The stored colour slots
    -- and patterns stay - they belong to the customer, not to the part, and
    -- are back at the next install.
    if feature == Tuning.Feature.NEON then
        fields.rgb_state = Tuning.neonState(nil)
        fields.rgb_control = false
    end

    return fields
end

--- Removes a module.
---
--- Others hang on the control unit: in te_tuner removing it took all
--- electronic modules along. Without that a car would remain whose neon and
--- nitrous keep running although the electronics for them are removed - and
--- whose antilag silently stops working without it being stated anywhere.
---
--- Also returns what was removed along. The mechanic should be able to tell
--- the customer before he notices himself.
function TuningStore.remove(plate, feature)
    local fields = removalFields(feature)
    local cascaded = {}

    if feature == Tuning.Feature.NEON and TuningStore.get(plate).rgb_control == true then
        cascaded[#cascaded + 1] = Tuning.Feature.RGB
    end

    if feature == Tuning.Feature.CONTROLUNIT then
        local current = TuningStore.get(plate)

        for _, module in ipairs(Config.Tuning.controlUnitModules or {}) do
            if current[module] == true then
                cascaded[#cascaded + 1] = module

                for field, value in pairs(removalFields(module)) do
                    fields[field] = value
                end
            end
        end
    end

    if TuningStore.set(plate, fields) == nil then return false end

    return true, cascaded
end

--- The install a completed catalog service triggers. Called by
--- server/order/steps.lua.
---
--- 'value' is what the customer chose in the catalog - for neon and xenon the
--- colour. It is stored in the step, not in the service: the same service is
--- sold in another colour tomorrow.
--- The tubes a choice from Config.NeonLayouts switches on, as zones in the
--- tuning state. Without a valid choice: all four, as in the stock tuning
--- state.
local function layoutZones(value)
    local layouts = Config.NeonLayouts or {}
    local index = type(value) == 'table' and tonumber(value.index) or nil
    local entry = index and layouts[index + 1] or nil

    if not entry then
        return { left = true, right = true, front = true, rear = true }
    end

    local on = {}
    for _, side in ipairs(entry.sides or {}) do on[side] = true end

    -- 0 left, 1 right, 2 front, 3 rear - see Config.NeonLayouts.
    return { left = on[0] == true, right = on[1] == true, front = on[2] == true, rear = on[3] == true }
end

--- Which colour a freshly installed underglow gets.
---
--- If someone already set one (the colour service ran before the install in
--- the same order), it stays. Otherwise the one from the vehicle properties,
--- if the car carries one there - a car that already glowed red should not be
--- white after the conversion. Otherwise white.
local WHITE = { r = 255, g = 255, b = 255 }

local function isWhite(color)
    return type(color) == 'table' and color.r == 255 and color.g == 255 and color.b == 255
end

local function startColor(plate, current)
    local color = current.rgb_state and current.rgb_state.color
    if color and not isWhite(color) then return Tuning.neonColor(color) end

    local props = Db.storedProps(plate)
    local stored = type(props) == 'table' and props.neonColor or nil

    if type(stored) == 'table' then
        -- ESX writes { r, g, b } as a list; some versions as a table.
        return Tuning.neonColor({
            r = stored.r or stored[1], g = stored.g or stored[2], b = stored.b or stored[3],
        })
    end

    return WHITE
end

function TuningStore.applyService(plate, service, value)
    local tuning = service and service.tuning
    if not tuning then return nil end

    -- Without an own tuning state (Config.Tuning.enabled = false, te_tuner
    -- still working) underglow and xenon headlights are carried through the
    -- vehicle properties as before. They must therefore not fail just
    -- because there is nothing to enter here - otherwise every such step
    -- would stay active forever.
    if not enabled() then
        if Config.Tuning.enabled ~= true and not tuning.remove and not service.bridge then
            return { kind = 'tuning', feature = tuning.feature, skipped = true }
        end

        -- WITH a reason, not just 'nil'. A bare nil lets 'Steps.finish' fall
        -- back to 'step.install_failed' and logs the bare '(-)' - neither tells
        -- the mechanic anything, and an expensive install would be reset
        -- silently.
        --
        -- The store can be not ready for hours (e.g. 'Bootstrap.isReady' false
        -- because the config did not load) while orders otherwise keep
        -- running. The outage would be invisible - except here.
        --
        -- Affects everything hanging on 'bridge = tuner': control unit, ESP
        -- module, NOS, antilag, xenon and underglow.
        Log.warn('%s on %s: tuning store not ready '
            .. '(Config.Tuning.enabled=%s, Bootstrap=%s, loaded=%s)',
            tostring(tuning.feature), tostring(plate),
            tostring(Config.Tuning.enabled), tostring(Bootstrap.isReady()),
            tostring(loaded))

        return nil, 'step.tuning_unavailable'
    end

    local feature = tuning.feature

    -- Removal. Xenon has no yes/no column: resetting there means putting
    -- the factory colour back.
    if tuning.remove then
        if feature == Tuning.Feature.XENON then
            -- Factory colour and removed. 'installed' drops with it, and the
            -- driver cannot switch it on again.
            local ok = TuningStore.set(plate, { xenon_state = Tuning.xenonState(nil) })
            return ok and { kind = 'tuning', feature = feature, removed = true } or nil
        end

        -- Suspension: only take back the sliders of this service. Only when
        -- none is left does the suspension go as a whole.
        if feature == Tuning.Feature.STANCER and tuning.unlocks then
            local current = TuningStore.get(plate)
            local profile = Tuning.stancerProfile(current.stancer_profile, true)

            if profile then
                profile.unlocked = profile.unlocked or {}
                for _, part in ipairs(tuning.unlocks) do
                    profile.unlocked[part] = nil

                    -- Also reset the VALUES of this part to stock. If only the
                    -- unlock dropped, track offset and tyre size would stay in the
                    -- profile and keep being applied on spawn - the stance kit
                    -- could not be removed, and with the tyre size not on stock,
                    -- aftermarket rims kept coming back.
                    if part == Tuning.StancerPart.OFFSETS then
                        profile.wheeloffsetfront = { ['0'] = 0.0, ['1'] = 0.0 }
                        profile.wheeloffsetrear  = { ['2'] = 0.0, ['3'] = 0.0 }
                    elseif part == Tuning.StancerPart.CAMBER then
                        profile.wheelrotationfront = { ['0'] = 0.0 }
                        profile.wheelrotationrear  = { ['2'] = 0.0 }
                    elseif part == Tuning.StancerPart.HEIGHT then
                        profile.height = 0.0
                    elseif part == Tuning.StancerPart.WHEELS then
                        profile.wheelwidth = 1.0
                        profile.wheelsize  = 1.0
                    end
                end

                if Tuning.hasStancerParts(profile) then
                    local ok = TuningStore.set(plate, { stancer_profile = profile })
                    return ok and { kind = 'tuning', feature = feature, removed = true } or nil
                end
            end
        end

        local ok, cascaded = TuningStore.remove(plate, feature)
        if not ok then return nil end

        -- The tubes hang not only on the tuning state but also on
        -- 'neonEnabled' in the vehicle row - and from there the garage puts
        -- them back on spawn. Without this line removal had no effect on any
        -- vehicle whose neon did not come through a workshop. See
        -- Db.clearStoredNeon.
        if feature == Tuning.Feature.NEON then
            Db.clearStoredNeon(plate)
        end

        return { kind = 'tuning', feature = feature, removed = true, cascaded = cascaded }
    end

    local extra = {}

    -- The neon colour alone. It installs nothing: if the lighting is not in
    -- yet (it only comes later in the same order), the colour waits in the
    -- state, and the install takes it over (startColor).
    if feature == Tuning.Feature.NEON and tuning.colorOnly then
        local current = TuningStore.get(plate)
        local state = Tuning.neonState(current.rgb_state)

        if type(value) == 'table' and type(value.rgb) == 'table' then
            state.color = Tuning.neonColor(value.rgb)
        end

        local ok = TuningStore.set(plate, { rgb_state = state })
        Log.debug('Neon colour %s: %d/%d/%d (lighting installed: %s)', plate,
            state.color.r, state.color.g, state.color.b, tostring(current.rgb == true))

        return ok and { kind = 'tuning', feature = feature } or nil
    end

    -- The underglow. The choice in the catalog (which tubes) becomes the
    -- zones in the tuning state - ONE source for the neon. If it only lived
    -- in the vehicle properties, the tuning state would switch it off at
    -- the next occasion.
    if feature == Tuning.Feature.NEON then
        local current = TuningStore.get(plate)
        local state = Tuning.neonState(current.rgb_state)

        state.zones = layoutZones(value)
        state.color = startColor(plate, current)
        state.enabled = true

        extra.rgb_state = state
    end

    -- Suspension: each of the three services unlocks its own sliders and
    -- leaves those of the others alone.
    if feature == Tuning.Feature.STANCER then
        local current = TuningStore.get(plate)
        local profile = Tuning.stancerProfile(current.stancer_profile, true) or Tuning.stancerProfile({}, true)

        profile.unlocked = profile.unlocked or {}
        for _, part in ipairs(tuning.unlocks or {}) do
            profile.unlocked[part] = true
        end

        extra.stancer_profile = profile
    end

    -- Xenon has no yes/no column, everything is in 'xenon_state'.
    --
    --   Headlights ('xenon')     installed and switched on, colour stays.
    --   Colour ('xenoncolor')    only the colour. Without headlights it waits
    --                            in the state, as with neon.
    if feature == Tuning.Feature.XENON then
        local state = Tuning.xenonState(TuningStore.get(plate).xenon_state)

        if tuning.colorOnly then
            if type(value) == 'table' and Tuning.isXenonColor(value.color) then
                state.color = value.color
            end
            -- Whoever pays for a colour wants to see it.
            if state.installed then state.enabled = true end
        else
            state.installed = true
            state.enabled = true
        end

        Log.debug('Xenon %s: %s, colour %d', plate,
            tuning.colorOnly and 'colour set' or 'installed', state.color)

        return TuningStore.set(plate, { xenon_state = state })
            and { kind = 'tuning', feature = feature } or nil
    end

    if not TuningStore.install(plate, feature, extra) then return nil end

    return { kind = 'tuning', feature = feature }
end

TE.callback.registerCb('te_mechanic:tuning', function(source, cb, plate)
    if type(plate) ~= 'string' then return cb(nil) end

    cb(TuningStore.get(plate))
end)

--- Request for the cases the spawn path does not cover: a vehicle that did
--- not come from the garage, or one that already stood at server start.
---
--- Deliberately NOT for every streamed vehicle: that would mean one net event
--- per client per streamed car, NPC traffic included - three digits per
--- second with a hundred players driving, for a question whose answer is
--- almost always "nothing". Only the vehicle someone sits in is asked for
--- (see client/vehicle/tuning.lua), and that at most once per second per
--- player.
local lastRequest = {}

-- How long to retry until the plate is set on the server.
--
-- A freshly spawned vehicle is created by the client, which then sets the
-- properties (plate, paint, mods) and reports it immediately. At that
-- moment the server still sees the model's random plate - 'cache[plate]'
-- misses, and the tuning state would never be attached. Nobody would ask
-- again afterwards: neon, xenon, suspension and exhaust would only come
-- when the driver got out and back in.
--
-- Two seconds in quarter steps. More does not help: if the plate is still
-- not there by then, something else is broken.
local REQUEST_TRIES = 8
local REQUEST_WAIT = 250

-- Which vehicles are being retried right now. Without this driver and
-- passenger would run two loops for the same vehicle.
local retrying = {}

--- Attaches the state to a vehicle named by its NetId.
---
--- true   attached (or was already)
--- false  plate not there (yet) or no tuning for this plate
--- nil    the vehicle no longer exists - retrying is pointless
local function publishByNetId(netId)
    local entity = NetworkGetEntityFromNetworkId(netId)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return nil end

    if Entity(entity).state.te_tuning then return true end

    local plate = plateOf(GetVehicleNumberPlateText(entity))
    if not plate or not cache[plate] then return false end

    Entity(entity).state:set('te_tuning', cache[plate], true)
    return true, plate
end

RegisterNetEvent('te_mechanic:requestTuning', function(netId)
    if not enabled() or type(netId) ~= 'number' then return end

    local src = source
    local now = GetGameTimer()

    if lastRequest[src] and now - lastRequest[src] < 1000 then return end
    lastRequest[src] = now

    local ok = publishByNetId(netId)
    if ok ~= false or retrying[netId] then return end

    retrying[netId] = true

    CreateThread(function()
        for try = 1, REQUEST_TRIES do
            Wait(REQUEST_WAIT)

            local done, plate = publishByNetId(netId)
            if done == nil then break end

            if done then
                Log.debug('Tuning delivered late: %s after %d ms (netId %d)',
                    tostring(plate or '?'), try * REQUEST_WAIT, netId)
                break
            end
        end

        retrying[netId] = nil
    end)
end)

AddEventHandler('playerDropped', function()
    lastRequest[source] = nil
end)

-- Loading happens from server/core/bootstrap.lua, not from here: the table
-- must exist before anyone reads it, and Schema.ensure() creates it. An own
-- onResourceStart handler would run before that - this file is loaded
-- earlier than bootstrap.lua.

-- ── What the driver changes himself ─────────────────────────────────────
--
-- Neon colour, zones, xenon, antilag and the nitrous level change at the
-- wheel, not in the workshop. The client may therefore trigger them - but
-- only these, only on its own vehicle, and only what is installed.

local DRIVER_FIELDS = {
    rgb_state = Tuning.Feature.NEON,
    rgb_profiles = Tuning.Feature.RGB,
    xenon_state = true,
    antilag_enabled = Tuning.Feature.ANTILAG,
    burst_config = Tuning.Feature.ANTILAG,
    stancer_profile = Tuning.Feature.STANCER,
    exhaust_profile = Tuning.Feature.ANTILAG,
    purge_offset = Tuning.Feature.NOS,
    purge_offsets = Tuning.Feature.NOS,
}

-- Which of them only an illegal tuner on duty may change.
--
-- The editors are workshop work, not operation at the wheel: whoever sets
-- suspension, tailpipes, purge points or the backfire does what a workshop
-- is otherwise paid for. Colours, tubes and patterns stay with the driver -
-- he can no longer switch his tuning off though, see 'mayDisable' further
-- down. The same rule is in the client (Permissions.canTune) - there it
-- only hides the entries, here it applies.
local TUNER_FIELDS = {
    stancer_profile = true,
    exhaust_profile = true,
    purge_offset = true,
    purge_offsets = true,
    burst_config = true,
}

-- 'nos_level' is deliberately NOT in the list.
--
-- If it were, every driver could send 'tuningSet(plate, { nos_level =
-- 100 })' and fill the bottle for free - the refill service and the item
-- 'nos_bottle' would be worthless.
--
-- The level may only DROP and only from boosting. There is its own way
-- for that, see 'te_mechanic:tuningDrain' below. Filling goes through
-- 'te_mechanic:refillNos', and that takes an item.

local function drives(source, plate)
    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return false end

    local vehicle = GetVehiclePedIsIn(ped, false)
    if not vehicle or vehicle == 0 then return false end
    if GetPedInVehicleSeat(vehicle, -1) ~= ped then return false end

    -- Via 'Const.SamePlate': for two vehicles without plates both sides
    -- would be nil, and 'nil == nil' would have passed the driver check.
    return Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate)
end

local function tunerSeated(source, plate, canTune)
    if not canTune then return nil end

    local ped = GetPlayerPed(source)
    if not ped or ped == 0 then return nil end

    local vehicle = GetVehiclePedIsIn(ped, false)
    if not vehicle or vehicle == 0 then return nil end
    if not Const.SamePlate(GetVehicleNumberPlateText(vehicle), plate) then return nil end

    return vehicle
end

local TUNER_PLACE = {
    stancer_profile = 'workshop',
    purge_offset = 'workshop',
    purge_offsets = 'workshop',
    exhaust_profile = 'mobile',
    burst_config = 'mobile',
}

local function tunerPlaceAllows(place, atShop, current)
    if place == 'workshop' then return atShop end
    if place == 'mobile' then return atShop or current.controlunit == true end
    return true
end

--- Fields that only concern the driver. They are saved but not published to
--- everyone - nobody else can see a car's fill level.
---
--- 'burst_config' must not be here: the client reads the backfires from the
--- state bag (client/vehicle/effects.lua) - a silently saved salvo would
--- never reach the vehicle until something else re-set the bag.
local PRIVATE_FIELDS = { nos_level = true }

TE.callback.registerCb('te_mechanic:tuningSet', function(source, cb, plate, fields)
    if not enabled() or type(plate) ~= 'string' or type(fields) ~= 'table' then
        return cb(false)
    end

    local xPlayer = TE.getPlayer(source)
    local canTune = xPlayer ~= nil and Permissions.canTune(xPlayer.job)

    -- Only the driver. The UI also only shows him the switches - whoever
    -- arrives here without the wheel sits next to it or just got out.
    --
    -- The one exception: a tuner who opened an editor via the eye option
    -- (client/vehicle/editor.lua). He stands outside at the car in his
    -- workshop and may then ONLY save the editor fields.
    local outside = nil
    if not drives(source, plate) then
        outside = tunerSeated(source, plate, canTune)

        if not outside then
            Log.debug('tuningSet %s: %s is not at the wheel, nothing changed', plate, tostring(source))
            return cb(false)
        end
    end

    local current = TuningStore.get(plate)
    local allowed = {}

    -- Only whoever may switch things off: the customer per config, a tuner
    -- on duty always. See Config.Tuning.customerMayDisable - it also says
    -- why the switch is 'false'. Recolouring and changing stays
    -- unaffected, this is only about on/off.
    local mayDisable = Config.Tuning.customerMayDisable == true or canTune

    for field, value in pairs(fields) do
        local requires = DRIVER_FIELDS[field]

        if outside and not TUNER_FIELDS[field] and field ~= 'rgb_state' then requires = nil end

        -- Not a tuner: editor fields are dropped. Loudly, because the UI
        -- does not even show the entries - whoever arrives here bypassed
        -- them or went off duty in the middle of the editor.
        if requires and TUNER_FIELDS[field] and not canTune then
            Log.warn('tuningSet %s: field %s refused, %s is not a tuner on duty (job %s, grade %s)',
                plate, field, tostring(source),
                tostring(xPlayer and xPlayer.job and xPlayer.job.name),
                tostring(xPlayer and xPlayer.job and xPlayer.job.grade))
            requires = nil
        end

        -- A field whose part is not installed is silently dropped: whoever
        -- has no nitrous does not refill any.
        if requires and (requires == true or current[requires] == true) then
            allowed[field] = value
        end
    end

    -- What is on stays on: the driver recolours his lighting and picks the
    -- tubes, but does not switch it off (Config.Tuning.customerMayDisable).
    -- Switching ON stays allowed - otherwise lighting that was off before
    -- the change would never come on again. Whoever wants to get rid of it
    -- has it removed; removal resets 'rgb_state'.
    if type(allowed.rgb_state) == 'table' and not mayDisable then
        local on = Tuning.neonState(current.rgb_state).enabled

        if on and allowed.rgb_state.enabled ~= true then
            allowed.rgb_state.enabled = true
            Log.debug('tuningSet %s: neon stays on, %s may not switch it off',
                plate, tostring(source))
        end

        -- Deselecting all four tubes is the same as switching off - just via
        -- another button. The tube choice stays free, but one must stay on,
        -- otherwise the rule runs into the void: the point is that the police
        -- can recognise tuned cars.
        if on and type(allowed.rgb_state.zones) == 'table' then
            local zones = allowed.rgb_state.zones
            local any = false

            for _, side in ipairs({ 'left', 'right', 'front', 'rear' }) do
                if zones[side] == true then any = true end
            end

            if not any then
                allowed.rgb_state.zones = Tuning.neonState(current.rgb_state).zones
                Log.debug('tuningSet %s: tube choice dropped, %s may not switch off ' ..
                    'all', plate, tostring(source))
            end
        end
    end

    local atShop = false
    if canTune then
        local entity = outside or TuningStore.entityFor(plate)
        atShop = entity ~= nil and entity ~= 0
            and Tuning.atWorkshop(xPlayer.job.name, GetEntityCoords(entity)) or false
    end

    for field, place in pairs(TUNER_PLACE) do
        if allowed[field] ~= nil and not tunerPlaceAllows(place, atShop, current) then
            Log.warn('tuningSet %s: field %s refused, %s is not in the workshop (%s)',
                plate, field, tostring(source), place)
            allowed[field] = nil
        end
    end

    local fixedOnly = not Tuning.hasRgb(current)
        and (not canTune or not tunerPlaceAllows('mobile', atShop, current))

    if type(allowed.rgb_state) == 'table' and fixedOnly then
        local fixed = Tuning.neonState(current.rgb_state)
        allowed.rgb_state = {
            enabled = allowed.rgb_state.enabled == true,
            color = fixed.color,
            zones = fixed.zones,
        }
    end

    -- Xenon is the special case: it has no yes/no column of its own, so the
    -- list above cannot check it. The driver may toggle, but only what the
    -- workshop installed.
    --
    -- He picks the colour himself, but only from the game's thirteen colours
    -- and the factory colour - no free RGB. What does not exist is refused
    -- and the previous colour stays, instead of silently jumping to
    -- 'Standard'.
    if allowed.xenon_state ~= nil then
        local raw = type(allowed.xenon_state) == 'table' and allowed.xenon_state or {}
        local installed = Tuning.xenonState(current.xenon_state)

        if not installed.installed then
            Log.debug('tuningSet %s: xenon not installed, toggle ignored', plate)
            allowed.xenon_state = nil
        else
            local color = installed.color

            if raw.color ~= nil and raw.color ~= installed.color then
                if Tuning.isXenonColor(raw.color) then
                    color = raw.color
                else
                    Log.warn('tuningSet %s: xenon colour %s from %s refused (allowed 0-12 and 255)',
                        plate, tostring(raw.color), tostring(source))
                end
            end

            -- The same rule as for neon: installed xenon that is on stays
            -- on. The driver still picks the colour freely.
            local on = raw.enabled == true

            if not mayDisable and installed.enabled and not on then
                on = true
                Log.debug('tuningSet %s: xenon stays on, %s may not switch it off',
                    plate, tostring(source))
            end

            allowed.xenon_state = {
                installed = true,
                enabled = on,
                color = color,
            }
        end
    end

    -- Custom neon patterns. If the colour slots come without patterns
    -- (older UI, or only 'remember colour'), the stored patterns stay - a
    -- missing field is no delete order.
    if type(allowed.rgb_profiles) == 'table' then
        local wanted = allowed.rgb_profiles

        if wanted.custom_presets == nil then
            wanted.custom_presets = current.rgb_profiles and current.rgb_profiles.custom_presets
        else
            local _, adjusted = Tuning.neonPatterns(wanted.custom_presets)
            if adjusted > 0 then
                Log.warn('tuningSet %s: %d values of custom neon patterns from %s dropped '
                    .. 'or clamped', plate, adjusted, tostring(source))
            end
        end
    elseif allowed.rgb_profiles ~= nil then
        allowed.rgb_profiles = nil
    end

    -- Antilag without a control unit cannot be switched on.
    if allowed.antilag_enabled == true and Config.Tuning.controlUnitRequired
        and not current.controlunit
    then
        allowed.antilag_enabled = nil
    end

    -- And the customer can no longer switch it off
    -- (Config.Tuning.customerMayDisable). An antilag he cannot get rid of
    -- does not stay behind: removing the control unit takes antilag along
    -- (Config.Tuning.controlUnitModules), and both removals set
    -- 'antilag_enabled' to false.
    if allowed.antilag_enabled == false and not mayDisable
        and current.antilag_enabled == true
    then
        Log.debug('tuningSet %s: antilag stays on, %s may not switch it off',
            plate, tostring(source))
        allowed.antilag_enabled = nil
    end

    -- On the suspension only what was bought may be adjusted. Otherwise the
    -- tyre profile would be enough to adjust camber and track width too.
    if allowed.stancer_profile ~= nil then
        local wanted = Tuning.stancerProfile(allowed.stancer_profile)
        local owned = Tuning.stancerProfile(current.stancer_profile, true)

        if not wanted or not owned then
            allowed.stancer_profile = nil
        else
            -- Unlocks come from the stored state, never from the client.
            wanted.unlocked = owned.unlocked

            local function keep(field, apply)
                if not Tuning.stancerAllows(owned, field) then apply() end
            end

            keep('offsetfront', function() wanted.wheeloffsetfront = owned.wheeloffsetfront end)
            keep('offsetrear',  function() wanted.wheeloffsetrear = owned.wheeloffsetrear end)
            keep('camberfront', function() wanted.wheelrotationfront = owned.wheelrotationfront end)
            keep('camberrear',  function() wanted.wheelrotationrear = owned.wheelrotationrear end)
            keep('height',      function() wanted.height = owned.height end)
            keep('wheelwidth',  function() wanted.wheelwidth = owned.wheelwidth end)
            keep('wheelsize',   function() wanted.wheelsize = owned.wheelsize end)

            allowed.stancer_profile = wanted
        end
    end

    -- Purge points: single object (editor) or list. What cannot be turned
    -- into valid points is dropped instead of clearing the state.
    if allowed.purge_offsets ~= nil and not Tuning.purgeOffsets(allowed.purge_offsets) then
        allowed.purge_offsets = nil
    end

    if allowed.purge_offset ~= nil and not Tuning.purgeOffsets(allowed.purge_offset) then
        allowed.purge_offset = nil
    end

    if not next(allowed) then return cb(false) end

    -- Only publish if someone else actually gets something out of it.
    local silent = true
    for field in pairs(allowed) do
        if not PRIVATE_FIELDS[field] then silent = false break end
    end

    -- Return the new state right away: the state bag is still on its way
    -- when the UI already redraws.
    -- The NetId of the vehicle the player sits in: it is available here
    -- anyway and saves publishing the search over all vehicles. From
    -- outside (editor via the eye option) it is the car he stands at.
    local ped = GetPlayerPed(source)
    local vehicle = outside or (ped and ped ~= 0 and GetVehiclePedIsIn(ped, false)) or 0
    local netId = vehicle ~= 0 and NetworkGetNetworkIdFromEntity(vehicle) or nil

    local result = TuningStore.set(plate, allowed, { silent = silent, netId = netId })

    -- Lights at the wheel: only in the debug log. They are switched often,
    -- and it only answers a question when a customer says his neon is gone.
    if result then
        local before, after = current.rgb_state or {}, result.rgb_state or {}

        if allowed.rgb_state ~= nil then
            if before.enabled ~= after.enabled then
                Log.debug('Neon %s: %s by %s', plate, after.enabled and 'on' or 'off', tostring(source))
            end

            local a, b = before.color or {}, after.color or {}
            if a.r ~= b.r or a.g ~= b.g or a.b ~= b.b then
                Log.debug('Neon %s: colour %s/%s/%s by %s', plate,
                    tostring(b.r), tostring(b.g), tostring(b.b), tostring(source))
            end
        end

        if allowed.xenon_state ~= nil then
            local x0, x1 = current.xenon_state or {}, result.xenon_state or {}
            if x0.enabled ~= x1.enabled or x0.color ~= x1.color then
                Log.debug('Xenon %s: %s, colour %s by %s', plate,
                    x1.enabled and 'on' or 'off', tostring(x1.color), tostring(source))
            end
        end
    end

    -- What an editor saved goes to the log: an adjusted suspension is the
    -- first question when a customer complains about his car.
    if result then
        local edited = {}
        for field in pairs(allowed) do
            if TUNER_FIELDS[field] then edited[#edited + 1] = field end
        end

        if #edited > 0 then
            table.sort(edited)
            Log.debug('tuningSet %s: %s saved by %s', plate,
                table.concat(edited, ', '), tostring(source))
        end
    end

    cb(result or false)
end)

--- LOWERS the nitrous level. Only down, only on the own vehicle.
---
--- Separate from 'tuningSet', because the direction matters: consumption is
--- something the client may report, refilling is not. A client reporting
--- too much only harms itself; one allowed to refill bypasses the bottle.
---
--- 'final' comes once at the end of a boost. Then the level is published:
--- during the boost everything is silent, otherwise the state bag would hold
--- the level from BEFORE the boost - the vehicle menu would permanently show
--- 100 %, and the client would refuse refilling because it read "full".
local lastDrainPublish = {}

TE.callback.registerCb('te_mechanic:tuningDrain', function(source, cb, plate, level, final)
    if not enabled() or type(plate) ~= 'string' or type(level) ~= 'number' then
        return cb(false)
    end

    if not drives(source, plate) then return cb(false) end

    local current = TuningStore.get(plate)
    if not current.nos then return cb(false) end

    local wanted = math.max(0.0, math.min(current.nos_level, level))

    -- Publish at most once per second and player: 'final' comes from the
    -- client, and every publish re-sets the bag for everyone nearby.
    local publish = false
    if final == true then
        local now = GetGameTimer()
        if now - (lastDrainPublish[source] or 0) >= 1000 then
            lastDrainPublish[source] = now
            publish = true
        end
    end

    local ped = GetPlayerPed(source)
    local vehicle = ped and ped ~= 0 and GetVehiclePedIsIn(ped, false) or 0
    local netId = vehicle ~= 0 and NetworkGetNetworkIdFromEntity(vehicle) or nil

    -- Nothing to do is no error: the boost can end without the level
    -- having changed. It is published at the end anyway - the intermediate
    -- states before were silent.
    if math.abs(wanted - current.nos_level) < 0.01 then
        if publish then TuningStore.publish(plate, current, netId) end

        Log.debug('NOS drain %s: %.1f unchanged (final=%s, publish=%s)',
            plate, current.nos_level, tostring(final == true), tostring(publish))
        return cb(current)
    end

    local saved = TuningStore.set(plate, { nos_level = wanted },
        { silent = not publish, netId = netId })

    Log.debug('NOS drain %s: %.1f -> %.1f (final=%s, publish=%s, ok=%s)',
        plate, current.nos_level, wanted, tostring(final == true),
        tostring(publish), tostring(saved ~= nil))

    cb(saved or false)
end)

AddEventHandler('playerDropped', function()
    lastDrainPublish[source] = nil
end)

--- Refills nitrous. The progress bar ran at the player, booking happens here:
--- the item disappears and the level is full - both or neither.
TE.callback.registerCb('te_mechanic:refillNos', function(source, cb, plate)
    -- EVERY refusal is logged.
    --
    -- Otherwise several ways out would be silent: no wheel, no bottle,
    -- booking refused. In game all of that looks the same - "nothing
    -- happens" - and whoever looks for the bug must be able to read WHERE
    -- the chain broke.
    if not enabled() or type(plate) ~= 'string' then
        Log.debug('NOS refill refused: tuning not ready or no plate (%s)',
            tostring(plate))
        return cb(false)
    end

    if not drives(source, plate) then
        Log.debug('NOS refill %s refused: %s is not at the wheel of this vehicle',
            plate, tostring(source))
        return cb(false)
    end

    local data = TuningStore.get(plate)
    if not data.nos or data.nos_level >= 100 then
        Log.debug('NOS refill %s refused: installed=%s, level=%.1f',
            plate, tostring(data.nos), data.nos_level or 0)
        return cb(false)
    end

    local nos = Config.Tuning.nos or {}
    local item = nos.refillItem

    -- The bottle is no longer in the inventory. That is the only failure
    -- the player can change himself - so he is told explicitly and not
    -- just a general "did not work".
    if not item or not Inventory.playerHas(source, item, 1) then
        Log.debug('NOS refill %s refused: %s has no %s in the inventory',
            plate, tostring(source), tostring(item))

        -- The reason goes back as a RETURN value, not as a message of its
        -- own.
        --
        -- A 'TriggerClientEvent' next to it would make the player read two
        -- lines: the precise one and right after the client's general one,
        -- which devalues the first. The client shows the precise one if there
        -- is one, otherwise the general one.
        return cb({ failed = true, reason = 'nos.no_bottle' })
    end

    if not Inventory.takeFromPlayer(source, item, 1) then
        Log.warn('NOS refill %s: %s could not be taken from %s',
            plate, tostring(item), tostring(source))
        return cb(false)
    end

    local before = data.nos_level
    local saved = TuningStore.set(plate, { nos_level = nos.refillTo or 100.0 })

    -- If writing failed, the player gets his bottle back.
    if not saved then
        Inventory.giveToPlayer(source, item, 1)
        Log.warn('NOS refill %s: saving failed, bottle returned', plate)
        return cb(false)
    end

    Log.debug('NOS refill %s by %s: %.1f -> %.1f', plate, tostring(source),
        before or 0, saved.nos_level or 0)

    -- The new state goes back along: the client keeps its own level and
    -- should not have to wait for the state bag.
    cb(saved)
end)

-- For ox_inventory: the item calls this export, the client turns it into a
-- work step.
exports('useNosBottle', function(source)
    TriggerClientEvent('te_mechanic:useNosBottle', source)
end)
