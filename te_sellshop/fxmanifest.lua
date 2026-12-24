fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_sellshop'
author 'TopicElite'
version '1.0.0'
description 'te_sellshop - merchants that buy items from players, framework-neutral through te_bridge'

-- te_bridge: character, job, inventory, money, target, progress, notify, log, item prices. oxmysql: limits, sales,
-- owed payouts.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource needs (te_bridge checks it at the start, docs/bridge-api.md#versions);
-- newer parts (price area, UI theme, config channel) are used only where the running te_bridge has them
te_bridge_min '1.2.0'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/rules.lua',
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    'server/store.lua',
    'server/source.lua',
    'server/main.lua',
}

client_scripts {
    '@te_bridge/imports/ground.lua',
    'client/main.lua',
}

ui_page 'web/index.html'

files {
    'config/*.lua',
    'locales/*.json',
    'web/index.html',
    'web/app.js',
    'web/app.css',
    'web/te-ui/*.css',
    'web/te-ui/*.js',
    'web/te-ui/fonts/*.woff2',
}
