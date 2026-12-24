-- Ranger station in the target.

local function openStation()
    local data = TE.callback.await('te_wildlife:station:open')
    if not data or not data.ok then return NotifyReason(data) end

    Nui.Open('station', data)
end

-- After `restart te_bridge` this client may start te_wildlife before te_bridge: add the point once it runs.
CreateThread(function()
    TE.waitForBridge()
    exports.te_bridge:addTargetPoint('station', Config.Ranger.station.coords, {
        {
            name        = 'te_wildlife_station',
            icon        = 'fas fa-tree',
            label       = TE.locale('target_station'),
            distance    = Config.Ranger.station.radius + 1.0,
            canInteract = function() return FW.IsRanger() end,
            onSelect    = openStation,
        },
    })
end)

-- Actions from the interface. Answers carry the new state, the interface
-- draws it at once.

Nui.Handle('station:protect', function(data)
    return TE.callback.await('te_wildlife:station:protect', data.species, data.protected == true)
end)

Nui.Handle('station:waypoint', function(data)
    local x, y = tonumber(data.x), tonumber(data.y)
    if not x or not y then return { ok = false, reason = 'failed' } end

    SetNewWaypoint(x, y)
    Notify(TE.locale('waypoint_set'), 'success')
    return { ok = true }
end)
