fx_version 'cerulean'
game 'gta5'
lua54 'yes'

author 'TopicElite'
name 'te_garage'
description 'te_garage - garages, impound, keys and garage halls; framework through te_bridge'
version '1.0.0'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    -- first: the table Config everything else reads (config/config.default.lua + config/config.lua)
    'shared/config.lua',
    -- Config.Garages: config/garages.lua (panel or operator) or the shipped config/garages.default.lua,
    -- then config/garages.local.lua when there is one
    'shared/garages.lua',
    'shared/garagedef.lua',
    'shared/keys.lua',
    'shared/permissions.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    -- VehicleDb: names of the vehicle table of the framework (ESX/QBCore/Qbox) for our own SQL.
    '@te_bridge/imports/vehicledb.lua',
    -- VehicleLook: the colours the game would roll anew for a vehicle whose props leave them out.
    '@te_bridge/imports/vehiclelook.lua',
    -- Before anything else: from here on every module can use Garage.Logger.
    'server/log.lua',
    -- Old garage ids of the example garages, moved by server/schema.lua.
    'server/legacy_ids.lua',
    -- First: creates missing tables/columns before anything accesses them.
    'server/schema.lua',
    'server/home.lua',
    'server/utils.lua',
    'server/checks.lua',
    'server/spawn.lua',
    'server/main.lua',
    'server/impound.lua',
    'server/fleet.lua',
    'server/vehicledata.lua',
    'server/keys.lua',
    'server/hall.lua',
    -- Last: the exports for other resources (e.g. te_housing).
    'server/api.lua',
    -- Console warning for other garage and key scripts.
    'server/foreign.lua',
}

client_scripts {
    -- TE.ground: puts the garage NPCs on the floor.
    '@te_bridge/imports/ground.lua',
    'client/utils.lua',
    'client/main.lua',
    'client/peds.lua',
    'client/spawn.lua',
    'client/keys.lua',
    'client/impound.lua',
    'client/preview.lua',
    'client/nui.lua',
    'client/hall.lua',
    'client/hall_tool.lua',
    -- Last: the exports for other resources (e.g. te_housing).
    'client/api.lua',
}

-- Production UI (built from web/, ends up in html/). For live reload
-- during UI development point to the Vite dev server instead:
--   ui_page 'http://localhost:5173/'
-- and comment out the files block below.
ui_page 'html/index.html'

files {
    -- Settings, read through te_bridge (loadConfig) on both sides.
    'config/config*.lua',
    -- garages.lua, garages.default.lua and garages.local.lua, read on both sides by shared/garages.lua
    'config/garages*.lua',
    -- Texts for the game and the UI (Config.Locale), read by TE.locale.
    'locales/*.json',
    'html/index.html',
    'html/assets/*.js',
    'html/assets/*.css',
    -- TE UI 5 (copy of te_bridge/ui): styles, helpers, bundled fonts
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*.woff2',
}

-- te_bridge: framework, inventory, keys, fuel, target, text hints, skill check, vehicle properties,
-- business accounts, log. The vehicle table is the one of the framework (ESX owned_vehicles,
-- QBCore/Qbox player_vehicles), named by te_bridge (imports/vehicledb.lua), see README.md.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'
-- files a one-click update in the panel never overwrites: the garages the panel generates (docs/bridge-api.md#update-keep)
te_update_keep { 'config/garages.lua' }
