-- Client side of the skill games, drawn by a HUD script through te_bridge (area minigame, te_hud is its
-- provider). Dealt and checked on the server (server/core/games.lua).
--
--   local result = Games.Play(round, {
--       title  = 'Front door',
--       anchor = vec3(...), leash = 10.0,       -- whoever walks further away gives up
--   })
--
--   round   what the server dealt: { id, game, setup }
--   result  { won = true|false, score = number, why = reason when lost }
--
-- Reasons: 'lost', 'quit', 'time', 'dead', 'left', 'stopped', 'busy', 'silent' (no answer, also: no script for
-- minigames). The call waits until the game is over, so it belongs in a thread.

Games = {}

local bridge = exports.te_bridge
local running = false

function Games.IsRunning()
    return running
end

--- Ends the running game from outside. It counts as lost.
function Games.Stop(why)
    if not running then return end
    pcall(function() bridge:stopMinigame(why or 'stopped') end)
end

function Games.Play(round, opts)
    if running then return { won = false, score = 0, why = 'busy' } end
    running = true
    local ok, result = pcall(function() return bridge:playMinigame(round, opts or {}) end)
    running = false
    if not ok or type(result) ~= 'table' then
        return { won = false, score = 0, why = 'silent' }
    end
    return result
end
