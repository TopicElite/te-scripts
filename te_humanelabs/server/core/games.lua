-- Server side of the minigames. A minigame script draws them (te_bridge area minigame).
--
--
-- Played on the client, decided here. The server deals a round and fixes which game runs
-- with which settings; the client reports the result with the number of the round,
-- and Games.Settle checks whether it can be right: right round, right player, plausible
-- duration, right place.
--
--   local round, why = Games.Deal(src, {
--       game    = 'cutter',
--       purpose = 'vent',
--       setup   = { bars = 4, spot = 12, speed = 70, misses = 2, seconds = 40 },
--       spot    = vec3(...), reach = 6.0,
--       tries   = { n = 4, perMs = 300000 },
--   })
--   TriggerClientEvent('te_humanelabs:...', src, round)       -- { id, game, setup }
--   ...
--   local ok, score = Games.Settle(src, 'vent', id, result)   -- result = { won, score }
--
-- One round is open per player. A new one replaces the old one.

Games = {}

local TAG = 'te_humanelabs:games'

-- How long after the game time a result still counts: result display, network
-- and a slow computer together.
local SLACK = 15000

-- What the server has to know about every game to check a result:
--
--   floor  ms below which even a perfect run cannot make it. Only what the game itself
--          enforces counts, and of that the shortest case - a value too high
--          would fail honest players.
--   best   highest score the game gives with these settings
local rules = {
    -- Cutting the grille (cutter): per bar the blade has to go from the left to at least
    -- 22 percent of the rail, at top speed (speed plus 12 percent per cut bar),
    -- plus a 250 ms pause after every cut (not after the last) and the result
    -- display, only 500 ms with reduced motion. Nine tenths of that.
    --
    cutter = {
        floor = function(s)
            local bars, speed = s.bars or 4, s.speed or 70
            local ms = 500 - 250

            for b = 0, bars - 1 do
                ms = ms + 22 / (speed * (1 + b * 0.12)) * 1000 + 250
            end

            return math.floor(ms * 0.9)
        end,
        best  = function(s) return (s.bars or 4) * 100 + ((s.misses or 2) + 1) * 60 + (s.seconds or 40) * 5 end,
    },
    -- Laying the wire (circuit): at least one turn, plus the result display.
    circuit = {
        floor = function() return 1200 end,
        best  = function(s) return 300 + (s.seconds or 55) * 6 end,
    },
    -- Matching the signal (signal): the hold time per signal, the tuning before it comes
    -- on top.
    signal = {
        floor = function(s) return (s.rounds or 1) * ((s.hold or 700) + 200) end,
        best  = function(s) return (s.rounds or 1) * 100 + (s.seconds or 30) * 10 end,
    },
}

--- The highest score of a game with these settings, or nil.
function Games.Best(game, setup)
    local rule = rules[game]

    return rule and rule.best(setup or {}) or nil
end

-- src -> { id, game, purpose, dealt, quickest, slowest, spot, reach, best }
local rounds = {}

-- purpose:src -> list of the times a round was dealt
local dealt = {}

local serial = 0

local function newId(src)
    serial = serial + 1

    return ('%x-%x-%x'):format(src, serial, math.random(0x100000, 0xFFFFFF))
end

--- false when the player has started too often within the window.
local function mayTry(src, purpose, tries, now)
    if not tries then return true end

    local key = ('%s:%d'):format(purpose, src)
    local recent = {}

    for _, at in ipairs(dealt[key] or {}) do
        if now - at < tries.perMs then recent[#recent + 1] = at end
    end

    dealt[key] = recent

    if #recent >= tries.n then return false end

    recent[#recent + 1] = now
    return true
end

--- Deals a round. Returns what goes to the client, or nil and the
--- reason ('tries': tried too often).
function Games.Deal(src, spec)
    local now = GetGameTimer()

    if not mayTry(src, spec.purpose or spec.game, spec.tries, now) then
        return nil, 'tries'
    end

    local id = newId(src)
    local setup = spec.setup or {}
    local rule = rules[spec.game]

    rounds[src] = {
        id       = id,
        game     = spec.game,
        purpose  = spec.purpose or spec.game,
        dealt    = now,
        quickest = rule and rule.floor(setup) or 0,
        slowest  = (tonumber(setup.seconds) or 30) * 1000 + SLACK,
        spot     = spec.spot,
        reach    = spec.reach or 10.0,
        best     = rule and rule.best(setup) or nil,
    }

    return { id = id, game = spec.game, setup = setup }
end

--- The number of the round open for this player, or nil.
function Games.Open(src)
    local round = rounds[src]

    return round and round.id or nil
end

--- Settles a round. It is gone afterwards, however it ends.
---
--- Returns true and the score, or false and the reason:
---   'unknown'    no such round open
---   'lost'       the player reports a loss himself
---   'too_quick'  faster than the game allows
---   'too_slow'   longer than the round is valid
---   'away'       no longer standing at the place
--- purpose: what the round was dealt for; a round of another game settles nothing here.
function Games.Settle(src, purpose, id, result)
    local round = rounds[src]
    if not round or round.id ~= id or round.purpose ~= purpose then return false, 'unknown' end

    rounds[src] = nil

    if type(result) ~= 'table' or result.won ~= true then return false, 'lost' end

    local took = GetGameTimer() - round.dealt

    if took < round.quickest then
        Log.Warn(TAG, 'player %d finished %s (%s) after %d ms, the game cannot be won before %d ms',
            src, round.game, round.purpose, took, round.quickest)
        return false, 'too_quick'
    end

    if took > round.slowest then return false, 'too_slow' end

    if round.spot and not Security.DistanceCheck(src, round.spot, round.reach) then
        return false, 'away'
    end

    -- The score comes from the client. It may only grade, never decide, and
    -- NaN slips through every comparison: hence the self comparison.
    local best = round.best or 100000
    local score = tonumber(result.score) or 0
    if score ~= score or score < 0 then score = 0 end
    if score > best then score = best end

    return true, math.floor(score)
end

--- Throws away the open round of a player.
function Games.Void(src)
    rounds[src] = nil
end

AddEventHandler('playerDropped', function()
    local src = source
    rounds[src] = nil

    local suffix = ':' .. src
    for key in pairs(dealt) do
        if key:sub(-#suffix) == suffix then dealt[key] = nil end
    end
end)
