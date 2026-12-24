--- Server presets and the default layout as data, without natives (tested by src/test/lua/tehud_presets_test.lua).
--- A layout is the table the UI stores for a player (web/src/hud/layoutModel.js). Lua checks only the shape and the
--- size: the UI cleans every value itself.
---
--- One list of presets in three layers: the presets te_hud ships (SHIPPED), then config.lua, then the config
--- channel. A layer holds only its difference to the layers below: an entry with an id from below overrides it
--- (label and/or layout; a missing field keeps the one below), { id, hidden = true } hides it, an entry with a new id
--- adds a preset. Resetting removes the layer's entry, so an update of te_hud still reaches every shipped preset a
--- server never changed.

Layouts = {}

Layouts.MAX_PRESETS = 32
Layouts.MAX_LAYOUT_BYTES = 16 * 1024
-- Built-in base layouts of the UI (PRESETS in layoutModel.js). Every shipped preset is one of them unchanged.
Layouts.BUILTIN = { classic = true, strip = true, edge = true, round = true, minimal = true }
-- Earlier ids of the same base layouts; saved layouts, config.lua and channel blocks may still carry them, so they
-- are mapped on load (web/src/hud/layoutModel.js LEGACY_PRESETS, same table).
Layouts.LEGACY = { bisher = 'classic', leiste = 'strip', kante = 'edge', rund = 'round' }
-- What te_hud ships, in this order. The label comes from the UI texts (hud.preset.<id>) unless a layer sets one.
Layouts.SHIPPED_IDS = { 'classic', 'strip', 'edge', 'round', 'minimal' }
-- The default when no layer names one (DEFAULT_PRESET in layoutModel.js).
Layouts.SHIPPED_DEFAULT = 'strip'

local ID_PATTERN = '^[%w_%-]+$'

local function isList(t)
    return type(t) == 'table' and (next(t) == nil or t[1] ~= nil)
end

--- The current id for an earlier one, any other value unchanged.
function Layouts.id(id)
    return Layouts.LEGACY[id] or id
end

function Layouts.validId(id)
    return type(id) == 'string' and #id > 0 and #id <= 32 and id:match(ID_PATTERN) ~= nil
end

function Layouts.shipped()
    local list = {}
    for i, id in ipairs(Layouts.SHIPPED_IDS) do list[i] = { id = id, layout = { v = 2, preset = id } } end
    return list
end

--- An id from a label: lower case, letters, digits, '_' and '-'. A name taken by a shipped preset gets a suffix, so
--- "save as new" never overrides one by accident (ids like edge_server from earlier versions stay as they are).
function Layouts.idFrom(label)
    local id = tostring(label or ''):lower():gsub('[%s]+', '_'):gsub('[^%w_%-]', ''):sub(1, 32)
    if id == '' then id = 'preset' end
    if Layouts.BUILTIN[id] or Layouts.LEGACY[id] then id = (id .. '_server'):sub(1, 32) end
    return id
end

--- A layout table, or nil and why. encode: json.encode (passed in, the tests have none of their own).
function Layouts.cleanLayout(layout, encode)
    if type(layout) ~= 'table' or (next(layout) ~= nil and isList(layout)) then return nil, 'not a table' end
    if next(layout) == nil then return nil, 'empty' end
    if layout.g ~= nil and type(layout.g) ~= 'table' then return nil, 'g is not a table' end
    if layout.w ~= nil and type(layout.w) ~= 'table' then return nil, 'w is not a table' end
    if layout.use ~= nil and type(layout.use) ~= 'string' then return nil, 'use is not a text' end
    if Layouts.LEGACY[layout.preset] then layout.preset = Layouts.LEGACY[layout.preset] end
    if Layouts.LEGACY[layout.use] then layout.use = Layouts.LEGACY[layout.use] end
    if encode then
        local ok, text = pcall(encode, layout)
        if not ok or type(text) ~= 'string' then return nil, 'not encodable' end
        if #text > Layouts.MAX_LAYOUT_BYTES then return nil, 'too large' end
    end
    return layout
end

local function cleanLabel(label)
    if type(label) ~= 'string' then return nil end
    label = label:gsub('^%s+', ''):gsub('%s+$', ''):sub(1, 40)
    return label ~= '' and label or nil
end

--- The valid entries of one layer; problems are collected, not fatal (one bad entry must not drop the others).
--- An entry is { id, label?, layout? } or { id, hidden = true }.
function Layouts.cleanPresets(list, encode)
    local out, problems, seen = {}, {}, {}
    if list == nil then return out, problems end
    if not isList(list) then return out, { 'Presets is not a list' } end
    for i, entry in ipairs(list) do
        local id = type(entry) == 'table' and Layouts.id(entry.id) or nil
        local layout, why
        if type(entry) == 'table' and entry.layout ~= nil then layout, why = Layouts.cleanLayout(entry.layout, encode) end
        if type(entry) ~= 'table' then
            problems[#problems + 1] = ('preset %d is not a table'):format(i)
        elseif not Layouts.validId(id) then
            problems[#problems + 1] = ('preset %d: invalid id %s'):format(i, tostring(entry.id))
        elseif seen[id] then
            problems[#problems + 1] = ('preset %s twice'):format(id)
        elseif entry.layout ~= nil and not layout then
            problems[#problems + 1] = ('preset %s: layout %s'):format(id, why)
        elseif #out >= Layouts.MAX_PRESETS then
            problems[#problems + 1] = ('more than %d presets'):format(Layouts.MAX_PRESETS)
            break
        elseif entry.hidden == true then
            seen[id] = true
            out[#out + 1] = { id = id, hidden = true }
        elseif not layout and not cleanLabel(entry.label) then
            problems[#problems + 1] = ('preset %s: neither a layout nor a label'):format(id)
        else
            seen[id] = true
            out[#out + 1] = { id = id, label = cleanLabel(entry.label), layout = layout }
        end
    end
    return out, problems
end

--- One layer (config.lua or the config channel): { presets, default } with default false when it has none.
function Layouts.cleanSource(presets, default, encode)
    local list, problems = Layouts.cleanPresets(presets, encode)
    local def = false
    if default ~= nil and default ~= false and not (type(default) == 'table' and next(default) == nil) then
        local why
        def, why = Layouts.cleanLayout(default, encode)
        if not def then
            problems[#problems + 1] = 'Default: ' .. tostring(why)
            def = false
        end
    end
    return { presets = list, default = def }, problems
end

local function copy(entry)
    return { id = entry.id, label = entry.label, layout = entry.layout, hidden = entry.hidden, shipped = entry.shipped,
        changed = entry.changed }
end

--- The list after laying `layers` (bottom first) over the shipped presets, hidden entries included, and the problems
--- (an override of nothing that has no layout). Entries carry shipped (te_hud ships the id) and changed (a layer
--- overrides or hides it).
function Layouts.stack(layers)
    local list, at, problems = {}, {}, {}
    for i, entry in ipairs(Layouts.shipped()) do
        list[i] = { id = entry.id, layout = entry.layout, shipped = true, changed = false }
        at[entry.id] = i
    end
    for _, layer in ipairs(layers) do
        for _, entry in ipairs(layer and layer.presets or {}) do
            local below = at[entry.id] and list[at[entry.id]]
            if below then
                if entry.hidden then
                    below.hidden = true
                else
                    below.hidden = nil
                    below.label = entry.label or below.label
                    below.layout = entry.layout or below.layout
                end
                below.changed = true
            elseif entry.hidden then
                -- Hides something no layer below has (any more): nothing to do.
            elseif not entry.layout then
                problems[#problems + 1] = ('preset %s: no layout and nothing below to take it from'):format(entry.id)
            elseif #list < Layouts.MAX_PRESETS then
                list[#list + 1] = { id = entry.id, label = entry.label or entry.id, layout = entry.layout,
                    shipped = false, changed = false }
                at[entry.id] = #list
            end
        end
    end
    return list, problems
end

local function visible(list)
    local out = {}
    for _, entry in ipairs(list) do if not entry.hidden then out[#out + 1] = copy(entry) end end
    return out
end

local function find(list, id)
    for i, entry in ipairs(list) do if entry.id == id then return entry, i end end
    return nil
end

--- The default as players get it: a layout, or { use = <id of a visible preset> }. A default naming a preset that is
--- hidden or gone falls back to the shipped default, else the first preset; the second value says so.
function Layouts.resolveDefault(presets, default)
    local fallback = (find(presets, Layouts.SHIPPED_DEFAULT) and Layouts.SHIPPED_DEFAULT) or (presets[1] and presets[1].id)
    if type(default) == 'table' and type(default.use) == 'string' then
        local id = Layouts.id(default.use)
        if find(presets, id) then return { use = id } end
        return fallback and { use = fallback } or false, ('Default: preset %s is hidden or missing, %s is used')
            :format(id, tostring(fallback))
    end
    if type(default) == 'table' and next(default) ~= nil then return default end
    return fallback and { use = fallback } or false
end

--- What the players get from config.lua (file) and the channel (nil = only the file): the visible presets and the
--- default, plus the problems found on the way.
function Layouts.merge(file, channel)
    local list, problems = Layouts.stack({ file, channel })
    local presets = visible(list)
    local default = (channel and channel.default) or (file and file.default) or false
    local resolved, why = Layouts.resolveDefault(presets, default)
    if why then problems[#problems + 1] = why end
    return { presets = presets, default = resolved }, problems
end

--- Where an admin's change goes: 'channel' (te_bridge config channel) or 'file' (a snippet for config.lua).
--- mode = Config.PresetStore; revision = the block's revision in the channel (0 = nothing published).
function Layouts.store(mode, revision, hasChannel)
    if not hasChannel then return 'file' end
    if mode == 'channel' then return 'channel' end
    if mode == 'file' then return 'file' end
    return (tonumber(revision) or 0) > 0 and 'channel' or 'file'
end

local function count(list)
    local n = 0
    for _, entry in ipairs(list) do if not entry.hidden then n = n + 1 end end
    return n
end

--- Applies one admin action to the layer being edited and returns the new layer, or nil and the result code.
--- below = the layers under it (bottom first; {} for config.lua, { file } for the channel).
---   save    { label, layout }       a new preset (id from the label; the same name replaces an own one)
---   update  { id, label?, layout? } change a preset of the list, a shipped one too
---   default { id } | { layout }     the default for players without a layout of their own
---   delete  { id, default? }        remove or hide a preset; deleting the default needs the new one in `default`
---   reset   { id }                  drop this layer's change to a preset from below (back to the state below)
function Layouts.apply(source, op, args, encode, below)
    below = below or {}
    local next_ = { presets = {}, default = source and source.default or false }
    for i, entry in ipairs(source and source.presets or {}) do next_.presets[i] = entry end
    local under = Layouts.stack(below)
    local layers = {}
    for i, layer in ipairs(below) do layers[i] = layer end
    layers[#layers + 1] = next_
    local stacked = Layouts.stack(layers)
    local shown = visible(stacked)
    local id = type(args.id) == 'string' and Layouts.id(args.id) or nil

    if op == 'save' then
        local label = cleanLabel(args.label)
        if not label then return nil, 'invalid' end
        local layout = Layouts.cleanLayout(args.layout, encode)
        if not layout then return nil, 'invalid' end
        layout.sp = nil
        id = Layouts.idFrom(label)
        local n = 1
        while find(under, id) do
            n = n + 1
            id = (Layouts.idFrom(label):sub(1, 29) .. '_' .. n)
        end
        local _, at = find(next_.presets, id)
        if at then
            next_.presets[at] = { id = id, label = label, layout = layout }
            return next_, 'saved', id
        end
        if #stacked >= Layouts.MAX_PRESETS or #next_.presets >= Layouts.MAX_PRESETS then return nil, 'tooMany' end
        next_.presets[#next_.presets + 1] = { id = id, label = label, layout = layout }
        return next_, 'saved', id
    elseif op == 'update' then
        if not id or not find(shown, id) then return nil, 'notFound' end
        local label = cleanLabel(args.label)
        local layout
        if args.layout ~= nil then
            layout = Layouts.cleanLayout(args.layout, encode)
            if not layout then return nil, 'invalid' end
            layout.sp = nil
        end
        if not label and not layout then return nil, 'invalid' end
        local base = find(under, id)
        if base and label and label == base.label then label = nil end
        local own, at = find(next_.presets, id)
        local entry = { id = id, label = label or (own and not own.hidden and own.label) or nil,
            layout = layout or (own and own.layout) or nil }
        if not base and not entry.layout then entry.layout = find(shown, id).layout end
        if not base and not entry.label then entry.label = find(shown, id).label end
        if base and not entry.label and not entry.layout then
            -- Nothing left that differs from below: the same as a reset.
            if at then table.remove(next_.presets, at) end
        elseif at then
            next_.presets[at] = entry
        else
            next_.presets[#next_.presets + 1] = entry
        end
        return next_, 'saved', id
    elseif op == 'default' then
        if id then
            if not find(shown, id) then return nil, 'notFound' end
            next_.default = { use = id }
            return next_, 'defaultSet', id
        end
        local layout = Layouts.cleanLayout(args.layout, encode)
        if not layout then return nil, 'invalid' end
        layout.sp = nil
        next_.default = layout
        return next_, 'defaultSet'
    elseif op == 'delete' then
        if not id or not find(shown, id) then return nil, 'notFound' end
        if count(stacked) <= 1 then return nil, 'lastPreset' end
        local def = next_.default
        for i = #below, 1, -1 do def = def or below[i].default end
        local current = Layouts.resolveDefault(shown, def)
        if type(current) == 'table' and current.use == id then
            local replacement = type(args.default) == 'string' and Layouts.id(args.default) or nil
            if not replacement or replacement == id or not find(shown, replacement) then return nil, 'isDefault' end
            next_.default = { use = replacement }
        end
        local _, at = find(next_.presets, id)
        if find(under, id) then
            if at then next_.presets[at] = { id = id, hidden = true } else next_.presets[#next_.presets + 1] = { id = id, hidden = true } end
        elseif at then
            table.remove(next_.presets, at)
        end
        return next_, 'deleted', id
    elseif op == 'reset' then
        if not id or not find(under, id) then return nil, 'notFound' end
        local _, at = find(next_.presets, id)
        if not at then return nil, 'notFound' end
        table.remove(next_.presets, at)
        return next_, 'reset', id
    end
    return nil, 'invalid'
end

-- ---------------------------------------------------------------------------
-- Lua snippet for config.lua
-- ---------------------------------------------------------------------------

local function luaKey(k)
    if type(k) == 'string' and k:match('^[%a_][%w_]*$') then return k end
    return '[' .. (type(k) == 'string' and ('%q'):format(k) or tostring(k)) .. ']'
end

local function luaValue(v, indent)
    local t = type(v)
    if t == 'string' then return ('%q'):format(v) end
    if t == 'number' then
        if v == math.floor(v) and math.abs(v) < 1e15 then return ('%d'):format(v) end
        return tostring(v)
    end
    if t == 'boolean' then return tostring(v) end
    if t ~= 'table' then return 'nil' end
    if next(v) == nil then return '{}' end
    local inner = indent .. '    '
    local parts = {}
    if isList(v) then
        for _, item in ipairs(v) do parts[#parts + 1] = inner .. luaValue(item, inner) end
    else
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, k in ipairs(keys) do parts[#parts + 1] = inner .. luaKey(k) .. ' = ' .. luaValue(v[k], inner) end
    end
    return '{\n' .. table.concat(parts, ',\n') .. ',\n' .. indent .. '}'
end
Layouts.luaValue = luaValue

--- The keys Presets and Default of config.lua for a layer (only its difference to the shipped presets), ready to
--- paste inside its `return { ... }`.
function Layouts.snippet(source)
    local presets = {}
    for i, entry in ipairs(source.presets or {}) do
        presets[i] = { id = entry.id, label = entry.label, layout = entry.layout, hidden = entry.hidden or nil }
    end
    return '    Presets = ' .. luaValue(presets, '    ') .. ',\n'
        .. '    Default = ' .. luaValue(source.default or {}, '    ') .. ',\n'
end
