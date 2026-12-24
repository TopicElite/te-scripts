fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_arena'
author 'TopicElite'
description 'te_arena - paintball lobbies, teams, rounds and stats for the map te_paintball_arena'
version '1.0.0'

-- te_bridge: character, messages, interaction (target), HUD, needs, inventory lock, invincibility, team
-- radio (voice) and anti-cheat grace. oxmysql: statistics.
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

shared_scripts {
    -- te_bridge helpers: TE.callback, TE.locale (locales/<lang>.json), TE.requestModel …
    '@te_bridge/imports/lib.lua',
    -- Settings from config.default.lua and the operator's config.lua (te_bridge loadConfig)
    'shared/config.lua',
}

client_scripts {
    'client/main.lua',
    'client/match.lua',
    'client/board.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    '@te_bridge/imports/schema.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'config*.lua',
    'locales/*.json',
    'html/index.html',
    'html/board.html',
    'html/assets/css/*.css',
    'html/assets/js/*.js',
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*.woff2',
    'html/js/*.js',
    'meta/weapons.meta',
    'meta/weaponanimations.meta',
    'meta/weaponarchetypes.meta',
}

data_file 'DLC_ITYP_REQUEST' 'stream/te_arena_props.ytyp'
data_file 'WEAPON_METADATA_FILE' 'meta/weaponarchetypes.meta'
data_file 'WEAPON_ANIMATIONS_FILE' 'meta/weaponanimations.meta'
data_file 'WEAPONINFO_FILE' 'meta/weapons.meta'
