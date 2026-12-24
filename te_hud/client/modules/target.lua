--- Colour and size of the interaction menu of a target script from the HUD settings.
---
--- Only the look: a target script that wants it listens to te_hud:targetStyle (a small file of its own) and
--- hands the values to its UI. No dependency either way: without te_hud the target script keeps its defaults.
---
--- Sent when the settings are saved, when ox_target starts and when a target script asks
--- (te_hud:targetStyleRequest).

local function send()
    local s = Hud.settings or {}
    TriggerEvent('te_hud:targetStyle', {
        color = s.targetColor or nil,
        scale = s.targetScale or 1.0,
    })
end

Hud.on('settings', function(new, old)
    if not old or new.targetColor ~= old.targetColor or new.targetScale ~= old.targetScale then send() end
end)

AddEventHandler('te_hud:targetStyleRequest', send)

AddEventHandler('onClientResourceStart', function(resource)
    if resource == 'ox_target' then SetTimeout(500, send) end
end)

CreateThread(send)
