-- The three ways in, as options of the target.

local busy = false

local function open()
    local p = Lab.State().phase
    return p == 'contract' or p == 'breached'
end

local function guard(fn)
    return function(...)
        if busy then return Notify(TE.locale('busy'), 'error') end
        busy = true
        local ok, err = pcall(fn, ...)
        busy = false
        if not ok then print(('^1[te_humanelabs] %s^7'):format(tostring(err))) end
    end
end

-- ---------------------------------------------------------------- Lab employee

local scientist, scientistSpot

local function removeScientist()
    if scientist and DoesEntityExist(scientist) then
        exports.te_bridge:removeTargetEntity(scientist)
        DeleteEntity(scientist)
    end
    scientist, scientistSpot = nil, nil
end

local takeCard = guard(function()
    local answer = TE.callback.await('te_humanelabs:keycard:begin')
    if not answer or not answer.ok then return NotifyReason(answer) end

    if scientist and DoesEntityExist(scientist) then
        TaskHandsUp(scientist, answer.ms + 1500, PlayerPedId(), -1, true)
    end

    if not Progress(answer.ms, TE.locale('progress_take')) then return end

    local done = TE.callback.await('te_humanelabs:keycard:finish')
    if done and done.ok then Notify(done.message, 'success') else NotifyReason(done) end
end)

local function placeScientist(index)
    removeScientist()

    local spot = Config.Keycard.spots[index]
    local model = spot and TE.requestModel(Config.Keycard.model)
    if not model then return end

    local ped = CreatePed(4, model, spot.x, spot.y, spot.z - 1.0, spot.w, false, true)
    SetModelAsNoLongerNeeded(model)
    SetBlockingOfNonTemporaryEvents(ped, true)
    SetEntityInvincible(ped, true)
    FreezeEntityPosition(ped, true)
    TaskStartScenarioInPlace(ped, 'WORLD_HUMAN_AA_COFFEE', 0, true)

    exports.te_bridge:addTargetEntity(ped, {
        {
            name        = 'te_humanelabs:keycard',
            label       = TE.locale('target_keycard'),
            icon        = 'fa-solid fa-id-badge',
            distance    = 2.5,
            canInteract = function() return IsPedArmed(PlayerPedId(), 4) end,
            onSelect    = takeCard,
        },
    })

    scientist, scientistSpot = ped, index
end

-- The employee stands while the contract runs and he still has his card.
CreateThread(function()
    while true do
        local index = Lab.inside and Lab.State().keycard or nil

        if index and index ~= scientistSpot then placeScientist(index)
        elseif not index and scientist then removeScientist() end

        Wait(2000)
    end
end)

-- ---------------------------------------------------------------- Reader

local useReader = guard(function()
    local answer = TE.callback.await('te_humanelabs:reader')
    if answer and answer.ok then Notify(answer.message, 'success') else NotifyReason(answer) end
end)

-- ---------------------------------------------------------------- Ventilation shaft

local function crawl(to)
    DoScreenFadeOut(500)
    while not IsScreenFadedOut() do Wait(10) end

    local ped = PlayerPedId()
    SetEntityCoords(ped, to.x, to.y, to.z - 1.0, false, false, false, false)
    SetEntityHeading(ped, to.w or 0.0)
    Wait(600)

    DoScreenFadeIn(700)
end

local useVent = guard(function(inward)
    if inward then
        local answer = TE.callback.await('te_humanelabs:vent:begin')
        if not answer or not answer.ok then return NotifyReason(answer) end

        if answer.round then
            local result = Games.Play(answer.round, {
                title  = TE.locale('game_vent'),
                anchor = Config.Vent.outside.xyz,
                leash  = 5.0,
                anim   = { dict = 'mini@repair', clip = 'fixing_a_ped', flag = 1 },
            })
            if result.why == 'silent' and not Games.Available() then return Notify(TE.locale('no_hud'), 'error') end

            local settled = TE.callback.await('te_humanelabs:vent:finish', answer.round.id, result)
            if not settled or not settled.ok then return NotifyReason(settled) end
        end
    end

    local way = TE.callback.await('te_humanelabs:vent:crawl', inward)
    if not way or not way.ok then return NotifyReason(way) end

    Notify(TE.locale('vent_through'), 'info')
    crawl(way.to)
end)

-- ---------------------------------------------------------------- Roller door motor

local useDrill = guard(function()
    local answer = TE.callback.await('te_humanelabs:drill:begin')
    if not answer or not answer.ok then return NotifyReason(answer) end

    local ok = Progress(answer.ms, TE.locale('drill_progress'), {
        dict = 'anim@heists@fleeca_bank@drilling', clip = 'drill_straight_idle', flag = 1,
    })
    if not ok then return end

    local done = TE.callback.await('te_humanelabs:drill:finish')
    if done and done.ok then Notify(done.message, 'success') else NotifyReason(done) end
end)

-- ---------------------------------------------------------------- Points

CreateThread(function()
    -- After `restart te_bridge` this client may start te_humanelabs before te_bridge (addTargetPoint & co.).
    TE.waitForBridge()
    exports.te_bridge:addTargetPoint('te_humanelabs:reader', Config.Keycard.reader, { {
            name = 'te_humanelabs:reader', label = TE.locale('target_reader'), icon = 'fa-solid fa-id-card',
            distance = 2.0,
            canInteract = function() return open() and not Lab.State().doors end,
            onSelect = function() useReader() end,
        } })

    exports.te_bridge:addTargetPoint('te_humanelabs:vent', Config.Vent.outside.xyz, { {
            name = 'te_humanelabs:vent', label = TE.locale('target_vent'), icon = 'fa-solid fa-scissors',
            distance = 2.0,
            canInteract = function() return open() end,
            onSelect = function() useVent(true) end,
        } })

    exports.te_bridge:addTargetPoint('te_humanelabs:vent_back', Config.Vent.inside.xyz, { {
            name = 'te_humanelabs:vent_back', label = TE.locale('target_vent_back'), icon = 'fa-solid fa-person-walking-arrow-right',
            distance = 2.0,
            canInteract = function() return open() and Lab.State().vent end,
            onSelect = function() useVent(false) end,
        } })

    exports.te_bridge:addTargetPoint('te_humanelabs:drill', Config.Drill.spot, { {
            name = 'te_humanelabs:drill', label = TE.locale('target_drill'), icon = 'fa-solid fa-screwdriver',
            distance = 2.0,
            canInteract = function() return open() and not Lab.State().doors end,
            onSelect = function() useDrill() end,
        } })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    removeScientist()
end)
