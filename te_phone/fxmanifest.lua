fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_phone'
author 'TopicElite'
description 'te_phone - smartphone: calls, messages, camera, apps of other resources (te_apps); framework through te_bridge'
version '1.0.0'

-- te_bridge: character and job, money, inventory (the phone item), target (phone booths), voice (calls),
-- screenshot (camera), notifications. oxmysql: the te_phone_* tables, created on start.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

ui_page 'web/index.html'

files {
    'config*.lua',
    'locales/*.json',
    'web/index.html',
    'web/css/*.css',
    'web/js/*.js',
    -- shared TE UI 5 (tokens, fonts, theme helper), a copy of te_bridge/ui made by scripts/sync-te-ui.sh
    'web/te-ui/*.css',
    'web/te-ui/*.js',
    'web/te-ui/fonts/*.woff2',
    -- a map picture of your own: 'web/img/<file>' (see map in config.default.lua)
}

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/config.lua',
    'shared/signal.lua',
}

client_scripts {
    'client/main.lua',
    'client/calls.lua',
    'client/camera.lua',
    'client/light.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    -- First: creates the tables, the other files wait for it (DB.Wait).
    'server/db.lua',
    'server/item.lua',
    'server/devices.lua',
    'server/voice.lua',
    'server/contacts.lua',
    'server/calls.lua',
    'server/messages.lua',
    'server/apprules.lua',
    'server/apps.lua',
    'server/services.lua',
    'server/media.lua',
    'server/near.lua',
    'server/liverules.lua',
    'server/live.lua',
    'server/main.lua',
    -- orders from the admin panel (te_phone_actions)
    'server/panel.lua',
    -- console command te_phone_import (take over lb-phone data)
    'server/import.lua',
}
