-- The workbench window. Every answer comes from the server; the window never decides what may be crafted.

Ui = {}

local openBench = nil
local opened = 0          -- counts the windows, so a watch ends with its own
local texts = nil

--- The texts of the window (keys ui.*) in the configured language, English for missing ones.
local function uiTexts()
    if texts then return texts end
    local function load(lang)
        local raw = LoadResourceFile(GetCurrentResourceName(), ('locales/%s.json'):format(lang))
        local ok, data = pcall(json.decode, raw or '')
        return ok and type(data) == 'table' and data or {}
    end
    texts = {}
    for key, value in pairs(load('en')) do
        if key:sub(1, 3) == 'ui.' then texts[key] = value end
    end
    if Config.locale ~= 'en' then
        for key, value in pairs(load(Config.locale)) do
            if key:sub(1, 3) == 'ui.' then texts[key] = value end
        end
    end
    return texts
end

local function reasonText(reason)
    return TE.locale('error.' .. tostring(reason or 'failed'))
end

--- Closes the window when the player dies or is no longer at the workbench (teleported, pushed away): the focus
--- would stay with it, and no key prompt shows while a window has it. Runs only while the window is open.
local function watch(coords)
    opened = opened + 1
    local mine = opened
    local spot = vector3(coords.x, coords.y, coords.z)
    CreateThread(function()
        while openBench and opened == mine do
            local ped = PlayerPedId()
            if IsEntityDead(ped) or #(GetEntityCoords(ped) - spot) > Config.range.open + 2.0 then
                Ui.close()
                break
            end
            Wait(500)
        end
    end)
end

--- @param coords the place of the workbench
function Ui.open(benchId, coords)
    if openBench then return end
    local ok, data = TE.callback.await('open', benchId)
    if not ok then
        TE.notify(reasonText(data), 'error')
        return
    end
    openBench = benchId
    TE.nui.open({ action = 'open', data = data, texts = uiTexts(), locale = Config.locale }, {
        onTimeout = function() openBench = nil end,
    })
    watch(coords)
end

function Ui.close()
    if not openBench then return end
    openBench = nil
    TE.nui.close({ action = 'close' })
end

function Ui.queue(state)
    if openBench then TE.nui.send({ action = 'queue', queue = state }) end
end

TE.onUiTheme(function() if openBench then TE.sendUiTheme() end end)

RegisterNUICallback('close', function(_, cb)
    openBench = nil
    TE.nui.close()
    cb({})
end)

--- Reloads the window's data after a change (counts, max runs, queue); closes it when the bench is gone.
local function refresh()
    local ok, data = TE.callback.await('open', openBench)
    if not ok then
        Ui.close()
        return nil
    end
    return data
end

RegisterNUICallback('craft', function(body, cb)
    if not openBench or type(body) ~= 'table' then return cb({ ok = false }) end
    local ok, reason = TE.callback.await('craft', openBench, body.recipe, body.variant, tonumber(body.runs))
    if not ok then return cb({ ok = false, error = reasonText(reason) }) end
    cb({ ok = true, data = refresh() })
end)

RegisterNUICallback('collect', function(body, cb)
    if not openBench or type(body) ~= 'table' then return cb({ ok = false }) end
    local ok, reason = TE.callback.await('collect', tonumber(body.order), openBench)
    if not ok then return cb({ ok = false, error = reasonText(reason) }) end
    cb({ ok = true, data = refresh() })
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() and openBench then SetNuiFocus(false, false) end
end)
