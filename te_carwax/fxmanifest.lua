fx_version 'cerulean'
games { 'gta5' }
lua54 'yes'

name 'te_carwax'
author 'TopicElite'
description 'te_carwax - car wax and paint sealant applied by workshop jobs'
version '0.1.0'

-- te_bridge: framework, inventory, target, menu, progress bar and text hints.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    -- Settings: config.default.lua + the operator's config.lua (te_bridge loadConfig).
    'shared/config.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    'server/main.lua',
}

files {
    'config*.lua',
    'locales/*.json',
}
