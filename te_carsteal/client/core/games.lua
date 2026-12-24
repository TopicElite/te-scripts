-- Minigames. A HUD script draws them (te_bridge area `minigame`); dealt and settled on the server of
-- this resource (server/core/games.lua).
--
--   local result = Games.Play(round, { title = 'Tracker', anchor = vec3(...), leash = 6.0 })
--
--   round   what the server dealt: { id, game, setup }
--   result  { won = true|false, score = number, why = reason when lost }
--
-- The call waits until the game is over, so it belongs in a thread. Without a minigame script the
-- result is { won = false, why = 'silent' } at once.

Games = {}

local bridge = exports.te_bridge

function Games.Play(round, opts)
    local ok, result = pcall(function() return bridge:playMinigame(round, opts or {}) end)
    if not ok or type(result) ~= 'table' then
        return { won = false, score = 0, why = 'silent' }
    end
    return result
end

function Games.Stop(why)
    pcall(function() bridge:stopMinigame(why) end)
end
