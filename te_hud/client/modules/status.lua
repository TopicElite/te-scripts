--- Health, armour, air under water (natives), hunger and thirst (te_bridge area needs), alcohol, intoxication
--- and stress (state bags).

local floor, ceil = math.floor, math.ceil

local function percent(value)
    value = floor(value + 0.5)
    if value < 0 then return 0 end
    if value > 100 then return 100 end
    return value
end

-- ---------------------------------------------------------------------------
-- Body: tick in the slow loop
-- ---------------------------------------------------------------------------

local playerId = PlayerId()
local AIR_FACTOR = 100.0 / Config.UnderwaterSeconds

Hud.set('health', 100)
Hud.set('armor', 0)
Hud.set('stamina', 100)
Hud.set('underwater', false)

Hud.module({
    id    = 'status',
    keys  = { 'health', 'armor', 'stamina' },
    every = Config.Intervals.slow,

    tick = function(ped)
        if Hud.wants('health') then
            -- GTA counts 100-200 (below 100 = dead); a script can raise the upper limit, so do not count on a
            -- fixed 200.
            local max = GetEntityMaxHealth(ped) - 100
            if max > 0 then
                Hud.set('health', percent((GetEntityHealth(ped) - 100) / max * 100))
            else
                Hud.set('health', 0)
            end
        end

        if Hud.wants('armor') then
            Hud.set('armor', percent(GetPedArmour(ped)))
        end

        -- The key 'stamina' stays (the players' layouts depend on the widget id), but only shows the air now:
        -- there is no stamina on the server. Above water it is at 100 and the display is gone.
        if Hud.wants('stamina') then
            if IsPedSwimmingUnderWater(ped) then
                -- Air supply in seconds; turns negative while drowning.
                Hud.set('underwater', true)
                Hud.set('stamina', percent(GetPlayerUnderwaterTimeRemaining(playerId) * AIR_FACTOR))
            else
                Hud.set('underwater', false)
                Hud.set('stamina', 100)
            end
        end
    end,
})

-- ---------------------------------------------------------------------------
-- Down: medical scripts write their countdown at the bottom of the screen
-- ---------------------------------------------------------------------------

if Config.HideStatusWhenDown ~= false then
    Hud.set('down', false)

    Hud.module({
        id    = 'down',
        every = Config.Intervals.slow,
        stop  = function() Hud.set('down', false) end,
        tick  = function() Hud.set('down', exports.te_bridge:isPlayerDown() == true) end,
    })
end

-- ---------------------------------------------------------------------------
-- Needs: hunger and thirst through te_bridge (area needs), from its event te_bridge:needsChanged
-- ---------------------------------------------------------------------------
-- No polling: te_bridge sends the event whenever a value changes (it listens to the framework). Read once
-- when the module starts, for the values from before.

local NEEDS = { hunger = true, thirst = true, drunk = true, high = true, stress = true }
local FROM_BRIDGE = { 'hunger', 'thirst' }
local bridge = exports.te_bridge

Hud.set('hunger', 100)
Hud.set('thirst', 100)
Hud.set('drunk', 0)
Hud.set('high', 0)
Hud.set('stress', 0)

-- rounded up as before: 0 means really empty, not "below half a percent"
local function showNeed(name, value)
    if value ~= nil and Hud.wants(name) then Hud.set(name, percent(ceil(value))) end
end

-- changes = { hunger = 87.5, thirst = … }, only the needs that changed (one event per framework report)
AddEventHandler('te_bridge:needsChanged', function(changes)
    if type(changes) ~= 'table' then return end
    if changes.hunger then showNeed('hunger', tonumber(changes.hunger)) end
    if changes.thirst then showNeed('thirst', tonumber(changes.thirst)) end
end)

-- getNeed reads te_bridge's cache, no framework call
local function readAll()
    for _, name in ipairs(FROM_BRIDGE) do showNeed(name, bridge:getNeed(name)) end
end

-- start: loaded; update: a display may have been switched on again
Hud.module({
    id     = 'needs',
    keys   = { 'hunger', 'thirst', 'drunk', 'high', 'stress' },
    start  = readAll,
    update = readAll,
})

-- ---------------------------------------------------------------------------
-- Alcohol, intoxication, stress: state bags of the own player
-- ---------------------------------------------------------------------------
-- Scripts that keep such a value set it on the player (Config.StatusBags: bag name, display, full at). The
-- handlers only run when a value changes. Without such a script the displays stay at 0 (switch them off in
-- Config.Disabled).

local bagOwner = 'player:' .. GetPlayerServerId(PlayerId())

for bag, target in pairs(Config.StatusBags or {}) do
    local function apply(value)
        local max = tonumber(target.max) or 100
        Hud.set(target.key, percent((tonumber(value) or 0) / max * 100))
    end

    AddStateBagChangeHandler(bag, bagOwner, function(_, _, value)
        apply(value)
    end)

    apply(LocalPlayer.state[bag])
end

--- Sets a status value from outside (export SetStatus), for a script that keeps such a value
--- without a state bag.
function Hud.setStatus(name, value)
    if not NEEDS[name] then return false end
    Hud.set(name, percent(tonumber(value) or 0))
    return true
end
