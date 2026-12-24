-- Everything this resource needs from the framework and other scripts, through te_bridge only.

Bridge = {}

local function call(name, ...)
    local ok, a, b = pcall(function(...) return exports.te_bridge[name](exports.te_bridge, ...) end, ...)
    if not ok then return nil end
    return a, b
end

--- Character id of the player (ESX identifier, QBCore/Qbox citizenid), nil without a loaded character.
function Bridge.CharacterId(src) return call('getCharacterId', src) end

--- The player's game account (Rockstar license), the same for all of their characters; the character id without one
--- (a local test server).
function Bridge.AccountId(src, identifier)
    return GetPlayerIdentifierByType(tostring(src), 'license') or identifier
end

function Bridge.CharacterName(src) return call('getCharacterName', src) end

function Bridge.SourceOf(characterId) return call('getSourceByCharacterId', characterId) end

function Bridge.Notify(src, text, kind)
    call('notify', src, { title = L('chat_author'), text = text, kind = kind or 'info' })
end

local warned = {}
local function warnOnce(key, text)
    if warned[key] then return end
    warned[key] = true
    print(('^3[te_coinshop] %s^0'):format(text))
end

--- Garage a bought vehicle of `vtype` is parked in: { name, label } from Config.garage or, without it, a public
--- garage of the garage script; nil when neither names one. Most garage scripts only show a vehicle in the garage
--- stored with it, so an empty column would hide it from its owner.
function Bridge.DeliveryGarage(vtype)
    local garage = call('pickGarage', vtype or 'car', Config.garage)
    if type(garage) ~= 'table' or type(garage.name) ~= 'string' then
        warnOnce('none', 'no garage for bought vehicles: the garage script lists none and the setting `garage` is '
            .. 'empty. If your garage script shows vehicles per garage, set `garage` to one of its names.')
        return nil
    end
    if not garage.listed and #(call('listGarages') or {}) > 0 then
        warnOnce(garage.name, ('the setting `garage` names "%s", which is no public garage of the garage script. If '
            .. 'players do not find bought vehicles, correct it or leave it empty.'):format(garage.name))
    end
    return garage
end

--- Waits for a te_bridge export that answers through a callback; nil after 10 seconds.
local function await(name, ...)
    local p, done = promise.new(), false
    local function finish(result)
        if done then return end
        done = true
        p:resolve(result)
    end
    local args = table.pack(...)
    args[args.n + 1] = function(...) finish(table.pack(...)) end
    local ok = pcall(function() exports.te_bridge[name](exports.te_bridge, table.unpack(args, 1, args.n + 1)) end)
    if not ok then return nil end
    SetTimeout(10000, function() finish({ n = 0 }) end)
    local result = Citizen.Await(p)
    return table.unpack(result, 1, result.n)
end

--- Paint of the setting `vehiclePaint` as vehicle properties: the test drive shows what the purchase stores.
function Bridge.Paint()
    local paint = type(Config.vehiclePaint) == 'table' and Config.vehiclePaint or {}
    local function number(value)
        value = math.tointeger(tonumber(value))
        return value and value >= 0 and value <= 160 and value or 111
    end
    local primary = number(paint.primary)
    return { color1 = primary, color2 = number(paint.secondary), pearlescentColor = primary, wheelColor = 156 }
end

function Bridge.PlateTaken(plate) return await('isPlateTaken', plate) end

--- Adds a stored vehicle to the loaded character of `src`. true or false, reason.
function Bridge.AddVehicle(src, data) return await('addOwnedVehicle', src, data) end

function Bridge.DeleteVehicle(characterId, plate) return await('deleteOwnedVehicle', characterId, plate) end

--- Log entry through te_bridge (a log script set up in te_bridge); nothing happens without one.
function LogEvent(event, level, actor, data, options)
    call('log', event, level, actor, data, options)
end

--- A character id as the panel or an admin hands it over: any framework's key (char1:abc…, a citizenid),
--- no spaces, at most 64 characters.
function ValidCharacterId(id)
    return type(id) == 'string' and #id > 0 and #id <= 64 and id:match('^[%w:_%-]+$') ~= nil
end
