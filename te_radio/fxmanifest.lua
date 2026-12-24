fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_radio'
author 'TopicElite'
version '0.1.0'
description 'te_radio - radio device with four channels, secured frequencies per faction and short-wave radio'

-- te_bridge: voice script (radio device of the area voice), character and job, inventory, messages,
-- dialogs. oxmysql: the radio profiles (name, saved frequencies, animation).
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/config.lua',
    'shared/rules.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/schema.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'config*.lua',
    'locales/*.json',
    'html/index.html',
    'html/style.css',
    'html/locales.js',
    'html/script.js',
    'html/assets/radio_case.png',
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*',
}
