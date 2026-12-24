--- Minimap: on/off, shape and the GTA bars below it.
---
--- SHAPE
---   sharp  The minimap as the core script sets it. Nothing is replaced here, except on screens wider than 16:9,
---          where the map is put at the left edge.
---   soft   Same position, but with a mask with round corners.
---   round  Circular clip ('SetMinimapClipType(1)'), round mask and the circle position of the components.
---
--- The masks are created in memory at runtime and take the place of the game texture 'radarmasksm'.

local MINIMAP_MS = Config.Intervals.minimap

-- Position of the three components. The rectangle values are the ones the core script sets for the minimap at
-- start - including the offset for screens wider than 16:9.
local function offsetX()
    local w, h = GetActiveScreenResolution()
    local aspect, base = w / h, 1920 / 1080
    if aspect > base then return (base - aspect) / 3.6 end
    return 0.0
end

local RECT = {
    minimap      = { -0.0045, 0.002, 0.150, 0.188888 },
    minimap_mask = { 0.020, 0.030, 0.111, 0.159 },
    minimap_blur = { -0.030, 0.022, 0.266, 0.237 },
}

-- WHAT THE MASK REALLY SHAPES (read off screenshots on a test server): the mask texture is stretched over the
-- field of 'minimap_blur', and the map is visible wherever the mask is bright. The blur field is clearly larger
-- than the map window; the game's mask is therefore only bright in a sub-rectangle.
--
-- Own masks stick to the same sub-rectangle. The components then stay in their place for every shape - and with
-- them the blips the game collects at the edge of the window. (Shrinking the blur field instead clips the map
-- correctly, but the blips stay at the old, larger edge.)
--
-- Position of the window in the mask as a share (left, top, right, bottom), measured on a screenshot with an
-- unclipped map.
-- Every shape has its own window. A calibration result stored in KVP applies instead of these values.
--
--   soft   fills the game's map window. Set in the game by the operator until map and blips matched.
--   round  the rectangle the circle is inscribed in. Centre and height from the operator's setting, the width
--          computed so that it is a square in pixels at 16:9 (blur field 0.266 x 0.237 of the screen) - not yet
--          confirmed in the game.
local UV = {
    soft  = { 0.108, 0.171, 0.646, 0.869 },
    round = { 0.204, 0.171, 0.554, 0.869 },
}

local KVP_WINDOW = 'te_hud:mapwindow:'

-- The first version of the tool stored ONE window for both shapes. Whoever set up the round map after that
-- would have misaligned the rounded one - so the old key is dropped.
DeleteResourceKvp('te_hud:mapwindow')

for shape, window in pairs(UV) do
    local raw = GetResourceKvpString(KVP_WINDOW .. shape)
    local ok, saved = pcall(json.decode, raw or '')
    if ok and type(saved) == 'table' and #saved == 4 then
        for i = 1, 4 do
            if type(saved[i]) == 'number' then window[i] = saved[i] end
        end
    end
end

-- Bottom left corner of the visible window; the map grows from here when scaled. At first the corner of
-- 'minimap_mask' (0.020/0.030) was here. With an enlarged map it then lay visibly next to the frame of the
-- preview: the window starts further left and further down, close to the corner of 'minimap' (calculated
-- back from the offset at about 160 %).
local WINDOW = { 0.010, 0.003 }

-- The shape of the map is given by the game's mask texture 'radarmasksm'. It is replaced by an own one at
-- runtime; that needs no streamed .ytd.
local MASK_TXD   = 'te_hud_minimap'
local MASK_ORIG  = { 'platform:/textures/graphics', 'radarmasksm' }
local masksReady = false

-- The masks are built pixel by pixel in memory instead of loaded from an image file: so nothing depends on
-- whether the file reached the client. White and opaque inside, black and transparent outside - brightness
-- AND opacity carry the shape, because it is not proven which of the two the game evaluates.
local MASK_SIZE = 256
local FEATHER   = 0.02

-- Both shapes compute in window coordinates: (0,0) is the top left corner of the window, (1,1) the bottom
-- right. Outside the mask is dark.
local function inWindow(window, u, v)
    return (u - window[1]) / (window[3] - window[1]),
           (v - window[2]) / (window[4] - window[2])
end

-- Round: the ellipse that fits exactly into the window. Whether it becomes a circle is decided by the window
-- alone - so it can be pulled round with the calibration tool without assuming an aspect ratio here (a fixed
-- assumption once produced an egg shape).
local function roundAlpha(u, v)
    local x, y = inWindow(UV.round, u, v)
    local dx, dy = x - 0.5, y - 0.5
    return (0.5 - math.sqrt(dx * dx + dy * dy)) / (FEATHER * 2)
end

-- Rounded: rectangle with round corners over the whole window. The window is about 1.6 times as wide as high,
-- but the corners should look round.
local SOFT_ASPECT = 1.6

local function softAlpha(u, v)
    local x, y = inWindow(UV.soft, u, v)
    local ry = 0.16
    local rx = ry / SOFT_ASPECT
    local px = math.abs(x - 0.5) - (0.5 - rx)
    local py = math.abs(y - 0.5) - (0.5 - ry)
    if px <= 0 and py <= 0 then return 1.0 end

    local d
    if px <= 0 then d = py / ry - 1.0
    elseif py <= 0 then d = px / rx - 1.0
    else d = math.sqrt((px / rx) ^ 2 + (py / ry) ^ 2) - 1.0 end
    return -d * ry / (FEATHER * 2)
end

local maskTxd  = nil
local textures = {}

local function buildMask(name, alphaOf)
    if not maskTxd then maskTxd = CreateRuntimeTxd(MASK_TXD) end
    local texture = textures[name]
    if not texture then
        texture = CreateRuntimeTexture(maskTxd, name, MASK_SIZE, MASK_SIZE)
        textures[name] = texture
    end
    for y = 0, MASK_SIZE - 1 do
        for x = 0, MASK_SIZE - 1 do
            local a = alphaOf((x + 0.5) / MASK_SIZE, (y + 0.5) / MASK_SIZE)
            if a < 0.0 then a = 0.0 elseif a > 1.0 then a = 1.0 end
            local value = math.floor(a * 255 + 0.5)
            SetRuntimeTexturePixel(texture, x, y, value, value, value, value)
        end
        -- Spread the rows over a few frames instead of in one go.
        if y % 32 == 31 then Wait(0) end
    end
    CommitRuntimeTexture(texture)
end

local function loadMasks()
    if masksReady then return end
    buildMask('round', roundAlpha)
    buildMask('soft', softAlpha)
    masksReady = true
    Wait(0)
end

local appliedShape = 'sharp'  -- what currently applies in the game: 'sharp' | 'soft' | 'round'
local appliedKey   = nil      -- shape with offset, to rebuild only on a change
local wasMoved     = false
local barsHidden   = false
local scaleform    = nil

-- ---------------------------------------------------------------------------
-- Radar on/off
-- ---------------------------------------------------------------------------

local function wantRadar()
    if not Hud.loaded or Hud.hidden or Hud.cinema then return false end

    local mode = Hud.settings.minimapMode
    if mode == 'off' then return false end
    if mode == 'vehicle' then return Hud.inVehicle end
    return true
end

-- What was asked for last, and what to do after showing it again (set further down once the functions for it
-- exist).
local lastWant  = nil
local afterShow = nil

local function applyRadar()
    local want = wantRadar()

    -- Depending on the runtime, 'IsRadarHidden' returns a number instead of a boolean. With the direct
    -- comparison 'IsRadarHidden() == want' the map did not come back after "Off" or "Only in vehicle": 1 never
    -- equals true.
    local hidden = IsRadarHidden()
    hidden = hidden == true or hidden == 1

    -- Switch when the own wish changes or the game currently shows something other than asked for.
    if want ~= lastWant or hidden == want then
        DisplayRadar(want)
        -- Freshly shown: rebuild once, so shape, position and the hidden GTA bars are right again.
        if want and lastWant == false and afterShow then afterShow() end
        lastWant = want
    end
    return want
end

-- ---------------------------------------------------------------------------
-- GTA bars (health/armour) below the minimap
-- ---------------------------------------------------------------------------

--- 'SETUP_HEALTH_ARMOUR' with 3 hides the bars (the usual way, done like this in many HUDs). The 0 to restore
--- them is an assumption and still to be checked in the game.
--- Whoever requests the minimap scaleform MUST have the minimap rebuilt once afterwards (big map on and off
--- briefly). Without that the frame stays, but the map inside it is empty.
local scaleformReady = false

--- Have the minimap rebuilt once: briefly to the big map and back. ONE place for everybody who needs it, and
--- never two runs at once - the map once stayed big after the start, because two threads (bars and shape)
--- interleaved the on/off.
local rebuilding   = false
local rebuildAgain = false

local function rebuildMinimap(after)
    if rebuilding then
        rebuildAgain = true
        return
    end
    rebuilding = true

    CreateThread(function()
        repeat
            rebuildAgain = false
            SetBigmapActive(true, false)
            Wait(100)
            SetBigmapActive(false, false)
            Wait(100)
        until not rebuildAgain

        -- If the game does not accept switching back (that happens while logging in), try a few more times.
        local tries = 0
        while IsBigmapActive() and tries < 10 do
            SetBigmapActive(false, false)
            Wait(200)
            tries = tries + 1
        end

        rebuilding = false
        if after then after() end
    end)
end

local function requestScaleform()
    if scaleform then return end
    scaleform = RequestScaleformMovie('minimap')

    CreateThread(function()
        local tries = 0
        while not HasScaleformMovieLoaded(scaleform) and tries < 100 do
            Wait(50)
            tries = tries + 1
        end

        scaleformReady = true
        rebuildMinimap()
    end)
end

local function setBars(hide)
    requestScaleform()
    -- Until the scaleform is loaded, the once-a-second check below takes over the hiding.
    if not scaleformReady then return end

    BeginScaleformMovieMethod(scaleform, 'SETUP_HEALTH_ARMOUR')
    ScaleformMovieMethodAddParamInt(hide and 3 or 0)
    EndScaleformMovieMethod()
end

local function applyBars()
    if Hud.settings.hideGtaBars then
        setBars(true)
        barsHidden = true
    elseif barsHidden then
        setBars(false)
        barsHidden = false
    end
end

-- ---------------------------------------------------------------------------
-- Shape
-- ---------------------------------------------------------------------------

--- The player can move the map (handle "Minimap" in edit mode). 'ox'/'oy' are shares of the screen
--- width/height, positive to the right or upwards; with bottom alignment y counts downwards, hence the minus.
---
--- 'scale' enlarges or shrinks the map from the bottom left corner of its window: all three components grow
--- along, and so do their distances to each other, otherwise the window would no longer lie on the map.
local function placeAll(set, ox, oy, scale)
    local dx = offsetX() + (ox or 0.0)
    local dy = oy or 0.0
    local k  = scale or 1.0
    local x0, y0 = WINDOW[1], WINDOW[2]
    for name, v in pairs(set) do
        SetMinimapComponentPosition(name, 'L', 'B',
            x0 + (v[1] - x0) * k + dx, y0 + (v[2] - y0) * k - dy, v[3] * k, v[4] * k)
    end
end

local function applyShape()
    local shape = Hud.settings.minimapShape
    if shape ~= 'round' and shape ~= 'soft' then shape = 'sharp' end

    local ox, oy = Hud.settings.minimapX or 0.0, Hud.settings.minimapY or 0.0
    local scale = Hud.settings.minimapScale or 1.0
    local moved = ox ~= 0.0 or oy ~= 0.0 or scale ~= 1.0
    local key = ('%s:%.4f:%.4f:%.3f'):format(shape, ox, oy, scale)
    if key == appliedKey then return end

    -- Unchanged, square at its home position: touch nothing, the core script sets that. Not on screens wider
    -- than 16:9: only some core scripts move the map to the left edge there, and the HUD layout counts on it.
    local placed = moved or offsetX() ~= 0.0
    local untouched = shape == 'sharp' and not placed and appliedShape == 'sharp' and not wasMoved
    appliedKey, appliedShape, wasMoved = key, shape, placed
    if untouched then return end

    CreateThread(function()
        if shape == 'sharp' then
            RemoveReplaceTexture(MASK_ORIG[1], MASK_ORIG[2])
        else
            loadMasks()
            AddReplaceTexture(MASK_ORIG[1], MASK_ORIG[2], MASK_TXD, shape)
        end

        if shape == 'round' then
            SetMinimapClipType(1)
            -- With clip type 1 the game collects the blips on an ellipse. It
            -- is as wide as the map field, so the blips stood left and right
            -- of the circle. Narrowing 'minimap_mask' alone changed nothing,
            -- so the ellipse depends on the field 'minimap': both are brought
            -- to the width of the circle around their centre. The visible map
            -- is still shaped by the mask over the unchanged blur field.
            -- ROUND_NARROW: how much narrower the map field gets. With 1.6 the
            -- blips were too far inside and the map looked squashed; without
            -- it (1.0) they stand next to the circle. 1.25 is the middle way.
            local ROUND_NARROW = 1.25
            local function narrow(v)
                local width = v[3] / ROUND_NARROW
                return { v[1] + (v[3] - width) / 2.0, v[2], width, v[4] }
            end
            placeAll({
                minimap      = narrow(RECT.minimap),
                minimap_mask = narrow(RECT.minimap_mask),
                minimap_blur = RECT.minimap_blur,
            }, ox, oy, scale)
        else
            SetMinimapClipType(0)
            placeAll(RECT, ox, oy, scale)
        end

        -- The game only takes over position and mask once the minimap is rebuilt; briefly switching to the big
        -- map and back forces that. The rebuild also resets the bars.
        rebuildMinimap(applyBars)
    end)
end

afterShow = function()
    rebuildMinimap(applyBars)
end

-- ---------------------------------------------------------------------------
-- Another HUD (Config.ForeignHuds) owns the minimap
-- ---------------------------------------------------------------------------

local FOREIGN = {}
for _, name in ipairs(Config.ForeignHuds or {}) do FOREIGN[name] = true end

local function findForeignHud()
    for name in pairs(FOREIGN) do
        local state = GetResourceState(name)
        if state == 'started' or state == 'starting' then return name end
    end
    return nil
end

local foreignHud = findForeignHud()
Hud.setForeignHud(foreignHud)

--- Undo what te_hud changed on the minimap (bars, shape, position) and forget the applied state, so the next
--- applyAll starts from scratch. The radar itself is left as it is.
local function restore()
    if barsHidden then setBars(false) end
    if appliedShape ~= 'sharp' or wasMoved then
        RemoveReplaceTexture(MASK_ORIG[1], MASK_ORIG[2])
        SetMinimapClipType(0)
        placeAll(RECT)
    end
    barsHidden, appliedShape, appliedKey, wasMoved, lastWant = false, 'sharp', nil, false, nil
end

-- ---------------------------------------------------------------------------
-- Module
-- ---------------------------------------------------------------------------

local function applyAll()
    if foreignHud then return end
    applyRadar()
    applyShape()
    applyBars()
end

local function applyRadarIfOwn()
    if foreignHud then return end
    applyRadar()
end

-- A listed HUD starting or stopping later: hand the minimap over or take it back.
local function recheckForeign()
    local now = findForeignHud()
    if now == foreignHud then return end
    foreignHud = now
    Hud.setForeignHud(now)
    if now then
        restore()
    elseif Hud.loaded then
        applyAll()
    end
end

AddEventHandler('onClientResourceStart', function(resource)
    if FOREIGN[resource] then recheckForeign() end
end)
AddEventHandler('onClientResourceStop', function(resource)
    if FOREIGN[resource] then SetTimeout(0, recheckForeign) end
end)

Hud.module({
    id    = 'minimap',
    every = MINIMAP_MS,

    start = applyAll,
    stop  = applyRadarIfOwn,   -- logged out: radar off (character selection)

    -- Catch up once per second: other scripts switch the radar, and the game resets the bars by itself on some
    -- changes (big map, pause menu). That is two to five natives.
    tick = function()
        if foreignHud then return end
        -- Safeguard: no script on the server uses the big map. If it shows anyway, a rebuild got stuck.
        if not rebuilding and IsBigmapActive() then
            SetBigmapActive(false, false)
        end

        if applyRadar() and Hud.settings.hideGtaBars then
            setBars(true)
        end
    end,
})

Hud.on('settings', applyAll)
Hud.on('vehicle', applyRadarIfOwn)
Hud.on('cinema', applyRadarIfOwn)
Hud.on('visible', applyRadarIfOwn)

-- When the resource stops, do not leave the player without a radar and with a bent minimap.
AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() or foreignHud then return end

    if barsHidden then setBars(false) end
    if appliedShape ~= 'sharp' or wasMoved then
        RemoveReplaceTexture(MASK_ORIG[1], MASK_ORIG[2])
        SetMinimapClipType(0)
        placeAll(RECT)
    end
    if Hud.loaded then DisplayRadar(true) end
end)

