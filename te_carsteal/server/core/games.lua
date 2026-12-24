-- Server side of the minigames. A HUD script draws them (te_bridge area `minigame`).
--
-- Played on the client, decided here. The server deals a round and decides which game runs with which
-- settings; the client reports the result with the number of the round, and Games.Settle checks whether
-- it can be right: right round, right player, plausible duration, right place.
--
--   local round, why = Games.Deal(src, {
--       game    = 'tracker',
--       purpose = 'tracker',
--       setup   = { rounds = 3, start = 3, pads = 6, misses = 1, seconds = 45 },
--       spot    = vec3(...), reach = 6.0,
--       tries   = { n = 4, perMs = 300000 },
--   })
--   TriggerClientEvent('te_carsteal:...', src, round)       -- { id, game, setup }
--   ...
--   local ok, score = Games.Settle(src, id, result)        -- result = { won, score }
--
-- One round is open per player. A new one replaces the old.

Games = {}

local TAG = 'te_carsteal:games'

-- A result still counts this long after the playing time: result screen, network and a slow computer
-- together.
local SLACK = 15000

-- What the server needs to know about every game to check a result:
--
--   floor  ms that even a perfect run cannot beat. Only what the game itself enforces is counted, and
--          of that the shortest case - a value too high would fail honest players.
--   best   highest score the game gives with these settings
local rules = {
    -- Tracker game: every sequence plays out before tapping is allowed: 450 ms lead per sequence and
    -- 680 ms display per pad. Plus the result screen, 500 ms with reduced motion. Tapping can be as fast as
    -- one likes, that does not count. Nine tenths of that.
    tracker = {
        floor = function(s)
            local rounds, start = s.rounds or 3, s.start or 3
            local ms = 500

            for r = 1, rounds do
                ms = ms + 450 + (start + r - 1) * 680
            end

            return math.floor(ms * 0.9)
        end,
        best  = function(s) return (s.rounds or 3) * 100 + ((s.misses or 1) + 1) * 50 + (s.seconds or 45) * 6 end,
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

--- false when the player started too often within the window.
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

--- Deals a round. Returns what goes to the client, or nil and the reason ('tries': too many tries).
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

--- Settles a round. It is gone afterwards, whatever the outcome.
---
--- Returns true and the score, or false and the reason:
---   'unknown'    no such round open
---   'lost'       the player reports losing himself
---   'too_quick'  faster than the game allows
---   'too_slow'   longer than the round is valid
---   'away'       no longer at the place
function Games.Settle(src, id, result)
    local round = rounds[src]
    if not round or round.id ~= id then return false, 'unknown' end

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

    -- The score comes from the client. It may only grade, never decide, and NaN slips through every
    -- comparison: hence comparing it with itself.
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
