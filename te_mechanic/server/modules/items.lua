-- Usable items.
--
-- Deliberately NOT usable:
--
--   'fixkit' and 'repair_kit': the emergency repair is started from the target
--   eye on the vehicle (client/stations/targets.lua) or through
--   '/roadsiderepair'. The kit is required, but it is checked up front and only
--   booked once the work is done (server/vehicle/wear.lua). Using the item
--   should not repair some vehicle that is not even the player's own.
--
--   'mech_tire': a burst or missing tyre is a job for the workshop. The tyre is
--   the part the workshop books for a wheel change (Config.Services.repair.tire).
--
-- About ox_inventory: the repair kit is called 'fixkit'. A stock data/items.lua
-- may also contain a 'repair_kit' whose 'client.event' points at another
-- resource; if that resource is not installed the event goes nowhere, which is
-- fine because using the item is not the way to repair.
--
-- The nitrous bottle comes from te_tuner and is made usable here. Its
-- ox_inventory entry has neither an export nor a handler, so without these
-- lines the bottle is dead inventory once te_tuner is switched off.
--
-- The export stays as well (server/vehicle/tuning.lua, 'useNosBottle') in case
-- someone wires the item through ox_inventory later. Both paths end up in the
-- same place.
if Config.Tuning.enabled then
    local bottle = (Config.Tuning.nos or {}).refillItem

    if bottle then
        exports.te_bridge:registerUsableItem(bottle, function(source)
            -- Booking only happens after the work step ('te_mechanic:refillNos').
            -- Here we only note that someone applied the bottle.
            Log.debug('NOS bottle used by %s', tostring(source))
            TriggerClientEvent('te_mechanic:useNosBottle', source)
        end)
    end
end
