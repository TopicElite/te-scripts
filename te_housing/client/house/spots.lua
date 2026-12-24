-- Stash and wardrobe where the residents put them (server/house/spots.lua).
--
-- Placing happens on foot: the UI closes, a small menu stays open, and whoever stands at the spot confirms. The
-- server reads the spot itself.

--- The points of a house for the markers in the interior. The wardrobe falls back to the spot the property
--- provides; the stashes only exist once they are placed.
function HouseSpots(houseId)
    local info = GetHouseOwner(houseId)
    local spots = info and info.spots or {}
    local interior = GetInterior(houseId)

    return {
        wardrobe = spots.wardrobe or (interior and interior.wardrobe),
        menu     = spots.menu or (interior and interior.menu),
        storage1 = spots.storage1,
        storage2 = spots.slots2 and spots.storage2 or nil,
    }
end

--- Opens the menu for placing a point ('wardrobe', 'storage1', 'storage2').
function PlaceSpot(houseId, kind)
    if not InsideHouse or not CurrHouse or CurrHouse.house_id ~= houseId then
        return Notify({ description = Lang.spots.go_inside, type = 'error' })
    end

    if not Lang.spots[kind] then return end

    if IsUIOpen then SetDisplayMenu(false) end
    IsMenuOpen = true

    Menu.Open({
        id = 'te_housing_spot',
        title = Lang.spots.menu_title:format(Lang.spots[kind]),
        walk = true,
        options = {
            { label = Lang.spots.menu_hint },
            {
                label = Lang.spots.menu_here,
                icon = 'Check',
                onSelect = function()
                    Menu.Close()
                    IsMenuOpen = false
                    TriggerServerEvent('te_housing:spots:set', houseId, kind)
                end,
            },
            {
                label = Lang.spots.menu_abort,
                icon = 'X',
                onSelect = function()
                    Menu.Close()
                    IsMenuOpen = false
                end,
            },
        },
        onClose = function()
            if Menu.IsOpen() then return end
            IsMenuOpen = false
        end,
    })
end

RegisterNUICallback('housing/placeSpot', function(data, cb)
    cb(true)

    if not data or type(data.house_id) ~= 'string' or type(data.kind) ~= 'string' then return end

    PlaceSpot(data.house_id, data.kind)
end)

RegisterNUICallback('housing/buySecondWarehouse', function(data, cb)
    if not IsUIOpen or not data or not data.house_id then return cb(false) end

    CreateThread(function()
        local price = ConfirmPrice(Lang.warehouse.second_title, data.price)
        if price then
            TriggerServerEvent('te_housing:warehouse:buySecond', data.house_id, price)
            Wait(250)
        end
        cb(true)
    end)
end)
