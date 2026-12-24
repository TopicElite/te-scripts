-- Calibrating a prop in the hand otherwise costs a restart per attempt:
-- change a value, restart, look, start over. And the values only ever fit the
-- pose they were measured in - the same wheel sits right in the walking pose
-- and crooked in the work animation.
--
-- So here you measure IN the animation that will actually run, and see the
-- change immediately. '/mechanic_grip preset wheel' switches the part, at the
-- end '/mechanic_grip show' prints the finished line for your config/config.lua.
--
-- Only present in debug mode.

if not Config.Debug then return end

local SPRAY = 'spray'

local active = false
local generation = 0
local target = SPRAY
local prop = nil
local stopMist = nil

--- Say what happened - on screen AND in the console.
---
--- With 'print' only, anyone without the F8 console open types a command and
--- sees nothing: neither the result nor the hint that an argument is missing.
local function say(text, ...)
    local line = select('#', ...) > 0 and text:format(...) or text

    print('[te_mechanic] grip: ' .. line)

    -- Through the same path as every other message of the resource. A debug
    -- tool is no reason for a second kind of in-game notification - and
    -- ox_lib should not appear here at all.
    Notify.raw('inform', 'grip: ' .. line)
end

local function preset()
    return Config.Carry.presets[target]
end

local function effect()
    return Config.PaintBooth.sprayEffect
end

--- The pose in which this part is actually used later.
local function animFor()
    if target == SPRAY then return Config.PaintBooth.sprayAnim end
    return preset().anim or Config.Carry.workAnim
end

local function attachProp()
    if prop and DoesEntityExist(prop) then
        DeleteEntity(prop)
        prop = nil
    end

    local config = preset()
    local model = joaat(config.model)

    if not TE.requestModel(model, 5000) then
        print(('[te_mechanic] grip: %s could not be loaded'):format(config.model))
        return
    end

    local ped = PlayerPedId()
    prop = CreateObject(model, GetEntityCoords(ped), true, true, false)

    AttachEntityToEntity(prop, ped,
        GetPedBoneIndex(ped, config.bone or Config.Carry.defaultBone),
        config.pos.x, config.pos.y, config.pos.z,
        config.rot.x, config.rot.y, config.rot.z,
        true, true, false, true, 1, true)

    SetModelAsNoLongerNeeded(model)
end

--- Rebuild so a changed number is visible immediately. The mist has to go too:
--- it is attached to the prop, which no longer exists after the switch.
local function rebuild()
    if not active then return end

    if stopMist then
        stopMist()
        stopMist = nil
    end

    attachProp()

    if target == SPRAY and PaintBooth.loadEffect() then
        stopMist = PaintBooth.mist({ r = 200, g = 40, b = 40 })
    end
end

local function playAnim()
    local anim = animFor()
    if not anim then return end

    if not TE.requestAnimDict(anim.dict, 5000) then
        print(('[te_mechanic] grip: anim %s missing'):format(anim.dict))
        return
    end

    generation = generation + 1
    local mine = generation

    CreateThread(function()
        while active and generation == mine do
            local ped = PlayerPedId()

            if not IsEntityPlayingAnim(ped, anim.dict, anim.clip, 3) then
                TaskPlayAnim(ped, anim.dict, anim.clip, 4.0, -4.0, -1,
                    anim.flag or 1, 0, false, false, false)
            end

            Wait(250)
        end

        if generation == mine then ClearPedTasks(PlayerPedId()) end
    end)
end

local function start()
    active = true

    playAnim()
    rebuild()

    say('on for %s. preset|pos|rot|bone|show, for spray also nozzle|aim', target)
end

local function stop()
    active = false

    if stopMist then
        stopMist()
        stopMist = nil
    end

    if prop and DoesEntityExist(prop) then
        DeleteEntity(prop)
        prop = nil
    end

    say('off')
end

--- Clear everything attached to the player.
---
--- Not just our own prop: measuring with several tools - a staff script, for
--- example - can leave one stuck in the hand that grip.lua never created and
--- does not know. 'stop' alone did not help, and without a grip it stayed until
--- the next respawn.
---
--- So EVERY attached object goes here, whoever created it - if need be also the
--- tool of a running work step. This is a debug command, and an empty hand is
--- worth more there than consideration.
local function clearAll()
    stop()

    local ped = PlayerPedId()
    local removed = 0

    for _, object in ipairs(GetGamePool('CObject')) do
        if DoesEntityExist(object) and IsEntityAttachedToEntity(object, ped) then
            -- Detach first and claim it as our own entity: an object owned by
            -- someone else cannot be deleted otherwise.
            DetachEntity(object, true, true)
            SetEntityAsMissionEntity(object, true, true)
            DeleteEntity(object)
            removed = removed + 1
        end
    end

    ClearPedTasks(ped)
    ClearPedSecondaryTask(ped)

    say('%d object(s) cleared, animation stopped', removed)
end

local function listPresets()
    local names = {}
    for name in pairs(Config.Carry.presets) do names[#names + 1] = name end
    table.sort(names)

    say(table.concat(names, ', '))
end

local function switchTo(name)
    if not Config.Carry.presets[name] then
        say('%s does not exist', tostring(name))
        return listPresets()
    end

    target = name

    if not active then return start() end

    -- Different pose, different fit: the old animation must go, otherwise the
    -- new part is measured in the pose of the old one.
    ClearPedTasks(PlayerPedId())
    playAnim()
    rebuild()

    print(('[te_mechanic] grip: now %s'):format(target))
end

local function show()
    local config = preset()
    local anim = animFor()

    print('[te_mechanic] --- config/config.lua, Config.Carry.presets ---')
    print(("        %-8s = { model = '%s', pos = { x = %.4f, y = %.4f, z = %.4f }, rot = { x = %.2f, y = %.2f, z = %.2f }, bone = %d },")
        :format(target, config.model, config.pos.x, config.pos.y, config.pos.z,
                config.rot.x, config.rot.y, config.rot.z,
                config.bone or Config.Carry.defaultBone))

    if anim then
        print(("        -- measured in %s / %s"):format(anim.dict, anim.clip))
    end

    if target ~= SPRAY then return end

    local fx = effect()
    local nozzle = fx.nozzle or vector3(0.0, 0.0, 0.0)
    local aim = fx.nozzleRot or vector3(0.0, 0.0, 0.0)

    print('[te_mechanic] --- config/config.lua, Config.PaintBooth.sprayEffect ---')
    print(('        nozzle = { x = %.4f, y = %.4f, z = %.4f },'):format(nozzle.x, nozzle.y, nozzle.z))
    print(('        nozzleRot = { x = %.2f, y = %.2f, z = %.2f },'):format(aim.x, aim.y, aim.z))
end

--- Three numbers from the command arguments, starting at position 'from'.
local function triple(args, from)
    local x = tonumber(args[from])
    local y = tonumber(args[from + 1])
    local z = tonumber(args[from + 2])

    if not x or not y or not z then return nil end
    return vector3(x, y, z)
end

local setters = {
    pos = function(value) preset().pos = value end,
    rot = function(value) preset().rot = value end,
    nozzle = function(value) effect().nozzle = value end,
    aim = function(value) effect().nozzleRot = value end,
}

Command('mechanic_grip', function(_, args)
    local action = args[1]

    if not action then
        if active then return stop() end
        return start()
    end

    if action == 'off' or action == 'stop' then return stop() end
    if action == 'clear' then return clearAll() end
    if action == 'show' then return show() end
    if action == 'list' then return listPresets() end
    if action == 'preset' then return switchTo(args[2]) end

    if action == 'bone' then
        local bone = tonumber(args[2])
        if not bone then return say('bone <number>') end

        preset().bone = bone
        return rebuild()
    end

    local setter = setters[action]
    if not setter then
        return say('preset | list | pos | rot | nozzle | aim | bone | show | off | clear')
    end

    local value = triple(args, 2)
    if not value then
        return say('%s <x> <y> <z> - three numbers, separated by spaces', action)
    end

    setter(value)

    -- Switch on if still off: a value set without the tool running changes the
    -- number but shows nothing - and that looks as if the command did nothing.
    if not active then
        start()
    else
        rebuild()
    end

    say('%s = %.4f %.4f %.4f', action, value.x, value.y, value.z)
end)

--- Which door and window bones the vehicle REALLY has.
---
--- The vehicle menu only shows a window when door AND window have a bone
--- (client/vehicle/carmenu.lua). If one is missing, the button is missing -
--- and from the outside it looks as if the script cannot count. Only this list
--- answers whether it is the model or the code.
Command('mechanic_bones', function()
    local ped = PlayerPedId()
    local entity = GetVehiclePedIsIn(ped, false)

    if entity == 0 then
        entity = ClosestVehicle(GetEntityCoords(ped))
    end

    if not entity or entity == 0 or not DoesEntityExist(entity) then
        return say('no vehicle nearby')
    end

    say('model %s, doors according to GTA: %d, seats: %d',
        tostring(GetEntityModel(entity)),
        GetNumberOfVehicleDoors(entity),
        GetVehicleModelNumberOfSeats(GetEntityModel(entity)))

    for index = 0, 3 do
        local door = ({ [0] = 'door_dside_f', [1] = 'door_pside_f',
                        [2] = 'door_dside_r', [3] = 'door_pside_r' })[index]
        local window = ({ [0] = 'window_lf', [1] = 'window_rf',
                          [2] = 'window_lr', [3] = 'window_rr' })[index]

        print(('[te_mechanic] %d: %-14s %-7s | %-10s %-7s | window intact: %s')
            :format(index,
                door,   GetEntityBoneIndexByName(entity, door) ~= -1 and 'ok' or 'MISSING',
                window, GetEntityBoneIndexByName(entity, window) ~= -1 and 'ok' or 'MISSING',
                tostring(IsVehicleWindowIntact(entity, index))))
    end

    say('bone list is in the F8 console')
end)

--- The emergency exit, short enough to type when something really is stuck.
Command('grip_off', function()
    clearAll()
end)

AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

    -- On restart take everything along, not just our own prop: otherwise one
    -- stayed stuck right here, because the restart ends the resource before
    -- anyone could type 'stop'.
    clearAll()
end)
