-- Own table: radio name, saved frequencies and radio animation per character.

Schema = { ready = false }

CreateThread(function()
    local ok, err = pcall(function()
        MySQL.query.await([[
            CREATE TABLE IF NOT EXISTS te_radio_profiles (
                identifier VARCHAR(64) NOT NULL PRIMARY KEY,
                radio_name VARCHAR(30) NULL,
                presets TEXT NULL,
                animation VARCHAR(16) NULL,
                updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin
        ]])
    end)
    if not ok then
        print(('^1[te_radio] table te_radio_profiles could not be created: %s^0'):format(tostring(err)))
        return
    end
    Schema.ready = true
end)

function Schema.await()
    local waited = 0
    while not Schema.ready and waited < 10000 do
        Wait(100)
        waited = waited + 100
    end
    return Schema.ready
end
