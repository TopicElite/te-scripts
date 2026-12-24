local list = {
    { id = 'lifeinvader', replaces = 'lifeinvader', name = 'Life Invader', icon = 'li', tabletIcon = 'li', color = { '#e8414a', '#b81e25', '#ffffff' }, category = 'social', summary = TE.locale('app_summary_lifeinvader') },
    { id = 'instapic', replaces = 'instapic', name = 'Instapic', icon = 'ip', tabletIcon = 'camera', color = { '#f9a03f', '#d6249f', '#ffffff' }, category = 'social', summary = TE.locale('app_summary_instapic') },
    { id = 'pages', replaces = 'pages', name = 'YellowPages', icon = 'pages', tabletIcon = 'book', color = { '#ffd84a', '#f2b600', '#1b1b1b' }, category = 'city', summary = TE.locale('app_summary_pages') },
    { id = 'market', replaces = 'market', name = 'Marketplace', icon = 'market', tabletIcon = 'tag', color = { '#4f9bff', '#1668e3', '#ffffff' }, category = 'city', summary = TE.locale('app_summary_market') },
    { id = 'spark', replaces = 'spark', name = 'Spark', icon = 'spark', tabletIcon = 'heart', color = { '#ff7854', '#fd267a', '#ffffff' }, category = 'social', summary = TE.locale('app_summary_spark') },
    { id = 'trendy', replaces = 'trendy', name = 'Trendy', icon = 'play', tabletIcon = 'play', color = { '#25292e', '#000000', '#ff3b5c' }, category = 'social', summary = TE.locale('app_summary_trendy') },
    { id = 'darkchat', replaces = 'darkchat', name = 'DarkChat', icon = 'dark', tabletIcon = 'chat', color = { '#2b2f36', '#0d0f12', '#3ddc84' }, category = 'social', summary = TE.locale('app_summary_darkchat') },
    { id = 'notes', replaces = 'notes', name = TE.locale('app_name_notes'), icon = 'notes', tabletIcon = 'edit', color = { '#ffe27a', '#f5b700', '#3b2a00' }, category = 'tools', summary = TE.locale('app_summary_notes') },
    { id = 'garage', replaces = 'garage', name = 'Garage', icon = 'car', tabletIcon = 'car', color = { '#4aa8ff', '#14457d', '#ffffff' }, category = 'tools', summary = TE.locale('app_summary_garage') },
    { id = 'gallery', replaces = 'gallery', name = TE.locale('app_name_gallery'), icon = 'photos', tabletIcon = 'image', color = { '#ffd86b', '#ff7a59', '#ffffff' }, category = 'tools', summary = TE.locale('app_summary_gallery') },
}

for _, def in ipairs(list) do
    if Tablet.Apps[def.id] then Apps.Add(def, Tablet.Apps[def.id]) end
end
