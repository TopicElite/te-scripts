Hud.adsOn = true
local known = false

local function apply(on)
    on = on ~= false
    known = true
    Hud.adsOn = on
    Hud.send({ action = 'adsPref', on = on })
end

Hud.onServer('te_hud:adsPref', apply)

Hud.on('ready', function()
    TriggerServerEvent('te_hud:server:adsPref')
end)

Hud.on('settings', function(new, _, saved)
    if not saved or not known or type(new) ~= 'table' or type(new.modules) ~= 'table' then return end
    local on = new.modules.ads ~= false
    if on == Hud.adsOn then return end
    Hud.adsOn = on
    TriggerServerEvent('te_hud:server:adsPref', on)
end)
