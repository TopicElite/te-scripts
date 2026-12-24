-- luacheck for the FiveM resources of this repository (CI job "Lua", see docs/bridge-api.md).
--
-- FiveM loads every file of a resource into one global scope, and natives are thousands of global
-- functions. luacheck checks file by file and cannot know them, so reading an undefined global (113)
-- is not reported. What it does report: syntax errors, globals set inside functions (a forgotten
-- `local`), unused and shadowed variables, unreachable code.

std = "lua53"
allow_defined_top = true
max_line_length = false

ignore = {
    "113",   -- reading globals: natives and the globals of the other files of the resource
    "111/[%u_].*",   -- top-level globals shared between the files (Config, Http, api_…)
    "131",   -- unused globals: used by the other files of the resource
    "212",   -- unused arguments: event handlers and NUI callbacks have fixed signatures
    "213",   -- unused loop variables
    "542",   -- empty if branch (used for documented no-ops)
    "6..",   -- whitespace and line length
}

-- One resource per line: the public export keeps a line only when the resource is part of it.
include_files = {}
include_files[#include_files + 1] = "te_arena/**/*.lua"
include_files[#include_files + 1] = "te_paintball_arena/**/*.lua"
include_files[#include_files + 1] = "te_humanelabs/**/*.lua"
include_files[#include_files + 1] = "te_wildlife/**/*.lua"
include_files[#include_files + 1] = "te_housing/**/*.lua"
include_files[#include_files + 1] = "te_hud/**/*.lua"
include_files[#include_files + 1] = "te_radio/**/*.lua"
include_files[#include_files + 1] = "te_phone/**/*.lua"
include_files[#include_files + 1] = "te_apps/**/*.lua"
include_files[#include_files + 1] = "te_tablet/**/*.lua"
include_files[#include_files + 1] = "te_economy/**/*.lua"
include_files[#include_files + 1] = "te_coinshop/**/*.lua"
include_files[#include_files + 1] = "te_creatorcode/**/*.lua"
include_files[#include_files + 1] = "te_sellshop/**/*.lua"
include_files[#include_files + 1] = "te_crafting/**/*.lua"
include_files[#include_files + 1] = "te_garage/**/*.lua"
include_files[#include_files + 1] = "te_mechanic/**/*.lua"
include_files[#include_files + 1] = "te_carsteal/**/*.lua"
include_files[#include_files + 1] = "te_carwax/**/*.lua"
include_files[#include_files + 1] = "te_transport/**/*.lua"
include_files[#include_files + 1] = "te_banking/**/*.lua"
exclude_files = {}
exclude_files[#exclude_files + 1] = "te_housing/html/**"
exclude_files[#exclude_files + 1] = "te_hud/web/**"
exclude_files[#exclude_files + 1] = "te_hud/html/**"

-- GlobalState is a state bag of FiveM: scripts write its fields, they never replace it.
globals = { "GlobalState" }

