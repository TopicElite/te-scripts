fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_humanelabs'
author 'TopicElite'
version '0.1.0'
description 'te_humanelabs - heist on the Humane Labs research lab: access, alarm level, loot, sample case'

ui_page 'html/index.html'

files {
    'config*.lua',
    'locales/*.json',
    'html/index.html',
    'html/assets/css/*.css',
    'html/assets/js/*.js',
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*.woff2',
    'html/js/*.js',
    'html/js/views/*.js',
}

shared_scripts {
    -- te_bridge helpers: TE.callback, TE.locale (locales/<lang>.json), TE.requestModel …
    '@te_bridge/imports/lib.lua',
    -- Settings from config.default.lua and the operator's config.lua (te_bridge loadConfig)
    'shared/config.lua',
}

-- client/core first, then the heist in its order:
--   contract  contact and buyer
--   lab       doors, site, status display
--   entry     keycard, ventilation shaft, roller door
--   loot      crates, lockers, trunk, cold room
--   security  cameras, guards, alarm
client_scripts {
    'client/core/framework.lua',
    'client/core/nui.lua',
    'client/core/games.lua',     -- minigames through te_bridge (area minigame)

    'client/contract.lua',
    'client/lab.lua',
    'client/entry.lua',
    'client/loot.lua',
    'client/security.lua',
    'client/admin.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',

    'server/core/log.lua',
    'server/core/framework.lua',
    'server/core/security.lua',
    'server/core/games.lua',
    'server/core/inventory.lua',
    'server/core/audit.lua',

    'server/heist.lua',
    'server/alarm.lua',
    'server/contract.lua',
    'server/entry.lua',
    'server/loot.lua',
    'server/security.lua',
    'server/admin.lua',
}

-- te_bridge: framework, inventory, target, messages, progress bars, minigames, dispatch, duty, log.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'
