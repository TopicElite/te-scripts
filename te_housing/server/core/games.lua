-- Server side of the skill games (UI: html/public/games/).
--
-- Played on the client, decided here. The server deals a round and fixes which game
-- runs with which settings; the client reports the result back with the round's id,
-- and Games.Settle checks whether it can be right: right round, right player,
-- plausible duration, right place.
--
--   local round, why = Games.Deal(src, {
--       game    = 'pins',
--       purpose = 'door',
--       setup   = { pins = 4, window = 18, speed = 70, picks = 3, seconds = 45 },
--       spot    = vec3(...), reach = 10.0,
--       tries   = { n = 3, perMs = 300000 },
--   })
--   TriggerClientEvent('te_housing:...', src, round)       -- { id, game, setup }
--   ...
--   local ok, score = Games.Settle(src, id, result)        -- result = { won, score }
--
-- One round is open per player. A new one replaces the old one.

Games = {}

local TAG = 'te_housing:games'

-- How long after the play time a result still counts: result screen, network and a
-- slow computer together.
local SLACK = 15000

-- What the server has to know about each game to check a result:
--
--   floor  ms below which even a perfect run cannot make it. Only what the game itself
--          enforces is counted, and of that the shortest case - a value too high would
--          make honest players fail.
--   best   highest score the game awards with these settings
local rules = {
    -- Per pin the way into the field: it starts at 30 percent minus half the field
    -- height at the earliest, and the fastest pin runs at 1.25 times the speed, plus
    -- 7 percent per pin already set. Four fifths of that.
    pins = {
        floor = function(s)
            local pins = s.pins or 4
            local way = math.max(5, 30 - (s.window or 18) / 2)
            local pace = (s.speed or 70) * 1.25 * (1 + (pins - 1) * 0.07)

            return math.floor(pins * way / pace * 800) + 400
        end,
        best  = function(s) return (s.pins or 4) * 100 + (s.picks or 3) * 50 + (s.seconds or 45) * 5 end,
    },
    -- Per signal the hold time; tuning in before it comes on top.
    signal = {
        floor = function(s) return (s.rounds or 1) * ((s.hold or 700) + 200) end,
        best  = function(s) return (s.rounds or 1) * 100 + (s.seconds or 30) * 10 end,
    },
    -- The whole door in soft material and without a single pause.
    drill = {
        floor = function() return 2500 end,
        best  = function(s) return (s.bits or 2) * 100 + (s.seconds or 40) * 8 end,
    },
    -- Nothing waits between two grabs; only the result screen is fixed.
    search = {
        floor = function() return 400 end,
        best  = function(s) return ((s.moves or 7) - (s.items or 1)) * 60 + (s.seconds or 25) * 5 end,
    },
    -- Between two parts there is a fixed pause of at least 200 ms.
    parts = {
        floor = function(s) return ((s.rounds or 3) - 1) * 200 + 400 end,
        best  = function(s) return ((s.misses or 2) + 1) * 80 + (s.seconds or 30) * 6 end,
    },
}

--- The highest score of a game with these settings, or nil.
function Games.Best(game, setup)
    local rule = rules[game]

    return rule and rule.best(setup or {}) or nil
end

-- src -> { id, game, purpose, dealt, quickest, slowest, spot, reach, best }
local rounds = {}

-- purpose:src -> list of the times at which a round was dealt
local dealt = {}

local serial = 0

local function newId(src)
    serial = serial + 1

    return ('%x-%x-%x'):format(src, serial, math.random(0x100000, 0xFFFFFF))
end

--- false when the player has already tried too often within the window.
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

--- Deals a round. Returns what goes to the client, or nil and the reason
--- ('tries': tried too often).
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

--- The id of the round open for this player, or nil.
function Games.Open(src)
    local round = rounds[src]

    return round and round.id or nil
end

--- Settles a round. It is gone afterwards, whatever the outcome.
---
--- Returns true and the score, or false and the reason:
---   'unknown'    no such round open
---   'lost'       the player reports a loss themselves
---   'too_quick'  faster than the game allows
---   'too_slow'   longer than the round is valid
---   'away'       no longer standing at the spot
--- Whether a refused result points at a tampered client. Losing, waiting too long or walking away happen in
--- normal play; an unknown round or an impossible time do not.
function Games.Suspicious(why)
    return why == 'unknown' or why == 'too_quick'
end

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

    -- The score comes from the client. It may only grade, never decide, and NaN
    -- slips through every comparison: hence the self-comparison.
    local best = round.best or 100000
    local score = tonumber(result.score) or 0
    if score ~= score or score < 0 then score = 0 end
    if score > best then score = best end

    return true, math.floor(score)
end

--- Discards a player's open round.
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
