-- Messages and focus of the page all UIs of this resource share.

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function(_, opts)
        SetNuiFocus(true, true)
        if opts.keepInput ~= nil then SetNuiFocusKeepInput(opts.keepInput) end
    end,
    send = function(message) SendNUIMessage(message) end,
    close = function() SetNuiFocus(false, false) end,
}

function SendToNui(action, data)
    nui.send({ action = action, data = data })
end

-- House UI, menu, input form, creator and build mode lie on one page and may wait for it together, so a page that
-- never loads has to close all of them.
local nuiTimeouts = {}

function OnNuiTimeout(fn) nuiTimeouts[#nuiTimeouts + 1] = fn end

--- Takes the focus; before the page has loaded it stays with the game until then (te_bridge TE.nui).
function TakeNuiFocus(keepInput)
    nui.open(nil, {
        keepInput = keepInput,
        onTimeout = function()
            IsUIOpen = false
            for _, fn in ipairs(nuiTimeouts) do fn() end
        end,
    })
end

function DropNuiFocus() nui.close() end
