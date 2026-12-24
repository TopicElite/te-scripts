-- Names of characters for lists of offline players (residents, owners, logs). te_bridge only knows the online
-- ones, so te_housing keeps the last known name of every character that loaded once.

Names = {}

local cache = {}

CreateThread(function()
    DB.Query([[
        CREATE TABLE IF NOT EXISTS `te_housing_names` (
            `identifier` VARCHAR(64) NOT NULL PRIMARY KEY,
            `name` VARCHAR(100) NOT NULL,
            `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_bin
    ]])
end)

function Names.Get(identifier)
    if not identifier then return nil end
    if cache[identifier] then return cache[identifier] end
    local row = DB.Single('SELECT `name` FROM `te_housing_names` WHERE `identifier` = @id LIMIT 1', { ['@id'] = identifier })
    if row and row.name then cache[identifier] = row.name end
    return row and row.name or nil
end

local function remember(src)
    local identifier, name = FW.GetIdentifier(src), FW.GetName(src)
    if not identifier or not name or cache[identifier] == name then return end
    cache[identifier] = name
    DB.Query([[
        INSERT INTO `te_housing_names` (`identifier`, `name`) VALUES (@id, @name)
        ON DUPLICATE KEY UPDATE `name` = VALUES(`name`)
    ]], { ['@id'] = identifier, ['@name'] = name })
end

FW.OnPlayerLoaded(remember)

AddEventHandler('onResourceStart', function(resource)
    if resource ~= GetCurrentResourceName() then return end
    for _, src in ipairs(FW.GetPlayers()) do remember(src) end
end)
