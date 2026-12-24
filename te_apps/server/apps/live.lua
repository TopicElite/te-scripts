local SESSION_APP = { email = 'mail' }

exports('ActiveAccount', function(src, app)
    local xPlayer = TE.getPlayer(src)
    if not xPlayer or type(app) ~= 'string' then return nil end
    local active = Sessions.Active(xPlayer.identifier, SESSION_APP[app] or app)
    return type(active) == 'string' and active ~= '' and active or nil
end)

if Tablet.Apps.instapic then
    Tablet.Apps.instapic.live = function()
        local ok, list = Optional('te_phone', 'LiveList')
        -- an older te_phone has no such export, there the button stays
        local known, can = Optional('te_phone', 'LiveAvailable')
        return { ok = true, data = ok and type(list) == 'table' and list or {}, off = known and can == false }
    end
end
