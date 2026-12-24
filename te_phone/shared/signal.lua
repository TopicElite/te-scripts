--- Signal bars (0–4) at a position: distance to the nearest tower of Config.towers. Without towers the
--- signal is always full.
function SignalBars(pos)
    if #Config.towers == 0 then return 4 end
    local nearest = math.huge
    for i = 1, #Config.towers do
        local dist = #(pos - Config.towers[i])
        if dist < nearest then nearest = dist end
    end
    for level = 4, 1, -1 do
        local range = Config.signal.ranges[level]
        if range and nearest <= range then return level end
    end
    return Config.signal.min
end
