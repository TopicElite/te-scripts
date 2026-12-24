-- The site: roller doors, status display, shots, siren, police marking.

Lab = { inside = false }

-- Last value of GlobalState.teHumaneLabs, kept by the state bag handler below: the site loop reads it every
-- frame during a heist, a GlobalState read decodes the whole table each time. Read only, do not change it.
local stateCache

function Lab.State()
    if stateCache == nil then stateCache = GlobalState.teHumaneLabs end
    return stateCache or { phase = 'idle', alarm = 0, stage = 0 }
end

function Lab.Loot()
    return GlobalState.teHumaneLabsLoot or { crates = {}, lockers = {} }
end

-- ---------------------------------------------------------------- Roller doors

local doorKeys = {}

local function doors(open)
    for i, pos in ipairs(Config.Doors.list) do
        local key = doorKeys[i]
        if not key then
            key = joaat(('te_humanelabs_door_%d'):format(i))
            if not IsDoorRegisteredWithSystem(key) then
                AddDoorToSystem(key, Config.Doors.model, pos.x, pos.y, pos.z, false, false, false)
            end
            doorKeys[i] = key
        end

        DoorSystemSetDoorState(key, open and 0 or 1, false, false)
        DoorSystemSetOpenRatio(key, open and 1.0 or 0.0, false, false)
    end
end

local sirenOn   -- further down, the state bag handler already needs it

-- ---------------------------------------------------------------- Status display

local camsUntil = 0
local lastStatus   -- what the display shows now (JSON), only changes go to the NUI

local function sendStatus(data)
    local key = json.encode(data)
    if key == lastStatus then return end
    lastStatus = key
    Nui.Status(data)
end

local function status()
    local st = Lab.State()
    if not Lab.inside or st.phase ~= 'breached' then
        sendStatus(nil)
        return
    end

    sendStatus({
        alarm   = st.alarm,
        stage   = st.stage,
        cameras = st.cameras,
        camsLeft = math.max(0, math.floor((camsUntil - GetGameTimer()) / 1000)),
    })
end

AddStateBagChangeHandler('teHumaneLabs', 'global', function(_, _, value)
    if type(value) ~= 'table' then
        stateCache = nil
        return
    end
    stateCache = value

    camsUntil = GetGameTimer() + (value.camsLeft or 0) * 1000

    if Lab.inside then doors(value.doors == true) end
    -- Who only arrives during the full alarm hears the siren too.
    local loud = value.phase == 'breached' and (value.stage or 0) >= 3
    CreateThread(function() sirenOn(loud) end)
    -- The display reads the new state itself; the handler runs before the write.
    SetTimeout(0, status)
end)

-- Entry and exit, display, shots. Far away the loop sleeps.
CreateThread(function()
    -- Entering the site places the crate stacks (te_bridge target), so wait for te_bridge first.
    TE.waitForBridge()
    local lastShot = 0

    while true do
        local ped = PlayerPedId()
        local distance = #(GetEntityCoords(ped) - Config.Lab.center)
        local inside = distance <= Config.Lab.radius

        if inside ~= Lab.inside then
            Lab.inside = inside
            if inside then doors(Lab.State().doors == true) end
            status()
            TriggerEvent('te_humanelabs:zone', inside)
        end

        local st = Lab.State()
        local wait = inside and 250 or 2500

        if inside and (st.phase == 'contract' or st.phase == 'breached') then
            wait = 0
            if IsPedShooting(ped) and GetGameTimer() - lastShot > 1000 then
                lastShot = GetGameTimer()
                TriggerServerEvent('te_humanelabs:shot')
            end
        end

        Wait(wait)
    end
end)

-- Refresh the time left of the cameras every few seconds.
CreateThread(function()
    while true do
        Wait(5000)
        if Lab.inside then status() end
    end
end)

-- ---------------------------------------------------------------- Siren

local siren = false

function sirenOn(on)
    if on == siren then return end
    siren = on

    if on then
        PrepareAlarm('FIB_05_BIOTECH_LAB_ALARMS')
        local tries = 0
        while not PrepareAlarm('FIB_05_BIOTECH_LAB_ALARMS') and tries < 20 do
            Wait(100)
            tries = tries + 1
        end
        StartAlarm('FIB_05_BIOTECH_LAB_ALARMS', false)
    else
        StopAlarm('FIB_05_BIOTECH_LAB_ALARMS', true)
    end
end

RegisterNetEvent('te_humanelabs:siren', function(on) sirenOn(on == true) end)

-- ---------------------------------------------------------------- Police

local policeBlips = {}

local function clearPolice()
    for _, blip in ipairs(policeBlips) do
        if DoesBlipExist(blip) then RemoveBlip(blip) end
    end
    policeBlips = {}
end

RegisterNetEvent('te_humanelabs:policeBlip', function(minutes)
    if not FW.IsPolice() then return end
    clearPolice()

    local c = Config.Lab.center
    local area = AddBlipForRadius(c.x, c.y, c.z, 160.0)
    SetBlipColour(area, 1)
    SetBlipAlpha(area, 90)

    local point = AddBlipForCoord(c.x, c.y, c.z)
    SetBlipSprite(point, 499)
    SetBlipColour(point, 1)
    SetBlipFlashes(point, true)
    SetBlipAsShortRange(point, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(TE.locale('blip_alarm'))
    EndTextCommandSetBlipName(point)

    policeBlips = { area, point }
    SetTimeout((minutes or 15) * 60000, clearPolice)
end)

RegisterNetEvent('te_humanelabs:ended', function()
    sirenOn(false)
    clearPolice()
    if Lab.inside then doors(false) end
    status()
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    sirenOn(false)
    clearPolice()
end)
