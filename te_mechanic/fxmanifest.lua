fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_mechanic'
description 'te_mechanic - workshop system'
author 'TopicElite'
version '1.0.0'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/te.lua',

    'locales/de.lua',
    'locales/en.lua',

    -- the table Config everything else reads (config/config.default.lua + config/config.lua)
    'shared/config.lua',

    'shared/safe.lua',
    'shared/const.lua',
    'shared/locale.lua',
    'shared/classes.lua',
    'shared/liftkinds.lua',
    'shared/permissions.lua',
    'shared/pricing.lua',
    'shared/tuning.lua',
    'shared/variant.lua',
    'shared/installation.lua',
    'shared/order.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/vehicledb.lua',
    '@te_bridge/imports/schema.lua',

    'server/core/log.lua',
    'server/core/schema.lua',
    'server/core/db.lua',
    'server/core/economy.lua',

    'server/bridge/garage.lua',
    'server/bridge/tuner.lua',
    'server/bridge/banking.lua',
    'server/bridge/inventory.lua',

    'server/order/repository.lua',
    'server/order/steps.lua',
    'server/order/lifecycle.lua',
    'server/order/api.lua',

    'server/catalog/availability.lua',
    'server/catalog/drafts.lua',
    'server/catalog/api.lua',

    'server/storage/stash.lua',
    'server/storage/restock.lua',

    'server/vehicle/valuation.lua',
    'server/vehicle/wear.lua',
    'server/vehicle/protection.lua',
    'server/vehicle/tuning.lua',
    'server/vehicle/inspection.lua',
    'server/vehicle/persistence.lua',
    'server/vehicle/lifecycle.lua',
    'server/order/installation.lua',

    'server/workshop/billing.lua',
    'server/workshop/custody.lua',
    'server/workshop/keys.lua',
    'server/workshop/colleagues.lua',
    'server/workshop/stations.lua',
    'server/workshop/carts.lua',
    'server/workshop/estimate.lua',
    'server/workshop/api.lua',

    'server/modules/bridged.lua',
    'server/modules/repair.lua',
    'server/modules/towing.lua',
    'server/modules/fallback.lua',
    'server/modules/illegal.lua',
    'server/modules/scrap.lua',
    'server/modules/items.lua',

    'server/core/maintenance.lua',
    'server/core/bootstrap.lua',
    'server/core/foreign.lua',
}

client_scripts {
    -- TE.ground: the floor under a station point (client/stations/ground.lua)
    '@te_bridge/imports/ground.lua',
    'client/core/log.lua',
    'client/core/notify.lua',
    'client/core/network.lua',
    -- every window sends and takes the focus through it
    'client/ui/page.lua',

    'client/bridge/garage.lua',
    'client/bridge/target.lua',
    'client/bridge/services.lua',
    'client/bridge/inventory.lua',

    'client/camera/orbit.lua',

    -- before every station: they wait for its measured floor
    'client/stations/ground.lua',
    'client/stations/lift.lua',
    'client/stations/paintbooth.lua',
    'client/stations/dyno.lua',
    'client/stations/decor.lua',
    'client/stations/targets.lua',

    'client/work/hud.lua',
    'client/work/progress.lua',
    'client/work/carry.lua',
    'client/work/workspot.lua',
    'client/work/wheels.lua',
    'client/work/station.lua',
    'client/work/polish.lua',
    'client/work/paperwork.lua',
    'client/work/towing.lua',
    'client/work/custody.lua',
    'client/work/cleaning.lua',
    'client/work/steps.lua',
    'client/work/diagnosis.lua',
    'client/work/watchdog.lua',

    'client/vehicle/mileage.lua',
    'client/vehicle/protection.lua',
    'client/vehicle/tuning.lua',
    'client/vehicle/carmenu.lua',
    'client/vehicle/editor.lua',
    'client/vehicle/effects.lua',
    'client/vehicle/damage.lua',
    'client/vehicle/handling.lua',
    'client/vehicle/condition.lua',
    'client/vehicle/deformation.lua',
    'client/vehicle/repairs.lua',
    'client/vehicle/selfrepair.lua',
    'client/vehicle/variants.lua',
    'client/vehicle/install.lua',
    'client/vehicle/network_install.lua',
    'client/vehicle/preview.lua',
    'client/vehicle/persistence.lua',
    'client/vehicle/lifecycle.lua',

    'client/police/inspection.lua',

    -- Calibrate props and the spray jet in game without a restart for every
    -- attempt. The file bails out by itself with 'Config.Debug = false'.
    'client/debug/grip.lua',


    -- 'Dialog.ask' is used from billing.lua, paperwork.lua and selfrepair.lua -
    -- always inside a function body, never at load. The order here is
    -- therefore free; the file sits with the other interfaces.
    'client/ui/dialog.lua',
    'client/ui/nui.lua',
    'client/ui/tablet.lua',
    'client/ui/catalog.lua',
    'client/ui/billing.lua',

    'client/core/bootstrap.lua',
}

-- Workshop props from our mapper. The .ytyp has to be declared: without it the
-- models exist in the stream folder but are not spawnable archetypes, and
-- CreateObject silently gets nothing.
data_file 'DLC_ITYP_REQUEST' 'stream/ina_workshop_props.ytyp'

-- The INA mechanic pack: lifts, dyno, workshop carts, compressor
-- (ina_mechanic_props), the 46 parts and tools (ina_mechanic_parts) and the
-- heavy-duty lift (ina_hdlift). The press and the scrap bales from the same
-- pack belong to a scrapyard and are deliberately NOT here. If
-- 'ina_mechanic_pack' still runs, it streams the same models a second time -
-- switch it off then.
data_file 'DLC_ITYP_REQUEST' 'stream/ina_mechanic_props.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/ina_mechanic_parts.ytyp'
data_file 'DLC_ITYP_REQUEST' 'stream/ina_hdlift.ytyp'
-- The compact orange truck lift (ina_lkwlift_base + ina_lkwlift_platform,
-- kind 'lkwlift_orange' in shared/liftkinds.lua).
data_file 'DLC_ITYP_REQUEST' 'stream/ina_lkwlift.ytyp'
-- The orange car and truck lifts (ina_mech_or_* / ina_hdlift_or_*, kinds
-- *_orange in shared/liftkinds.lua).
data_file 'DLC_ITYP_REQUEST' 'stream/ina_mech_orange.ytyp'

-- The chameleon paints.
--
-- They are NOT a script matter but game data: 'carcols_gen9.meta' defines the
-- 16 colours (internally 161 to 176, in game from build 2699 shifted by 62 to
-- 223 to 238), 'carmodcols_gen9.meta' gives them the chameleon id, and
-- 'vehicle_paint_ramps.ytd' supplies the colour ramps as a texture. Without
-- these files the game does not know the indices - and it draws an undefined
-- colour index BLACK.
--
-- Other tuning scripts (e.g. 'rcore_tuning') ship them too; te_mechanic does
-- not run next to them (server/core/bootstrap.lua refuses to start), so it
-- brings the files itself - otherwise vehicles that saved a chameleon paint
-- would come out of the garage black.
--
-- The long name is not a typo but the real identifier CitizenFX assigns to
-- CARMODCOLS.
data_file 'CARCOLS_GEN9_FILE' 'data/carcols_gen9.meta'
data_file 'CARMODCOLS_GEN9_FILE' 'data/carmodcols_gen9.meta'
data_file 'FIVEM_LOVES_YOU_447B37BE29496FA0' 'data/carmodcols.ymt'

ui_page 'html/index.html'

-- locales/*.json are bundled into the UI at build time by Vite, so they do not
-- belong here. Changing a UI text means running "npm run build" again.
files {
    -- Settings, read through te_bridge (loadConfig) on both sides.
    'config/config*.lua',

    'html/index.html',
    'html/assets/*.js',
    'html/assets/*.css',

    -- TE UI 5 (copy of te_bridge/ui) with its fonts. Without the woff2 line CEF
    -- does not load them and everything falls back to 'system-ui' - without an
    -- error, it just looks wrong.
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*.woff2',

    -- The chameleon paints. See the block at data_file.
    'data/carcols_gen9.meta',
    'data/carmodcols_gen9.meta',
    'data/carmodcols.ymt',
    'stream/vehicle_paint_ramps.ytd',
}

-- te_bridge: framework, inventory (stashes need an inventory that has them), target, menus, text hints,
-- vehicle properties, usable items, business accounts, log; the vehicle table of the framework through
-- @te_bridge/imports/vehicledb.lua (ESX owned_vehicles, QBCore/Qbox player_vehicles).
-- te_garage: the workshop garage (vehicles in custody), keys and owner lookups of every order.
dependencies {
    'te_bridge',
    'te_garage',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'
