Ops = Ops or {}

local RANGE = 8.0
local TTL = 60
local pending = {}
local asked = {}

local function near(a, b)
    local pa, pb = GetPlayerPed(a), GetPlayerPed(b)
    if pa == 0 or pb == 0 then return false end
    return #(GetEntityCoords(pa) - GetEntityCoords(pb)) <= RANGE
end

function Ops.nearList(src, args)
    local mine = Devices.Of(src)
    if not mine or type(args.ids) ~= 'table' then return {} end
    local out = {}
    for i = 1, math.min(#args.ids, 16) do
        local id = tonumber(args.ids[i])
        local row = id and id ~= src and Devices.Of(id) or nil
        if row and near(src, id) and not (row.settings and row.settings.flight) then
            out[#out + 1] = { id = id, name = Contacts.Name(mine.number, row.number) or TE.locale('near_phone') }
        end
    end
    return out
end

function Ops.nearSend(src, args)
    local mine, target = Devices.Of(src), tonumber(args.target)
    local row = target and target ~= src and Devices.Of(target) or nil
    if not mine or not row or not near(src, target) then return { ok = false, why = 'far' } end
    local now = os.time()
    if (asked[src] or 0) + 5 > now then return { ok = false, why = 'wait' } end
    asked[src] = now
    if type(args.payload) ~= 'table' then return { ok = false, why = 'error' } end
    local title = type(args.title) == 'string' and args.title:sub(1, 80) or TE.locale('content')
    local who = Contacts.Name(row.number, mine.number) or TE.locale('near_someone')
    pending[target] = { from = src, number = mine.number, payload = args.payload, at = now, who = who, title = title }
    TriggerClientEvent('te_phone:client:near', target, { who = who, title = title })
    exports.te_phone:Notify(target, { app = 'messages', title = TE.locale('neardrop'), text = TE.locale('near_wants', who), store = false })
    return { ok = true }
end

function Ops.nearPending(src)
    local item = pending[src]
    if not item or os.time() - item.at > TTL then
        pending[src] = nil
        return false
    end
    return { who = item.who, title = item.title }
end

function Ops.nearAnswer(src, args)
    local item = pending[src]
    pending[src] = nil
    local mine = Devices.Of(src)
    if not item or not mine or os.time() - item.at > TTL then return { ok = false, why = 'gone' } end
    if args.accept ~= true or not Devices.Of(item.from) or Devices.Of(item.from).number ~= item.number then
        if Devices.Of(item.from) then exports.te_phone:Notify(item.from, { app = 'messages', title = TE.locale('neardrop'), text = TE.locale('near_declined'), store = false }) end
        return { ok = true }
    end
    local payload = {}
    for key, value in pairs(item.payload) do payload[key] = value end
    payload.chat, payload.reply, payload.to = nil, nil, mine.number
    local result = Messages.Send(item.from, payload)
    return { ok = type(result) == 'table' and result.ok == true }
end

AddEventHandler('playerDropped', function()
    pending[source] = nil
    asked[source] = nil
end)
