local fallbackLanguage = 'en'

local function activeLanguage()
    return (Config and Config.Locale) or fallbackLanguage
end

local function lookup(key)
    local table = Locales[activeLanguage()]
    if table and table[key] then return table[key] end

    local fallback = Locales[fallbackLanguage]
    if fallback and fallback[key] then return fallback[key] end

    return nil
end

function L(key, ...)
    local text = lookup(key)
    if not text then return key end
    if select('#', ...) == 0 then return text end

    local ok, formatted = pcall(string.format, text, ...)
    return ok and formatted or text
end

function HasLocale(key)
    return lookup(key) ~= nil
end

--- Registers a command through te_bridge (TE.command): the English name always works, the name in the
--- configured language comes from the locale key 'command.<name>'. Restricted server commands check the
--- ACE 'command.<English name>'. The chat help comes from 'command.<name>.help' and '.param1' ... def is optional (restricted, help, params, keymap - see TE.command).
function Command(name, def, handler)
    if type(def) == 'function' then def, handler = {}, def end
    def = def or {}
    def.key = def.key or ('command.' .. name)
    def.localized = def.localized or L(def.key)
    def.text = L
    return TE.command(name, def, handler)
end

--- An amount as shown in a message, in the format of the active language.
function Money(amount)
    return TE.money(amount, activeLanguage())
end
