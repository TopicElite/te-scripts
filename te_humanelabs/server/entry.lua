-- The three ways in: keycard, ventilation shaft, roller door motor.

local S = Heist.State

local UNARMED = joaat('WEAPON_UNARMED')

-- src -> { key, at }: actions with a progress bar the server checks for time.
local timed = {}

local function begin(src, key)
    timed[src] = { key = key, at = GetGameTimer() }
end

--- Did the action key run long enough? It is finished afterwards either way.
local function done(src, key, ms)
    local t = timed[src]
    timed[src] = nil
    return t and t.key == key and GetGameTimer() - t.at >= ms * 0.85
end
Timed = { Begin = begin, Done = done }

AddEventHandler('playerDropped', function() timed[source] = nil end)

local function open()
    if not Heist.Open() then return false, 'not_ready' end
    return true
end

-- ---------------------------------------------------------------- Keycard

local function keycardSpot()
    local i = S.keycardSpot
    return i and Config.Keycard.spots[i]
end

TE.callback.register('te_humanelabs:keycard:begin', function(src)
    local ok, why = open()
    if not ok then return { ok = false, reason = why } end
    if S.keycardTaken then return { ok = false, reason = 'keycard_gone' } end

    local spot = keycardSpot()
    if not spot or not Security.DistanceCheck(src, spot.xyz, 4.0) then return { ok = false, reason = 'too_far' } end
    if GetSelectedPedWeapon(GetPlayerPed(src)) == UNARMED then return { ok = false, reason = 'keycard_need_gun' } end

    begin(src, 'keycard')
    return { ok = true, ms = Config.Keycard.take }
end)

TE.callback.register('te_humanelabs:keycard:finish', function(src)
    if not done(src, 'keycard', Config.Keycard.take) then return { ok = false, reason = 'failed' } end
    if not Heist.Open() or S.keycardTaken then return { ok = false, reason = 'keycard_gone' } end

    local spot = keycardSpot()
    if not spot or not Security.DistanceCheck(src, spot.xyz, 5.0) then return { ok = false, reason = 'too_far' } end
    if not Inv.CanCarry(src, Config.Keycard.item, 1) then return { ok = false, reason = 'inventory_full' } end

    S.keycardTaken = true
    if not Inv.AddMeta(src, Config.Keycard.item, 1, { heist = S.serial }) then
        S.keycardTaken = false
        return { ok = false, reason = 'inventory_full' }
    end
    Heist.Sync()
    Alarm.Add(Config.Keycard.alarm)

    Audit.Log('KeycardTaken', src)
    return { ok = true, message = TE.locale('keycard_taken') }
end)

TE.callback.register('te_humanelabs:reader', function(src)
    if not Security.Cooldown('reader', 2000, src) then return { ok = false, reason = 'busy' } end

    local ok, why = open()
    if not ok then return { ok = false, reason = why } end
    if S.doorsOpen then return { ok = false, reason = 'already_open' } end
    if not Security.DistanceCheck(src, Config.Keycard.reader, 3.0) then return { ok = false, reason = 'too_far' } end
    -- Counted as well: removing with metadata alone says nothing on an inventory without metadata (ESX).
    if Inv.Count(src, Config.Keycard.item) < 1 or not Inv.RemoveMeta(src, Config.Keycard.item, 1, { heist = S.serial }) then return { ok = false, reason = 'keycard_need' } end

    Heist.Breach(src, 'keycard')
    Heist.OpenDoors()
    return { ok = true, message = TE.locale('doors_open') }
end)

-- ---------------------------------------------------------------- Ventilation shaft

local function ventSetup()
    local g = Config.Vent.game
    return { bars = g.bars, spot = g.spot, speed = g.speed, misses = g.misses, seconds = g.seconds }
end

TE.callback.register('te_humanelabs:vent:begin', function(src)
    if not Security.Cooldown('vent', 2000, src) then return { ok = false, reason = 'busy' } end

    local ok, why = open()
    if not ok then return { ok = false, reason = why } end

    local outside = Config.Vent.outside.xyz
    if not Security.DistanceCheck(src, outside, 3.5) then return { ok = false, reason = 'too_far' } end

    -- If the grille is already open, it goes through without a game.
    if S.ventOpen then return { ok = true, open = true } end

    if Inv.Count(src, Config.Vent.item) < 1 then return { ok = false, reason = 'vent_need' } end

    local round = Games.Deal(src, {
        game = 'cutter', purpose = 'vent', setup = ventSetup(),
        spot = outside, reach = 6.0, tries = { n = 4, perMs = 600000 },
    })
    if not round then return { ok = false, reason = 'busy' } end

    return { ok = true, round = round }
end)

TE.callback.register('te_humanelabs:vent:finish', function(src, id, result)
    if not Heist.Open() then Games.Void(src) return { ok = false, reason = 'not_ready' } end
    if not Security.Cooldown('vent:finish', 2000, src) then return { ok = false, reason = 'busy' } end
    if not Security.DistanceCheck(src, Config.Vent.outside.xyz, 6.0) then Games.Void(src) return { ok = false, reason = 'too_far' } end

    local won, why = Games.Settle(src, 'vent', id, result)
    if not won then
        -- Noise only when something was really cut: a round that was never dealt ('unknown')
        -- must not drive the alarm, otherwise any client could push it up.
        if why ~= 'unknown' then Alarm.Add(Config.Vent.failed) end
        return { ok = false, reason = 'vent_failed' }
    end

    S.ventOpen = true
    Alarm.Add(Config.Vent.alarm)
    Heist.Breach(src, 'vent')

    return { ok = true, open = true }
end)

-- Crawling through in both directions once the grille is open.
TE.callback.register('te_humanelabs:vent:crawl', function(src, inward)
    if not S.ventOpen or not Heist.Open() then return { ok = false, reason = 'not_ready' } end

    local from = inward and Config.Vent.outside or Config.Vent.inside
    if not Security.DistanceCheck(src, from.xyz, 3.5) then return { ok = false, reason = 'too_far' } end

    local to = inward and Config.Vent.inside or Config.Vent.outside
    return { ok = true, to = { x = to.x, y = to.y, z = to.z, w = to.w } }
end)

-- ---------------------------------------------------------------- Drilling the roller door

TE.callback.register('te_humanelabs:drill:begin', function(src)
    if not Security.Cooldown('drill', 2000, src) then return { ok = false, reason = 'busy' } end

    local ok, why = open()
    if not ok then return { ok = false, reason = why } end
    if S.doorsOpen then return { ok = false, reason = 'already_open' } end
    if not Security.DistanceCheck(src, Config.Drill.spot, 3.0) then return { ok = false, reason = 'too_far' } end
    if Inv.Count(src, Config.Drill.item) < 1 then return { ok = false, reason = 'drill_need' } end

    begin(src, 'drill')
    return { ok = true, ms = Config.Drill.duration }
end)

TE.callback.register('te_humanelabs:drill:finish', function(src)
    if not done(src, 'drill', Config.Drill.duration) then return { ok = false, reason = 'failed' } end
    if not Heist.Open() then return { ok = false, reason = 'not_ready' } end
    if not Security.DistanceCheck(src, Config.Drill.spot, 4.0) then return { ok = false, reason = 'too_far' } end
    if Config.Drill.consume and not Inv.Remove(src, Config.Drill.item, 1) then return { ok = false, reason = 'drill_need' } end

    Heist.Breach(src, 'drill')
    Heist.OpenDoors()
    Alarm.Full()

    return { ok = true, message = TE.locale('doors_open') }
end)
