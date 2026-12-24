-- House burglary. The burglar opens the front door, goes in and searches the loot
-- spots; whether the police learn about it is decided by the house's alarm stage,
-- from stage 1 on by the system at the door. Every burglary leaves traces that the
-- emergency jobs can secure at the house for a few days.
--
-- Door, alarm system and loot spots are skill games. They are dealt and settled
-- through server/core/games.lua; this file holds what follows from a result.

local RES = GetCurrentResourceName()

-- houseId -> { src, id, best, expires }: someone stands at the door. The house is
-- taken by that, but not open yet - ActiveRobbers is only set once it opens.
-- id is the dealt round, best its highest score.
local picking = {}

-- houseId -> { [index] = kind }: which kind lies at which point.
local lootKinds = {}

-- houseId -> { [index] = true }: the spot is taken. This is set when the round is
-- dealt already, not only with the result - otherwise the client decides whether its
-- lost attempt counts, and simply keeps trying. A spot only becomes free again when
-- the result is rejected for a reason that is not down to the game.
local lootTaken = {}

-- houseId -> share of the highest score the burglar reached at the door, 0 to 1. It
-- grades the loot and nothing else.
local doorShare = {}

-- src -> { houseId, index, id }: which loot spot someone is working on. Which one it
-- is stands here and not in the client's message.
local looting = {}

-- houseId -> { owner = identifier, cops = { src, ... } }: who got the blip. Exactly
-- this list counts when clearing up. A freshly built blipReceivers() would skip
-- everyone who changed jobs during the burglary.
local blipped = {}

-- houseId -> { src, at, fingerprint, noise, opened, panel, alarm }: what of the
-- running burglary ends up in the traces. alarm is the reason once it was triggered.
local runs = {}

-- houseId -> { src, id, expires }: the game at the alarm system is running.
local panels = {}

-- What triggered an alarm, in words for the Discord log.
local ALARM_CAUSE = {
    panel  = 'alarm system not bypassed',
    noise  = 'too much noise in the house',
    chance = 'chance by alarm stage',
    timer  = 'time limit after breaking in',
}

--- Emergency job and on duty. Duty comes with the job from te_bridge; only an explicit false
--- counts as off duty.
local function onDuty(src)
    local job = FW.GetJob(src)
    if not job or job.onDuty == false then return false end

    return Util.contains(Config.Robbery.jobs, job.name)
end

local function houseCoords(houseId)
    local house = AllHouses[houseId]
    if not house or not house.enter then return nil end
    return vec3(house.enter.x, house.enter.y, house.enter.z)
end

local function lootCount(houseId)
    local catalog = AllHouses[houseId]
    if not catalog or not catalog.robbery then return 0 end

    return #catalog.robbery
end

--- The coordinate of a loot spot. From the catalogue, never from the client's call.
local function lootPoint(houseId, index)
    if index < 1 or index > lootCount(houseId) then return nil end

    local point = AllHouses[houseId].robbery[index]
    return vec3(point.x, point.y, point.z)
end

local function spotSpec(kind)
    for _, spec in ipairs(Config.Robbery.spots) do
        if spec.kind == kind then return spec end
    end

    return nil
end

--- A kind by weight. Rolled anew per loot spot and per burglary.
local function rollKind()
    local total = 0
    for _, spec in ipairs(Config.Robbery.spots) do
        total = total + spec.weight
    end

    local roll = math.random(total)

    for _, spec in ipairs(Config.Robbery.spots) do
        roll = roll - spec.weight
        if roll <= 0 then return spec.kind end
    end
end

--- The house's risk row. Without a matching row the first one - a renamed level
--- should not stop the burglary.
local function riskRow(houseId)
    local catalog = AllHouses[houseId]
    local risk = Housing.NormalizeRisk(catalog and catalog.risk)

    for _, row in ipairs(Config.Robbery.risk) do
        if row.risk == risk then return row end
    end

    return Config.Robbery.risk[1]
end

--- Bonus on the loot from the performance at the door: the full doorBonus at the
--- highest score, proportionally below.
local function doorFactor(houseId)
    return 1 + (doorShare[houseId] or 0) * Config.Robbery.doorBonus / 100
end

--- The blip for the owner. state = false clears it again. The identifier comes from
--- outside: for a terminated flat the house is no longer in Houses, but the blip is
--- still on the map.
local function tellOwner(houseId, owner, state)
    if not owner then return end

    local src = FW.GetSource(owner)
    if not src then return end

    TriggerClientEvent('te_housing:robbery:ownerBlip', src, {
        state   = state,
        houseid = houseId,
        coords  = state and houseCoords(houseId) or nil,
    })

    if not state then return end

    Notify({ target = src, description = Lang.robbery.owner_alert, type = 'error' })
end

--- Who sees the burglary blip: the emergency jobs and the agent from robberyMinGrade on.
local function blipReceivers()
    local out = {}

    for _, src in ipairs(FW.GetPlayers()) do
        local job = FW.GetJob(src)
        if job then
            if Util.contains(Config.Robbery.jobs, job.name) then
                out[#out + 1] = src
            elseif job.name == Config.Agents.job and (job.grade or 0) >= Config.Agents.robberyMinGrade then
                out[#out + 1] = src
            end
        end
    end

    return out
end

--- Call in a police dispatch script (te_bridge area dispatch). Only with a real dispatch script: the blip and the
--- message to the police come from here anyway, the fallback of the area would send them twice. The burglary must
--- never hang on it.
local function sendDispatch(houseId, coords, priority, title, text)
    local ok, err = pcall(function()
        local provider = exports.te_bridge:getIntegration('dispatch')
        if not provider or provider == 'notify' then return end
        exports.te_bridge:dispatch({
            jobs     = Config.Robbery.jobs,
            priority = priority,
            code     = '10-31',
            title    = title,
            text     = text:format(houseId),
            location = Lang.warehouse.label:format(houseId),
            coords   = { x = coords.x, y = coords.y, z = coords.z },
        })
    end)

    if not ok then
        Log.Warn(RES, 'could not send the dispatch for house %s: %s', houseId, tostring(err))
    end
end

--- Alert to police and owner, at most once per burglary. Alarm system, noise and
--- chance can all strike - only the first one counts.
local function raiseAlarm(houseId, reason)
    local run = runs[houseId]
    if not run or run.alarm then return end

    run.alarm = reason

    local house = Houses[houseId]
    local sent = { owner = house and house.owner, cops = {} }
    blipped[houseId] = sent

    Housing.Log(houseId, 'alarm', nil, { reason = reason })

    Audit.Log('RobberyAlarm', run.src, houseId, 'Trigger', ALARM_CAUSE[reason] or reason)

    tellOwner(houseId, sent.owner, true)

    local coords = houseCoords(houseId)
    if not coords then return end

    -- The dispatch entry gets lost in daily business, hence our own blip on top
    -- and a message to everyone allowed to see it.
    sent.cops = blipReceivers()

    for _, target in ipairs(sent.cops) do
        TriggerClientEvent('te_housing:robbery:blip', target, {
            state   = true,
            houseid = houseId,
            coords  = coords,
        })
        Notify({ target = target, description = Lang.robbery.police_alert, type = 'info' })
    end

    sendDispatch(houseId, coords, 'high', Lang.robbery.dispatch_title, Lang.robbery.dispatch_text)
end

local function traceSince()
    return os.time() - Config.Robbery.traces.days * 86400
end

--- One row of traces per burglary. The emergency jobs only get the house number so
--- the marker shows up - what it contains they fetch at the house.
local function storeTrace(houseId, run)
    DB.Async([[
        INSERT INTO `te_housing_traces` (`house_id`, `created_at`, `data`) VALUES (@house, @at, @data)
    ]], {
        ['@house'] = houseId,
        ['@at']    = run.at,
        ['@data']  = json.encode({
            alarm       = run.alarm or false,
            panel       = run.panel,
            noise       = run.noise,
            spots       = run.opened,
            fingerprint = run.fingerprint,
        }),
    })

    for _, src in ipairs(FW.GetPlayers()) do
        if onDuty(src) then
            TriggerClientEvent('te_housing:robbery:trace', src, houseId)
        end
    end
end

--- Noise from a botched loot spot. The caller must have cleared looting[src] already,
--- otherwise the same spot counts once more through a second path.
local function spotLost(src, job)
    local run = runs[job.houseId]
    if not run then return end

    -- Noise counts even without an alarm system or power: the neighbours hear it.
    run.noise = math.min(100, run.noise + Config.Robbery.noise.perFail)

    Audit.Log('RobberySpotFailed', src, job.houseId,
        'Loot spot', ('%s (no. %d)'):format(spotSpec(lootKinds[job.houseId][job.index]).label, job.index),
        'Noise afterwards', run.noise .. ' %')

    Notify({ target = src, description = Lang.robbery.noise:format(run.noise), type = 'warn' })

    if run.noise >= 100 then
        raiseAlarm(job.houseId, 'noise')
    end
end

function StopRobbery(houseId)
    if not houseId then return end

    local house = Houses[houseId]
    local robber = ActiveRobbers[houseId]

    if not robber and not blipped[houseId] and not (house and house.robbing) then return end

    -- Both can still trigger an alarm and therefore have to run before blipped,
    -- otherwise nobody clears the blips of that alarm again.
    if panels[houseId] then
        panels[houseId] = nil
        runs[houseId].panel = false
        raiseAlarm(houseId, 'panel')
    end

    local job = robber and looting[robber]
    if job and job.houseId == houseId then
        looting[robber] = nil
        spotLost(robber, job)
    end

    local sent = blipped[houseId]
    local run = runs[houseId]

    ActiveRobbers[houseId] = nil
    blipped[houseId] = nil
    lootKinds[houseId] = nil
    lootTaken[houseId] = nil
    doorShare[houseId] = nil
    runs[houseId] = nil
    panels[houseId] = nil

    -- Only here into the log: a silent burglary should not catch the owner's eye
    -- while it is still running.
    if run then
        storeTrace(houseId, run)
        Housing.Log(houseId, 'robbery', nil, { alarm = run.stage })

        Audit.Log('RobberyFinished', run.src, houseId,
            'Alarm', run.alarm and (ALARM_CAUSE[run.alarm] or run.alarm) or 'nobody',
            'Alarm bypassed', run.panel,
            'Noise', run.noise .. ' %',
            'Emptied loot spots', #run.opened > 0 and table.concat(run.opened, ', ') or 'none')
    end

    Housing.CleanupRobberyStash(houseId)

    -- Lock up only while the house still exists at all; the blips below have to go
    -- even when the contract was terminated in the middle of the burglary.
    if house and house.robbing then
        Housing.Set(houseId, 'locked', 1)
        house.locked = true
        house.robbing = false
        Housing.Sync()
    end

    if robber then
        looting[robber] = nil
        TriggerClientEvent('te_housing:robbery:stopped', robber, houseId)
    end

    if not sent then return end

    tellOwner(houseId, sent.owner, false)

    for _, src in ipairs(sent.cops) do
        TriggerClientEvent('te_housing:robbery:blip', src, { state = false, houseid = houseId })
    end

    -- The first alert cannot be withdrawn, only dispatch can close an
    -- incident. So a second one follows.
    local coords = houseCoords(houseId)
    if coords then
        sendDispatch(houseId, coords, 'low', Lang.robbery.dispatch_end_title, Lang.robbery.dispatch_end_text)
    end
end

--- An attempt that never got an answer - crashed, kicked, Alt+F4. Without this the
--- house would stay taken forever.
local function sweepPicking()
    local now = os.time()

    for houseId, attempt in pairs(picking) do
        if attempt.expires < now then picking[houseId] = nil end
    end
end

--- The row for the game at the alarm system. A stage without its own row takes the
--- highest one below, so a newly added upgrade stage does not become easier.
local function panelRow(stage)
    local best

    for _, row in ipairs(Config.Robbery.alarm.panel) do
        if row.stage >= 1 and row.stage <= stage and (not best or row.stage > best.stage) then
            best = row
        end
    end

    return best
end

--- The alarm system is decided, either way it goes into the house afterwards - the
--- door is open already.
local function closePanel(houseId, won)
    local run = runs[houseId]

    panels[houseId] = nil
    run.panel = won

    if won then
        Notify({ target = run.src, description = Lang.robbery.panel_done, type = 'success' })
    else
        Notify({ target = run.src, description = Lang.robbery.panel_failed, type = 'error' })
        raiseAlarm(houseId, 'panel')
    end

    TriggerClientEvent('te_housing:robbery:started', run.src, houseId, lootKinds[houseId])
end

--- From entering in main.lua. Whoever goes in while the game at the alarm system is
--- still running has not bypassed it - without this call only the loop would notice,
--- up to three seconds later.
function Housing.RobberEntered(houseId, src)
    local panel = panels[houseId]
    if not panel or panel.src ~= src then return end

    closePanel(houseId, false)
end

local function openPanel(src, houseId, row)
    local round = Games.Deal(src, {
        game    = 'signal',
        purpose = 'alarm',
        setup   = {
            rounds  = row.rounds,
            knobs   = row.knobs,
            need    = row.need,
            hold    = row.hold,
            drift   = row.drift,
            seconds = row.seconds,
        },
        spot    = houseCoords(houseId),
        reach   = Config.Marker.drawDistance,
        tries   = { n = 3, perMs = 300000 },
    })

    -- No round, no game. Whoever breaks the limit still does not get in quietly.
    if not round then return closePanel(houseId, false) end

    panels[houseId] = { src = src, id = round.id, expires = os.time() + row.seconds + 15 }

    TriggerClientEvent('te_housing:robbery:panel', src, houseId, round)
end

RegisterNetEvent('te_housing:robbery:start', function(houseId)
    local src = source
    if type(houseId) ~= 'string' then return end
    if not Security.Cooldown('te_housing:rob', 3000, src) then return end

    sweepPicking()

    if not Housing.Exists(houseId) then return end
    if not Housing.NearHouse(src, houseId) then return end

    local house = Houses[houseId]
    if not house then return end

    -- Default setting, unless the object has its own row in HouseOverrides.
    local rule = Housing.Rule(houseId)
    if not rule.robbery then
        return Notify({ target = src, description = Lang.robbery.disabled, type = 'error' })
    end

    local identifier = FW.GetIdentifier(src)
    if house.owner == identifier or Housing.KeyEntry(house, identifier) then
        return Notify({ target = src, description = Lang.robbery.own_house, type = 'error' })
    end

    if ActiveRobbers[houseId] then
        return Notify({ target = src, description = Lang.robbery.running, type = 'error' })
    end

    if FW.GetOnDutyCount(Config.Robbery.jobs) < rule.minPolice then
        return Notify({
            target = src,
            description = Lang.robbery.min_police:format(rule.minPolice),
            type = 'error',
        })
    end

    local cooldown = rule.cooldown * 60
    local elapsed = os.time() - (RobbedAt[houseId] or 0)

    if cooldown > 0 and elapsed < cooldown then
        local left = cooldown - elapsed
        return Notify({
            target = src,
            description = Lang.robbery.cooldown:format(math.floor(left / 3600), math.floor((left % 3600) / 60)),
            type = 'error',
        })
    end

    if not Loot.ResidentsFit(Loot.rules.residents, houseId, src) then
        return Notify({ target = src, description = Lang.robbery['residents_' .. Loot.rules.residents], type = 'error' })
    end

    if picking[houseId] then
        return Notify({ target = src, description = Lang.robbery.running, type = 'error' })
    end

    if (exports.te_bridge:getItemCount(src, Config.Robbery.item) or 0) < 1 then
        local label = exports.te_bridge:getItemLabel(Config.Robbery.item)

        return Notify({
            target = src,
            description = Lang.robbery.need_item:format(label or Config.Robbery.item),
            type = 'error',
        })
    end

    -- The tool is gone as soon as someone starts. A failed attempt costs it, then,
    -- otherwise trying would be free and a house's alarm stage would not matter.
    if not exports.te_bridge:removeItem(src, Config.Robbery.item, 1) then
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    local door = Config.Robbery.door

    -- How easily the door opens is calculated by the server: the house's risk and its
    -- condition make the field at the pin lock bigger, a neglected house holds up
    -- worse. The client only gets the result.
    local neglect = (100 - Upkeep.Condition(houseId)) / 100
    local window = door.window + riskRow(houseId).window + neglect * Config.Upkeep.condition.doorEase

    local round = Games.Deal(src, {
        game    = 'pins',
        purpose = 'door',
        setup   = {
            pins    = door.pins,
            window  = math.min(40, math.max(6, window)),
            speed   = door.speed,
            picks   = door.picks,
            seconds = door.seconds,
        },
        spot    = houseCoords(houseId),
        reach   = Config.Marker.drawDistance,
        tries   = { n = 3, perMs = 300000 },
    })

    if not round then
        exports.te_bridge:addItem(src, Config.Robbery.item, 1)
        return Notify({ target = src, description = Lang.robbery.too_often, type = 'error' })
    end

    -- The house is reserved for the duration of the attempt, but not open yet.
    picking[houseId] = {
        src     = src,
        id      = round.id,
        best    = Games.Best('pins', round.setup),
        expires = os.time() + door.seconds + 30,
    }

    TriggerClientEvent('te_housing:robbery:door', src, houseId, round)
end)

-- The result from the front door. Won, it opens; anything else frees the house again -
-- the tool stays gone in both cases.
RegisterNetEvent('te_housing:robbery:doorDone', function(houseId, id, result)
    local src = source
    if type(houseId) ~= 'string' or type(id) ~= 'string' then return end

    local attempt = picking[houseId]
    if not attempt or attempt.src ~= src or attempt.id ~= id then return end

    picking[houseId] = nil

    -- Last gate before the mutation: round, player, duration and distance to the house.
    local ok, score = Games.Settle(src, id, result)

    if not ok then
        -- Losing is normal and not logged. Anything else means the message does not match what
        -- was dealt.
        if score ~= 'lost' then
            local report = Games.Suspicious(score) and Log.Warn or Log.Debug
            report(RES, 'door of house %s: the result of player %d was not accepted (%s)', houseId, src, score)
        end

        Audit.Log('RobberyDoorFailed', src, houseId)
        return Notify({ target = src, description = Lang.robbery.pick_failed, type = 'error' })
    end

    local house = Houses[houseId]
    if not house then return end

    -- Housing.Set waits for the database; whoever gets kicked in the meantime has no
    -- identifier afterwards.
    local identifier = FW.GetIdentifier(src)

    -- Taken before the wait, or a second one could start at the same door meanwhile.
    ActiveRobbers[houseId] = src

    if not Housing.Set(houseId, 'locked', 0) then
        ActiveRobbers[houseId] = nil
        return Notify({ target = src, description = Lang.common.db_error, type = 'error' })
    end

    house.locked = false
    house.robbing = true

    -- The kind per loot spot is rolled anew on every burglary; the points themselves
    -- stay those from the catalogue.
    local kinds = {}

    for index = 1, Loot.rules.lootSpots and lootCount(houseId) or 0 do
        kinds[index] = rollKind()
    end

    lootKinds[houseId] = kinds
    lootTaken[houseId] = {}

    -- The score comes from the client and only grades the loot. Games.Settle decided
    -- on success, and it is capped there as well.
    doorShare[houseId] = (attempt.best and attempt.best > 0) and score / attempt.best or 0

    RobbedAt[houseId] = os.time()
    DB.Async([[
        INSERT INTO `te_housing_robberies` (`house_id`, `last_robbed`) VALUES (@id, @at)
        ON DUPLICATE KEY UPDATE `last_robbed` = @at
    ]], { ['@id'] = houseId, ['@at'] = RobbedAt[houseId] })

    local stage = house.alarm or 0

    -- The print is only a fragment of the hash: the same burglar always leaves the
    -- same one, a name appears nowhere.
    runs[houseId] = {
        src         = src,
        at          = RobbedAt[houseId],
        stage       = stage,
        fingerprint = identifier and ('%08X'):format(joaat('te_housing:' .. identifier) & 0xFFFFFFFF):sub(1, 6),
        noise       = 0,
        opened      = {},
    }

    Housing.Sync()

    local powered = Upkeep.HasPower(houseId)

    Audit.Log('RobberyStarted', src, houseId,
        'Owner', Audit.Code(house.owner),
        'Alarm stage', stage,
        'Power in the house', powered,
        'Condition of the house', Upkeep.Condition(houseId) .. ' %',
        'Points at the door', ('%d of %d'):format(score, attempt.best or 0))

    if Config.Robbery.alarm.always then
        local current = runs[houseId]

        SetTimeout(Config.Robbery.alarm.delay * 1000, function()
            -- In the meantime the burglary can be over and the next one started already.
            if runs[houseId] ~= current then return end
            raiseAlarm(houseId, 'timer')
        end)
    end

    -- The stash is open to the burglar even without power, so the hint always applies.
    if Loot.Hint(houseId, src) then
        Notify({ target = src, description = Lang.robbery.stash_hint, type = 'info' })
    end

    -- An alarm system without power cannot be bypassed either; AlarmChance returns 0
    -- for it.
    local row = stage >= 1 and powered and panelRow(stage)

    if row then
        openPanel(src, houseId, row)
    else
        local chance = Housing.AlarmChance(houseId)
        if chance > 0 and math.random(100) <= chance then
            raiseAlarm(houseId, 'chance')
        end

        TriggerClientEvent('te_housing:robbery:started', src, houseId, kinds)
    end

    -- The burglary ends when the burglar leaves the house again. As long as they have
    -- not been inside yet, only the time limit and the distance to the door hold it -
    -- otherwise a house would stand open whose lock fell but which nobody ever entered.
    CreateThread(function()
        local bucket = Housing.Bucket(houseId)
        local deadline = os.time() + Config.Robbery.enterGrace
        local entered, strayed, gaveUp = false, false, false

        while ActiveRobbers[houseId] == src do
            Wait(3000)
            if not FW.GetIdentifier(src) then break end

            -- Whoever sits out the alarm system or goes in without a result has not
            -- bypassed it. panels[houseId] = nil in closePanel is enough: afterwards no
            -- message matches the round any more.
            local panel = panels[houseId]
            if panel and (panel.expires < os.time() or GetPlayerRoutingBucket(src) == bucket) then
                closePanel(houseId, false)
            end

            if GetPlayerRoutingBucket(src) == bucket then
                entered = true
            elseif entered then
                break
            elseif os.time() >= deadline then
                gaveUp = true
                break
            elseif Housing.NearHouse(src, houseId) then
                strayed = false
            elseif strayed then
                gaveUp = true
                break
            else
                -- While loading and on respawn GetPlayerPed briefly returns 0, and the
                -- distance check then reports "too far away". A single outlier
                -- therefore does not end the burglary yet.
                strayed = true
            end
        end

        -- Only end our own burglary. If the loop condition flips, either leaving the
        -- house has cleaned up already, or the next burglary at the house is long
        -- running - neither is this thread's business any more.
        if ActiveRobbers[houseId] ~= src then return end

        -- Without the message the burglar stands in front of a locked door again, has
        -- lost the tool and does not know why.
        if gaveUp then
            Notify({ target = src, description = Lang.robbery.gave_up, type = 'error' })
        end

        StopRobbery(houseId)
    end)
end)

-- The game at the alarm system is decided. Lost, aborted or rejected by the server
-- all mean alarm alike.
RegisterNetEvent('te_housing:robbery:panelDone', function(houseId, id, result)
    local src = source
    if type(houseId) ~= 'string' or type(id) ~= 'string' then return end

    local panel = panels[houseId]
    if not panel or panel.src ~= src or panel.id ~= id then return end

    local ok, why = Games.Settle(src, id, result)

    if not ok and why ~= 'lost' then
        local report = Games.Suspicious(why) and Log.Warn or Log.Debug
        report(RES, 'alarm of house %s: the result of player %d was not accepted (%s)', houseId, src, why)
    end

    closePanel(houseId, ok)
end)

AddEventHandler('playerDropped', function()
    looting[source] = nil

    for houseId, attempt in pairs(picking) do
        if attempt.src == source then picking[houseId] = nil end
    end
end)

--- The burglar stands in the interior. Housing.NearHouse measures against the front
--- door and is no use for this.
local function insideHouse(src, houseId)
    return PlayerInHouse[FW.GetIdentifier(src)] == houseId
end

--- Returns a taken spot and has the marker redrawn.
local function freeSpot(src, job)
    local taken = lootTaken[job.houseId]
    if not taken then return end

    taken[job.index] = nil
    TriggerClientEvent('te_housing:robbery:spotFree', src, job.houseId, job.index,
        lootKinds[job.houseId][job.index])
end

-- A loot spot is tackled. Which game runs there is in lootKinds and not in the call.
-- With the dealt round the spot is taken - whoever blows it has blown it, and that is
-- exactly the choice between the safe and the easier spots.
RegisterNetEvent('te_housing:robbery:spot', function(houseId, index)
    local src = source
    index = math.tointeger(index)
    if type(houseId) ~= 'string' or not index then return end
    if not Security.Cooldown('te_housing:loot', 2000, src) then return end

    if ActiveRobbers[houseId] ~= src then return end

    local house = Houses[houseId]
    if not house or not house.robbing then return end

    -- The last spot never reported a result. Without this every lost game could be
    -- aborted silently, and the noise would stay at 0.
    local open = looting[src]
    if open then
        looting[src] = nil
        spotLost(src, open)
    end

    local taken = lootTaken[houseId]
    if not taken or taken[index] then return end

    local spec = spotSpec(lootKinds[houseId][index])
    if not spec then return end

    local point = lootPoint(houseId, index)
    if not point then return end

    if not insideHouse(src, houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    local round = Games.Deal(src, {
        game    = spec.game,
        purpose = 'loot',
        setup   = spec.setup,
        spot    = point,
        reach   = Config.Marker.drawDistance,
        tries   = { n = 5, perMs = 120000 },
    })

    if not round then
        return Notify({ target = src, description = Lang.robbery.too_often, type = 'error' })
    end

    taken[index] = true
    looting[src] = { houseId = houseId, index = index, id = round.id }

    TriggerClientEvent('te_housing:robbery:spotStart', src, houseId, index, spec.kind, round)
end)

-- The result from a loot spot. Which one it was is in looting and not in the message:
-- otherwise one would get a round for the cupboard and empty the safe with it.
RegisterNetEvent('te_housing:robbery:spotDone', function(id, result)
    local src = source
    if type(id) ~= 'string' then return end

    local job = looting[src]
    if not job or job.id ~= id then return end

    looting[src] = nil

    local ok, score = Games.Settle(src, id, result)

    if not ok then
        -- Whoever stands too far away at settling or took too long has not blown the
        -- spot. Everything else stays taken and makes noise.
        if score == 'away' or score == 'too_slow' then
            freeSpot(src, job)
            return Notify({ target = src, description = Lang.robbery.spot_denied, type = 'error' })
        end

        if score ~= 'lost' then
            local report = Games.Suspicious(score) and Log.Warn or Log.Debug
            report(RES, 'loot spot at house %s: the result of player %d was not accepted (%s)',
                job.houseId, src, score)
        end

        return spotLost(src, job)
    end

    -- The whole game lies between dealing and settling. In that time the burglary can
    -- be over, and the player can be out of the house too.
    local house = Houses[job.houseId]

    if ActiveRobbers[job.houseId] ~= src or not house or not house.robbing then
        return Notify({ target = src, description = Lang.robbery.spot_over, type = 'error' })
    end

    if not insideHouse(src, job.houseId) then
        return Notify({ target = src, description = Lang.common.too_far, type = 'error' })
    end

    local spec = spotSpec(lootKinds[job.houseId][job.index])
    local run = runs[job.houseId]
    run.opened[#run.opened + 1] = spec.label

    local risk = riskRow(job.houseId)
    local bonus = doorFactor(job.houseId)
    local found = {}

    for _ = 1, #Config.Robbery.items > 0 and spec.rolls or 0 do
        local entry = Config.Robbery.items[math.random(1, #Config.Robbery.items)]
        local amount = math.max(1, math.floor(math.random(entry.min, entry.max)
            * spec.factor / 100 * risk.loot / 100 * bonus))

        if entry.type == 'money' then
            FW.AddMoney(src, entry.name, amount, Lang.booking.robbery:format(job.houseId))
            Notify({ target = src, description = Lang.robbery.loot_money:format(Audit.Money(amount)), type = 'success' })
            found[#found + 1] = ('%s (%s)'):format(Audit.Money(amount), entry.name)
        elseif exports.te_bridge:canCarryItem(src, entry.name, amount)
            and exports.te_bridge:addItem(src, entry.name, amount) then
            Notify({
                target = src,
                description = Lang.robbery.loot_item:format(amount, entry.label),
                type = 'success',
            })
            found[#found + 1] = ('%dx %s'):format(amount, entry.label)
        else
            Notify({ target = src, description = Lang.robbery.loot_full:format(entry.label), type = 'error' })
        end
    end

    Audit.Log('RobberySpotLooted', src, job.houseId,
        'Loot spot', ('%s (no. %d)'):format(spec.label, job.index),
        'Loot', #found > 0 and table.concat(found, ', ') or 'nothing taken')
end)

-- Which houses have traces right now. Only for the emergency jobs, everyone else
-- should not even learn where a burglary happened.
TE.callback.register('robbery:traceHouses', function(src)
    -- nil leaves the client its markers, {} would delete them.
    if not Security.RateLimit('te_housing:traceHouses', 5, 60000, src) then return nil end
    if not onDuty(src) then return {} end

    local rows = DB.Query('SELECT DISTINCT `house_id` FROM `te_housing_traces` WHERE `created_at` >= @since', {
        ['@since'] = traceSince(),
    })

    local out = {}
    for i, row in ipairs(rows) do
        out[i] = row.house_id
    end

    return out
end)

-- The traces themselves, newest first. Only read, nothing is used up - a second
-- officer finds the same. nil means: not at the house. A progress bar of at least one
-- second runs before the call, nobody honest hits the cooldown.
TE.callback.register('robbery:traces', function(src, houseId)
    if not Security.Cooldown('te_housing:traces', 1000, src) then return nil end
    if type(houseId) ~= 'string' or not onDuty(src) then return {} end
    if not Housing.NearHouse(src, houseId) then return nil end

    local rows = DB.Query([[
        SELECT `created_at`, `data` FROM `te_housing_traces`
        WHERE `house_id` = @house AND `created_at` >= @since
        ORDER BY `created_at` DESC, `id` DESC
    ]], { ['@house'] = houseId, ['@since'] = traceSince() })

    local out = {}
    for i, row in ipairs(rows) do
        local trace = Housing.Decode(row.data) or {}
        trace.at = tonumber(row.created_at)
        out[i] = trace
    end

    return out
end)

-- main.lua creates the table with the rest of the schema. Old traces go at start,
-- during operation traceSince filters.
CreateThread(function()
    while not HousingReady do Wait(500) end

    local removed = DB.Update('DELETE FROM `te_housing_traces` WHERE `created_at` < @since', {
        ['@since'] = traceSince(),
    })

    if removed > 0 then
        Log.Debug(RES, 'removed %d old robbery trace(s)', removed)
    end
end)

-- Lifts a house's lock after a burglary. Without a house number the command shows
-- which houses are locked right now and for how long.
TE.command('houserobreset', function(src, args)
    if src ~= 0 and not Housing.IsAdmin(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    local function say(text, kind)
        if src == 0 then return print(text) end
        Notify({ target = src, description = text, type = kind or 'info', duration = 10000 })
    end

    local houseId = args[1] and tostring(args[1])

    if not houseId then
        local now = os.time()
        local locked = {}

        for id, at in pairs(RobbedAt) do
            local left = Housing.Rule(id).cooldown * 60 - (now - at)
            if left > 0 then
                locked[#locked + 1] = { id = id, left = left }
            end
        end

        if #locked == 0 then return say(Lang.robbery.locks_none) end

        -- Longest lock on top: what falls by itself in a few minutes nobody lifts by
        -- hand anyway.
        table.sort(locked, function(a, b) return a.left > b.left end)

        local parts = {}
        for i = 1, math.min(#locked, 15) do
            local entry = locked[i]
            parts[i] = ('#%s (%dh %dm)'):format(entry.id, math.floor(entry.left / 3600),
                math.floor((entry.left % 3600) / 60))
        end

        return say(Lang.robbery.locks_list:format(#locked, table.concat(parts, ', ')))
    end

    if not RobbedAt[houseId] then
        return say(Lang.robbery.locks_unknown:format(houseId), 'error')
    end

    RobbedAt[houseId] = nil
    DB.Async('DELETE FROM `te_housing_robberies` WHERE `house_id` = @id', { ['@id'] = houseId })

    say(Lang.robbery.unlocked:format(houseId), 'success')

    if src ~= 0 then
        Audit.Log('RobberyLockLifted', src, houseId)
    end
end)
