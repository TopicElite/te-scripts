-- Client export Prices(prefix): the effective prices of all keys that start with prefix, from the server
-- (TE.callback of te_bridge). An empty table when the server does not answer.

exports('Prices', function(prefix)
    local result = TE.callback.await('prices', prefix)
    return type(result) == 'table' and result or {}
end)
