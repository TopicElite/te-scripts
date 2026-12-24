-- Mailbox in the house UI. Posts are written from outside through the house menu, only deleting is here.

RegisterNUICallback('housing/deletePost', function(data, cb)
    if not IsUIOpen or not data or not data.postId or data.postId == 0 then
        return cb(false)
    end

    local info = GetHouseOwner(data.house_id)
    if not info then
        Notify({ description = Lang.common.no_house, type = 'error' })
        return cb(false)
    end

    local player = FW.GetPlayerData()
    if not player or info.owner ~= player.identifier then
        Notify({ description = Lang.posts.not_owner, type = 'error' })
        return cb(false)
    end

    TriggerServerEvent('te_housing:post:delete', data.house_id, data.postId)
    cb(true)
end)
