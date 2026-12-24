-- Creates the tables from sql/te_economy.sql at every start; the other files wait for it (TeEconomy.AwaitSchema).

TeEconomy = TeEconomy or {}

local ready = false

function TeEconomy.AwaitSchema()
    while not ready do Wait(100) end
end

MySQL.ready(function()
    local source = LoadResourceFile(GetCurrentResourceName(), 'sql/te_economy.sql') or ''
    source = source:gsub('%-%-[^\n]*', '')
    for statement in source:gmatch('([^;]+);') do
        if statement:match('%S') then
            local ok, err = pcall(MySQL.query.await, statement)
            if not ok then print(('^1[te_economy] creating the tables failed: %s^0'):format(tostring(err))) end
        end
    end
    ready = true
end)
