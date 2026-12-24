-- Messages and focus of the page all windows of this resource share (tablet, catalogue, vehicle menu, dialogs …).
-- Nobody else calls SendNUIMessage or SetNuiFocus.

Page = {}

-- te_bridge before 1.2.0 has no TE.nui: messages and focus go out at once.
local nui = TE.nui or {
    open = function() SetNuiFocus(true, true) end,
    send = function(message) SendNUIMessage(message) end,
    close = function() SetNuiFocus(false, false) end,
}

function Page.send(message) nui.send(message) end

--- Takes the focus; before the page has loaded it stays with the game until then. Windows can wait on top of each
--- other, so a page that never loads closes all of them.
function Page.focus()
    nui.open(nil, { onTimeout = function() Nui.closeAll() end })
end

function Page.release() nui.close() end
