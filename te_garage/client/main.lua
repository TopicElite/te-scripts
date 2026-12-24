-- Blips, markers, interaction with the te_bridge text UI.
--
-- The expensive part is not drawing, but searching: with ~200 garages in
-- the config "which one is near me?" costs noticeable time every frame. So
-- three levels:
--
--   1. Grid (once):         pre-sort garages into map cells.
--   2. Nearby (0.75 s):     collect the reachable garages from the nine
--                           cells around the player. Also checks the
--                           permission – not every frame.
--   3. Tick (per frame):    draws and evaluates the E key, but only for the
--                           handful of garages from level 2. If none is
--                           near, it sleeps 500 ms.
--
-- So normally not a single loop runs over all garages.

-----------------------------------------------------------------------
-- Registered garages that want to be drawn
--
-- Otherwise the client does not know registered garages: its config only
-- holds the fixed ones. It fetches these from the server (callback
-- 'te_garage:drawableGarages'), and only those it may see and that have
-- 'draw' set - that is off by default, so house garages are not included.
--
-- They live NEXT TO Config.Garages, not in it: the config is shared, and
-- writing something into it that only applies to this player would be the
-- kind of bug you hunt for half a year later.
local drawable = {}
-----------------------------------------------------------------------

--- job: PlayerJob(), passed in by loops so they read it once.
local function canAccessGarage(g, job)
    -- Registered garages were already filtered by the SERVER (only it can
    -- ask the registering resource). What arrives here, this player may see
    -- - whether he may use it is still decided by Garage.CanAccess on open.
    if g.drawable then return true end

    if g.kind == 'public' or g.kind == 'impound' then return true end
    if g.kind == 'job' then
        if not job then return false end
        local min = g.jobs and g.jobs[job.name]
        if min == nil then return false end
        return job.grade >= min
    end
    return false
end

local function createBlip(g)
    -- A registered garage brings its blip values in 'draw'; one from the
    -- config has them directly. Both end up in the same form here.
    if g.drawable then
        g = {
            blip   = g.draw and g.draw.blip or nil,
            coords = g.coords,
            label  = g.label,
            kind   = g.kind,
        }
    end

    if not g.blip then return nil end
    local b = AddBlipForCoord(g.coords.x, g.coords.y, g.coords.z)
    SetBlipSprite(b, g.blip.sprite or 357)
    SetBlipColour(b, g.blip.color or 3)
    -- The garage's own value wins, otherwise the global one from the config.
    SetBlipScale(b, g.blip.scale or Config.BlipScale or 0.5)
    SetBlipAsShortRange(b, true)

    -- Blip category: in the map legend all garages end up under ONE
    -- expandable entry instead of over a hundred single lines. The name stays
    -- on the single blip, you see it when selecting it and when hovering on
    -- the map.
    --
    -- Must happen BEFORE setting the name, otherwise the grouping does not
    -- apply on some builds.
    local cat = Config.BlipCategory and Config.BlipCategory[g.kind]
    if cat then SetBlipCategory(b, cat) end

    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(g.label)
    EndTextCommandSetBlipName(b)
    return b
end

--- Registers the headings of our own blip categories.
--- Must run before the first SetBlipCategory, otherwise the legend shows
--- the placeholder "BLIP_CAT_105" instead of the label.
local function registerBlipCategories()
    for id, label in pairs(Config.BlipCategoryLabels or {}) do
        if type(id) == 'number' and id >= 12 and id <= 133 then
            AddTextEntry('BLIP_CAT_' .. id, label)
        else
            print(('[te_garage] Blip category %s ignored – allowed are 12 to 133.'):format(tostring(id)))
        end
    end
end

-----------------------------------------------------------------------
-- Blips
--
-- Only for garages the player may use. With over sixty faction garages the
-- map would otherwise be plastered with targets most players have no
-- business at – and you would see at a glance where every faction keeps
-- its vehicles.
--
-- So they are rebuilt on a job change: whoever was a civilian a moment ago
-- should find the garages of his new faction right away – and stop seeing
-- them after his shift.
-----------------------------------------------------------------------
local blips = {}

local function clearBlips()
    for id, handle in pairs(blips) do
        if DoesBlipExist(handle) then RemoveBlip(handle) end
        blips[id] = nil
    end
end

--- Both sets in one pass: the fixed ones from the config and the
--- registered ones that want to be drawn.
local function eachGarage(fn)
    for id, g in pairs(Config.Garages) do fn(id, g) end
    for id, g in pairs(drawable) do fn(id, g) end
end

local function refreshBlips()
    clearBlips()
    local job = PlayerJob()
    eachGarage(function(id, g)
        if canAccessGarage(g, job) then
            local b = createBlip(g)
            if b then blips[id] = b end
        end
    end)
end

-----------------------------------------------------------------------
-- Level 1: grid
--
-- Once at start: sort every garage into a map cell. After that the nearby
-- check only has to look at nine cells instead of all entries. 250 m edge
-- length is coarse enough for few garages per cell and fine enough that the
-- neighbour cells safely cover the search radius.
-----------------------------------------------------------------------
local CELL_SIZE     = 250.0
local NEAR_RADIUS   = 150.0
local NEAR_RADIUS2  = NEAR_RADIUS * NEAR_RADIUS

--- From which distance to the marker the spawn points are not checked at
--- all. The farthest point in the stock is just under 44 m from its marker;
--- 60 m leaves room for new garages.
local SPAWN_SCAN_RADIUS2 = 60.0 * 60.0

local grid = {}

local function cellKey(cx, cy)
    return cx .. ':' .. cy
end

--- Rebuilds the grid.
---
--- Running it only once at start is enough as long as only the config is in
--- it - but registered garages come and go at runtime: a housing script
--- unregisters and registers all of them on every restart. Without a
--- rebuild there would be markers where there is no garage any more.
local function buildGrid()
    grid = {}
    local n = 0
    eachGarage(function(id, g)
        if g.coords then
            local key = cellKey(math.floor(g.coords.x / CELL_SIZE), math.floor(g.coords.y / CELL_SIZE))
            local cell = grid[key]
            if not cell then
                cell = {}
                grid[key] = cell
            end
            cell[#cell + 1] = { id = id, garage = g }
            n = n + 1
        else
            print(('[te_garage] Garage "%s" has no coords and is ignored.'):format(tostring(id)))
        end
    end)
    GarageDbg(('Grid built: %d garages'):format(n))
end

-----------------------------------------------------------------------
-- Level 2: nearby
--
-- Determined anew every 0.75 s. At top speed in a plane you cover about
-- 100 m in that time – the radius of 150 m catches that before a garage
-- comes into interaction range.
--
-- The permission is checked here, not in the tick: the job changes at most
-- every few minutes, not sixty times a second.
-----------------------------------------------------------------------
local nearby = {}

-- May the player manage the impound? Controls whether he can park a vehicle
-- there. Updated together with the nearby list instead of every frame – the
-- job does not change sixty times a second.
local canManageImpound = false

local function refreshNearby()
    -- once per run, not per garage: PlayerJob() is cached until te_bridge:jobChanged
    local job = PlayerJob()
    canManageImpound = Permissions.CanManageImpound(job)

    local pc = GetEntityCoords(PlayerPedId())
    local cx = math.floor(pc.x / CELL_SIZE)
    local cy = math.floor(pc.y / CELL_SIZE)
    local list = {}

    for ox = -1, 1 do
        for oy = -1, 1 do
            local cell = grid[cellKey(cx + ox, cy + oy)]
            if cell then
                for i = 1, #cell do
                    local e = cell[i]
                    local c = e.garage.coords
                    local dx, dy = pc.x - c.x, pc.y - c.y

                    -- Blip and marker are two decisions. A registered garage
                    -- may be on the map without having a ground marker - then
                    -- it does not belong here, because this list feeds the
                    -- marker AND the E key.
                    local marks = (not e.garage.drawable)
                        or (e.garage.draw and e.garage.draw.marker == true)

                    if marks and (dx * dx + dy * dy) < NEAR_RADIUS2
                        and canAccessGarage(e.garage, job)
                    then
                        list[#list + 1] = e
                    end
                end
            end
        end
    end

    nearby = list
end

--- The garages nearby, for the NPCs in client/peds.lua. The same list as
--- for marker and E key, so both never drift apart: whoever may not use it
--- does not see an NPC either.
function GarageNearbyList()
    return nearby
end

--- Is there an NPC at this garage? Then it is opened on foot through it
--- (ox_target) instead of marker and E key. Registered garages (housing)
--- get none: they keep the marker.
function GarageHasPed(e)
    local cfg = Config.GaragePeds
    if not cfg or not cfg.enabled or e.garage.drawable then return false end
    local o = cfg.overrides and cfg.overrides[e.id]
    return not (o and o.disabled)
end

--- Opens a garage on foot – through the E key or the NPC.
function GarageOpenFromPoint(id, garage)
    GarageHideText('garage')
    -- Only set it once the panel really opens. OpenGarageUI quietly bails
    -- out while one is already open – e.g. a house garage triggered through
    -- an export whose answer is still pending. CurrentGarage would then
    -- point to the wrong garage. Same fix as in client/api.lua.
    if OpenGarageUI(id, garage) then
        CurrentGarage = { id = id, garage = garage }
    end
end

-----------------------------------------------------------------------
-- Fetch registered garages
--
-- The server answers WHICH ones this player may see. Then grid and blips
-- are rebuilt, because both depend on the stock.
--
-- Debounced: a restart of a housing script unregisters and registers many
-- garages. The server already merges that into few broadcasts, but two
-- close ones should still not trigger two full rebuilds.
-----------------------------------------------------------------------
local drawablePending = false

local function refreshDrawable()
    if drawablePending then return end
    drawablePending = true

    CreateThread(function()
        Wait(250)
        drawablePending = false

        TE.callback.trigger('te_garage:drawableGarages', function(list)
            drawable = {}

            for _, g in ipairs(list or {}) do
                if g.id and g.coords then
                    -- Into the SHARED def cache GarageDef() reads from.
                    --
                    -- Without it the rest of the client does not know the
                    -- garage: 'RequestUnpark' looks it up there and reports
                    -- "no access" if nothing comes back - blip and marker
                    -- were there, the panel opened, and taking out aborted
                    -- without the server even being asked.
                    --
                    -- The cache also normalises the coordinates: across the
                    -- resource boundary they arrive as a table, not as
                    -- vector3/vector4.
                    local cached = GarageCacheDef(g.id, g) or g

                    -- 'drawable' marks the origin: canAccessGarage and
                    -- createBlip must be able to tell it from a config
                    -- garage.
                    cached.drawable = true

                    drawable[g.id] = cached
                end
            end

            buildGrid()
            refreshBlips()
            GarageDbg(('%d registered garages drawn'):format(#(list or {})))
        end)
    end)
end

-- The server tells us when something in the stock changed.
RegisterNetEvent('te_garage:drawableChanged', refreshDrawable)

CreateThread(function()
    while not TE.isLoaded() do Wait(250) end

    registerBlipCategories()
    buildGrid()
    refreshBlips()
    refreshDrawable()

    while true do
        refreshNearby()
        Wait(750)
    end
end)

-- Rebuild blips on a job change. The job cache of TE (imports/lib.lua of
-- te_bridge) and PlayerJob() (utils.lua) are already updated when this runs;
-- the short wait stays for the server side of registered garages. The nearby
-- list catches up by itself (next run).
AddEventHandler('te_bridge:jobChanged', function()
    CreateThread(function()
        Wait(500)
        refreshBlips()

        -- Fetch the registered ones again too: who may see a workshop
        -- garage depends on the job - and that just changed.
        refreshDrawable()
    end)
end)

-- After the character reloads (reconnect, character switch) the old blips
-- are gone, but the job is new – so rebuild as well.
AddEventHandler('te_bridge:playerLoaded', function()
    CreateThread(function()
        Wait(500)
        refreshBlips()
        refreshDrawable()
    end)
end)

-----------------------------------------------------------------------
-- TextUI helper
-----------------------------------------------------------------------
-- Through the shared TextUI in client/utils.lua: the hint in the vehicle
-- (client/keys.lua) uses the same global ox_lib display, and without a
-- shared owner both hid each other.
local function showText(msg) return GarageShowText('garage', msg) end
local function hideText()    GarageHideText('garage')      end

-----------------------------------------------------------------------
-- Level 3: tick
--
-- Draws the markers and evaluates the E key – both in ONE pass, because
-- both need the same distance.
--
-- Behaviour:
--   On foot + within InteractDistance       → "open garage"
--   In a car + within InteractDistanceVeh   → "store vehicle"
--                                             (except impound garage)
-----------------------------------------------------------------------
CreateThread(function()
    local m             = Config.Marker
    local renderDist    = m.renderDistance or 15.0
    local renderDist2   = renderDist * renderDist
    -- Later in a vehicle: as long as a marker is in view this tick runs
    -- every frame, and with around 190 car garages you are almost always
    -- within 20 m of one in the city.
    local renderDistVeh  = m.renderDistanceVehicle or renderDist
    local renderDistVeh2 = renderDistVeh * renderDistVeh
    local interactFoot  = Config.InteractDistance or 2.0
    local interactVeh   = Config.InteractDistanceVehicle or 5.0
    local interactFoot2 = interactFoot * interactFoot
    local interactVeh2  = interactVeh * interactVeh

    while true do
        local sleep = 500
        local list  = nearby

        if #list > 0 then
            local ped    = PlayerPedId()
            local pc     = GetEntityCoords(ped)
            local inVeh  = IsPedInAnyVehicle(ped, false)
            local limit2 = inVeh and interactVeh2 or interactFoot2
            local draw2  = inVeh and renderDistVeh2 or renderDist2

            local near, nearD2

            for i = 1, #list do
                local e = list[i]
                local c = e.garage.coords
                local dx, dy, dz = pc.x - c.x, pc.y - c.y, pc.z - c.z
                -- Squared distance: saves the root, enough for comparing
                local d2 = dx * dx + dy * dy + dz * dz

                -- If there is an NPC, the marker on foot is superfluous – it
                -- would be at its feet anyway. In a vehicle it stays visible
                -- as a parking spot.
                local footViaPed = not inVeh and GarageHasPed(e)

                if d2 < draw2 and not footViaPed then
                    sleep = 0
                    DrawMarker(
                        m.type,
                        c.x, c.y, c.z + (m.offsetZ or 0.0),
                        0.0, 0.0, 0.0,
                        m.rotation.x, m.rotation.y, m.rotation.z,
                        m.size.x, m.size.y, m.size.z,
                        m.color.r, m.color.g, m.color.b, m.color.a,
                        m.bobUpAndDown or false,
                        m.faceCamera or false,
                        2,
                        m.rotate or false,
                        nil, nil, false
                    )
                end

                -- In a vehicle the spawn points also count as parking spot.
                -- Whoever puts his car back where it stood before should not
                -- have to manoeuvre to the marker first.
                --
                -- Only in a vehicle: on foot it stays at the marker,
                -- otherwise the panel could be opened from half across the
                -- yard.
                --
                -- The pre-filter on SPAWN_SCAN_RADIUS2 saves the inner loop
                -- for everything that is too far anyway – the nearby list
                -- reaches 150 m, no spawn point is farther than about 45 m
                -- from its marker.
                local parkD2 = d2
                if inVeh and Config.ParkAtSpawnPoints
                    and d2 < SPAWN_SCAN_RADIUS2 and e.garage.spawn then
                    for si = 1, #e.garage.spawn do
                        local s = e.garage.spawn[si]
                        local sx, sy, sz = pc.x - s.x, pc.y - s.y, pc.z - s.z
                        local sd2 = sx * sx + sy * sy + sz * sz
                        if sd2 < parkD2 then parkD2 = sd2 end
                    end
                end

                if not footViaPed and parkD2 < limit2 and (not nearD2 or parkD2 < nearD2) then
                    near, nearD2 = e, parkD2
                end
            end

            if near then
                sleep = 0
                -- The id is in the entry: no reverse search over all garages
                -- on every key press.
                local id, garage = near.id, near.garage

                if inVeh then
                    local veh = GetVehiclePedIsIn(ped, false)
                    -- Only from the driver's seat. In the impound only whoever
                    -- manages it may park in addition – for everyone else the
                    -- lot is a one-way street.
                    local isImpound = garage.kind == 'impound'
                    local mayPark   = GetPedInVehicleSeat(veh, -1) == ped
                        and not GarageIsForeign(veh)
                        and (not isImpound or canManageImpound)

                    local hall = mayPark and not isImpound and HallOf(id, garage)
                    local canDriveIn = hall and hall.drive ~= nil and not garage.gate

                    if mayPark then
                        local mine = showText(isImpound and L('text_park_impound')
                            or (canDriveIn and L('text_park_or_drive_in') or L('text_park')))
                        if mine and IsControlJustReleased(0, Config.InteractKey) then
                            hideText()
                            ParkCurrentVehicle(id)
                        elseif mine and canDriveIn and IsControlJustReleased(0, Config.Halls.driveInKey) then
                            hideText()
                            HallDriveIn(id)
                        end
                    else
                        hideText()
                    end
                else
                    if showText(L('text_open_garage')) and IsControlJustReleased(0, Config.InteractKey) then
                        GarageOpenFromPoint(id, garage)
                    end
                end
            else
                hideText()
            end
        else
            hideText()
        end

        Wait(sleep)
    end
end)
