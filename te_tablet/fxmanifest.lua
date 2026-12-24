fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_tablet'
author 'TopicElite'
description 'te_tablet - tablet with home screen, app store and apps of other resources (te_apps); framework through te_bridge'
version '1.0.0'

-- te_bridge: character, items (the tablet), jobs. oxmysql: the te_tablet_* tables, created on start.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

ui_page 'web/index.html'

files {
    'config*.lua',
    'web/*.html',
    'web/css/*.css',
    'web/js/*.js',
    'web/te-ui/*',
    'web/te-ui/fonts/*',
    'locales/*.json',
}

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    'server/main.lua',
    'server/sessions.lua',
    'server/social.lua',
    'server/apps/*.lua',
}
