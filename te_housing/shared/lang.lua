-- Texts for players from locales/<lang>.json (TE.locale of te_bridge, English as fallback). Lang keeps the old
-- shape: Lang.house.menu_title reads the key "house.menu_title"; a key that is no text is a group (Lang.log.kinds).
-- Console output stays English and is not here.

Config.Locale = TE.setLocale(Config.Locale)

local function group(prefix)
    return setmetatable({}, {
        __index = function(_, key)
            local full = prefix .. '.' .. tostring(key)
            local text = TE.locale(full)
            if text ~= full then return text end
            return group(full)
        end,
    })
end

Lang = setmetatable({}, {
    __index = function(_, section) return group(tostring(section)) end,
})

-- Labels of the key rights (Config.KeyRights) from the texts, the UI gets them with the list.
for _, right in ipairs(Config.KeyRights or {}) do
    right.label = right.label or TE.locale('keyrights.' .. right.name)
    right.hint = right.hint or TE.locale('keyrights.' .. right.name .. '_hint')
end

--- The text of a key, or fallback when the locales do not know it (TE.locale returns the key itself then).
local function textOr(key, fallback)
    local text = TE.locale(key)
    if text == key then return fallback end
    return text
end

-- Names of the furniture catalogue (Config.Catalog): category catalog.category.<id>, piece catalog.item.<model>.
-- An entry with its own label in config/config.lua keeps it; without a text the id or model name is shown.
for _, category in ipairs(Config.Catalog or {}) do
    if type(category) == 'table' then
        category.label = category.label or textOr('catalog.category.' .. tostring(category.id), tostring(category.id))
        for _, item in ipairs(category.items or {}) do
            if type(item) == 'table' and item.model then
                item.label = item.label or textOr('catalog.item.' .. item.model, item.model)
            end
        end
    end
end

-- Shells (Config.Shells.list): name shells.name.<id> for the creator, the label adds "Empty: " or "Furnished: " for
-- the lists of the agent tools.
for _, shell in ipairs(Config.Shells and Config.Shells.list or {}) do
    if type(shell) == 'table' and shell.id then
        shell.name = shell.name or shell.label or textOr('shells.name.' .. shell.id, shell.id)
        shell.label = shell.label
            or TE.locale(shell.furnished and 'shells.label_furnished' or 'shells.label_empty', shell.name)
    end
end

-- Burglary: loot spots robbery.spot.<kind>, loot robbery.loot.<name>.
local robbery = Config.Robbery or {}
for _, spot in ipairs(robbery.spots or {}) do
    spot.label = spot.label or textOr('robbery.spot.' .. tostring(spot.kind), tostring(spot.kind))
end
for _, loot in ipairs(robbery.items or {}) do
    loot.label = loot.label or textOr('robbery.loot.' .. tostring(loot.name), tostring(loot.name))
end
