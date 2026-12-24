--- Dialogs that wait for the player, drawn on the surfaces of te_hud. te_bridge hands its areas input,
--- skillcheck, menu and progress to these exports when te_hud runs (te_hud is the provider there):
---
---   InputDialog(title, fields) -> { value, ... } | nil        fields as in the te_bridge area input
---   ConfirmDialog({ title, text }) -> true | false
---   SkillCheck(rounds) -> true | false                        rounds = { 'easy' | 'medium' | 'hard', ... }
---   ShowMenu({ id, title, options = { { title, description, icon, disabled, onSelect } } }) -> true
---   RunProgress({ duration, label, canCancel, disable, anim }) -> true | false   (waits)
---   CancelProgress()
---
--- The blocking ones belong in a thread. Only one of each kind runs at a time; a second call while one is
--- open answers nil / false at once.

local waiting = {}   -- [surface name] = { id, promise }

local function open(name, props, allowInput, cursor)
    if waiting[name] then return nil end
    local entry = { promise = promise.new() }
    waiting[name] = entry
    Hud.focus('surface', true, cursor ~= false, allowInput == true)
    entry.id = Hud.surfaceOpen(name, props)
    return entry
end

local function finish(name, value)
    local entry = waiting[name]
    if not entry then return end
    waiting[name] = nil
    Hud.focus('surface', false, false, false)
    entry.promise:resolve(value)
end

AddEventHandler('te_hud:surface', function(name, event, value, id)
    local entry = waiting[name]
    if not entry or entry.id ~= id then return end

    if name == 'input' then
        if event == 'submit' then finish(name, type(value) == 'table' and value or nil)
        elseif event == 'cancel' then finish(name, nil) end
    elseif name == 'alert' then
        if event == 'close' then finish(name, value == 'confirm') end
    elseif name == 'skill' then
        if event == 'done' then finish(name, value == true) end
    elseif name == 'context' then
        if event == 'select' then
            local option = entry.options and entry.options[tonumber(value) or value]
            finish(name, true)
            Hud.surfaceClose('context')
            if option and option.onSelect then
                local ok, err = pcall(option.onSelect)
                if not ok then print(('^1[te_hud] menu option failed: %s^0'):format(tostring(err))) end
            end
        elseif event == 'close' or event == 'back' then
            finish(name, true)
        end
    end
end)

local function inputDialog(title, fields)
    if type(fields) ~= 'table' then return nil end
    local rows = {}
    for i, field in ipairs(fields) do
        rows[i] = {
            type = field.type == 'number' and 'number' or (field.type == 'textarea' and 'textarea' or 'input'),
            label = tostring(field.label or ''),
            description = field.description,
            default = field.default,
            required = field.required == true,
            min = tonumber(field.min),
            max = tonumber(field.max),
        }
    end
    local entry = open('input', { heading = tostring(title or ''), rows = rows, allowCancel = true })
    if not entry then return nil end
    return Citizen.Await(entry.promise)
end

local function confirmDialog(data)
    data = type(data) == 'table' and data or {}
    local entry = open('alert', {
        header = tostring(data.title or ''), content = tostring(data.text or ''), centered = true, cancel = true,
    })
    if not entry then return false end
    return Citizen.Await(entry.promise) == true
end

local function skillCheck(rounds)
    if type(rounds) == 'string' then rounds = { rounds } end
    if type(rounds) ~= 'table' or #rounds == 0 then return false end
    -- keyboard only, no cursor
    local entry = open('skill', { difficulty = rounds, inputs = false }, false, false)
    if not entry then return false end
    return Citizen.Await(entry.promise) == true
end

local function showMenu(menu)
    if type(menu) ~= 'table' or type(menu.options) ~= 'table' then return false end
    local options, shown = {}, {}
    for i, option in ipairs(menu.options) do
        options[i] = option
        shown[i] = {
            key = i, title = tostring(option.title or ''), description = option.description, icon = option.icon,
            disabled = option.disabled == true,
        }
    end
    -- a menu does not block: it answers at once, the option runs when it is picked
    if waiting.context then finish('context', true) Hud.surfaceClose('context') end
    local entry = open('context', { title = tostring(menu.title or ''), canClose = true, options = shown })
    if not entry then return false end
    entry.options = options
    return true
end

-- ---------------------------------------------------------------------------
-- Progress bar with logic: blocks the disabled controls, plays the animation, X cancels.
-- ---------------------------------------------------------------------------

local CANCEL_KEY = 73   -- X
local running = nil

local function cancelProgress()
    if running then running.cancelled = true end
end

local function runProgress(data)
    if running or type(data) ~= 'table' then return false end
    local duration = math.tointeger(tonumber(data.duration)) or 0
    if duration <= 0 then return false end

    local disable = type(data.disable) == 'table' and data.disable or {}
    local anim = type(data.anim) == 'table' and data.anim or nil
    local canCancel = data.canCancel ~= false
    local ped = PlayerPedId()
    local run = { cancelled = false }
    running = run

    if anim and anim.dict and anim.clip and TE.requestAnimDict(anim.dict) then
        TaskPlayAnim(ped, anim.dict, anim.clip, 3.0, -3.0, -1, anim.flag or 49, 0, false, false, false)
    elseif anim and anim.scenario then
        TaskStartScenarioInPlace(ped, anim.scenario, 0, true)
    else
        anim = nil
    end

    Hud.showProgress({ label = data.label, duration = duration, canCancel = canCancel })

    local endsAt = GetGameTimer() + duration
    while GetGameTimer() < endsAt and not run.cancelled do
        if disable.move then
            DisableControlAction(0, 30, true) DisableControlAction(0, 31, true)
            DisableControlAction(0, 21, true) DisableControlAction(0, 22, true)
        end
        if disable.car then DisableControlAction(0, 71, true) DisableControlAction(0, 72, true) end
        if disable.combat then
            DisablePlayerFiring(PlayerId(), true)
            DisableControlAction(0, 24, true) DisableControlAction(0, 25, true)
        end
        if canCancel and IsControlJustPressed(0, CANCEL_KEY) then run.cancelled = true end
        if IsEntityDead(ped) then run.cancelled = true end
        Wait(0)
    end

    Hud.hideProgress()
    if anim then
        if anim.dict then StopAnimTask(ped, anim.dict, anim.clip, 1.0) else ClearPedTasks(ped) end
    end
    running = nil
    return not run.cancelled
end

exports('InputDialog', inputDialog)
exports('ConfirmDialog', confirmDialog)
exports('SkillCheck', skillCheck)
exports('ShowMenu', showMenu)
exports('RunProgress', runProgress)
exports('CancelProgress', cancelProgress)

-- answer everybody who waits when te_hud stops
AddEventHandler('onClientResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for name in pairs(waiting) do finish(name, name == 'input' and nil or false) end
    if running then running.cancelled = true end
end)
