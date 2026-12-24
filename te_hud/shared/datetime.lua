--- Date and time patterns of the clock, the date and the chat times: Config.Date (presets or an own pattern) resolved
--- once into a pattern the UI fills in (web/src/hud/datetime.js). No natives, so it can be tested outside of FiveM.

DateTime = {}

local DATE = { iso = 'YYYY-MM-DD', eu = 'DD.MM.YYYY', us = 'MM/DD/YYYY' }
local TIME = { ['24h'] = 'HH:mm', ['12h'] = 'h:mm A' }

-- By the short language code; a full code with its own habits (en-US) comes first.
local AUTO = {
    ['en-us'] = { date = DATE.us, time = TIME['12h'] },
    de        = { date = DATE.eu, time = TIME['24h'] },
}
local FALLBACK = { date = DATE.iso, time = TIME['24h'] }

-- Longest first, the same as in web/src/hud/datetime.js.
local TOKENS = {
    date = { 'YYYY', 'YY', 'MM', 'M', 'DD', 'D' },
    time = { 'HH', 'H', 'hh', 'h', 'mm', 'A' },
}
local MAX_LENGTH = 24

--- An own pattern is made of placeholders and separators: at least one placeholder, no other letters.
local function validPattern(kind, value)
    if #value > MAX_LENGTH then return false end
    local rest, found = value, 0
    for _, token in ipairs(TOKENS[kind]) do
        local count
        rest, count = rest:gsub(token, '\0')
        found = found + count
    end
    return found > 0 and not rest:find('%a')
end

local function automatic(kind, locale)
    locale = type(locale) == 'string' and locale:lower():gsub('_', '-'):gsub('%s', '') or ''
    return (AUTO[locale] or AUTO[locale:match('^%a+') or ''] or FALLBACK)[kind]
end

---@param kind 'date'|'time'
---@param value any     Config.Date.format or Config.Date.time
---@param locale any    the language as written in the config ('de', 'en-US')
---@return string pattern, boolean valid  (false: the value was unusable and 'auto' applies)
function DateTime.resolve(kind, value, locale)
    if value == nil or value == '' then return automatic(kind, locale), true end
    if type(value) ~= 'string' then return automatic(kind, locale), false end
    local preset = value:lower()
    if preset == 'auto' then return automatic(kind, locale), true end
    local known = (kind == 'date' and DATE or TIME)[preset]
    if known then return known, true end
    if validPattern(kind, value) then return value, true end
    return automatic(kind, locale), false
end
