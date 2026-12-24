--- Compass, street, district and nearest postal code.

local floor = math.floor

local COMPASS_MS = Config.Intervals.compass
local SLOW_MS    = Config.Intervals.slow
local POSTAL_MS  = Config.Intervals.postal

local DIRS = {}
for i, dir in ipairs({ 'n', 'ne', 'e', 'se', 's', 'sw', 'w', 'nw' }) do DIRS[i] = TE.locale('compass_' .. dir) end

-- Street and postal code do not change while standing still. Only from this distance on (squared, metres) is
-- it looked up again.
local STREET_MOVE_SQ = 5.0 * 5.0
local POSTAL_MOVE_SQ = 10.0 * 10.0

Hud.set('compass', { dir = 'N', deg = 0 })
Hud.set('street', '')
Hud.set('area', '')
Hud.set('postal', false)

-- ---------------------------------------------------------------------------
-- Postal codes
-- ---------------------------------------------------------------------------
-- The list of postal codes (Config.Postals: a JSON file of another resource) is loaded ONCE and split into three
-- flat fields; a search is then a loop over numbers.

local postalX, postalY, postalCode
local postalCount = 0
local postalTried = false

local function loadPostals()
    if postalTried then return end
    postalTried = true

    local source = Config.Postals or {}
    if (source.resource or '') == '' then return end
    local raw = LoadResourceFile(source.resource, source.file or 'new-postals.json')
    if not raw then
        print(('[te_hud] %s/%s not readable - no postal codes'):format(source.resource, tostring(source.file)))
        return
    end

    local ok, list = pcall(json.decode, raw)
    if not ok or type(list) ~= 'table' then
        print('[te_hud] the postal code list is not valid JSON - no postal codes')
        return
    end

    postalX, postalY, postalCode = {}, {}, {}
    for i = 1, #list do
        local entry = list[i]
        if entry.x and entry.y and entry.code then
            postalCount = postalCount + 1
            postalX[postalCount] = entry.x + 0.0
            postalY[postalCount] = entry.y + 0.0
            postalCode[postalCount] = tostring(entry.code)
        end
    end
end

local function nearestPostal(x, y)
    if postalCount == 0 then return false end

    local best, bestSq = 0, math.huge
    for i = 1, postalCount do
        local dx, dy = postalX[i] - x, postalY[i] - y
        local sq = dx * dx + dy * dy
        if sq < bestSq then
            best, bestSq = i, sq
        end
    end
    return postalCode[best] or false
end

-- ---------------------------------------------------------------------------
-- Tick
-- ---------------------------------------------------------------------------

local lastStreetAt, lastPostalAt = 0, 0
local streetX, streetY = nil, nil
local postalAtX, postalAtY = nil, nil

local location

local function setInterval()
    -- The compass heading may run faster than the rest, but only while it is visible.
    location.every = Hud.wants('compass') and COMPASS_MS or SLOW_MS
end

location = Hud.module({
    id    = 'location',
    keys  = { 'compass', 'street', 'area', 'postal' },
    every = SLOW_MS,

    start = function()
        setInterval()
        lastStreetAt, lastPostalAt = 0, 0
        streetX, postalAtX = nil, nil
        if Hud.wants('postal') then loadPostals() end
    end,

    update = function()
        setInterval()
        if Hud.wants('postal') then loadPostals() end
    end,

    tick = function(ped, now)
        if Hud.wants('compass') then
            -- GTA turns counter-clockwise (90 = west), a compass clockwise.
            local deg = floor(360.0 - GetEntityHeading(ped) + 0.5) % 360
            Hud.set('compass', { dir = DIRS[floor((deg + 22.5) / 45.0) % 8 + 1], deg = deg })
        end

        local wantStreet = Hud.wants('street') or Hud.wants('area')
        local wantPostal = Hud.wants('postal')

        local streetDue = wantStreet and now - lastStreetAt >= SLOW_MS - 20
        local postalDue = wantPostal and now - lastPostalAt >= POSTAL_MS - 20
        if not streetDue and not postalDue then return end

        local coords = GetEntityCoords(ped)
        local x, y, z = coords.x, coords.y, coords.z

        if streetDue then
            lastStreetAt = now
            if not streetX or (x - streetX) ^ 2 + (y - streetY) ^ 2 >= STREET_MOVE_SQ then
                streetX, streetY = x, y
                local streetHash = GetStreetNameAtCoord(x, y, z)
                Hud.set('street', GetStreetNameFromHashKey(streetHash) or '')
                Hud.set('area', GetLabelText(GetNameOfZone(x, y, z)) or '')
            end
        end

        if postalDue then
            lastPostalAt = now
            if not postalAtX or (x - postalAtX) ^ 2 + (y - postalAtY) ^ 2 >= POSTAL_MOVE_SQ then
                postalAtX, postalAtY = x, y
                Hud.set('postal', nearestPostal(x, y))
            end
        end
    end,
})

--- Nearest postal code for the export 'GetPostal'. If the module is running, it is the displayed value;
--- otherwise it is computed once for this call.
function Hud.getPostal()
    if location.active and Hud.wants('postal') and Hud.shown() and postalAtX then
        return Hud.get('postal') or nil
    end

    loadPostals()
    local coords = GetEntityCoords(PlayerPedId())
    return nearestPostal(coords.x, coords.y) or nil
end
