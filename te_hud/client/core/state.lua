--- State of the HUD and the module management.
---
--- ONE table 'Hud' for the whole resource. Every file attaches its functions here; there is no second
--- collection point.
---
--- Ground rule for performance: nobody calls 'SendNUIMessage' for state values himself. Everything goes through
--- 'Hud.set', which compares against the last state, collects changes and sends them after ~50 ms as ONE
--- 'state' message (NUI-CONTRACT.md, section 2). A tick that touches ten values, one of which changed, thus costs
--- one message with one field.
Hud = {}

Hud.loaded    = false   -- character loaded (te_bridge)
Hud.ready     = false   -- the UI reported 'ready'
Hud.hidden    = false   -- hidden by HideHud or '/hud'
Hud.manual    = false   -- hidden by '/hud'
Hud.cinema    = false   -- cinema mode
Hud.inVehicle = false   -- sits in a vehicle (also as a passenger)

local FLUSH_MS = Config.Intervals.flush
local SLOW_MS  = Config.Intervals.slow

local state        = {}     -- current state, keys as in the contract
local dirty        = {}     -- keys not sent yet
local flushPending = false

-- ---------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------

--- Deep comparison. The tables in the state are small (voice, veh, mech, ext), hence no cycle protection.
local function same(a, b)
    if a == b then return true end
    if type(a) ~= 'table' or type(b) ~= 'table' then return false end

    for k, v in pairs(a) do
        if not same(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

local function flush()
    flushPending = false
    if not Hud.ready then return end

    local data, any = {}, false
    for key in pairs(dirty) do
        data[key] = state[key]
        dirty[key] = nil
        any = true
    end

    if any then
        SendNUIMessage({ action = 'state', data = data })
    end
end

--- Set a state value. Returns 'true' if it changed.
---
--- ALWAYS BUILD TABLES ANEW, never modify the one passed last and pass it again: the state holds the reference,
--- comparing the table with itself would find no change. To swap only some fields, use 'Hud.patch'.
---
--- 'nil' becomes 'false' - JSON has no nil, the contract asks for 'false' for "does not exist right now".
function Hud.set(key, value)
    if value == nil then value = false end
    if same(state[key], value) then return false end

    state[key] = value
    dirty[key] = true

    -- Without a UI only remember; 'ready' triggers 'Hud.full'.
    if Hud.ready and not flushPending then
        flushPending = true
        SetTimeout(FLUSH_MS, flush)
    end
    return true
end

function Hud.get(key)
    return state[key]
end

--- Merge fields into a table value (shallow copy, then 'Hud.set').
function Hud.patch(key, fields)
    local current = state[key]
    local copy = {}
    if type(current) == 'table' then
        for k, v in pairs(current) do copy[k] = v end
    end
    for k, v in pairs(fields) do copy[k] = v end
    return Hud.set(key, copy)
end

--- Send the whole state again (after 'ready', so also after a reload of the UI).
function Hud.full()
    if not Hud.ready then return end

    local data = {}
    for key, value in pairs(state) do
        data[key] = value
        dirty[key] = nil
    end
    SendNUIMessage({ action = 'state', data = data })
end

-- ---------------------------------------------------------------------------
-- Internal signals
-- ---------------------------------------------------------------------------
-- A few places have to know about each other (minimap about the vehicle, speedometer about the settings). A
-- list of functions is enough for that; 'TriggerEvent' would go through the event layer of FiveM and could be
-- triggered from outside.
--
-- Signals: 'loaded'(bool), 'ready'(), 'visible'(bool), 'settings'(new, old),
--          'vehicle'(bool, entity), 'cinema'(bool)

local hooks = {}

function Hud.on(name, fn)
    local list = hooks[name]
    if not list then
        list = {}
        hooks[name] = list
    end
    list[#list + 1] = fn
end

function Hud.emit(name, ...)
    local list = hooks[name]
    if not list then return end
    for i = 1, #list do
        list[i](...)
    end
end

--- A net event only the server may trigger (a local TriggerEvent has an
--- empty 'source').
function Hud.onServer(name, fn)
    RegisterNetEvent(name, function(...)
        if source == '' then return end
        fn(...)
    end)
end

-- ---------------------------------------------------------------------------
-- Visibility
-- ---------------------------------------------------------------------------

-- 'hidden' is set by other scripts (HideHud, freecam ...), 'manual' by the player with '/hud'
-- (modules/cinema.lua). Separate, so one does not show again what the other hid.
local flags = { loaded = false, paused = false, hidden = false, manual = false }

--- 'visible' follows from four reasons that come and go independently: player loaded, pause menu, HideHud,
--- '/hud'.
function Hud.flag(name, value)
    value = value and true or false
    if flags[name] == value then return end

    flags[name] = value
    Hud.hidden = flags.hidden or flags.manual

    -- The signal comes on EVERY change of a reason, even if 'visible' stays the same (HideHud during the pause
    -- menu): the minimap depends on 'hidden', not on 'visible'.
    local visible = flags.loaded and not flags.paused and not Hud.hidden
    Hud.set('visible', visible)
    Hud.emit('visible', visible)
end

--- One of the reasons above ('loaded', 'paused', 'hidden', 'manual'). The chat only follows the pause menu.
function Hud.flagged(name)
    return flags[name] == true
end

--- Is anything on display right now? As long as not, the loops check nothing.
function Hud.shown()
    return state.visible == true and not Hud.cinema
end

-- ---------------------------------------------------------------------------
-- Modules
-- ---------------------------------------------------------------------------
-- A module is a data source:
--
--   Hud.module({
--       id    = 'status',
--       keys  = { 'health', 'armor' },  -- state keys it fills
--       start = function() end,         -- once loaded AND at least one key visible
--       stop  = function() end,
--       update = function() end,        -- settings changed, module stays on
--       tick  = function(ped, now) end, -- optional, runs in the ONE slow loop
--       every = 500,                    -- tick interval in ms
--       idle  = false,                  -- true: tick rests (e.g. unarmed)
--   })
--
-- Without 'keys' the module always runs while the player is loaded.
-- Modules with events (money, voice) have no tick and cost nothing.

local modules = {}   -- id -> def
local order   = {}   -- in load order
local tickers = {}   -- active modules with a tick
local looping = false

-- The UI switches modules through 'settings.modules[id]'. Mostly the id is the state key itself; where a
-- component of the UI shows several keys, the mapping is here. A key is checked as long as any component
-- showing it is visible.
Hud.groups = {
    -- Names as in web/src/hud/registry.js ('module'): the speedometer needs the whole veh object, street and
    -- district are shown in the compass.
    speedo  = { 'veh' },
    compass = { 'street', 'area' },
}

local groupsOf = nil   -- key -> { group id, ... }
local wanted   = {}    -- cache for Hud.wants

local function buildGroups()
    groupsOf = {}
    for group, keys in pairs(Hud.groups) do
        for i = 1, #keys do
            local list = groupsOf[keys[i]]
            if not list then
                list = {}
                groupsOf[keys[i]] = list
            end
            list[#list + 1] = group
        end
    end
end

--- Should this state key be filled right now?
--- No only if the player has hidden every component showing it.
function Hud.wants(key)
    local cached = wanted[key]
    if cached ~= nil then return cached end

    local mods = Hud.settings and Hud.settings.modules or {}
    local result

    if mods[key] == true then
        result = true
    else
        local off = mods[key] == false
        local groups = groupsOf and groupsOf[key]
        if groups then
            for i = 1, #groups do
                local value = mods[groups[i]]
                if value == true then
                    off = false
                    break
                elseif value == false then
                    off = true
                end
            end
        end
        result = not off
    end

    wanted[key] = result
    return result
end

local function moduleWanted(def)
    if not Hud.loaded then return false end
    if not def.keys then return true end
    for i = 1, #def.keys do
        if Hud.wants(def.keys[i]) then return true end
    end
    return false
end

local function call(def, name)
    local fn = def[name]
    if not fn then return end
    local ok, err = pcall(fn)
    if not ok then
        print(('[te_hud] module %s, %s: %s'):format(def.id, name, err))
    end
end

--- The one slow loop. It only runs while there is something to tick and rests while the HUD is not visible
--- (pause menu, HideHud, cinema mode).
local function runLoop()
    if looping then return end
    looping = true

    CreateThread(function()
        while #tickers > 0 do
            local step = SLOW_MS

            if Hud.shown() then
                local now = GetGameTimer()
                local ped = PlayerPedId()

                for i = 1, #tickers do
                    local def = tickers[i]
                    if def then
                        -- 20 ms headroom: Wait() never hits the interval exactly.
                        if now - def.last >= def.every - 20 then
                            def.last = now
                            -- An error in one module must not end the loop, otherwise the whole
                            -- HUD stands still.
                            local ok, err = pcall(def.tick, ped, now)
                            if not ok then
                                print(('[te_hud] module %s, tick: %s'):format(def.id, err))
                            end
                        end
                        if def.every < step then step = def.every end
                    end
                end
            end

            Wait(step)
        end
        looping = false
    end)
end

local function rebuildTickers()
    local list = {}
    for i = 1, #order do
        local def = order[i]
        if def.active and def.tick and not def.idle then
            list[#list + 1] = def
        end
    end
    tickers = list

    if #tickers > 0 then runLoop() end
end

function Hud.module(def)
    def.active = false
    def.last   = 0
    def.every  = def.every or SLOW_MS
    def.idle   = def.idle or false

    modules[def.id] = def
    order[#order + 1] = def
    return def
end

--- Let the tick of a module rest or wake it (on foot). Only for a module an event wakes again.
function Hud.idle(id, idle)
    local def = modules[id]
    if not def then return end

    idle = idle and true or false
    if def.idle == idle then return end

    def.idle = idle
    def.last = 0
    rebuildTickers()
end

--- After every change of loaded state or settings: start or stop modules, or inform them about the change.
function Hud.refreshModules()
    if not groupsOf then buildGroups() end
    wanted = {}

    for i = 1, #order do
        local def = order[i]
        local want = moduleWanted(def)

        if want and not def.active then
            def.active = true
            def.last = 0
            call(def, 'start')
        elseif not want and def.active then
            def.active = false
            call(def, 'stop')
        elseif want then
            call(def, 'update')
        end
    end

    rebuildTickers()
end

-- Base state: with the first 'state' the UI gets a value for every key, even if the player is not loaded yet.
Hud.set('visible', false)
Hud.set('cinema', false)
