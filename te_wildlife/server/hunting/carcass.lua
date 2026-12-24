-- Killed animals: gut (everybody with a knife), inspect and remove (rangers).

local TAG = 'te_wildlife:carcass'

local function lockActive(record)
    return record.lock and record.lock.expires > GetGameTimer()
end

local function carcassFor(src, netId, range)
    local record = Animals.ByNetId(netId)
    if not record or record.alive or not DoesEntityExist(record.entity) then return nil, 'gut_gone' end

    if not Security.DistanceCheck(src, GetEntityCoords(record.entity), range) then return nil, 'gut_too_far' end

    return record
end

local function rollLoot(species)
    local items = {}

    for _, entry in ipairs(species.loot or {}) do
        if not entry.chance or math.random(100) <= entry.chance then
            local min = entry.min or 1
            local amount = math.random(min, math.max(min, entry.max or min))

            if amount > 0 then
                if Inv.Exists(entry.item) then
                    items[#items + 1] = { item = entry.item, amount = amount }
                else
                    Log.Warn(TAG, 'loot item %s of %s is not registered in the inventory', entry.item, species.id)
                end
            end
        end
    end

    return items
end

TE.callback.register('te_wildlife:gut:start', function(src, netId)
    if not Security.Cooldown('gut:start', 1000, src) then return { ok = false, reason = 'busy' } end

    local record, reason = carcassFor(src, netId, Config.Hunting.gutDistance + 1.5)
    if not record then return { ok = false, reason = reason } end

    if record.gutted then return { ok = false, reason = 'gut_done_already' } end
    if record.kind == 'roadkill' then return { ok = false, reason = 'gut_roadkill' } end
    if record.kind ~= 'hunted' then return { ok = false, reason = 'gut_unusable' } end
    if lockActive(record) and record.lock.src ~= src then return { ok = false, reason = 'gut_locked' } end
    if not Inv.HasAny(src, Config.Hunting.knives) then return { ok = false, reason = 'gut_no_knife' } end

    local species = Config.Animals[record.species]
    local duration = species.gutTime or 8000

    record.lock = {
        src      = src,
        started  = GetGameTimer(),
        duration = duration,
        expires  = GetGameTimer() + math.max(duration + 5000, Config.Carcass.gutLock * 1000),
    }

    return { ok = true, duration = duration, label = species.label }
end)

TE.callback.register('te_wildlife:gut:finish', function(src, netId)
    local record, reason = carcassFor(src, netId, Config.Hunting.gutDistance + 2.0)
    if not record then return { ok = false, reason = reason } end

    local lock = record.lock
    if not lock or lock.src ~= src or not lockActive(record) then return { ok = false, reason = 'gut_locked' } end
    if record.gutted then return { ok = false, reason = 'gut_done_already' } end

    -- An honest progress bar needs its full time. Some air for latency.
    if GetGameTimer() - lock.started < lock.duration * 0.85 then
        record.lock = nil
        return { ok = false, reason = 'gut_too_fast' }
    end

    if not Inv.HasAny(src, Config.Hunting.knives) then
        record.lock = nil
        return { ok = false, reason = 'gut_no_knife' }
    end

    record.gutted = true
    record.lock = nil

    local species = Config.Animals[record.species]
    local coords = GetEntityCoords(record.entity)
    local items = rollLoot(species)
    local given, dropped = {}, {}

    for _, entry in ipairs(items) do
        if Inv.CanCarry(src, entry.item, entry.amount) and Inv.Add(src, entry.item, entry.amount) then
            given[#given + 1] = { label = Inv.Label(entry.item), amount = entry.amount }
        else
            dropped[#dropped + 1] = entry
        end
    end

    if #dropped > 0 then Inv.Drop(dropped, coords) end

    local summary = {}
    for _, entry in ipairs(items) do summary[#summary + 1] = ('%dx %s'):format(entry.amount, Inv.Label(entry.item)) end

    local zone = ZoneById[record.zone]
    Log.Event('AnimalGutted', 'info', src, {
        animal = species.label,
        species = record.species,
        zone = zone and zone.label or record.zone,
        zoneId = record.zone,
        loot = #summary > 0 and table.concat(summary, ', ') or 'nothing',
        items = items,
    })

    -- Leave it lying briefly, so the animal does not vanish under the player's hands.
    Animals.Publish(record)
    SetTimeout(1500, function()
        if Animals.Get(record.entity) == record then Animals.Remove(record, 'gutted', false) end
    end)

    return { ok = true, loot = given, dropped = #dropped > 0 }
end)

TE.callback.register('te_wildlife:gut:cancel', function(src, netId)
    local record = Animals.ByNetId(netId)
    if record and record.lock and record.lock.src == src then record.lock = nil end
    return true
end)

TE.callback.register('te_wildlife:carcass:remove', function(src, netId)
    if not FW.IsRanger(src) then return { ok = false, reason = 'remove_denied' } end

    local record, reason = carcassFor(src, netId, 4.0)
    if not record then return { ok = false, reason = reason } end
    if lockActive(record) then return { ok = false, reason = 'gut_locked' } end

    local species = Config.Animals[record.species]
    local zone = ZoneById[record.zone]

    Log.Event('CarcassRemoved', 'info', src, {
        animal = species.label,
        species = record.species,
        zone = zone and zone.label or record.zone,
        zoneId = record.zone,
        condition = TE.locale(record.cause or 'cause_unknown'),
    })

    Animals.Remove(record, 'ranger', false)
    return { ok = true }
end)

--- Findings for rangers: what it was, what it died of, how long it lies. It does not name
--- the shooter, the rangers have to find them themselves.
TE.callback.register('te_wildlife:carcass:inspect', function(src, netId)
    if not FW.IsRanger(src) then return { ok = false, reason = 'no_ranger' } end

    local record, reason = carcassFor(src, netId, 4.0)
    if not record then return { ok = false, reason = reason } end

    local species = Config.Animals[record.species]
    local zone = ZoneById[record.zone]

    return {
        ok        = true,
        species   = species.label,
        protected = Protection.IsProtected(record.species),
        cause     = TE.locale(record.cause or 'cause_unknown'),
        kind      = record.kind,
        minutes   = math.floor((os.time() - (record.diedAt or os.time())) / 60),
        remaining = math.max(0, math.floor(((record.expires or os.time()) - os.time()) / 60)),
        area      = zone and zone.label or nil,
        gutted    = record.gutted == true,
    }
end)
