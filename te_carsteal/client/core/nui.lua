-- Opening and closing the UI. Every view is a panel of its own in html/js/views; Lua only says which
-- one and hands over the data. The texts of the UI (keys ui_*) go along with every message.
--
-- Lua -> NUI:  { action = 'open', view = 'broker' | 'yard', data, language, theme }
--              { action = 'update', view, data }
--              { action = 'setVisible', visible = false }
--              { action = 'card', data }   order card at the edge, without focus; data nil = gone
--              { action = 'copy', text }   text to the clipboard
--              { action = 'te:theme', theme }   theme changed in te_bridge (TEUI.listen)
-- NUI -> Lua:  close, and the actions Nui.Handle registers.

Nui = { view = nil }

-- The keys of the UI texts, read once from the English locale file (it has every key).
local uiKeys = (function()
    local raw = LoadResourceFile(GetCurrentResourceName(), 'locales/en.json')
    local ok, all = pcall(json.decode, raw or '{}')
    local keys = {}
    for key in pairs(ok and type(all) == 'table' and all or {}) do
        if key:sub(1, 3) == 'ui_' then keys[#keys + 1] = key end
    end
    return keys
end)()

local function uiTexts()
    local texts = {}
    for _, key in ipairs(uiKeys) do texts[key] = L(key) end
    return texts
end

-- Look of the UI from te_bridge (panel > its Config.ui), sent with every open. TE.uiTheme/onUiTheme are missing
-- before te_bridge 1.2.0; the page then keeps the TE UI defaults.
local function uiTheme()
    return TE.uiTheme and TE.uiTheme() or nil
end
if TE.onUiTheme then TE.onUiTheme(function() TE.sendUiTheme() end) end

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(message) SendNUIMessage(message) SetNuiFocus(true, true) end,
    send = function(message) SendNUIMessage(message) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}

function Nui.Open(view, data)
    Nui.view = view
    nui.open({
        action = 'open', view = view, data = data, texts = uiTexts(),
        language = Config.Locale, theme = uiTheme(),
    }, { onTimeout = function() Nui.view = nil end })
end

function Nui.Update(view, data)
    if Nui.view ~= view then return end
    nui.send({ action = 'update', view = view, data = data })
end

function Nui.Close()
    if not Nui.view then return end

    Nui.view = nil
    nui.close({ action = 'setVisible', visible = false })
end

--- Order card at the edge of the screen. It takes no focus and stays while panels open and close.
function Nui.Card(data)
    nui.send({ action = 'card', data = data, texts = uiTexts(), language = Config.Locale, theme = uiTheme() })
end

--- Action from the UI. handler(data) returns the answer for the UI.
function Nui.Handle(name, handler)
    RegisterNUICallback(name, function(data, cb)
        local ok, result = pcall(handler, data or {})
        if not ok then
            print(('^1[te_carsteal] nui %s failed: %s^7'):format(name, tostring(result)))
            result = { ok = false, reason = 'failed' }
        end

        -- No answer (the server did not reply in time) must not look like a success.
        if result == nil then result = { ok = false, reason = 'failed' } end

        -- Reasons go along as text, so the UI can show them.
        if type(result) == 'table' and result.ok == false and result.reason and not result.error then
            result.error = L(result.reason, table.unpack(result.args or {}))
        end

        cb(result)
    end)
end

RegisterNUICallback('close', function(_, cb)
    Nui.view = nil
    nui.close()
    cb({ ok = true })
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() and Nui.view then SetNuiFocus(false, false) end
end)
