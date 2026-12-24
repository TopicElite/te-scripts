-- Tells the interface which language to show: the page asks once it is loaded
-- (html/public/js/te-i18n.js). Unknown codes fall back to English there.
RegisterNUICallback('housing/getLanguage', function(_, cb)
    cb(type(Config.Locale) == 'string' and Config.Locale or 'en')
end)

-- The look of the interface (accent, font, corners, motion, number format) comes from te_bridge: the page asks once
-- it is loaded, later changes are pushed as they happen.
RegisterNUICallback('housing/getTheme', function(_, cb)
    cb(TE.uiTheme())
end)

TE.onUiTheme(function()
    TE.sendUiTheme()
end)
