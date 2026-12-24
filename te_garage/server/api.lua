-- Interface for other resources.
--
-- Meant for garages that cannot exist in config/garages.lua because they
-- appear and disappear at runtime – e.g. house garages from a housing
-- script (te_housing).
--
-- ── Usage (from the registering resource, server side) ──────────────
--
--   exports['te_garage']:RegisterGarage('house_42', {
--       label  = 'House garage #42',
--       type   = 'car',                                  -- car | boat | air
--       coords = vector3(x, y, z),                       -- optional
--       spawn  = vector4(x, y, z, heading),              -- or a list
--       access = { resource = 'te_housing', id = '42' }, -- see below
--   })
--
--   exports['te_garage']:UnregisterGarage('house_42')
--
-- ── Access protection ───────────────────────────────────────────────
--
-- Who may use the garage is decided by the registering resource. For that
-- it must offer the following export on the server:
--
--   exports('HasGarageAccess', function(src, id) return true|false end)
--
-- IMPORTANT: registered garages do NOT survive a restart of te_garage -
-- they only live in its memory. Whoever registers garages must therefore
-- listen to 'te_garage:ready' and register them again there. Without that
-- the garage is gone after every 'ensure te_garage', and its vehicles are
-- no longer reachable for their owners.
--
-- A resource with CUSTODY GARAGES (kind = 'custody') additionally offers:
--
--   exports('GetCustodyInfo',   function(plate)  return table|nil end)
--   exports('HasGarageControl', function(src, id) return true|false end)
--
-- 'GetCustodyInfo' shows the owner in his vehicle list that his car is
-- currently in a workshop. If the export is missing, the field stays empty -
-- the list must not fail because of it. te_garage knows NO resource by name
-- here: it asks the one that registered a custody garage.
--
-- 'HasGarageControl' answers the SECOND question a custody garage raises:
-- not "may enter", but "may dispose of other people's property". Two
-- different people may enter there - the business, which sees and takes
-- out everything, and the customer, who picks up exactly his own car.
-- true means: sees the whole stock of the garage and may take it out.
-- false (also without the export) means: ownership applies as everywhere
-- else.
--
-- te_garage calls it again on every open, take-out and store – so a house
-- sale or a revoked key takes effect immediately, without the garage having
-- to be registered again. If the resource does not answer (not started,
-- export missing, error), access counts as denied.
--
-- ── Drawing ─────────────────────────────────────────────────────────
--
-- By default te_garage draws NOTHING for registered garages - neither blip
-- nor marker. That is the right default: a housing script may register
-- hundreds of house garages, and they have no business on the map. Such
-- resources operate their garage themselves through
-- exports['te_garage']:OpenGarage(id) or :ParkVehicle(id).
--
-- Whoever wants it differently says so in the definition:
--
--   draw = { marker = true, blip = { sprite = 357, color = 3 } }
--
-- Then the garage behaves like one from the config: blip on the map, ground
-- marker, E key, the same panel. Meant for garages that should look like a
-- normal garage to the players and only differ in access - a workshop
-- garage for example.
--
-- Who SEES them is answered by the server per player
-- ('te_garage:drawableGarages') and sent to the client. Who may USE them is
-- still decided by Garage.CanAccess on every open and store. The two
-- questions are deliberately separate: a cached visibility is harmless, a
-- cached permission would be a hole.

exports('RegisterGarage', function(id, def)
    -- The access decision must lie with whoever registers the garage.
    --
    -- Garage.Register only requires that access.resource IS set – not that
    -- it is the caller. Without this check a resource could register a
    -- garage whose "may he enter?" question goes to a completely different
    -- resource.
    local invoker = GetInvokingResource()
    if invoker and type(def) == 'table' and type(def.access) == 'table'
        and def.access.resource and def.access.resource ~= invoker then
        Garage.Logger.Warn(('RegisterGarage("%s") refused: %s tried to delegate the access check to %s.')
            :format(tostring(id), tostring(invoker), tostring(def.access.resource)))
        return false, 'no_access_source'
    end

    local ok, reason = Garage.Register(id, def)
    if not ok then
        Garage.Logger.Warn(('RegisterGarage("%s") refused: %s')
            :format(tostring(id), tostring(reason)))
    end
    return ok or false, reason
end)

exports('UnregisterGarage', function(id)
    return Garage.Unregister(id)
end)

--- Handy when the housing script restarts: first clear everything, then
--- register fresh, without leaving orphaned entries.
exports('UnregisterGaragesOf', function(resource)
    return Garage.UnregisterResource(resource)
end)

--- Does the garage exist (fixed or registered)?
exports('HasGarage', function(id)
    return Garage.Get(id) ~= nil
end)

--- What the garage is called, or nothing.
---
--- So a foreign resource can tell the player WHERE his vehicle was put
--- without showing the garage id: 'Legion Square' instead of
--- 'legion_square'. The names are in Config.Garages and in the
--- registration - only te_garage knows both.
exports('GarageLabel', function(id)
    local g = Garage.Get(id)
    return g and g.label or nil
end)

--- Where an owned vehicle that is stored or impounded can be collected, as text for the player, also for vehicles
--- without a te_garage garage (other scripts write only the framework's column): their home garage, the default
--- garage, "any public garage", or for an impound without a record its only lot or "any impound lot".
--- vehicle = { plate, type, status = 'stored' | 'impound', garage, legacyGarage, legacyJob, impoundGarage }.
--- te_bridge offers it as describeVehicle of its area `garage` (getOwnedVehicles).
--- @return table|nil { garage = id|nil, place = text }
exports('DescribeVehicle', function(vehicle)
    local where = GarageHome.describe(vehicle, Garage.HomeContext(), Garage.All())
    if not where then return nil end
    if type(vehicle) == 'table' then Garage.NoteUnknownGarage(vehicle.garage) end
    local place = where.label
    if where.any == 'garage' then place = L('location_any_garage')
    elseif where.any == 'impound' then place = L('location_any_impound') end
    return { garage = where.garage, place = place }
end)

--- The public garages from Config.Garages, where a player's own vehicle may be parked:
--- { { name = garage id, label = display name, type = 'car' | 'boat' | 'air' } }, sorted by name.
--- te_bridge offers it as listGarages of its area `garage` (the admin panel's choice of garages).
exports('ListGarages', function()
    local list = {}
    for id, g in pairs(Config.Garages or {}) do
        if type(g) == 'table' and g.kind == 'public' then
            list[#list + 1] = { name = id, label = g.label or id, type = g.type or 'car' }
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end)

-----------------------------------------------------------------------
-- Definition for the client.
--
-- The client needs label, type and spawn points to open the panel and place
-- a vehicle. Registered garages are not in its config though – so it fetches
-- them here, and only with access rights. That way nobody learns through
-- the NUI console where other people's house garages are.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:getGarage', function(source, cb, garageId)
    local xPlayer = TE.getPlayer(source)
    local garage  = Garage.Get(garageId)

    -- Log every refusal, like spawnRequest does.
    --
    -- A bare 'return cb(nil)' looks like "not allowed" to the player and
    -- leaves NOTHING in the log - not even that he tried. A refusal without
    -- a trace is a dead end when searching: you do not even know whether
    -- the request arrived.
    local function refuse(reason)
        Garage.Logger.Debug(('Garage access refused (%s) | player=%s (%s) | garage=%s | job=%s/%s')
            :format(reason,
                GetPlayerName(source) or '?', tostring(source), tostring(garageId),
                xPlayer and xPlayer.job and tostring(xPlayer.job.name) or '?',
                xPlayer and xPlayer.job and tostring(xPlayer.job.grade) or '?'))
        return cb(nil)
    end

    if not xPlayer then return refuse('no player') end
    if not garage  then return refuse('unknown garage') end

    if not Garage.CanAccess(xPlayer, garage) then
        -- For registered garages the answer lies in a foreign resource.
        -- Logging it saves guessing whether it was the cause.
        local acc = garage.access
        local via = (garage.kind == 'house' or garage.kind == 'custody')
            and (' | asked: %s(%s), running=%s'):format(
                tostring(acc and acc.resource), tostring(acc and acc.id),
                tostring(acc and acc.resource and GetResourceState(acc.resource)))
            or ''

        return refuse('no access (kind=' .. tostring(garage.kind) .. ')' .. via)
    end

    cb({
        label  = garage.label,
        type   = garage.type,
        kind   = garage.kind,
        coords = garage.coords,
        spawn  = garage.spawn,
    })
end)

-----------------------------------------------------------------------
-- Drawable registered garages for THIS player.
--
-- Otherwise the client does not know registered garages at all: its config
-- only holds the fixed ones, and a registered one only reaches it when it
-- opens it. But it needs them for blip and marker BEFORE it opens them.
--
-- Two questions deliberately kept apart here:
--
--   May he SEE it?   This answer here. It may be outdated for a moment -
--                    at worst someone briefly sees a blip he may no longer
--                    use.
--   May he USE it?   Still decided exclusively by Garage.CanAccess, anew
--                    on every open and store (server/main.lua,
--                    te_garage:getGarage).
--
-- The separation matters: if drawing also decided usage, a cached answer
-- would be a permission hole. This way it is only a display that corrects
-- itself.
--
-- The answer only holds what drawing needs. Where other people's house
-- garages are is nobody's business - and since 'draw' is off by default,
-- they are not in here anyway.
-----------------------------------------------------------------------
TE.callback.registerCb('te_garage:drawableGarages', function(source, cb)
    local xPlayer = TE.getPlayer(source)
    if not xPlayer then return cb({}) end

    local out = {}

    for id, garage in pairs(Garage.Drawable()) do
        if Garage.CanAccess(xPlayer, garage) then
            out[#out + 1] = {
                id     = id,
                label  = garage.label,
                type   = garage.type,
                kind   = garage.kind,
                coords = garage.coords,
                spawn  = garage.spawn,
                draw   = garage.draw,
            }
        end
    end

    cb(out)
end)

-----------------------------------------------------------------------
-- "te_garage is back" – please register again.
--
-- Registered garages live exclusively in the memory of this resource (see
-- `registered` in server/utils.lua). A restart of te_garage deletes them
-- completely - and the resources that registered them notice nothing,
-- because THEY were not restarted.
--
-- The result is unpleasantly silent: the garage is gone, its vehicles are
-- in the database on a garage_id nobody knows any more, and the owner gets
-- "not allowed". In the log only the number of orphaned garage_id values
-- grows by one.
--
-- Hence this call. Whoever registers garages listens to it and registers
-- them again:
--
--   AddEventHandler('te_garage:ready', function() ... RegisterGarage ... end)
--
-- It comes once on start and is addressed to everyone - te_garage does not
-- know its registrants by name, and that should stay so.
--
-- Not in the same frame: at server start the other resources may not be
-- running yet, and an event to nobody is lost. A few seconds of lead time
-- cost nothing - a garage that is there a second later goes unnoticed.
-----------------------------------------------------------------------
AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    CreateThread(function()
        Wait(2000)

        Garage.Logger.Debug('te_garage:ready - registered garages can be registered again.')
        TriggerEvent('te_garage:ready')
    end)
end)

-----------------------------------------------------------------------
-- Clean up when the registering resource stops.
--
-- Without this a house garage would stay registered whose access question
-- nobody can answer any more – it would no longer open for anyone, but
-- would still be in the list.
-----------------------------------------------------------------------
AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then return end
    local n = Garage.UnregisterResource(resource)
    if n > 0 then
        Garage.Logger.Debug(('%d garages of "%s" unregistered.'):format(n, resource))
    end
end)
