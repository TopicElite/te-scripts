-- The only place that loads the catalog (categories, recipes, workbenches, limits). Two sources:
--   1. the config channel of te_bridge (area config: getConfig/reportConfig/publishFileConfig, local event
--      te_bridge:configChanged), where the panel publishes revisions with rollback;
--   2. the settings file (Config.catalog), or config/catalog.example.lua with `example = true` while it is empty.
-- The channel wins once it holds a revision. A te_bridge without the channel answers no export, then the file
-- counts. Every revision is checked by CraftRules.cleanCatalog; a revision with problems still loads its valid
-- entries and reports the problems back, so a typo in one recipe never takes down the other workbenches.

Catalog = {}

local RESOURCE = GetCurrentResourceName()
local NAME = 'catalog'

local loaded = false
local current = { categories = {}, recipes = {}, workbenches = {}, limits = { active = 5, total = 10 } }
local revision = nil
local listeners = {}

local function bridge(fn, ...)
    local args = table.pack(...)
    local ok, a, b = pcall(function() return exports.te_bridge[fn](exports.te_bridge, table.unpack(args, 1, args.n)) end)
    if not ok then return nil end
    return a, b
end

local function fileCatalog()
    local raw = Config.catalog
    if CraftRules.isEmpty(raw) and Config.example then
        local source = LoadResourceFile(RESOURCE, 'config/catalog.example.lua')
        local chunk = source and load(source, ('@%s/config/catalog.example.lua'):format(RESOURCE), 't', {})
        local ok, example = pcall(chunk or function() return nil end)
        if ok and type(example) == 'table' then return example, 'example' end
    end
    return raw, 'file'
end

--- The channel's block: data (nil = the file counts) and revision (0 = nothing published, nil = channel missing or
--- not readable).
local function channelCatalog()
    local data, rev = bridge('getConfig', RESOURCE, NAME)
    return type(data) == 'table' and data or nil, tonumber(rev)
end

local function apply(raw, source, rev)
    local catalog, problems = CraftRules.cleanCatalog(raw)
    for _, line in ipairs(problems) do
        Log.warn('CatalogProblem', nil, { message = ('%s (%s): %s'):format(NAME, source, line) })
    end
    -- rules that act now but were often written without effect elsewhere: name them once per load
    local notices = CraftRules.notices(catalog)
    for _, line in ipairs(notices) do
        Log.info('CatalogNotice', nil, { message = ('%s (%s): %s'):format(NAME, source, line) })
    end
    current, revision, loaded = catalog, rev, true
    if source == 'channel' then
        -- the notices stay out: they describe valid entries, and the panel would show them as something left out
        bridge('reportConfig', RESOURCE, NAME, rev, true, #problems > 0 and problems or nil)
    end
    local count = 0
    for _ in pairs(catalog.workbenches) do count = count + 1 end
    Log.info('CatalogLoaded', nil, { message = ('catalog from %s%s: %d workbenches'):format(source,
        rev and (' revision ' .. tostring(rev)) or '', count), source = source, revision = rev })
    for _, fn in ipairs(listeners) do
        local ok, err = pcall(fn, current)
        if not ok then Log.error('CatalogListener', nil, { message = tostring(err) }) end
    end
end

--- Loads the catalog from the channel, else from the file. Also offers the file's state to the channel, so the
--- panel can show and adopt it.
function Catalog.reload()
    local raw, source = fileCatalog()
    if source == 'file' then bridge('publishFileConfig', RESOURCE, NAME, raw) end
    local data, rev = channelCatalog()
    -- not readable right now: keep the catalogue that counts
    if rev == nil and loaded then return end
    if data then
        apply(data, 'channel', rev)
    else
        apply(raw, source, nil)
        -- nothing published in the panel: tell it the file counts
        if rev == 0 then bridge('reportConfig', RESOURCE, NAME, 0, true, nil) end
    end
end

function Catalog.get() return current end
function Catalog.revision() return revision end

--- fn(catalog) after every load (start and each new revision).
function Catalog.onChange(fn) listeners[#listeners + 1] = fn end

AddEventHandler('te_bridge:configChanged', function(resource, name)
    if resource ~= RESOURCE or name ~= NAME then return end
    Catalog.reload()
end)

-- te_bridge restarted: its channel cache is new, ask again.
AddEventHandler('onResourceStart', function(name)
    if name == 'te_bridge' then SetTimeout(2000, Catalog.reload) end
end)
