fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_crafting'
author 'TopicElite'
version '0.1.0'
description 'te_crafting - workbenches, recipes and a persistent crafting queue; framework through te_bridge'

ui_page 'web/index.html'

files {
    'config/config*.lua',
    'config/catalog.example.lua',
    'locales/*.json',
    'web/index.html',
    'web/*.js',
    'web/*.css',
    'web/te-ui/*.css',
    'web/te-ui/*.js',
    'web/te-ui/fonts/*.woff2',
}

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/config.lua',
    'shared/rules.lua',
}

client_scripts {
    '@te_bridge/imports/ground.lua',
    'client/nui.lua',
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    'server/log.lua',
    'server/store.lua',
    'server/access.lua',
    'server/catalog.lua',
    'server/queue.lua',
    'server/main.lua',
    'server/admin.lua',
}

-- te_bridge: framework, jobs and multijobs, inventory, target, messages, HUD display, log, config channel.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'
