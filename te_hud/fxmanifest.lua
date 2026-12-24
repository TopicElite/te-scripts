fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'te_hud'
description 'te_hud - HUD with status, vehicle and voice displays, messages, dialogs, radial menu and minigames'
author 'TopicElite'
version '1.0.0'

-- te_bridge: character, job, money, needs, voice; te_hud is the provider of its areas hud, notify, announce,
-- textui, progress, input, skillcheck, menu and minigame.
dependencies {
    'te_bridge',
}
-- oldest te_bridge with every export this resource uses (te_bridge checks it at the start, docs/bridge-api.md#versions)
te_bridge_min '1.2.0'

-- The chat (Config.Chat) answers to the events of the cfx resource 'chat', but te_hud does not claim its name: with
-- the chat switched off, a provide here would satisfy "dependency 'chat'" of other resources with nothing behind it.
-- Running te_hud's chat without the cfx chat AND a resource that declares "dependency 'chat'"? Remove the line from
-- that resource, or uncomment the next line (README.md, section Chat).
-- provide 'chat'

shared_scripts {
    '@te_bridge/imports/lib.lua',
    'shared/datetime.lua',
    'shared/config.lua',
}

client_scripts {
    'client/core/state.lua',
    'client/core/settings.lua',
    'client/core/nui.lua',
    'client/core/presets.lua',
    'client/modules/*.lua',
    'client/surfaces/surfaces.lua',
    'client/surfaces/dialogs.lua',
    -- items.lua first: the built-in entries radial.lua shows
    'client/radial/items.lua',
    'client/radial/radial.lua',
    'client/games/*.lua',
    'client/chat/chat.lua',
    -- last: starts the HUD once every module is registered
    'client/core/exports.lua',
}

server_scripts {
    'server/*.lua',
}

ui_page 'html/index.html'

files {
    'config/config*.lua',
    'locales/*.json',
    'html/index.html',
    'html/assets/*.js',
    'html/assets/*.css',
    'html/assets/*.woff2',
    -- TE UI 5 (copy of te_bridge/ui) with its fonts
    'html/te-ui/*.css',
    'html/te-ui/*.js',
    'html/te-ui/fonts/*.woff2',
}
