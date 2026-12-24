fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_carsteal'
author 'TopicElite'
version '1.0.0'
description 'te_carsteal - car theft to order at a broker: offers, hints, tracker, inspection'

ui_page 'html/index.html'

files {
    'config/config*.lua',
    'locales/*.json',
    'html/index.html',
    'html/assets/css/*.css',
    'html/assets/js/*.js',
    -- TE UI 5 (copy of te_bridge/ui) with its fonts
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*.woff2',
    'html/js/*.js',
    'html/js/views/*.js',
}

shared_scripts {
    '@te_bridge/imports/lib.lua',

    -- Settings (config/config.default.lua + the operator's config/config.lua) and texts.
    'shared/config.lua',
    'shared/orders.lua',
}

-- client/core first, then the course of an order in its order:
--   broker   broker and order book
--   hunt     hints, order card, preparing the vehicle
--   tracker  removing the tracker, trackings for the police
--   yard     yard and inspection
client_scripts {
    'client/core/framework.lua',
    'client/core/nui.lua',
    'client/core/games.lua',     -- minigames through te_bridge (area `minigame`)

    'client/broker.lua',
    'client/hunt.lua',
    'client/tracker.lua',
    'client/yard.lua',
    'client/admin.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',

    'server/core/log.lua',
    'server/core/framework.lua',
    'server/core/security.lua',
    'server/core/games.lua',
    'server/core/report.lua',

    'server/reputation.lua',
    'server/offers.lua',
    'server/orders.lua',
    'server/tracker.lua',
    'server/yard.lua',
    'server/broker.lua',
    'server/admin.lua',
}

-- te_bridge: framework, money, police on duty, alert, target, minigame, log. te_garage is used when it
-- runs (locking the order vehicle, keys), not required.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'
