fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_economy'
author 'TopicElite'
version '1.0.0'
description 'te_economy - price catalogue for all scripts, with money flow statistics'

-- te_bridge: settings (loadConfig), texts, commands, callbacks, UI theme, log, bookings of player money (area
-- banking). oxmysql: the tables.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

files {
    'config*.lua',
    'locales/*.json',
    'web/index.html',
    'web/menu-model.js',
    'web/app.js',
    'web/app.css',
    'web/te-ui/*.css',
    'web/te-ui/*.js',
    'web/te-ui/fonts/*.woff2',
}

ui_page 'web/index.html'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/config.lua',
}

client_scripts {
    'client/prices.lua',
    'client/menu.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/schema.lua',
    'server/keys.lua',
    'server/rules.lua',
    'server/catalog.lua',
    'server/write.lua',
    'server/admin.lua',
    'server/flow.lua',
    'server/cleanup.lua',
}
