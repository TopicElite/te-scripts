--- Cinema mode: black bars, HUD and radar off.
---
--- The UI draws the bars (state 'cinema'); no loop runs here. modules/minimap.lua hides the radar through the
--- signal 'cinema', and while cinema mode is on, all checks rest (Hud.shown).

--- Set cinema mode or toggle it (without an argument). Returns the new state.
function Hud.setCinema(on)
    if on == nil then on = not Hud.cinema end
    on = on and true or false

    -- Before logging in there is nothing to hide.
    if on and not Hud.loaded then return false end
    if on == Hud.cinema then return on end

    Hud.cinema = on
    Hud.set('cinema', on)
    Hud.emit('cinema', on)
    return on
end

--- '/hud' hides the HUD and minimap and shows them again.
function Hud.toggleManual()
    local on = not Hud.manual
    Hud.manual = on
    Hud.flag('manual', on)
    return on
end

-- Commands (names: Config.Commands, through TE.command); also in the radial menu (HUD). Other scripts use the export
-- ToggleCinema.
--   hud     only hide
--   cinema  hide and black bars at the top and bottom
TE.command('hud', function()
    Hud.toggleManual()
end)

TE.command('cinema', function()
    Hud.setCinema()
end)
