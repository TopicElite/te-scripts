Notify = {}

-- Read per message, not at load: the title follows Config.Locale.
local function title() return L('notify.title') end

-- The kinds as the notification target names them. In this resource the
-- neutral message has always been called 'inform' (from the 'lib.notify' days),
-- and that is how it comes from the server too ('te_mechanic:notify'). It is
-- mapped only here, at the one place where it leaves the resource.
local KIND = {
    inform  = 'info',
    info    = 'info',
    success = 'success',
    warning = 'warning',
    error   = 'error',
}

-- How long a message stays. An error needs longer than a confirmation:
-- "done" is read in passing, "that did not work because ..." is not.
local LIFETIME = {
    success = 4500,
    info    = 5000,
    warning = 6500,
    error   = 7500,
}

--- A message to the player.
---
--- TRANSLATION STAYS HERE, not in the notification resource: 'L()' reads the
--- locale file, and the receiver only gets WHAT is shown - not which key is
--- behind it.
local function show(kind, message)
    kind = KIND[kind] or 'info'

    -- Through te_bridge (area `notify`).
    exports.te_bridge:notify({
        title    = title(),
        text     = message,
        kind     = kind == 'inform' and 'info' or kind,
        duration = LIFETIME[kind],
    })
end

function Notify.info(key, ...)
    show('inform', L(key, ...))
end

function Notify.success(key, ...)
    show('success', L(key, ...))
end

function Notify.error(key, ...)
    show('error', L(key, ...))
end

function Notify.warn(key, ...)
    show('warning', L(key, ...))
end

--- A message that is already worded.
---
--- For places without a locale key - the debug tool, for example, which
--- prints measurements. Takes the same path so there is NOT a second kind of
--- notification in the game again.
function Notify.raw(kind, text)
    if type(text) ~= 'string' then return end
    show(kind or 'inform', text)
end

RegisterNetEvent('te_mechanic:notify', function(kind, key, ...)
    if type(key) ~= 'string' then return end
    show(kind or 'inform', L(key, ...))
end)
