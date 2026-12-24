-- State of the charges on a van. Pure Lua, so the rules can be tested without the game. session.robbery holds:
--   placing[src] = { kind, readyAt, until }   somebody kneels at the doors
--   charges[kind] = { defusable }             the charge sticks and runs; a new table per charge, so a timer of an
--                                             earlier one never acts on a later one
--   alertAt[kind]                             last police alert

TransportCharges = {}

-- The bar of an honest client runs its full time; the answer of the server starts it, so it can only be late.
local TOLERANCE = 0.9
-- How long after the bar a client may still report: a slow computer, a lag.
local GRACE_MS = 30000
-- One alert per attempt would let anybody ring the police without ever placing something.
local ALERT_GAP_MS = 120000

function TransportCharges.new()
    return { doorOpen = false, placing = {}, charges = {}, alertAt = {}, lootProps = {} }
end

--- Somebody starts to attach a charge. → true, or false and the text key of the reason
function TransportCharges.start(robbery, src, kind, now, placeMs)
    if robbery.doorOpen then return false, 'tour_robbed' end
    if robbery.charges[kind] then return false, 'charge_active' end
    robbery.placing[src] = { kind = kind, readyAt = now + placeMs * TOLERANCE, untilAt = now + placeMs + GRACE_MS }
    return true
end

--- True when this attempt rings the police, at most once per kind and gap.
function TransportCharges.alert(robbery, kind, now)
    local last = robbery.alertAt[kind]
    if last and now - last < ALERT_GAP_MS then return false end
    robbery.alertAt[kind] = now
    return true
end

--- The bar is over: the charge sticks. → the charge, or nil and the text key of the reason
function TransportCharges.place(robbery, src, kind, now)
    local attempt = robbery.placing[src]
    robbery.placing[src] = nil
    if robbery.doorOpen then return nil, 'tour_robbed' end
    if not attempt or attempt.kind ~= kind or now < attempt.readyAt or now > attempt.untilAt then
        return nil, 'charge_failed'
    end
    if robbery.charges[kind] then return nil, 'charge_active' end
    robbery.charges[kind] = { defusable = true }
    return robbery.charges[kind]
end

--- Security takes the charge off. → true, or false and the text key of the reason (nil: there is none)
function TransportCharges.defuse(robbery, kind)
    local charge = robbery.charges[kind]
    if not charge then return false end
    if not charge.defusable then return false, kind .. '_defuse_expired' end
    robbery.charges[kind] = nil
    return true
end
