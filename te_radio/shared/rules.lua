-- Plain rules over the settings (no natives).

Rules = {}

--- The group of a job, nil when it has none.
function Rules.groupOfJob(job)
    if type(job) ~= 'string' then return nil end
    for _, group in ipairs(Config.groups or {}) do
        for _, name in ipairs(group.jobs or {}) do
            if name == job then return group.name end
        end
    end
    return nil
end

function Rules.group(name)
    for _, group in ipairs(Config.groups or {}) do
        if group.name == name then return group end
    end
    return nil
end

local WHOLE_DIGITS, DECIMALS = 6, 3

--- The one written form of a frequency ("123.4", "123.40" and "0123.4" are all "123.4", "123" is "123.0"), nil when it
--- is none. Voice scripts tell channels apart by their text, so every way in goes through here: joining, locking,
--- saving and comparing.
function Rules.frequency(value)
    local whole, decimals = tostring(value or ''):match('^%s*(%d+)%.?(%d*)%s*$')
    if not whole then return nil end

    whole = whole:gsub('^0+(%d)', '%1')
    decimals = decimals:gsub('0+$', '')
    if #whole > WHOLE_DIGITS or #decimals > DECIMALS then return nil end
    if decimals == '' then decimals = '0' end
    if whole == '0' and decimals == '0' then return nil end

    return whole .. '.' .. decimals
end

function Rules.inRange(frequency, range)
    local value = tonumber(frequency)
    local from, to = tonumber(range and range.from), tonumber(range and range.to)
    if not value or not from or not to then return false end
    return value >= from and value <= to
end

function Rules.canUseShortwave(groupName)
    local group = Rules.group(groupName)
    return group ~= nil and group.shortwave == true
end

function Rules.colour(channel)
    if channel == Config.shortwaveChannel then return Config.shortwaveColour end
    return (Config.colours or {})[channel]
end

function Rules.animation(id)
    for _, preset in ipairs(Config.animations or {}) do
        if preset.id == id then return preset end
    end
    return nil
end

function Rules.mayBlock(job)
    local jobs = Config.tempBlock.jobs or {}
    if #jobs == 0 then return true end
    for _, name in ipairs(jobs) do
        if name == job then return true end
    end
    return false
end
