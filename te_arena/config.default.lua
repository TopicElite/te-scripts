-- Settings of te_arena with their defaults. Copy only the lines you change into a config.lua next to this
-- file (it returns a table as well); te_bridge merges it in key by key, a list replaces the default list as a
-- whole. A key that is not in this file is ignored with a warning. Plain data only: coordinates are
-- { x, y, z, w } tables, the resource turns them into vectors.

return {
    -- Settings of te_arena. The coordinates fit the map te_paintball_arena (under the Kortz Center); with
    -- another map change Entrance, Arena and Spawns.


    Debug = false,

    -- Language of the texts in the game: 'en' or 'de' (locales/).
    Locale = 'en',

    -- Names of the chat commands (paintball). Every command answers to its English name and to the name of
    -- the language. Here, keyed by the English name, a name of your own replaces the name of the language:
    -- { paintball = 'x' }, per language { paintball = { de = 'x' } }; false turns a command off; _english = false drops
    -- the English names. ACE (command.<English name>) and key bindings stay on the English name.
    Commands = {},

    Weapon = 'WEAPON_PAINTBALL',
    WeaponLabel = 'Paintball marker',

    -- Seconds an anti-cheat looks away while the server gives or takes the marker (te_bridge area
    -- anticheat), 0 = never ask.
    AnticheatGrace = 5,

    -- Inside the arena: hide the HUD (te_bridge hud) and keep hunger and thirst (te_bridge needs).
    HideHud = true,
    HoldNeeds = true,

    -- Names inside the streamed files (stream/ of te_arena and te_paintball_arena). They are stored inside the
    -- binary files as text and as hashes; change them only together with the files.
    Assets = {
        splat = 'te_pb_splat_%s',            -- paint splat per team: red, blue
        boardDictionary = 'te_pb_arena_shell',   -- texture dictionary of the scoreboard in the arena
        boardTexture = 'te_pba_board',           -- texture replaced by the live scoreboard
    },

    Entrance = {
        coords = { x = -2300.6113, y = 365.4207, z = 174.6016, w = 9.4587 },
        ped = 's_m_y_ammucity_01',
        blip = { sprite = 313, color = 2, scale = 0.8, label = 'Paintball arena' },
    },

    -- How close to the entrance a player has to stand to open or join a lobby (metres), checked by the server.
    EntranceReach = 8.0,
    -- Whoever is in a lobby but this many seconds outside the arena (ArenaAir metres around halfExtents) leaves it.
    OutsideSeconds = 12,
    ArenaAir = 15.0,

    Arena = {
        origin = { x = -2298.67, y = 362.97, z = 140.0 },
        halfExtents = { x = 28.0, y = 18.0, z = 9.0 },
        field = { x = 24.0, y = 13.0 },
        lobbySpawn = { x = -2298.67, y = 346.97, z = 140.1, w = 0.0 },
        terminal = { x = -2295.67, y = 345.35, z = 141.5 },
        spectator = { x = -2298.67, y = 345.6, z = 146.5 },
    },

    Spawns = {
        red = {
            { x = -2324.67, y = 354.97, z = 140.1, w = 270.0 }, { x = -2324.67, y = 358.97, z = 140.1, w = 270.0 }, { x = -2324.67, y = 362.97, z = 140.1, w = 270.0 },
            { x = -2324.67, y = 366.97, z = 140.1, w = 270.0 }, { x = -2324.67, y = 370.97, z = 140.1, w = 270.0 }, { x = -2324.67, y = 352.47, z = 140.1, w = 270.0 },
            { x = -2324.67, y = 373.47, z = 140.1, w = 270.0 }, { x = -2324.67, y = 360.97, z = 140.1, w = 270.0 }, { x = -2324.67, y = 364.97, z = 140.1, w = 270.0 },
            { x = -2324.67, y = 368.97, z = 140.1, w = 270.0 },
        },
        blue = {
            { x = -2272.67, y = 354.97, z = 140.1, w = 90.0 }, { x = -2272.67, y = 358.97, z = 140.1, w = 90.0 }, { x = -2272.67, y = 362.97, z = 140.1, w = 90.0 },
            { x = -2272.67, y = 366.97, z = 140.1, w = 90.0 }, { x = -2272.67, y = 370.97, z = 140.1, w = 90.0 }, { x = -2272.67, y = 352.47, z = 140.1, w = 90.0 },
            { x = -2272.67, y = 373.47, z = 140.1, w = 90.0 }, { x = -2272.67, y = 360.97, z = 140.1, w = 90.0 }, { x = -2272.67, y = 364.97, z = 140.1, w = 90.0 },
            { x = -2272.67, y = 368.97, z = 140.1, w = 90.0 },
        },
    },

    Teams = {
        red = { label = 'Red', rgb = { 220, 45, 35 } },
        blue = { label = 'Blue', rgb = { 35, 95, 230 } },
    },

    Buckets = { from = 60000, to = 60999 },
    MaxLobbies = 10,
    NameMaxLength = 24,

    Options = {
        teamSize = { 1, 2, 3, 4, 5, 6, 8, 10 },
        rounds = { 1, 3, 5, 7 },
        roundTime = { 3, 5, 8, 10 },
        hits = { 1, 2, 3 },
        ammo = { 0, 50, 100, 200, 300 },
    },

    Defaults = { teamSize = 5, rounds = 3, roundTime = 5, hits = 1, ammo = 0 },

    PaintDecal = 1019,
    MaxShotsPerBatch = 12,

    Countdown = 5,
    RoundBreak = 7,
    SpawnProtectionMs = 3000,
    MaxHitDistance = 120.0,
    HitCooldownMs = 120,
    HitProtectionMs = 2000,
    OutOfBoundsMargin = 2.0,

    -- Team radio over te_bridge (area voice: yaca-voice, saltychat, pma-voice, mumble-voip; with one radio channel per
    -- player the team frequency replaces it for the match): radio channel slot and the base of the
    -- frequencies (base + lobby id, .1 red, .2 blue).
    TeamRadio = {
        enabled = true,
        channel = 9,
        base = 7700,
    },

    -- Test mode for players with the ACE permission te_arena.test: practice targets instead of a second team.
    Test = {
        dummies = 5,
        model = 's_m_y_blackops_01',
    },
}
