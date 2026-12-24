-- Game menu of the price catalogue (web/). The server opens it (command economy with the ACE) and answers every
-- request; the client only passes the requests on and never decides a right or a value.

local open = false
-- shown inside te_staff's menu: the page there asks by itself (embedOpen) and the focus belongs to te_staff
local embedded = false

local UI_KEYS = {
    "ui.title", "ui.close", "ui.search", "ui.tab.prices", "ui.tab.categories", "ui.tab.revisions",
    "ui.filter.category", "ui.filter.resource", "ui.filter.all", "ui.filter.own", "ui.filter.seed",
    "ui.col.key", "ui.col.value", "ui.col.price", "ui.col.seed", "ui.col.multiplier", "ui.col.range",
    "ui.badge.own", "ui.badge.seed", "ui.revision", "ui.empty", "ui.select_entry", "ui.select_revision",
    "ui.value", "ui.multiplier", "ui.comment", "ui.comment_hint", "ui.save", "ui.reset", "ui.rollback",
    "ui.rollback_hint", "ui.changes", "ui.author", "ui.time", "ui.no_changes", "ui.saved", "ui.range", "ui.cancel",
    "ui.confirm_reset", "ui.confirm_reset_text", "ui.confirm_rollback",
    "ui.unit.usd", "ui.unit.usd_km", "ui.unit.usd_h", "ui.unit.pct", "ui.unit.ratio", "ui.unit.count",
    "ui.entries", "ui.more", "ui.rollback_of", "ui.kind.item", "ui.kind.category", "ui.removed",
    "error.generic", "error.not_allowed", "error.too_fast", "error.comment_missing", "error.comment_too_long",
    "error.comment_invalid", "error.value_invalid", "error.value_range", "error.no_seed", "error.no_own_price",
    "error.unknown_category", "error.nothing_changed", "error.conflict", "error.revision_unknown",
    "error.key_invalid",
}

-- Texts of another language than the configured one: inside te_staff's menu the page follows the menu.
local otherTexts = {}

local function textsOf(lang)
    if type(lang) ~= "string" or not lang:match("^%a%a$") then return nil end
    lang = lang:lower()
    if lang == Config.locale then return nil end
    if otherTexts[lang] == nil then
        local raw = LoadResourceFile(GetCurrentResourceName(), ("locales/%s.json"):format(lang))
        local ok, decoded = pcall(json.decode, raw or "")
        otherTexts[lang] = ok and type(decoded) == "table" and decoded or false
    end
    return otherTexts[lang] or nil, lang
end

local function texts(lang)
    local other, code = textsOf(lang)
    local out = {}
    for _, key in ipairs(UI_KEYS) do out[key] = other and other[key] or TE.locale(key) end
    return out, other and code or Config.locale
end

local function close()
    if not open then return end
    open = false
    TE.nui.close({ action = "close" })
end

RegisterNetEvent("te_economy:openMenu", function()
    if open and not embedded then return end
    -- a page in te_staff's menu that was closed with the menu never says so; the own window takes over
    if embedded then open, embedded = false, false end
    local answer = TE.callback.await("menu")
    if type(answer) ~= "table" or not answer.ok then
        return TE.notify(TE.locale("error." .. tostring(type(answer) == "table" and answer.code or "generic")), "error")
    end
    open = true
    TE.nui.open({ action = "open", data = answer.data, texts = texts(), locale = Config.locale }, {
        onTimeout = function() open = false end,
    })
end)

local function forward(name, ...)
    local answer = TE.callback.await(name, ...)
    return type(answer) == "table" and answer or { ok = false, code = "generic" }
end

RegisterNUICallback("close", function(_, cb)
    close()
    cb({ ok = true })
end)

--- The page inside te_staff's menu: the same data as the own window, without taking the focus.
RegisterNUICallback("embedOpen", function(data, cb)
    local answer = forward("menu")
    if not answer.ok then return cb(answer) end
    open, embedded = true, true
    local shown, locale = texts(type(data) == "table" and data.lang or nil)
    cb({ ok = true, data = answer.data, texts = shown, locale = locale })
end)

RegisterNUICallback("embedClose", function(_, cb)
    if embedded then open, embedded = false, false end
    cb({ ok = true })
end)

RegisterNUICallback("refresh", function(_, cb)
    if not open then return cb({ ok = false }) end
    cb(forward("menu"))
end)

RegisterNUICallback("revision", function(data, cb)
    if not open then return cb({ ok = false }) end
    cb(forward("menuRevision", data and data.revision))
end)

RegisterNUICallback("setPrice", function(data, cb)
    if not open or type(data) ~= "table" then return cb({ ok = false }) end
    cb(forward("menuSetPrice", data.key, data.value, data.comment, data.base))
end)

RegisterNUICallback("resetPrice", function(data, cb)
    if not open or type(data) ~= "table" then return cb({ ok = false }) end
    cb(forward("menuResetPrice", data.key, data.comment, data.base))
end)

RegisterNUICallback("setMultiplier", function(data, cb)
    if not open or type(data) ~= "table" then return cb({ ok = false }) end
    cb(forward("menuSetMultiplier", data.key, data.value, data.comment, data.base))
end)

RegisterNUICallback("rollback", function(data, cb)
    if not open or type(data) ~= "table" then return cb({ ok = false }) end
    cb(forward("menuRollback", data.revision, data.comment, data.base))
end)

AddEventHandler("onResourceStop", function(resource)
    if resource == GetCurrentResourceName() and open then SetNuiFocus(false, false) end
end)
