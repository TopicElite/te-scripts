Tablet = { Apps = {} }

function Tablet.PhoneNumber(identifier)
    local ok, number = Optional('te_phone', 'GetNumber', identifier)
    return ok and number or nil
end

function Tablet.Moderator(src, app)
    return TE.aceAllowed(src, 'te_apps.moderate.' .. app)
end

function Tablet.ModLog(src, xPlayer, app, what, id)
    print(('[te_apps] Moderation %s: %s (%s, ID %s) deletes %s %s'):format(app, xPlayer.getName(), xPlayer.identifier, src, what, tostring(id)))
end

local MODERATED = { 'lifeinvader', 'instapic', 'pages', 'market' }

Apps.handlers.kit = {
    boot = function(src, xPlayer)
        local mod = {}
        for _, app in ipairs(MODERATED) do
            if Tablet.Moderator(src, app) then mod[app] = true end
        end
        return { ok = true, key = tostring(GetHashKey(xPlayer.identifier)), name = xPlayer.getName(), photoHosts = Config.PhotoHosts, mod = mod }
    end,
}
