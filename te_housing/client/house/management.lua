-- Residents list and log of the house UI.

RegisterNUICallback('housing/getMemberData', function(data, cb)
    if not data or not data.house_id then return cb(false) end

    CreateThread(function()
        local members = TE.callback.await('key:list', data.house_id)

        if not members or not members.success then
            Notify({
                description = members and members.message or Lang.keys.no_management,
                type = 'error',
            })
            return cb(false)
        end

        cb(members.list)
    end)
end)

-- The server reports a refusal itself. If no answer comes at all, it was a timeout or an error in the query,
-- then the client says so.
RegisterNUICallback('housing/getLog', function(data, cb)
    if not data or not data.house_id then return cb({ ok = false }) end

    CreateThread(function()
        local log = TE.callback.await('log:list', data.house_id)

        if not log then
            Notify({ description = Lang.log.no_data, type = 'error' })
            return cb({ ok = false })
        end

        if not log.success then return cb({ ok = false }) end

        cb({ ok = true, entries = log.entries, kinds = log.kinds, days = log.days })
    end)
end)
