-- Dry inside a shell: rain would fall through the shell. The weather script of the server is paused with the
-- local client events of Config.Weather (e.g. qb-weathersync:client:DisableSync / EnableSync) while the player is
-- in a shell; without them only the wetness of the player is cleared.

local DRY_WEATHER = 'EXTRASUNNY'

local dry = false
local spawning = false

local function setDry(on)
    if on == dry then return end
    dry = on

    local events = Config.Weather or {}
    if not on then
        if (events.enableSync or '') ~= '' then TriggerEvent(events.enableSync) end
        return
    end

    if (events.disableSync or '') ~= '' then
        TriggerEvent(events.disableSync)
        SetWeatherTypeNowPersist(DRY_WEATHER)
    end
    ClearPedWetness(PlayerPedId())
end

local spawnShell = SpawnShell
local removeShell = RemoveShell

function RemoveShell()
    removeShell()
    if not spawning then setDry(false) end
end

function SpawnShell(house)
    spawning = true
    local ok, reason = spawnShell(house)
    spawning = false

    if ok and (InsideHouse or (house and house.shell_spawn)) then
        setDry(true)
    else
        setDry(false)
    end

    return ok, reason
end
