-- The garages (Config.Garages) come from files, not from config.default.lua:
--   config/garages.lua          the operator's garages: written by the panel module "garages" or by hand.
--                               Never shipped, so unpacking a new release cannot overwrite it.
--   config/garages.default.lua  the shipped example (public garages and impounds of the GTA map), used only
--                               when there is no config/garages.lua.
--   config/garages.local.lua    optional, never shipped and never written by the panel; runs afterwards and may
--                               replace the list (Config.Garages = { … }), add to it or remove from it
--                               (Config.Garages.x = nil).
-- All three are Lua scripts (vector3/vector4 allowed). They are read with LoadResourceFile instead of being listed
-- as shared_scripts because FXServer cannot skip a missing shared_script.
local RESOURCE = GetCurrentResourceName()
local broken = false

local function run(path)
    local source = LoadResourceFile(RESOURCE, path)
    if not source then return false end
    local chunk, err = load(source, ('@%s/%s'):format(RESOURCE, path), 't')
    local ok = chunk ~= nil
    if ok then ok, err = pcall(chunk) end
    if not ok then
        print(('^1[te_garage] %s is ignored: %s^0'):format(path, tostring(err)))
        broken = true
    end
    return true
end

-- A broken garages.lua does not fall back to the example: the example garages would appear on a server that
-- has its own and hide the error.
if not run('config/garages.lua') then
    run('config/garages.default.lua')
end
run('config/garages.local.lua')
Config.Garages = Config.Garages or {}
-- server/schema.lua moves old garage ids only when it can see every garage the operator configured.
GarageFilesBroken = broken
