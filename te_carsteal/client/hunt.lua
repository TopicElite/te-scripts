-- The own order: reading hints, order card at the edge of the screen, circle and waypoint.
--
-- The server sends a shifted point for every hint. Only the name the game knows for that place is read
-- from it: the area, then the street.

MyOrder = nil

local circle, yardBlip
local endsAt = 0

local function clearBlips()
    if circle and DoesBlipExist(circle) then RemoveBlip(circle) end
    if yardBlip and DoesBlipExist(yardBlip) then RemoveBlip(yardBlip) end
    circle, yardBlip = nil, nil
end

local function zoneName(p)
    local label = GetLabelText(p.zone or GetNameOfZone(p.x, p.y, p.z))
    if not label or label == 'NULL' or label == '' then return L('card_somewhere') end
    return label
end

local function streetName(p)
    local hash = GetStreetNameAtCoord(p.x, p.y, p.z)
    local name = hash and GetStreetNameFromHashKey(hash)
    if not name or name == '' then return zoneName(p) end
    return name
end

local function namedBlip(blip, text)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandSetBlipName(blip)
end

--- The lines of the order card, built from the state of the order.
local function card()
    local o = MyOrder
    if not o then return Nui.Card(nil) end

    local lines = {}
    local h = o.hints or {}

    if o.stage == 'hunt' then
        if h[1] then lines[#lines + 1] = { key = L('card_area'), value = zoneName(h[1]) } end
        lines[#lines + 1] = { key = L('card_street'), value = h[2] and streetName(h[2]) or '–' }
        if h[3] then lines[#lines + 1] = { key = L('card_near'), value = L('card_circle') } end
    else
        lines[#lines + 1] = { key = L('card_yard'), value = o.yard and o.yard.label or '–' }
        if o.tracker then lines[#lines + 1] = { key = L('card_tracker'), value = L('card_active'), warn = true } end
    end

    Nui.Card({
        title   = o.label,
        sub     = o.colour .. ' · ' .. o.plate,
        stage   = o.stage == 'hunt' and L('card_stage_hunt') or L('card_stage_taken'),
        lines   = lines,
        left    = math.max(0, math.floor((endsAt - GetGameTimer()) / 1000)),
    })
end

local function apply(order)
    local before = MyOrder
    MyOrder = order

    if not order then
        clearBlips()
        Nui.Card(nil)
        return
    end

    endsAt = order.left
    local h = order.hints or {}

    -- Circle of the last stage while searching.
    if order.stage == 'hunt' and h[3] then
        if not circle then
            circle = AddBlipForRadius(h[3].x, h[3].y, h[3].z, (h[3].radius or 45.0) + 0.0)
            SetBlipColour(circle, 47)
            SetBlipAlpha(circle, 110)
        end
    elseif circle then
        RemoveBlip(circle)
        circle = nil
    end

    -- The yard with a route once the vehicle runs.
    if order.stage == 'taken' and order.yard and not yardBlip then
        yardBlip = AddBlipForCoord(order.yard.x, order.yard.y, order.yard.z)
        SetBlipSprite(yardBlip, 524)
        SetBlipColour(yardBlip, 47)
        SetBlipScale(yardBlip, 0.85)
        SetBlipRoute(yardBlip, true)
        SetBlipRouteColour(yardBlip, 47)
        namedBlip(yardBlip, L('blip_yard') .. ': ' .. order.yard.label)
    end

    -- Announce hints once, when they are new.
    local seen = before and before.id == order.id and before.hint or 0
    if order.stage == 'hunt' and order.hint > seen then
        if order.hint == 1 and h[1] then Notify(L('hint_area', zoneName(h[1])), 'info') end
        if order.hint == 2 and h[2] then Notify(L('hint_street', streetName(h[2])), 'info') end
        if order.hint == 3 then Notify(L('hint_close', order.plate), 'info') end
    end

    card()
end

RegisterNetEvent('te_carsteal:order', function(order)
    -- The time left comes in seconds; the card counts on with the game clock.
    if order then order.left = GetGameTimer() + (order.left or 0) * 1000 end
    apply(order)
end)

-- The card counts the time down itself; it only needs the game clock for that.
CreateThread(function()
    while true do
        Wait(1000)
        if MyOrder then
            SendNUIMessage({ action = 'clock', left = math.max(0, math.floor((endsAt - GetGameTimer()) / 1000)) })
        end
    end
end)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then clearBlips() end
end)
