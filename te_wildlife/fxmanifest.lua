fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_wildlife'
author 'TopicElite'
version '1.0.0'
description 'te_wildlife - wild animals, hunting, game dealer, rangers and species protection'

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
    'data/weapon_musket.meta',
}

-- Musket only for hunting: no damage to vehicles and players (values in the file).
data_file 'WEAPONINFO_FILE_PATCH' 'data/weapon_musket.meta'

shared_scripts {
    -- te_bridge helpers: TE.callback, TE.locale (locales/<lang>.json), TE.requestModel …
    '@te_bridge/imports/lib.lua',
    -- Settings from config.default.lua and the operator's config.lua (te_bridge loadConfig)
    'shared/config.lua',
    'shared/geometry.lua',
    'shared/zones.lua',
}

-- client/core first, then the topic folders:
--   world    steer animals, find spawn spots, hunting areas on the map
--   hunting  gut, inspect, remove carcasses
--   ranger   alerts, ranger station
--   shop     game dealer and fence
client_scripts {
    'client/core/framework.lua',
    'client/core/nui.lua',

    'client/world/brain.lua',
    'client/world/spawn.lua',
    'client/world/map.lua',

    'client/hunting/carcass.lua',

    'client/ranger/alerts.lua',
    'client/ranger/station.lua',

    'client/shop/shop.lua',
    'client/shop/fence.lua',
}

server_scripts {
    'server/core/log.lua',
    'server/core/framework.lua',
    'server/core/inventory.lua',
    'server/core/security.lua',

    'server/ranger/licenses.lua',
    'server/ranger/protection.lua',
    'server/ranger/alerts.lua',

    'server/world/animals.lua',
    'server/world/deaths.lua',
    'server/world/spawner.lua',

    'server/hunting/carcass.lua',
    'server/hunting/weapon.lua',

    'server/ranger/station.lua',
    'server/shop/shop.lua',
    'server/shop/fence.lua',

    'server/admin.lua',
    'server/exports.lua',
}

-- te_bridge: framework, duty, money, inventory, target, messages, progress bars, licenses, dispatch, log.
dependencies {
    'te_bridge',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'
