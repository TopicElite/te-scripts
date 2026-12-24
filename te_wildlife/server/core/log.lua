-- Console output (English) and events for a log script (te_bridge area log).

Log = {}

local function out(colour, level, tag, text, ...)
    if select('#', ...) > 0 then
        local ok, formatted = pcall(string.format, text, ...)
        if ok then text = formatted end
    end

    print(('^%d[%s] %s:^7 %s'):format(colour, tag, level, text))
end

function Log.Info(tag, text, ...)  out(2, 'info', tag, text, ...) end
function Log.Warn(tag, text, ...)  out(3, 'warning', tag, text, ...) end
function Log.Error(tag, text, ...) out(1, 'error', tag, text, ...) end

--- An event for a log script; without one nothing is written.
function Log.Event(event, level, actor, data)
    exports.te_bridge:log(event, level, actor, data)
end

function Log.Debug(tag, text, ...)
    if Config.Debug then out(5, 'debug', tag, text, ...) end
end

--- A message over several lines that should not get lost in the console.
function Log.Box(level, lines)
    local colour = level == 'error' and 1 or (level == 'warn' and 3 or 2)
    local width = 0

    for _, line in ipairs(lines) do
        if #line > width then width = #line end
    end

    local bar = ('='):rep(width + 4)

    print(('^%d%s^7'):format(colour, bar))
    for _, line in ipairs(lines) do
        print(('^%d| %s%s |^7'):format(colour, line, (' '):rep(width - #line)))
    end
    print(('^%d%s^7'):format(colour, bar))
end
