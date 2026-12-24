fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_creatorcode'
-- Written by mrenvi and TopicElite.
author 'mrenvi, TopicElite'
version '1.0.0'
description 'te_creatorcode - creator codes for new players, managed in the TE Admin Panel'

-- te_bridge: character, money, items, vehicles, messages, play time, immigration. oxmysql: the tables.
-- Optional: te_economy (money per tier), te_coinshop (coin rewards).
dependencies {
    'te_bridge',
    'oxmysql',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

files {
    'config*.lua',
}

shared_scripts {
    -- te_bridge helpers: TE.command (command names per language)
    '@te_bridge/imports/lib.lua',
    'shared/config.lua',
    'shared/locale.lua',
}

client_scripts {
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/schema.lua',
    'server/main.lua',
    'server/codes.lua',
}
