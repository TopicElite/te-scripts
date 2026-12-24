-- Opening and closing the interface. Every view is a panel of its own in
-- html/js/views; Lua only says which one and hands over the data.
--
-- Lua -> NUI:  { action = 'open', view = 'contract' | 'buyer', data }
--              { action = 'update', view, data }
--              { action = 'setVisible', visible = false }
--              { action = 'card', data }   contract card at the edge, without focus; data nil = gone
-- NUI -> Lua:  close, and the actions Nui.Handle registers.

Nui = { view = nil }

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(message) SendNUIMessage(message) SetNuiFocus(true, true) end,
    send = function(message) SendNUIMessage(message) end,
    close = function(message) SetNuiFocus(false, false) if message then SendNUIMessage(message) end end,
}

function Nui.Open(view, data)
    Nui.view = view
    nui.open({ action = 'open', view = view, data = data }, { onTimeout = function() Nui.view = nil end })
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

--- State of the lab display at the screen edge, without focus; data nil = gone.
function Nui.Status(data)
    nui.send({ action = 'status', data = data })
end

--- Contract card at the screen edge. It takes no focus and stays while the
--- panels open and close.
function Nui.Card(data)
    nui.send({ action = 'card', data = data })
end

--- Action from the interface. handler(data) returns the answer for the interface.
function Nui.Handle(name, handler)
    RegisterNUICallback(name, function(data, cb)
        local ok, result = pcall(handler, data or {})
        if not ok then
            print(('^1[te_humanelabs] nui %s failed: %s^7'):format(name, tostring(result)))
            result = { ok = false, reason = 'failed' }
        end

        -- No answer (the server did not reply in time) must not look like a success.
        if result == nil then result = { ok = false, reason = 'failed' } end

        -- Hand reasons over as text so the interface can show them.
        if type(result) == 'table' and result.ok == false and result.reason and not result.error then
            result.error = TE.locale(result.reason, table.unpack(result.args or {}))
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

--- Texts for the NUI: English with the configured language over it (locales/<lang>.json).
function NuiTexts()
    local function read(lang)
        local raw = LoadResourceFile(GetCurrentResourceName(), ("locales/%s.json"):format(lang))
        local ok, data = pcall(json.decode, raw or "")
        return ok and type(data) == "table" and data or {}
    end
    local out = read("en")
    for key, value in pairs(read(Config.Locale or "en")) do out[key] = value end
    -- The page formats numbers and money in this language unless the UI theme names a number locale.
    out.ui_lang = Config.Locale or "en"
    return out
end

-- The page asks for its texts once it has loaded, so that is also when it can take the UI theme.
RegisterNUICallback("locale", function(_, cb)
    TE.sendUiTheme()
    cb(NuiTexts())
end)

-- Theme changes (panel or te_bridge Config.ui) while the page is loaded.
TE.onUiTheme(function() TE.sendUiTheme() end)
