-- The weapon card of te_hud over several weapons: the tick is the only thing that notices a change, so it has to keep
-- running while the hands are empty. Start from the repository root: lua5.3 src/test/lua/tehud_weapon_test.lua

local failures = 0
local function check(ok, what)
    if not ok then failures = failures + 1 end
    print((ok and "ok   " or "FAILED: ") .. what)
end

local selected, shown, module, resting = "WEAPON_UNARMED", nil, nil, false
local AMMO = { PISTOL = { 12, 60 }, MUSKET = { 1, 20 } }
Config = { Intervals = { slow = 500 } }
Hud = {
    set = function(_, value) shown = value end,
    idle = function(_, idle) resting = idle end,
    module = function(def) def.active = false module = def return def end,
}
TE = { locale = function(key) return key end, callback = { await = function(_, hash) return "label " .. hash end } }
local GROUPS = { GROUP_MELEE = 1, KNIFE = 1, PISTOL = 2, MUSKET = 3 }
GetHashKey = function(name) return GROUPS[name] or name end
GetWeapontypeGroup = function(weapon) return GROUPS[weapon] end
PlayerPedId = function() return 1 end
GetSelectedPedWeapon = function() return selected end
GetAmmoInClip = function(_, weapon) return true, AMMO[weapon][1] end
GetAmmoInPedWeapon = function(_, weapon) return AMMO[weapon][2] end
CreateThread = function(fn) fn() end

dofile("te_hud/client/modules/weapon.lua")
module.active = true
module.start()

--- What the loop of client/core/state.lua does: a resting module gets no tick.
local function hold(weapon)
    selected = weapon
    if not resting then module.tick(1) end
    return shown
end

check(hold("PISTOL") and shown.label == "label PISTOL" and shown.clip == 12 and shown.reserve == 48, "first weapon: name, magazine, reserve")
check(hold("WEAPON_UNARMED") == false, "put away: no card")
check(hold("MUSKET") and shown.label == "label MUSKET", "the second weapon gets its card as well")
check(hold("WEAPON_UNARMED") == false and hold("PISTOL") and shown.label == "label PISTOL", "and the first one again")
check(hold("MUSKET") and shown.clip == 1, "straight from one weapon to the other")

check(hold("KNIFE") and shown.label == "label KNIFE" and shown.clip == nil and shown.reserve == nil, "melee weapon: only the name")
check(hold("PISTOL") and shown.clip == 12, "after the knife the pistol has its ammunition again")

if failures > 0 then
    print(("%d check(s) failed"):format(failures))
    os.exit(1)
end
print("all checks passed")
