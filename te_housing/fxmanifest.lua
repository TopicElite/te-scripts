fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_housing'
author 'TopicElite'
version '1.0.0'
description 'te_housing - houses, rent, stashes, furnishing, upkeep, burglaries and a real estate office'

ui_page 'html/dist/index.html'

shared_scripts {
    '@te_bridge/imports/lib.lua',

    -- first: the table Config everything else reads (config/config.default.lua + config/config.lua)
    'shared/config.lua',
    'shared/util.lua',
    'shared/lang.lua',
    'shared/geometry.lua',
    'shared/economy.lua',
}

files {
    'config/config*.lua',
    'locales/*.json',
    'html/dist/index.html',
    'html/dist/**/*',
}

-- client/core first: framework access, markers, menu, input and the games everything else runs against. Then the
-- topic folders:
--   house      entering, markers in the house, stash, bell, mail, residents
--   upkeep     upkeep of the house
--   furniture  furnishing, build mode, surveillance camera
--   robbery    burglary
--   agency     agents: contracts, creator, plot, points, tools
client_scripts {
    'client/core/framework.lua',
    'client/core/economy.lua',
    'client/core/world.lua',
    'client/core/page.lua',
    'client/core/menu.lua',
    'client/core/games.lua',
    'client/core/main.lua',
    'client/core/weather.lua',
    'client/core/input.lua',
    'client/core/nui.lua',
    'client/core/nui_locale.lua',

    'client/house/house.lua',

    'client/agency/plot.lua',

    'client/furniture/props.lua',
    'client/furniture/builder.lua',

    'client/house/spots.lua',

    'client/furniture/camera.lua',

    'client/upkeep/upkeep.lua',

    'client/house/warehouse.lua',
    'client/house/settings.lua',
    'client/house/posts.lua',
    'client/house/bell.lua',
    'client/house/management.lua',
    'client/house/address.lua',

    'client/agency/agent.lua',

    'client/robbery/robbery.lua',

    'client/agency/creator.lua',
    'client/agency/points.lua',
    -- last: the tools use what the files above offer
    'client/agency/tools.lua',
}

-- server/core first, then house/houses.lua: it holds the table Housing everything else runs against. The topic
-- folders are named as on the client.
server_scripts {
    '@oxmysql/lib/MySQL.lua',

    'server/core/log.lua',
    'server/core/db.lua',
    'server/core/framework.lua',
    'server/core/names.lua',
    'server/core/economy.lua',
    'server/core/security.lua',
    'server/core/audit.lua',
    'server/core/games.lua',

    'server/house/houses.lua',
    'server/agency/shells.lua',
    -- right after it, so Housing.Log exists for every further file
    'server/house/log.lua',

    'server/upkeep/upkeep.lua',

    'server/agency/plot.lua',

    'server/furniture/props.lua',

    'server/house/spots.lua',

    'server/furniture/camera.lua',

    'server/core/money.lua',

    'server/house/main.lua',
    'server/house/address.lua',

    'server/agency/admin.lua',
    'server/agency/creator.lua',

    'server/house/bell.lua',
    'server/house/posts.lua',
    'server/house/settings.lua',
    -- what the stash of a burglary holds, read by warehouse.lua and robbery.lua
    'server/robbery/loot.lua',
    'server/house/warehouse.lua',

    'server/robbery/robbery.lua',

    'server/agency/agent.lua',

    -- house garages with te_garage
    'server/house/garage.lua',
}

-- te_bridge: framework, inventory, target, messages, dialogs, minigames, dispatch, duty, log, business accounts.
-- te_garage (house garages) and te_economy (prices) are used when they run.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'
