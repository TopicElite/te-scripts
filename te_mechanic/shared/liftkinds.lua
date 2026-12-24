LiftKinds = {}

-- The lifts from the purchased mechanic prop pack.
--
-- The old lifts have two parts: a case that stands still and a platform that
-- moves ('prop = { case = ..., platform = ... }'). The new ones have more
-- moving parts - the two-post lift swings its four arms under the vehicle,
-- the scissor lift unfolds two scissors. A station therefore only gets the
-- KIND:
--
--   prop = { kind = 'twopost' }
--
-- and everything else lives here.
--
-- This is not a setting but the geometry of the models in stream/: pivot
-- points, arm lengths, lift limits. It only changes when the models are
-- rebuilt - which is why it lives here and not in config/. The values come
-- from the prop pack's own configuration.
--
-- Shared by both sides: the client builds the lift from it, the server reads
-- the lift limit.
--
--   maxHeight  The lift goes no higher. The SMALLER of this value and
--              Config.Lift.maxHeight applies - the scissor lift only reaches
--              1.5 m with its arms, even if the workshop allows 1.6.
--   deck       How high the driving surface is above the ground. On a lift
--              with a deck the vehicle is DRIVEN UP before it is picked up;
--              standing in front of the ramp it would otherwise be placed into
--              the deck. The two-post lift has none, it grabs from below.

LiftKinds.kinds = {
    -- The two-post lift. The arms point sideways when idle and swing in as soon
    -- as a vehicle is picked up.
    twopost = {
        base      = Config.Models.mech_2post_base,
        carriage  = Config.Models.mech_2post_carriage,
        arm       = Config.Models.mech_2post_arm,
        maxHeight = 1.75,
        deck      = 0.0,

        -- Per arm: pivot on the carriage, angle at rest and under the car. The
        -- second arm swings to 220 instead of -140 degrees, otherwise it takes the
        -- long way round through 320 degrees.
        armZ  = 0.06,
        arms  = {
            { x = -1.40, y =  0.20, park =   0.0, work = -40.0 },
            { x = -1.40, y = -0.20, park = 180.0, work = 220.0 },
            { x =  1.40, y =  0.20, park =   0.0, work =  40.0 },
            { x =  1.40, y = -0.20, park = 180.0, work = 140.0 },
        },

        -- How long swinging in and out takes, in seconds.
        swingTime = 1.2,
    },

    -- The scissor lift. Two scissors on the same pivot, the angle follows from
    -- the lift height - which is why it stops at 1.5 m, where they stand almost
    -- vertical.
    scissor = {
        base      = Config.Models.mech_scissor_base,
        armA      = Config.Models.mech_scissor_arm_a,
        armB      = Config.Models.mech_scissor_arm_b,
        platform  = Config.Models.mech_scissor_platform,
        console   = Config.Models.mech_lift_console,
        maxHeight = 1.50,
        deck      = 0.20,

        armLength = 1.60,
        pinY      = -0.80,
        zBottom   = 0.06,
        zTop      = 0.14,

        consoleOffset  = vector3(1.75, -0.6, 0.0),
        consoleHeading = 90.0,
    },

    -- The red heavy-duty lift for 25 t. Large: 17 m long and almost 9 m wide
    -- with posts and control box - check the space before placing it.
    hdlift = {
        base      = Config.Models.hdlift_base,
        platform  = Config.Models.hdlift_platform,
        maxHeight = 2.40,
        deck      = 0.46,

        -- Additional control points (client/stations/targets.lua): the centre is
        -- under the truck. Control box front left, both long sides, ramp end. x
        -- right, y driving direction, z from the ground, r radius.
        targets = {
            { x = -2.85, y = 6.85,  z = 1.3, r = 1.2 },
            { x = -3.30, y = 0.0,   z = 1.0, r = 1.2 },
            { x =  3.30, y = 0.0,   z = 1.0, r = 1.2 },
            { x =  0.0,  y = -9.4,  z = 0.6, r = 1.2 },
        },
    },
}

-- THE ORANGE LIFTS.
--
-- The models ina_mech_or_* / ina_hdlift_or_* are 1:1 copies of the lifts
-- above - same geometry, same pivots, only the paint texture is orange
-- instead of red. So they take over all dimensions of the red kind and only
-- swap the model names.
--
-- They live in stream/ of THIS resource with their own ina_mech_orange.ytyp
-- (fxmanifest). Do not use copies that ship with a map: their ytyp belongs to
-- that map and is only loaded near it - elsewhere the lifts would be
-- invisible ("never a valid model").
--
--   prop = { kind = 'twopost_orange' }
--   prop = { kind = 'scissor_orange' }
--   prop = { kind = 'hdlift_orange' }
local ORANGE = {
    twopost = { base = Config.Models.mech_or_2post_base, carriage = Config.Models.mech_or_2post_carriage,
                arm = Config.Models.mech_or_2post_arm },
    scissor = { base = Config.Models.mech_or_scissor_base, armA = Config.Models.mech_or_scissor_arm_a,
                armB = Config.Models.mech_or_scissor_arm_b, platform = Config.Models.mech_or_scissor_platform,
                console = Config.Models.mech_or_lift_console },
    hdlift  = { base = Config.Models.hdlift_or_base, platform = Config.Models.hdlift_or_platform },
}

for name, models in pairs(ORANGE) do
    local kind = {}
    for field, value in pairs(LiftKinds.kinds[name]) do kind[field] = value end
    for field, model in pairs(models) do kind[field] = model end
    LiftKinds.kinds[name .. '_orange'] = kind
end

-- The COMPACT orange truck lift for truck bays. Same build as the hdlift
-- (base stands, platform moves) but smaller: posts +-1.78 / +-5.40 m (clear
-- width 3.20 m), runways 2 x 0.75 x 11.4 m, deck 0.42 m, ramps 2.5 m - so it
-- fits between the fittings of narrow truck bays. Models in stream/ of this
-- resource (ina_lkwlift.ytyp).
LiftKinds.kinds.lkwlift_orange = {
    base      = Config.Models.lkwlift_base,
    platform  = Config.Models.lkwlift_platform,
    maxHeight = 2.00,
    deck      = 0.42,

    -- Control points as on the hdlift: control box at the front left post, both
    -- long sides outside past the posts, ramp end.
    targets = {
        { x = -1.78, y = 5.65, z = 1.3, r = 1.2 },
        { x = -2.30, y = 0.0,  z = 1.0, r = 1.2 },
        { x =  2.30, y = 0.0,  z = 1.0, r = 1.2 },
        { x =  0.0,  y = -7.6, z = 0.6, r = 1.2 },
    },
}

function LiftKinds.of(station)
    local prop = station and station.prop
    return prop and prop.kind and LiftKinds.kinds[prop.kind] or nil
end

--- The highest lift height of this station - for every kind, old ones too.
function LiftKinds.maxHeight(station)
    local kind = LiftKinds.of(station)
    local limit = Config.Lift.maxHeight

    if kind and kind.maxHeight and kind.maxHeight < limit then
        return kind.maxHeight
    end

    return limit
end

--- All models of a kind, for cleaning up after a hard restart.
function LiftKinds.models(kind)
    local models = {}

    for _, field in ipairs({ 'base', 'carriage', 'arm', 'armA', 'armB', 'platform', 'console' }) do
        if kind[field] then models[#models + 1] = kind[field] end
    end

    return models
end
