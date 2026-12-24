fx_version 'cerulean'
games { 'gta5' }
lua54 'yes'

name 'te_transport'
author 'TopicElite'
description 'te_transport - cash transport for a security company: route planner, stations, delivery, robbery'
version '1.0.0'

-- te_bridge: framework, items and money, business account (society), keys, target, progress bar,
-- police alert (dispatch), log.
dependencies {
    'te_bridge',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

ui_page 'html/index.html'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    -- Settings: config.default.lua + the operator's config.lua (te_bridge loadConfig).
    'shared/config.lua',
    -- own ped or te_banking's teller at each delivery point (pure decision)
    'shared/peds.lua',
    -- where every case is, and which option the van offers whom (pure rules)
    'shared/cases.lua',
}

client_scripts {
    '@te_bridge/imports/ground.lua',
    -- first: the other files add their options to the van (AddVehicleOptions)
    'client/vehicle.lua',
    'client/main.lua',
    'client/stations.lua',
    'client/robbery.lua',
    'client/nui.lua',
}

server_scripts {
    'server/charges.lua',
    'server/main.lua',
    'server/robbery.lua',
}

files {
    'config*.lua',
    'locales/*.json',
    'html/index.html',
    'html/style.css',
    'html/script.js',
    -- TE UI 5, copied from te_bridge/ui by scripts/sync-te-ui.sh
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*.woff2',
    -- An own map image of the operator (Config.Map.image) goes here as its own line, e.g. 'html/assets/map.png'.
    -- No glob: none ships, and FXServer warns about a pattern without a match.
}
