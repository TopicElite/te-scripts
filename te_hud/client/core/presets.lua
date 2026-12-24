--- Presets and the default layout (NUI-CONTRACT.md, section 5a). The server lays config.lua and the config channel
--- over the shipped presets (server/presets.lua) and sends the result; here it is only kept and handed to the UI.
--- Admin actions go to the server, which checks the rights again.

-- Last state from the server: { presets = { ... }, default = { ... } | false, admin = bool, store = 'channel'|'file' }
Hud.presets = { presets = {}, default = false, admin = false, store = 'file' }

local function forward()
    Hud.send({
        action = 'presets', presets = Hud.presets.presets, default = Hud.presets.default,
        admin = Hud.presets.admin, store = Hud.presets.store,
    })
end

Hud.onServer('te_hud:presets', function(state)
    if type(state) ~= 'table' then return end
    Hud.presets = {
        presets = type(state.presets) == 'table' and state.presets or {},
        default = type(state.default) == 'table' and state.default or false,
        admin = state.admin == true,
        store = state.store == 'channel' and 'channel' or 'file',
    }
    if Hud.ready then forward() end
end)

Hud.onServer('te_hud:presetResult', function(result)
    if type(result) ~= 'table' then return end
    Hud.send({
        action = 'presetResult', ok = result.ok == true, message = result.message, id = result.id,
        snippet = result.snippet,
    })
end)

-- The layout stays a JSON string of the UI; Lua only passes it on, the server decodes and checks it.
local function text(v)
    return type(v) == 'string' and v or nil
end

local function action(op)
    return function(body, cb)
        if type(body) ~= 'table' then return cb({ ok = false }) end
        local id = text(body.id)
        -- savePreset with an id changes that preset; without one it adds a new preset.
        local which = (op == 'save' and id) and 'update' or op
        TriggerServerEvent('te_hud:server:preset', which, {
            label = text(body.label), id = id, layout = text(body.layout), default = text(body.default),
        })
        cb({ ok = true })
    end
end

RegisterNUICallback('savePreset', action('save'))
RegisterNUICallback('renamePreset', action('update'))
RegisterNUICallback('setDefault', action('default'))
RegisterNUICallback('deletePreset', action('delete'))
RegisterNUICallback('resetPreset', action('reset'))

-- Rights can change while the player is online (an ACE granted or taken away); the server answers with its current
-- verdict, so the admin part appears or goes without a restart of te_hud.
function Hud.refreshPresets()
    TriggerServerEvent('te_hud:server:presets')
end

CreateThread(Hud.refreshPresets)
