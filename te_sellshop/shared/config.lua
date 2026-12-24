-- Settings from config/config.default.lua and the operator's config/config.lua, merged by te_bridge (loadConfig).
-- While te_bridge is not started yet the defaults apply. The merchant list itself is read by server/source.lua,
-- the only place that decides between this file and te_bridge's config channel.

local RESOURCE = GetCurrentResourceName()

local function defaults()
    local source = LoadResourceFile(RESOURCE, "config/config.default.lua")
    local chunk = source and load(source, "@" .. RESOURCE .. "/config/config.default.lua", "t", {})
    local ok, result = pcall(chunk or function() return {} end)
    return ok and type(result) == "table" and result or {}
end

local ok, loaded = pcall(function() return exports.te_bridge:loadConfig(RESOURCE, "config/", { "merchants" }) end)
Config = (ok and type(loaded) == "table") and loaded or defaults()

local function clamp(value, min, max, fallback)
    value = tonumber(value)
    if not value then return fallback end
    return math.max(min, math.min(max, value))
end

Config.interactDistance = clamp(Config.interactDistance, 0.5, 10, 2.0)
Config.serverDistance = clamp(Config.serverDistance, Config.interactDistance, 50, 5.0)
Config.spawnDistance = clamp(Config.spawnDistance, 10, 300, 60)
Config.sellDuration = math.floor(clamp(Config.sellDuration, 0, 60000, 2500))
Config.cooldown = math.floor(clamp(Config.cooldown, 0, 60000, 1500))
Config.maxLines = math.floor(clamp(Config.maxLines, 1, 500, 50))
Config.maxPerLine = math.floor(clamp(Config.maxPerLine, 1, 100000, 1000))

local metadata = type(Config.metadata) == "table" and Config.metadata or {}
local ignore = {}
for _, key in ipairs(type(metadata.ignore) == "table" and metadata.ignore or {}) do ignore[key] = true end
Config.metadata = { mode = SellshopRules.METADATA_MODES[metadata.mode] and metadata.mode or "plain", ignore = ignore }

local dynamic = type(Config.dynamic) == "table" and Config.dynamic or {}
Config.dynamic = {
    enabled = dynamic.enabled == true,
    dropPerUnit = clamp(dynamic.dropPerUnit, 0, 1, 0.002),
    floor = clamp(dynamic.floor, 0, 1, 0.5),
    halfLife = clamp(dynamic.halfLife, 1, 100000, 60),
}

Config.imageSource = Config.imageSource == "url" and "url" or "inventory"
Config.logCategory = type(Config.logCategory) == "string" and Config.logCategory ~= "" and Config.logCategory or "sellshop"
Config.locale = TE.setLocale(Config.locale)
