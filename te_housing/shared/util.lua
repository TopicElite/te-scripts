-- Small helpers instead of ox_lib.

Util = {}

--- true when the list contains the value.
function Util.contains(list, value)
    if type(list) ~= 'table' then return false end
    for _, entry in pairs(list) do
        if entry == value then return true end
    end
    return false
end

--- true when two values are equal, tables compared deeply.
function Util.matches(a, b)
    if a == b then return true end
    if type(a) ~= 'table' or type(b) ~= 'table' then return false end
    for key, value in pairs(a) do
        if not Util.matches(value, b[key]) then return false end
    end
    for key in pairs(b) do
        if a[key] == nil then return false end
    end
    return true
end
