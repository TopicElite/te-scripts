fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_banking'
author 'TopicElite'
version '1.0.0'
description 'te_banking - personal, shared and business accounts, transfers, invoices, standing orders, ATMs'

-- te_bridge: character, money, jobs, target, notify, inventory (bank card), log; provider of its areas banking,
-- society and billing. oxmysql: the bank tables.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/logic.lua',
    'shared/config.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    'server/core.lua',
    'server/settings.lua',
    'server/schema.lua',
    'server/accounts.lua',
    'server/score.lua',
    'server/ledger.lua',
    'server/actions.lua',
    'server/invoices.lua',
    'server/orders.lua',
    'server/garnish.lua',
    'server/api.lua',
    'server/main.lua',
    'server/conflicts.lua',
}

client_scripts {
    '@te_bridge/imports/ground.lua',
    'client/window.lua',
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
