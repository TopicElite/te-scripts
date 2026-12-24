--- Weapon in the hand: name, magazine, reserve.
---
--- The change is checked in the slow loop (one native); the name comes once per weapon from the item catalogue
--- of the inventory (server, te_bridge getItems), else a neutral name.

-- No backtick hash: that one is CfxLua only, and the file should pass a plain luac.
local UNARMED = GetHashKey('WEAPON_UNARMED')

local MELEE   = GetHashKey('GROUP_MELEE') & 0xFFFFFFFF

local current = false   -- weapon hash or false
local melee   = false   -- no ammunition: the card shows only the name
local label   = ''
local labels  = {}      -- [hash] = label

Hud.set('weapon', false)

local weapon

local function read(ped)
    if not current then return end
    if melee then
        Hud.set('weapon', { label = label })
        return
    end

    local _, clip = GetAmmoInClip(ped, current)
    local total = GetAmmoInPedWeapon(ped, current)
    clip = clip or 0

    local reserve = total - clip
    if reserve < 0 then reserve = 0 end

    Hud.set('weapon', { label = label, clip = clip, reserve = reserve })
end

local function labelOf(hash)
    if labels[hash] == nil then
        labels[hash] = TE.callback.await('weaponLabel', hash) or false
    end
    return labels[hash] or TE.locale('weapon')
end

local function change(hash)
    if not hash or hash == UNARMED then hash = false end
    if hash == current then return end
    current = hash

    if not weapon.active then return end

    if not current then
        -- the tick must go on: nothing else notices the next weapon
        Hud.set('weapon', false)
        return
    end

    melee = GetWeapontypeGroup(current) & 0xFFFFFFFF == MELEE
    label = labels[current] or TE.locale('weapon')
    read(PlayerPedId())

    local asked = current
    CreateThread(function()
        local name = labelOf(asked)
        if current == asked then
            label = name
            read(PlayerPedId())
        end
    end)
end

weapon = Hud.module({
    id    = 'weapon',
    keys  = { 'weapon' },
    every = Config.Intervals.slow,

    start = function()
        current = false
        change(GetSelectedPedWeapon(PlayerPedId()))
    end,

    stop = function()
        Hud.set('weapon', false)
    end,

    tick = function(ped)
        change(GetSelectedPedWeapon(ped))
        read(ped)
    end,
})
