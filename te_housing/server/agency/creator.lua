-- Creating an object. The creator on the client collects the points, here they end up
-- in the catalog. An object is not an assigned house yet - only the agent does that.

local RES = GetCurrentResourceName()

local function encode(value)
    return value and json.encode(value) or nil
end

local MAX_POINTS = 50
local POINTS = { 'enter', 'garage', 'door', 'wardrobe', 'menu', 'plant', 'power', 'shell_spawn', 'shell_rot' }
local LISTS = { 'robbery', 'damage' }

--- A point as the client sent it: only the axes, only real numbers on the map. false = present but unusable.
local function cleanPoint(raw)
    if raw == nil then return nil end
    if type(raw) ~= 'table' then return false end

    local point = {}
    for _, axis in ipairs({ 'x', 'y', 'z', 'w', 'h' }) do
        local value = raw[axis]
        if type(value) == 'number' and value == value and value > -100000 and value < 100000 then
            point[axis] = value
        elseif value ~= nil then
            return false
        end
    end

    return point.x and point.y and point.z and point or false
end

--- The object of the creator with nothing but known fields. Every client gets the catalog, so one broken entry would
--- break the houses for everyone. nil = invalid.
local function cleanObject(data)
    local out = { house_id = data.house_id, auto_shell = data.auto_shell, risk = data.risk, plot = data.plot }

    for _, field in ipairs(POINTS) do
        local point = cleanPoint(data[field])
        if point == false then return nil end
        out[field] = point
    end

    for _, field in ipairs(LISTS) do
        local raw = data[field]
        if raw ~= nil then
            if type(raw) ~= 'table' or #raw > MAX_POINTS then return nil end
            out[field] = {}
            for i = 1, #raw do
                local point = cleanPoint(raw[i])
                if not point then return nil end
                out[field][i] = point
            end
        end
    end

    if data.interior_id ~= nil then
        if type(data.interior_id) ~= 'string' or #data.interior_id > 50 then return nil end
        out.interior_id = data.interior_id
    end
    if data.image ~= nil and data.image ~= '' then
        if type(data.image) ~= 'string' or #data.image > 255 then return nil end
        out.image = data.image
    end

    if not out.enter then return nil end
    if not out.auto_shell and not (out.door and out.menu and out.wardrobe) then return nil end
    return out
end

TE.callback.register('creator:may', function(src)
    return Housing.MayManage(src)
end)

RegisterNetEvent('te_housing:creator:create', function(data)
    local src = source

    if not Housing.MayManage(src) then
        return Notify({ target = src, description = Lang.common.no_permission, type = 'error' })
    end

    data = type(data) == 'table' and data.house_id and cleanObject(data)
    if not data then
        return Notify({ target = src, description = Lang.creator.invalid_data, type = 'error' })
    end

    local houseId = tostring(data.house_id)
    if not houseId:match('^[1-9]%d*$') or #houseId > 9 then
        -- Bucket = 1000000 + number: without a leading zero (07 = 7) and below int32
        return Notify({ target = src, description = Lang.creator.need_id, type = 'error' })
    end

    if AllHouses[houseId] then
        return Notify({ target = src, description = Lang.creator.exists, type = 'error' })
    end

    -- A shell from Config.Shells needs no points from the agent: where it stands and where
    -- its exit is follows from the entrance of the house.
    if data.auto_shell then
        local shell = Config.Shells.find(data.interior_id)

        if not shell or type(data.enter) ~= 'table' or not tonumber(data.enter.x) or not tonumber(data.enter.y)
            or not tonumber(data.enter.z) then
            return Notify({ target = src, description = Lang.creator.invalid_data, type = 'error' })
        end

        local plan = Housing.ShellPlan(shell, data.enter)

        data.shell_spawn = plan.spawn
        data.shell_rot   = { x = 0.0, y = 0.0, z = 0.0 }
        data.door        = { x = plan.door.x, y = plan.door.y, z = plan.door.z, h = plan.door.w }
        data.menu        = { x = plan.menu.x, y = plan.menu.y, z = plan.menu.z }
        data.wardrobe    = { x = plan.wardrobe.x, y = plan.wardrobe.y, z = plan.wardrobe.z }
        data.plant = nil
        data.robbery, data.damage = {}, {}
        data.power = plan.power and { x = plan.power.x, y = plan.power.y, z = plan.power.z } or nil

        for i, point in ipairs(plan.robbery) do data.robbery[i] = { x = point.x, y = point.y, z = point.z } end
        for i, point in ipairs(plan.damage) do data.damage[i] = { x = point.x, y = point.y, z = point.z } end
    end

    Housing.FloatPoints(data)
    local risk = Housing.NormalizeRisk(data.risk)

    -- The plot is optional. If one is given, it has to be valid: creating an object with a
    -- broken polygon and patching it afterwards would be the worse way.
    local plot

    if data.plot ~= nil then
        local why
        plot, why = Plot.Validate(data.plot, data.enter)

        if not plot then
            return Notify({ target = src, description = why, type = 'error' })
        end
    end

    local insertId = DB.Insert([[
        INSERT INTO `te_housing_all_houses`
        (`house_id`, `interior_id`, `shell_spawn`, `shell_rot`, `door`, `wardrobe`, `menu`,
         `robbery`, `plant`, `power`, `damage`, `risk`, `image`, `enter`, `garage`, `plot`, `points_checked`)
        VALUES (@house_id, @interior, @shell_spawn, @shell_rot, @door, @wardrobe, @menu,
                @robbery, @plant, @power, @damage, @risk, @image, @enter, @garage, @plot, 1)
    ]], {
        ['@house_id']    = houseId,
        ['@interior']    = data.interior_id,
        ['@shell_spawn'] = encode(data.shell_spawn),
        ['@shell_rot']   = encode(data.shell_rot),
        ['@door']        = encode(data.door),
        ['@wardrobe']    = encode(data.wardrobe),
        ['@menu']        = encode(data.menu),
        ['@robbery']     = encode(data.robbery),
        ['@plant']       = encode(data.plant),
        ['@power']       = encode(data.power),
        ['@damage']      = encode(data.damage),
        ['@risk']        = risk,
        ['@image']       = data.image or '',
        ['@enter']       = encode(data.enter),
        ['@garage']      = encode(data.garage),
        ['@plot']        = encode(plot),
    })

    if not insertId then
        Log.Error(RES, 'could not insert house %s into the catalog', houseId)
        return Notify({ target = src, description = Lang.creator.create_failed, type = 'error' })
    end

    AllHouses[houseId] = {
        house_id    = houseId,
        interior_id = data.interior_id,
        shell_spawn = data.shell_spawn,
        shell_rot   = data.shell_rot,
        door        = data.door,
        wardrobe    = data.wardrobe,
        menu        = data.menu,
        robbery     = data.robbery,
        plant       = data.plant,
        power       = data.power,
        damage      = data.damage,
        risk        = risk,
        image       = data.image or '',
        enter       = data.enter,
        garage      = data.garage,
        plot        = plot,
        -- Whoever leaves out the plant or power meter in the creator decided so. The
        -- retrofit at startup therefore leaves this object alone.
        points_checked = true,
    }

    Housing.SyncGarage(houseId)
    Housing.SyncCatalog()
    Address.Refresh(houseId, src)
    Notify({ target = src, description = Lang.creator.created:format(houseId), type = 'success' })

    Audit.Log('HouseCreated', src, houseId,
        'Interior', data.interior_id or 'default',
        'Construction', data.shell_spawn and 'Shell' or 'Interior',
        'Risk', risk,
        'Garage', data.garage and true or false,
    'Plot', plot and (math.floor(Geometry.Area(plot.points) + 0.5) .. ' m²') or false,
        'Upkeep', (data.plant or data.power or (data.damage and #data.damage > 0)) and true or false)
end)
