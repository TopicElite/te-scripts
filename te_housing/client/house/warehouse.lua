-- Stash. The menu only shows slots, weight and upgrades; the stash itself is always opened by the inventory resource
-- (te_bridge openStash / openStashForPlayer) at the spot where it stands in the house. There is no item view of our own.

-- The menu only closes once the server releases the stash. On a refusal the UI stays open instead of locking the
-- player out with a message.
RegisterNetEvent('te_housing:warehouse:opened', function()
    if IsUIOpen then SetDisplayMenu(false) end
end)

RegisterNUICallback('housing/getWarehouseData', function(data, cb)
    if not data or not data.house_id then return cb({}) end

    -- Await blocks; from the NUI handler it therefore runs in a thread of its own, so that the UI does not wait for
    -- the answer.
    CreateThread(function()
        local warehouse = TE.callback.await('warehouse:data', data.house_id, tonumber(data.index))

        if not warehouse or not warehouse.success then
            Notify({
                description = warehouse and warehouse.message or Lang.warehouse.no_data,
                type = 'error',
            })
            return cb(false)
        end

        cb(warehouse)
    end)
end)

RegisterNUICallback('housing/upgradeWarehouse', function(data, cb)
    if not IsUIOpen or not data or not data.house_id then return cb(false) end

    CreateThread(function()
        local price = ConfirmPrice(Lang.warehouse.upgrade_title, data.price)
        if price then
            TriggerServerEvent('te_housing:warehouse:upgrade', data.house_id, tonumber(data.index), price)
            Wait(250)
        end
        cb(true)
    end)
end)

-- The server could not open the stash itself (inventories that open on the client): open it here.
RegisterNetEvent('te_housing:warehouse:openClient', function(stashId)
    if type(stashId) == 'string' then exports.te_bridge:openStash(stashId) end
end)
