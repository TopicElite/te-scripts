-- Every line goes to the log area of te_bridge, which prints warn and error to the console; the console here only
-- serves when te_bridge is unreachable. Debug lines only print with Config.Debug.

Log = {}

local function format(text, ...)
    if select('#', ...) > 0 then
        local ok, formatted = pcall(string.format, text, ...)
        if ok then text = formatted end
    end

    return text
end

local function out(colour, level, tag, text)
    print(('^%d[%s] %s:^7 %s'):format(colour, tag, level, text))
end

--- An event for the log script of the server (te_bridge area log). Returns whether a log script took it
--- and whether te_bridge was reachable at all (te_bridge prints warn/error to the console itself).
function Log.Event(event, level, actor, data)
    local ok, sent = pcall(function() return exports.te_bridge:log(event, level, actor, data) end)
    return ok and sent == true, ok
end

local function console(colour, level, label, tag, text, ...)
    text = format(text, ...)

    local _, reached = Log.Event('ServerLog', level, nil, { tag = tag, message = text })
    if reached then return end

    out(colour, label, tag, text)
end

function Log.Info(tag, text, ...)  console(2, 'info', 'info', tag, text, ...) end
function Log.Warn(tag, text, ...)  console(3, 'warn', 'warning', tag, text, ...) end
function Log.Error(tag, text, ...) console(1, 'error', 'error', tag, text, ...) end

function Log.Debug(tag, text, ...)
    if Config.Debug then out(5, 'debug', tag, format(text, ...)) end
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
