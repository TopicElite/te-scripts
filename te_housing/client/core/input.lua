-- Input fields and confirmations. The form lives in the own UI: html/public/js/te-input.js hooks itself as an
-- overlay over the existing Vue page and answers the NUI callback below.
--
-- The call blocks until the input is done and therefore belongs in a thread.

local pending = {}
local counter = 0

-- Safety net: if the overlay does not load (file missing, NUI hangs), the focus would otherwise be gone and the
-- player could not do anything any more.
local TIMEOUT = 120000

-- The answer travels in an envelope. A cancel would otherwise be a resolve(nil), and what Citizen.Await makes of
-- that is not the place where one wants to guess.
local function finish(id, values)
    local entry = pending[id]
    if not entry then return end

    pending[id] = nil

    -- The focus is only taken back when the house UI is not open anyway - otherwise it would be dead after an
    -- input.
    ReleaseNuiFocus()

    entry.promise:resolve({ values = values })
end

function InputPending()
    return next(pending) ~= nil
end

--- Both forms run over the same way back; only the action tells them apart.
local function ask(action, payload)
    counter = counter + 1

    local id = counter
    local answer = promise.new()

    pending[id] = { promise = answer, hadUi = IsUIOpen }
    payload.id = id

    SendToNui(action, payload)
    TakeNuiFocus()
    SetTimeout(TIMEOUT, function() finish(id, nil) end)

    return Citizen.Await(answer).values
end

--- fields is a list of { label, placeholder, value, type, max }. Returns a list of the inputs in the same order,
--- or nil on cancel.
function OpenInput(title, fields)
    return ask('teInput', { title = title, fields = fields })
end

--- Confirmation before something that cannot be undone. true means confirmed.
function OpenConfirm(title, text, confirmLabel, danger)
    local answer = ask('teConfirm', {
        title        = title,
        text         = text,
        confirmLabel = confirmLabel,
        danger       = danger and true or false,
    })

    return answer ~= nil
end

OnNuiTimeout(function()
    for id in pairs(pending) do finish(id, nil) end
end)

--- The question before money is spent. Returns the whole amount the player agreed to - the server charges exactly that
--- or nothing - or nil.
function ConfirmPrice(title, price)
    price = tonumber(price)
    if not price then
        Notify({ description = Lang.common.price_unavailable, type = 'error' })
        return nil
    end

    price = math.floor(price)
    local amount = TE.money(price)
    local agreed = OpenConfirm(title, Lang.common.pay_text:format(amount), Lang.common.pay_button:format(amount), false)

    return agreed and price or nil
end

RegisterNUICallback('housing/inputResult', function(data, cb)
    cb({})
    if not data or not data.id then return end

    finish(data.id, type(data.values) == 'table' and data.values or nil)
end)

--- A single field, the most common case.
function OpenInputSingle(title, label, value)
    local values = OpenInput(title, { { label = label, value = value } })
    if not values then return nil end

    local text = values[1]
    if type(text) ~= 'string' then return nil end

    text = text:gsub('^%s+', ''):gsub('%s+$', '')

    return text ~= '' and text or nil
end
