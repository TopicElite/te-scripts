fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_apps'
author 'TopicElite'
description 'te_apps - apps for te_phone and te_tablet (social networks, mail, notes, gallery, garage, services); framework through te_bridge'
version '1.0.0'

-- te_bridge: character, items (the devices), vehicles, duty and jobs. oxmysql: the te_apps_* tables, created
-- on start; reads te_phone_* (photos, contacts, devices) of te_phone.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

ui_page 'web/kit/blank.html'

files {
    'config*.lua',
    'locales/*.json',
    'web/te-ui/*',
    'web/te-ui/fonts/*',
    'web/kit/*',
    'web/kit/css/*',
    'web/apps/**/*',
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
    -- first: creates the tables, the other files wait for it (Schema.Wait)
    'server/schema.lua',
    'server/main.lua',
    'server/sessions.lua',
    'server/tablet.lua',
    'server/social.lua',
    'server/tabletapps/*.lua',
    'server/apps/*.lua',
    'server/tabletapps_register.lua',
}
