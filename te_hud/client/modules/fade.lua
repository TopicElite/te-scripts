--- Fade with a logo (Config.FadeLogo) while a script darkens the screen.
---
---
--- Many scripts call DoScreenFadeOut/DoScreenFadeIn when teleporting. A native cannot be replaced (every script
--- calls it in its own Lua environment), but it can be seen: while the game fades out or is dark, the UI lays a
--- black area with the logo over it (action fade, NUI-CONTRACT.md). No script has to do anything for it.
---
--- Only after the character is loaded: the character selection fades out as well and shows its own UI.
---
--- Cost: two natives every 100 ms (50 ms while dark, so brightening does not lag behind).

local dark = false

local function set(on)
    if dark == on then return end
    dark = on
    if Hud.ready then SendNUIMessage({ action = 'fade', on = on }) end
end

CreateThread(function()
    while true do
        if Hud.loaded and Config.FadeLogo ~= '' then
            set(IsScreenFadingOut() or IsScreenFadedOut())
        else
            set(false)
        end
        Wait(dark and 50 or 100)
    end
end)
