fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_coinshop'
author 'TopicElite'
version '1.0.0'
description 'te_coinshop - vehicles for coins, Tebex and voucher codes, test drives; catalogue from the TE Admin Panel or the config'

-- te_bridge: character, vehicles, garages, keys, fuel, messages, log. oxmysql: the shop tables.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/config.lua',
    'shared/locale.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    'server/bridge.lua',
    'server/db.lua',
    'server/seed.lua',
    'server/account.lua',
    'server/catalog.lua',
    'server/redeem.lua',
    'server/purchase.lua',
    'server/testdrive.lua',
    'server/live.lua',
    'server/main.lua',
    'server/tablet.lua',
}

client_scripts {
    'client/main.lua',
    'client/testdrive.lua',
}

ui_page 'web/index.html'

files {
    'config*.lua',
    'web/index.html',
    'web/locales.js',
    'web/shop-model.js',
    'web/app.js',
    'web/app.css',
    -- An own logo (brand.logo) goes here as its own line, e.g. 'web/assets/logo.png' (none ships).
    -- TE UI 5, synced from te_bridge/ui by scripts/sync-te-ui.sh
    'web/te-ui/*.css',
    'web/te-ui/*.js',
    'web/te-ui/fonts/*.woff2',
}
