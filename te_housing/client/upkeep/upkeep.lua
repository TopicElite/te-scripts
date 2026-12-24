-- House upkeep in the interior: house plant, defect spots and power meter, plus the callbacks of the
-- "Upkeep" page in the house menu.
--
-- Only someone who has a key and stands inside gets the state of a house. So it does not come with the general
-- house state but is fetched on entering; after every change the server sends it on its own. Markers and
-- plant are then set again.

local cfg = Config.Upkeep

-- How often to ask again while someone stays in the house: the plant gets thirsty without anyone doing
-- anything, and the credit runs out on its own as well.
local REFRESH = 5 * 60 * 1000

local marks = {}

-- Which house is currently shown. Every entering and leaving counts up, so an answer that arrives too late
-- does not build anything any more.
local shownHouse = nil
local visit = 0

--- Asks the server, nil when it does not answer (a thread dying here would leave a page of the UI without an
--- answer).
local function ask(name, ...)
    local ok, answer = pcall(TE.callback.await, name, ...)
    if not ok then return nil end

    return answer
end

local function cash(amount) return TE.money(amount) end

local function rgb(hex)
    local r, g, b = tostring(hex):match('^#(%x%x)(%x%x)(%x%x)$')
    if not r then return 255, 255, 255 end

    return tonumber(r, 16), tonumber(g, 16), tonumber(b, 16)
end

local function mark(point, label, icon, onSelect)
    local m = Config.Marker
    local r, g, b = rgb(m.colour)

    marks[#marks + 1] = World.Marker({
        coords   = vec3(point.x, point.y, point.z),
        type     = m.type,
        size     = m.size,
        height   = m.height,
        color    = { r = r, g = g, b = b, a = m.alpha },
        zOffset  = 0.0,
        distance = m.drawDistance,
        radius   = m.interactDistance,
        reach    = m.reach,
        bob      = m.bob,
        rotate   = m.rotate,
        label    = label,
        icon     = icon,
        onSelect = onSelect,
    })
end

local function clearMarks()
    for i = #marks, 1, -1 do
        marks[i]:Remove()
        marks[i] = nil
    end
end


local function busy()
    local ok, reason = CanInteract()
    if ok then return false end

    Notify({ description = reason, type = 'error' })
    return true
end

--- Waters a plant of the furnishing. Called by the eye at the plant (client/furniture/props.lua).
function WaterPlant(houseId, id)
    if busy() then return end

    CreateThread(function()
        local done = Progress({
            label    = Lang.upkeep.watering,
            duration = cfg.plant.waterMs,
            disable  = { move = true, car = true, combat = true, sprint = true },
            anim     = { dict = 'amb@world_human_gardener_plant@male@base', clip = 'base', flags = 1 },
        })

        if done then TriggerServerEvent('te_housing:upkeep:water', houseId, id) end
    end)
end

--- Replaces a dead plant after asking.
function ReplacePlant(houseId, id)
    if busy() then return end

    CreateThread(function()
        local price = math.floor(tonumber(Economy.Price(Economy.Keys.plant)) or -1)
        local agreed = OpenConfirm(Lang.upkeep.plant_ask_title,
            Lang.upkeep.plant_ask_text:format(cash(price)), Lang.upkeep.plant_ask_button, false)

        if agreed then ask('upkeep:plant', houseId, price, id) end
    end)
end

local function closeMenu()
    Menu.Close()
    IsMenuOpen = false
end

--- The upkeep page of a house; the end of the credit comes as a moment and is shown in the player's time zone.
local function askPage(houseId)
    local page = ask('upkeep:page', houseId)
    if page and page.power and page.power.ends then page.power.ends = TE.date(page.power.ends) end
    return page
end

RegisterNetEvent('te_housing:upkeep:charged', function(days, ends)
    Notify({ description = Lang.upkeep.power_charged:format(days, TE.date(ends)), type = 'success' })
end)

--- The meter in the house: credit, the packages and - for the owner - the standing order. The same paths are
--- in the house menu under Upkeep.
local function openMeter(houseId)
    if busy() then return end

    CreateThread(function()
        local page = askPage(houseId)

        if not page or not page.success or not page.power then
            return Notify({ description = page and page.message or Lang.upkeep.no_data, type = 'error' })
        end

        local L = Lang.upkeep
        local power = page.power
        local options = {
            {
                label = power.on and L.meter_left:format(power.left) or L.meter_off,
                description = power.on and L.meter_until:format(power.ends) or nil,
            },
        }

        for index, pack in ipairs(power.packages) do
            options[#options + 1] = {
                label = L.meter_pack:format(pack.days),
                description = cash(pack.price),
                onSelect = function()
                    closeMenu()
                    CreateThread(function()
                        local price = ConfirmPrice(L.meter_pack:format(pack.days), pack.price)
                        if price then ask('upkeep:charge', houseId, index, price) end
                    end)
                end,
            }
        end

        if page.owner then
            options[#options + 1] = {
                label = power.auto and L.meter_auto_off or L.meter_auto_on,
                description = L.meter_auto_info:format(cash(power.standing.price), power.standing.days,
                    power.standing.under),
                onSelect = function()
                    closeMenu()
                    CreateThread(function() ask('upkeep:standing', houseId, not power.auto) end)
                end,
            }
        end

        options[#options + 1] = { label = Lang.common.back, icon = 'ArrowLeft', onSelect = closeMenu }

        IsMenuOpen = true

        Menu.Open({
            id = 'te_housing_meter',
            title = L.meter_title:format(houseId),
            options = options,
            onClose = function()
                if Menu.IsOpen() then return end
                IsMenuOpen = false
            end,
        })
    end)
end

--- Sets the markers according to the state the server sent.
local function apply(houseId, state, run)
    local interior = GetInterior(houseId)
    if not interior or run ~= visit then return end

    clearMarks()

    for _, defect in ipairs(state.defects or {}) do
        local point = interior.damage[defect.i]

        if point then
            mark(point, defect.major and Lang.upkeep.marker_defect_major or Lang.upkeep.marker_defect,
                'fa-solid fa-screwdriver-wrench', function()
                    if busy() then return end
                    TriggerServerEvent('te_housing:upkeep:fix', houseId, defect.i)
                end)
        end
    end

    if interior.power and state.power then
        mark(interior.power, Lang.upkeep.marker_meter, 'fa-solid fa-bolt', function()
            openMeter(houseId)
        end)
    end

end

--- Builds the upkeep points for this house. Runs on entering.
function ShowUpkeep(houseId)
    visit = visit + 1
    shownHouse = houseId

    local run = visit

    CreateThread(function()
        while run == visit do
            local state = ask('upkeep:view', houseId)

            -- false means: no key or not in the house. Then there is nothing to show here, not later either.
            -- nil means: no answer, then the next try comes sooner.
            if run ~= visit or state == false then return end

            if state then apply(houseId, state, run) end
            Wait(state and REFRESH or 15000)
        end
    end)
end

--- Clears everything away. Runs on leaving.
function HideUpkeep()
    visit = visit + 1
    shownHouse = nil

    clearMarks()
end

RegisterNetEvent('te_housing:upkeep:view', function(houseId, state)
    if type(houseId) ~= 'string' or type(state) ~= 'table' then return end
    if houseId ~= shownHouse then return end

    local run = visit
    CreateThread(function() apply(houseId, state, run) end)
end)

-- The server has handed out a game for this defect spot. The result always goes back, even when lost: the
-- open round is still waiting there.
RegisterNetEvent('te_housing:upkeep:fixRound', function(houseId, index, round)
    if type(houseId) ~= 'string' or type(index) ~= 'number' or type(round) ~= 'table' then return end

    local interior = GetInterior(houseId)
    local point = interior and interior.damage[index]
    if not point then return end

    CreateThread(function()
        local result = Games.Play(round, {
            title  = Lang.upkeep.fix_title,
            anchor = vec3(point.x, point.y, point.z),
            leash  = Config.Marker.drawDistance,
            anim   = cfg.defects.anim,
        })

        TriggerServerEvent('te_housing:upkeep:fixDone', round.id, { won = result.won, score = result.score })
    end)
end)

-- The "Upkeep" page in the house menu. Every action waits for the server's answer; the UI reloads afterwards
-- and shows what was really booked.

RegisterNUICallback('housing/upkeepPage', function(data, cb)
    if type(data) ~= 'table' or not data.house_id then return cb(false) end

    CreateThread(function()
        local page = askPage(tostring(data.house_id))

        if not page or not page.success then
            Notify({ description = page and page.message or Lang.upkeep.no_data, type = 'error' })
            return cb(false)
        end

        cb(page)
    end)
end)

--- title: the question before a paid action, the price comes with the click and goes back to the server.
local function pageAction(name, callback, argument, title)
    RegisterNUICallback(name, function(data, cb)
        if type(data) ~= 'table' or not data.house_id then return cb(false) end

        CreateThread(function()
            local args = {}
            if argument then
                args[1] = argument(data)
                if args[1] == nil then return cb(false) end
            end

            if title then
                local price = ConfirmPrice(title(data), data.price)
                if not price then return cb(false) end
                args[#args + 1] = price
            end

            cb(ask(callback, tostring(data.house_id), table.unpack(args)) == true)
        end)
    end)
end

pageAction('housing/upkeepCharge', 'upkeep:charge', function(data)
    return math.tointeger(tonumber(data.choice))
end, function(data) return Lang.upkeep.meter_pack:format(math.floor(tonumber(data.days) or 0)) end)

pageAction('housing/upkeepStanding', 'upkeep:standing', function(data)
    if type(data.on) ~= 'boolean' then return nil end
    return data.on
end)

pageAction('housing/upkeepCraftsman', 'upkeep:craftsman', nil, function() return Lang.upkeep.craftsman_ask end)
pageAction('housing/upkeepPlant', 'upkeep:plant', nil, function() return Lang.upkeep.plants_ask end)

AddEventHandler('onResourceStop', function(resource)
    if resource ~= GetCurrentResourceName() then return end

end)
