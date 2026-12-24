--- Layout and settings of the player.
---
--- Both live in KVP on the player's computer, not in the database: it is taste, depends on the screen and is
--- none of the server's business.
---
---   te_hud:layout    JSON string of the UI. Lua does NOT read it, it only hands it back on 'ready'
---                    (NUI-CONTRACT.md, section 5). Missing = the player follows the server's default layout.
---   te_hud:settings  the part Lua has to know (minimap, unit, modules).

local KVP_LAYOUT   = 'te_hud:layout'
local KVP_SETTINGS = 'te_hud:settings'

-- KVP does not take more without it showing; a layout is a few kB.
local MAX_LAYOUT_BYTES = 64 * 1024
local MAX_MODULES      = 128

local SHAPES = { sharp = true, soft = true, round = true }
local MODES  = { always = true, vehicle = true, off = true }
local UNITS  = { kmh = true, mph = true }

local function defaults()
    return {
        minimapShape = 'sharp',
        minimapMode  = 'always',
        minimapX     = 0.0,
        minimapScale = 1.0,
        minimapY     = 0.0,
        hideGtaBars  = true,
        speedUnit    = UNITS[Config.SpeedUnit] and Config.SpeedUnit or 'kmh',
        targetColor  = false,   -- false: ox_target uses its default colour
        targetScale  = 1.0,
        speedoPassenger = true, -- speedometer as a passenger too
        modules      = {},
    }
end

--- Take over only known fields with allowed values. The table comes from the UI or from a file on the player's
--- computer; whatever does not fit falls back to the previous value.
local function sanitize(input, base)
    local out = base or defaults()
    if type(input) ~= 'table' then return out end

    if SHAPES[input.minimapShape] then out.minimapShape = input.minimapShape end
    if MODES[input.minimapMode] then out.minimapMode = input.minimapMode end
    -- Offset of the minimap as a share of the screen width/height (positive = to the right or upwards).
    -- Size of the minimap as a factor (1.0 = as the game draws it).
    if type(input.minimapScale) == 'number' then out.minimapScale = math.max(0.5, math.min(2.0, input.minimapScale)) end
    if type(input.minimapX) == 'number' then out.minimapX = math.max(-1.0, math.min(1.0, input.minimapX)) end
    if type(input.minimapY) == 'number' then out.minimapY = math.max(-1.0, math.min(1.0, input.minimapY)) end
    if UNITS[input.speedUnit] then out.speedUnit = input.speedUnit end
    if type(input.hideGtaBars) == 'boolean' then out.hideGtaBars = input.hideGtaBars end
    if type(input.targetColor) == 'string' and input.targetColor:match('^#%x%x%x%x%x%x$') then out.targetColor = input.targetColor end
    if type(input.targetScale) == 'number' then out.targetScale = math.max(0.7, math.min(1.6, input.targetScale)) end
    if type(input.speedoPassenger) == 'boolean' then out.speedoPassenger = input.speedoPassenger end

    if type(input.modules) == 'table' then
        local modules, count = {}, 0
        for id, visible in pairs(input.modules) do
            if type(id) == 'string' and type(visible) == 'boolean' then
                modules[id] = visible
                count = count + 1
                if count >= MAX_MODULES then break end
            end
        end
        out.modules = modules
    end

    return out
end

local function load()
    local raw = GetResourceKvpString(KVP_SETTINGS)
    if not raw or raw == '' then return defaults() end

    local ok, decoded = pcall(json.decode, raw)
    return sanitize(ok and decoded or nil)
end

Hud.settings = load()

-- Is there a preview that is not saved yet? (callback 'settings')
local previewing = false

--- Apply new settings: start/stop modules, minimap and speedometer follow through the signal 'settings'.
---@param input table  settings as in the contract (whole or in part)
---@param save boolean store in KVP; without it is only the live preview
function Hud.applySettings(input, save)
    local old = Hud.settings

    -- Build on a copy of the current state: the preview may only send the one field that is changing.
    local base = {
        minimapShape = old.minimapShape,
        minimapMode  = old.minimapMode,
        minimapX     = old.minimapX,
        minimapScale = old.minimapScale,
        minimapY     = old.minimapY,
        hideGtaBars  = old.hideGtaBars,
        speedUnit    = old.speedUnit,
        targetColor  = old.targetColor,
        targetScale  = old.targetScale,
        speedoPassenger = old.speedoPassenger,
        modules      = old.modules,
    }

    Hud.settings = sanitize(input, base)

    if save then
        SetResourceKvp(KVP_SETTINGS, json.encode(Hud.settings))
        previewing = false
    else
        previewing = true
    end

    Hud.refreshModules()
    Hud.emit('settings', Hud.settings, old, save == true)
end

--- Discard the preview: back to the saved state. Called when edit mode closes without saving.
function Hud.revertSettings()
    if not previewing then return end
    previewing = false

    local old = Hud.settings
    Hud.settings = load()
    Hud.refreshModules()
    Hud.emit('settings', Hud.settings, old)
end

--- The saved layout string or false (then the default layout of the UI applies).
function Hud.getLayout()
    local raw = GetResourceKvpString(KVP_LAYOUT)
    if not raw or raw == '' then return false end
    return raw
end

--- layout false: the player follows the server's default again (nothing of their own stored).
function Hud.saveLayout(layout)
    if layout == false then
        local previous = GetResourceKvpString(KVP_LAYOUT)
        if previous and previous ~= '' then SetResourceKvp(KVP_LAYOUT .. ':prev', previous) end
        DeleteResourceKvp(KVP_LAYOUT)
        return true
    end
    if type(layout) ~= 'string' or #layout > MAX_LAYOUT_BYTES then return false end

    -- Keep the previous state for one generation. If something does go wrong with a HUD update, the player's
    -- layout is not lost: 'te_hud:layout:prev' can be restored.
    local previous = GetResourceKvpString(KVP_LAYOUT)
    if previous and previous ~= '' and previous ~= layout then
        SetResourceKvp(KVP_LAYOUT .. ':prev', previous)
    end

    SetResourceKvp(KVP_LAYOUT, layout)
    return true
end
