-- Minigames. A HUD script draws them (te_bridge area minigame); the server of this resource deals and
-- settles them (server/core/games.lua).
--
--   local result = Games.Play(round, { title = 'Tracker', anchor = vec3(...), leash = 6.0 })
--
--   round   what the server dealt: { id, game, setup }
--   result  { won = true|false, score = number, why = reason when lost }
--
-- The call waits until the game is over, so it belongs in a thread. Without a minigame script the result
-- is { won = false, why = 'silent' } at once.

Games = {}

function Games.Play(round, opts)
    return exports.te_bridge:playMinigame(round, opts or {})
end

function Games.Stop(why)
    exports.te_bridge:stopMinigame(why)
end

--- Is a minigame script there? (te_bridge reports the provider of the area)
function Games.Available()
    return exports.te_bridge:getIntegration('minigame') ~= nil
end
