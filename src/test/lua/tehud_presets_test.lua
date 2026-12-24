-- Presets and default layout of te_hud (te_hud/server/layouts.lua) outside of FiveM: the shipped presets, the layers
-- config.lua and config channel over them (override, hide, reset), the default that never points to nothing, legacy
-- ids, old config.lua and old channel revisions, the actions and the config.lua lines.
-- Start from the repository root: lua5.3 src/test/lua/tehud_presets_test.lua

local failures = 0
local function check(ok, what)
    if ok then print("ok   " .. what) else
        failures = failures + 1
        print("FAILED: " .. what)
    end
end

dofile("te_hud/server/layouts.lua")

-- a stand-in for json.encode: only the length matters here
local function encode(t)
    local n = 0
    local function walk(v) if type(v) == "table" then for _, x in pairs(v) do walk(x) end else n = n + #tostring(v) end end
    walk(t)
    return ("x"):rep(n)
end

local function ids(list)
    local out = {}
    for i, entry in ipairs(list) do out[i] = entry.id end
    return table.concat(out, ",")
end
local function byId(list, id)
    for _, entry in ipairs(list) do if entry.id == id then return entry end end
end

local police = { id = "police", label = "Police", layout = { v = 2, preset = "edge", g = { font = "oswald" } } }

-- ids
check(Layouts.validId("police") and Layouts.validId("a_b-1") and Layouts.validId("edge") and Layouts.validId("kante_server"),
    "ids: letters, digits, _ and -; shipped ids and earlier ones like kante_server are valid")
check(not Layouts.validId("a b") and not Layouts.validId(("x"):rep(33)) and not Layouts.validId(nil), "ids: space, too long, nil refused")
check(Layouts.idFrom("Police Day") == "police_day" and Layouts.idFrom("Edge") == "edge_server" and Layouts.idFrom("Rund") == "rund_server"
    and Layouts.idFrom("!!") == "preset", "ids from labels: lower case, a shipped name gets a suffix, empty becomes preset")

-- no panel and an empty config.lua: the shipped presets, default strip
local file, problems = Layouts.cleanSource({}, {}, encode)
check(#file.presets == 0 and file.default == false and #problems == 0, "empty config: no entries, no default, no warning")
local merged, found = Layouts.merge(file, nil)
check(ids(merged.presets) == "classic,strip,edge,round,minimal" and merged.default.use == "strip" and #found == 0,
    "empty config: the five shipped presets, default strip")
check(merged.presets[2].shipped and not merged.presets[2].changed and merged.presets[2].label == nil
    and merged.presets[2].layout.preset == "strip", "shipped preset: no label (the UI names it), its base layout")

-- an old config.lua (before one list): own presets and Default load unchanged
file, problems = Layouts.cleanSource({ police, { id = "x", layout = "no" }, police, { id = "nolabel", layout = { preset = "round" } },
    { id = "kante_server", label = "Kante", layout = { preset = "edge" } } }, { use = "police" }, encode)
check(#file.presets == 3 and #problems == 2, "old config: bad entries dropped with a warning each")
merged = Layouts.merge(file, nil)
check(ids(merged.presets) == "classic,strip,edge,round,minimal,police,nolabel,kante_server" and merged.default.use == "police",
    "old config: own presets after the shipped ones, default by name")
check(byId(merged.presets, "nolabel").label == "nolabel", "old config: label falls back to the id")
local _, notList = Layouts.cleanSource({ id = "x" }, nil, encode)
check(#notList == 1, "config: Presets that is no list is refused")
local _, bigDefault = Layouts.cleanSource({}, { g = { a = ("y"):rep(Layouts.MAX_LAYOUT_BYTES + 1) } }, encode)
check(#bigDefault == 1, "config: a default above the size limit is refused")
local _, empty = Layouts.cleanSource({ { id = "x" } }, nil, encode)
check(#empty == 1, "config: an entry with neither layout, label nor hidden is refused")
_, found = Layouts.merge(Layouts.cleanSource({ { id = "newone", label = "Only a name" } }, nil, encode), nil)
check(#found == 1, "config: a new id without a layout is reported")

-- override, hide, legacy ids in config.lua
file = Layouts.cleanSource({ { id = "edge", label = "Police edge", layout = { preset = "edge", g = { font = "oswald" } } },
    { id = "rund", label = "Round (renamed)" }, { id = "minimal", hidden = true } }, { use = "kante" }, encode)
merged = Layouts.merge(file, nil)
local edge = byId(merged.presets, "edge")
check(edge.label == "Police edge" and edge.layout.g.font == "oswald" and edge.shipped and edge.changed, "override: label and layout of a shipped preset")
local round = byId(merged.presets, "round")
check(round.label == "Round (renamed)" and round.layout.preset == "round" and round.changed, "override: label only keeps the shipped layout; legacy id rund = round")
check(not byId(merged.presets, "minimal") and #merged.presets == 4, "hide: a hidden shipped preset is not in the list")
check(merged.default.use == "edge", "legacy id in Default.use mapped")
check(not byId(merged.presets, "classic").changed, "untouched shipped preset stays unchanged (an update of te_hud reaches it)")
local sized = Layouts.cleanSource({ { id = "strip", layout = { preset = "strip",
    w = { chat = { ax = "l", ay = "b", x = 24, y = 300, w = 620, h = 340 } } } } }, false, encode)
local chat = byId(Layouts.merge(sized, nil).presets, "strip").layout.w.chat
check(chat.w == 620 and chat.h == 340, "override: the chat size of a preset is kept")

-- the default can never point to nothing
merged, found = Layouts.merge(Layouts.cleanSource({ { id = "strip", hidden = true } }, { use = "gone" }, encode), nil)
check(merged.default.use == "classic" and #found == 1, "default to a missing preset: first preset, with a warning (strip hidden)")
merged = Layouts.merge(Layouts.cleanSource({ { id = "edge", hidden = true } }, { use = "edge" }, encode), nil)
check(merged.default.use == "strip", "default to a hidden preset: the shipped default")
merged = Layouts.merge(Layouts.cleanSource({}, { preset = "classic", g = { font = "inter" } }, encode), nil)
check(merged.default.g.font == "inter", "default as a layout (old config) stays a layout")

-- channel over the file (an old revision has the same shape)
file = Layouts.cleanSource({ police }, { use = "police" }, encode)
local channel = Layouts.cleanSource({ { id = "police", label = "Police (new)", layout = { preset = "classic" } },
    { id = "ems", label = "EMS", layout = { preset = "round" } }, { id = "classic", hidden = true } },
    { preset = "strip", g = { font = "inter" } }, encode)
merged = Layouts.merge(file, channel)
check(ids(merged.presets) == "strip,edge,round,minimal,police,ems" and byId(merged.presets, "police").label == "Police (new)",
    "merge: channel replaces by id, adds after, hides a shipped one")
check(merged.default.g.font == "inter", "merge: the channel's default wins")
merged = Layouts.merge(file, { presets = {}, default = false })
check(merged.default.use == "police", "merge: without a channel default the file's counts")

-- where a change goes
check(Layouts.store("auto", 0, true) == "file" and Layouts.store("auto", 3, true) == "channel", "store auto: channel once it holds a revision")
check(Layouts.store("channel", 0, true) == "channel" and Layouts.store("file", 5, true) == "file", "store: channel and file as configured")
check(Layouts.store("channel", 5, false) == "file", "store: older te_bridge without the channel = file")

-- actions (file mode: below = {})
local layout = { v = 2, preset = "edge", sp = "police", g = { font = "barlow" } }
local after, code, id = Layouts.apply(file, "save", { label = "  Night  ", layout = layout }, encode, {})
check(code == "saved" and id == "night" and #after.presets == 2 and after.presets[2].label == "Night" and after.presets[2].layout.sp == nil,
    "save: new preset with id from the label, marker removed")
check(#file.presets == 1, "save: the layer itself is not changed")
after, code = Layouts.apply(after, "save", { label = "Night", layout = { preset = "round" } }, encode, {})
check(code == "saved" and #after.presets == 2 and after.presets[2].layout.preset == "round", "save: same name replaces an own preset")
after, code, id = Layouts.apply(file, "save", { label = "Edge", layout = layout }, encode, {})
check(id == "edge_server" and not byId(after.presets, "edge"), "save as new with a shipped name: never overrides it")
check(select(2, Layouts.apply(file, "save", { label = "", layout = layout }, encode, {})) == "invalid", "save: without a name refused")
check(select(2, Layouts.apply(file, "save", { label = "A", layout = "x" }, encode, {})) == "invalid", "save: without a layout refused")
local full = { presets = {} }
for i = 1, Layouts.MAX_PRESETS do full.presets[i] = { id = "p" .. i, label = "p" .. i, layout = { preset = "round" } } end
check(select(2, Layouts.apply(full, "save", { label = "one more", layout = layout }, encode, {})) == "tooMany", "save: limit of presets")

-- update a shipped preset: only the difference is kept
after, code, id = Layouts.apply(file, "update", { id = "edge", layout = layout }, encode, {})
local entry = byId(after.presets, "edge")
check(code == "saved" and id == "edge" and entry.layout.g.font == "barlow" and entry.label == nil and entry.layout.sp == nil,
    "update shipped: layout override, no label stored")
after = Layouts.apply(after, "update", { id = "edge", label = "Edge (police)" }, encode, {})
entry = byId(after.presets, "edge")
check(entry.label == "Edge (police)" and entry.layout.g.font == "barlow", "rename shipped: label added, layout kept")
check(select(2, Layouts.apply(file, "update", { id = "gone", label = "x" }, encode, {})) == "notFound", "update: unknown id")
after = Layouts.apply(file, "update", { id = "police", label = "Cops" }, encode, {})
check(byId(after.presets, "police").label == "Cops" and byId(after.presets, "police").layout.preset == "edge", "rename own preset")
after = Layouts.apply(file, "update", { id = "kante", label = "Kante" }, encode, {})
check(byId(after.presets, "edge").label == "Kante", "update with a legacy id")

-- reset: back to the shipped state
after = Layouts.apply(file, "update", { id = "edge", layout = layout }, encode, {})
after, code = Layouts.apply(after, "reset", { id = "edge" }, encode, {})
check(code == "reset" and not byId(after.presets, "edge") and not byId(Layouts.merge(after).presets, "edge").changed, "reset: the override is gone")
check(select(2, Layouts.apply(file, "reset", { id = "police" }, encode, {})) == "notFound", "reset: an own preset has nothing to go back to")
check(select(2, Layouts.apply(file, "reset", { id = "round" }, encode, {})) == "notFound", "reset: an unchanged shipped preset")

-- delete: shipped = hidden, own = removed; never the default without a new one; never the last
after, code = Layouts.apply(file, "delete", { id = "round" }, encode, {})
check(code == "deleted" and byId(after.presets, "round").hidden and not byId(Layouts.merge(after).presets, "round"), "delete shipped: hidden")
after = Layouts.apply(after, "reset", { id = "round" }, encode, {})
check(byId(Layouts.merge(after).presets, "round") ~= nil, "reset of a hidden preset shows it again")
check(select(2, Layouts.apply(file, "delete", { id = "police" }, encode, {})) == "isDefault", "delete the default without a new one: refused")
check(select(2, Layouts.apply(file, "delete", { id = "police", default = "police" }, encode, {})) == "isDefault", "delete the default: the new one must be another")
after, code = Layouts.apply(file, "delete", { id = "police", default = "edge" }, encode, {})
check(code == "deleted" and not byId(after.presets, "police") and after.default.use == "edge", "delete the default with a new one: removed, default moved")
check(select(2, Layouts.apply(file, "delete", { id = "gone" }, encode, {})) == "notFound", "delete: unknown id")
after = Layouts.apply(Layouts.cleanSource({}, {}, encode), "delete", { id = "strip", default = "edge" }, encode, {})
check(after.default.use == "edge", "delete the shipped default: needs a new one too")
local one = { presets = { { id = "classic", hidden = true }, { id = "strip", hidden = true }, { id = "edge", hidden = true },
    { id = "round", hidden = true } }, default = { use = "minimal" } }
check(select(2, Layouts.apply(one, "delete", { id = "minimal" }, encode, {})) == "lastPreset", "delete: at least one preset stays")
check(select(2, Layouts.apply(file, "rename", {}, encode, {})) == "invalid", "unknown action refused")

-- default
after, code = Layouts.apply(file, "default", { id = "round" }, encode, {})
check(code == "defaultSet" and after.default.use == "round", "default: a preset of the list")
check(select(2, Layouts.apply(file, "default", { id = "gone" }, encode, {})) == "notFound", "default: unknown id")
after, code = Layouts.apply(file, "default", { layout = layout }, encode, {})
check(code == "defaultSet" and after.default.g.font == "barlow" and after.default.sp == nil, "default: a layout (older UI)")

-- channel mode: below = { file }; the channel can hide or reset a preset of config.lua
channel = { presets = {}, default = false }
after, code = Layouts.apply(channel, "delete", { id = "police", default = "strip" }, encode, { file })
check(code == "deleted" and byId(after.presets, "police").hidden and after.default.use == "strip",
    "channel: deleting a preset of config.lua hides it, the default moves")
after = Layouts.apply(after, "reset", { id = "police" }, encode, { file })
check(byId(Layouts.merge(file, after).presets, "police") ~= nil, "channel: reset shows the preset of config.lua again")
after = Layouts.apply(channel, "update", { id = "police", label = "Police" }, encode, { file })
check(#after.presets == 0, "channel: an unchanged label is not stored")

-- the lines for config.lua load back to the same data
local snippet = Layouts.snippet({ presets = { { id = "police", label = "Po\"lice", layout = { v = 2, w = { ["ext:a:b"] = { x = 1.5, y = -2 } } } },
    { id = "edge", hidden = true } }, default = { use = "police" } })
local chunk = load("return {\n" .. snippet .. "}", "snippet", "t", {})
local back = chunk and chunk()
check(back and back.Presets[1].label == 'Po"lice' and back.Presets[1].layout.w["ext:a:b"].x == 1.5
    and back.Presets[1].layout.w["ext:a:b"].y == -2 and back.Presets[2].hidden == true and back.Default.use == "police",
    "snippet: valid Lua, same values, hidden entries kept")
local blank = load("return {\n" .. Layouts.snippet({ presets = {}, default = false }) .. "}", "snippet", "t", {})()
check(next(blank.Presets) == nil and next(blank.Default) == nil, "snippet: nothing = empty Presets and Default")

-- server/presets.lua: a channel revision with invalid parts is taken without them, and the reasons go back to te_bridge
do
    local handler, sent = nil, nil
    local noop = function() end
    json = { encode = encode, decode = noop }
    Config = { Presets = {}, Default = {}, PresetStore = "auto" }
    TE = { onConfig = function(_, fn) handler = fn end, publishConfig = noop, publishFileConfig = noop }
    exports = { te_bridge = { log = noop } }
    CreateThread, RegisterNetEvent, AddEventHandler = function(fn) fn() end, noop, noop
    GetPlayers = function() return { "1" } end
    TriggerClientEvent = function(_, _, state) sent = state end
    dofile("te_hud/server/presets.lua")
    local ok, left = handler({ presets = { { id = "x" }, police }, default = 5 }, 3)
    check(ok == true and #left == 2 and left[1]:find("preset x", 1, true) and left[2]:find("Default", 1, true),
        "channel: the parts left out are reported")
    local ids = {}
    for _, entry in ipairs(sent.presets) do ids[entry.id] = true end
    check(ids.police and not ids.x, "channel: the valid presets still arrive")
    ok, left = handler({ presets = { police } }, 4)
    check(ok == true and #left == 0, "channel: nothing left out, nothing reported")
    ok, left = handler(nil, 0)
    check(ok == true and left == nil, "channel: back to the file")
end

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
print("all checks passed")
