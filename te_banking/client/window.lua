-- State of the ATM keypad and the bank window. The server opens the window with the event te_banking:client:opened
-- and answers the PIN callback on its own way back, so both reach the client in either order: an answer may only
-- close the keypad, never the window the event has just opened. Pure Lua, no natives (client/main.lua carries out
-- the returned steps): src/test/lua/te_banking_window_test.lua.

BankWindow = {}

-- a window without focus counts as lost only after this time: the focus is set a moment after the state changes
local FOCUS_GRACE_MS = 1000

--- mode "closed" | "keypad" | "bank"; picking = the window is hidden behind the player picker.
function BankWindow.new() return { mode = "closed", picking = false, since = 0 } end

function BankWindow.busy(state) return state.mode ~= "closed" end

local function close(state, tellServer)
    if state.mode == "closed" then return {} end
    -- only the bank window has a session on the server
    local steps = { "hide" }
    if tellServer and state.mode == "bank" then steps[2] = "tellServer" end
    state.mode, state.picking = "closed", false
    return steps
end

local events = {}

--- The server opened the bank: replaces the keypad, an open window stays.
function events.opened(state, now)
    if state.mode == "bank" then return {} end
    state.mode, state.picking, state.since = "bank", false, now
    return { "showBank" }
end

--- The ATM asks for the PIN; something may have opened while the ATM was being asked.
function events.askPin(state, now)
    if state.mode ~= "closed" then return {} end
    state.mode, state.since = "keypad", now
    return { "showKeypad" }
end

function events.pinAccepted(state)
    if state.mode ~= "keypad" then return {} end
    return close(state, false)
end

function events.keypadClosed(state)
    if state.mode ~= "keypad" then return {} end
    return close(state, false)
end

--- The player closed the bank window.
function events.closed(state)
    if state.mode ~= "bank" then return {} end
    return close(state, true)
end

--- The server ended the session (walked away, script): nothing to report back.
function events.forced(state) return close(state, false) end

function events.died(state) return close(state, true) end

--- The page never loaded, so the window was never on the screen (te_bridge TE.nui).
function events.pageFailed(state) return close(state, true) end

--- Somebody wants to open something although a window counts as open: without focus it cannot be on the screen
--- (another resource took the focus, the page was reloaded), so it is given up instead of blocking the bank.
function events.checkLost(state, now, focused)
    if state.mode == "closed" or state.picking or focused or now - state.since < FOCUS_GRACE_MS then return {} end
    return close(state, true)
end

function events.pickStarted(state)
    if state.mode ~= "bank" or state.picking then return {} end
    state.picking = true
    return { "hideForPicker" }
end

function events.pickEnded(state, now)
    if state.mode ~= "bank" or not state.picking then return {} end
    state.picking, state.since = false, now
    return { "showAfterPicker" }
end

--- Applies an event and returns the steps for client/main.lua, in order.
function BankWindow.on(state, event, now, focused)
    return events[event](state, now or 0, focused)
end
