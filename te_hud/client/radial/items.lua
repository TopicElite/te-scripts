--- Built-in entries of the radial menu (key and walking: Radial in config/config.default.lua). Code, not settings:
--- the actions are client functions. Leave out an entry with Radial.hidden in config/config.lua; add your own from
--- your resource with exports.te_hud:AddRadialItem(item) and take them away with RemoveRadialItem(id). They come
--- after the entries of this file.
---
--- An entry:
---   id          unique (other scripts replace or remove an entry by its id)
---   label       text in the field
---   description text on the card under the wheel
---   icon        name from web/src/hud/icons.jsx; Font Awesome names work as well ('fa-solid fa-gear') where
---               the icon exists
---   job         only for these jobs: 'police' or { 'police', 'ambulance' }
---   submenu     list of further entries
---   action      function() ... end
---   keepOpen    true: the menu stays open after the choice
---   slot        true: only a place for an entry with the same id that another script brings with
---               AddRadialItem; empty without it

local L = TE.locale

local function radioRunning()
    return GetResourceState('te_radio') == 'started'
end

Config.Radial.items = {
    -- Place for the entry of a police computer while on duty (AddRadialItem with id 'mdt').
    { id = 'mdt', slot = true },
    {
        id = 'hud',
        label = L('radial_hud'),
        description = L('radial_hud_text'),
        icon = 'desktop',
        submenu = {
            {
                id = 'hud_toggle',
                label = L('radial_hud_toggle'),
                description = L('radial_hud_toggle_text'),
                icon = 'eye',
                action = function() Hud.toggleManual() end,
            },
            {
                id = 'hud_cinema',
                label = L('radial_cinema'),
                description = L('radial_cinema_text'),
                icon = 'film',
                action = function() Hud.setCinema() end,
            },
            {
                id = 'hud_settings',
                label = L('radial_settings'),
                description = L('radial_settings_text'),
                icon = 'gear',
                action = function() Hud.openEdit() end,
            },
            {
                id = 'hud_streamer',
                label = L('radial_streamer'),
                description = L('radial_streamer_text'),
                icon = 'volume-xmark',
                -- one switch for everything, see client/modules/streamer.lua
                action = function() Hud.toggleStreamer() end,
            },
        },
    },
    {
        id = 'radio',
        label = L('radial_radio'),
        description = L('radial_radio_text'),
        icon = 'radio',
        action = function()
            if radioRunning() then TriggerEvent('te_radio:openSettings') end
        end,
    },
}

-- Radial.hidden: ids of entries the operator does not want (also inside submenus)
local hidden = {}
for _, id in ipairs(Config.Radial.hidden or {}) do hidden[tostring(id)] = true end

local function withoutHidden(list)
    local out = {}
    for _, item in ipairs(list) do
        if not hidden[tostring(item.id)] then
            if item.submenu then item.submenu = withoutHidden(item.submenu) end
            out[#out + 1] = item
        end
    end
    return out
end

Config.Radial.items = withoutHidden(Config.Radial.items)
