-- Settings with their defaults. Copy only the lines you change into config/config.lua next to this file (it
-- returns a table as well); te_bridge merges it in key by key, a list replaces the default list as a whole. A key
-- that is not in this file is ignored with a warning. The entries of the radial menu are in client/radial/items.lua.

return {
    -- Language of the texts ("en" or "de") and name at the top of the HUD. Currency: a sign put before amounts
    -- ('$' gives "$ 1,500"); empty = currency and number format of the te_bridge UI theme (Config.ui or the panel).
    Locale     = 'en',
    ServerName = 'SERVER',
    Currency   = '',

    -- Date display, clock and the times in the chat. Applies to every player; weekdays follow Locale.
    --   format  'auto' = by Locale: 'de' 22.12.2026, 'en' 2026-12-22, 'en-US' 12/22/2026 (texts stay English);
    --           'iso' 2026-12-22, 'eu' 22.12.2026, 'us' 12/22/2026, or a pattern of your own made of
    --           YYYY YY (year), MM M (month), DD D (day) and separators, e.g. 'DD/MM/YYYY'
    --   time    'auto' = by Locale: 'en-US' 12 hours, all others 24 hours; '24h' 18:05, '12h' 6:05 PM, or a pattern
    --           of HH H (24 hours), hh h (12 hours), mm (minutes), A (AM/PM) and separators, e.g. 'HH.mm'
    -- An unusable pattern counts as 'auto' (with a warning in the console).
    Date = { format = 'auto', time = 'auto' },

    -- Logo next to the server name and while the screen is faded out (DoScreenFadeOut, e.g. on a teleport): a
    -- file of this resource (put it into html/ and list it in fxmanifest.lua) or an address. Empty = no logo, the
    -- fade stays black.
    Logo     = '',
    FadeLogo = '',

    -- Displays the server does not have. What is listed here is not drawn, does not show in the settings window
    -- and costs no checks. Names as in the settings tab "Displays":
    --   health, armor, hunger, thirst, drunk, high, stress, stamina, voice, id, job,
    --   cash, bank, black, clock, date, compass, weapon, speedo, notify, minimap, belt
    -- With cash and bank both listed, te_hud also stops hiding GTA's own money display (for scripts that use it).
    Disabled = { 'stress', 'belt', 'drunk', 'high' },

    -- The presets players pick in the layout editor: whole looks (positions and sizes, which displays show, font,
    -- colours). te_hud ships classic, strip, edge, round and minimal; Presets holds only what this server changes:
    --   { id = 'edge', label = 'Police', layout = { ... } }   change a shipped preset (label and/or layout)
    --   { id = 'minimal', hidden = true }                     hide a shipped preset
    --   { id = 'police', label = 'Police', layout = { ... } } add a preset (letters, digits, _ and -)
    -- Remove an entry to get the shipped preset back; updates of te_hud then reach it again. A layout is the table the
    -- editor stores, easiest made in game: an admin (PresetAce) changes the look and saves it, the server console and
    -- the editor then show these two keys ready to paste. Earlier ids (bisher, leiste, kante, rund) still work. At
    -- most 32 entries.
    --   Presets = {
    --       { id = 'police', label = 'Police', layout = {
    --           v = 2, preset = 'edge',                           -- built-in base for everything left out
    --           g = { font = 'oswald', shape = 'sharp' },         -- general settings of the editor
    --           w = { speedo = { ax = 'r', ay = 'b', x = 24, y = 24, scale = 110, color = '#3d7bff' },
    --                 st_stress = { ax = 'l', ay = 'b', x = 24, y = 226, hidden = true } } } },
    --       { id = 'minimal', hidden = true },
    --   },
    Presets = {},

    -- The look of a player who never saved a layout of their own (they keep following it when it changes):
    -- { use = '<id>' } for a preset of the list, or a layout as above. Empty = the shipped 'strip'. A default naming a
    -- hidden or missing preset falls back to 'strip', else the first preset (with a warning in the console).
    Default = {},

    -- ACE that may save presets and the default in game: add_ace group.admin te_hud.presets allow
    PresetAce = 'te_hud.presets',
    -- The editor is also an admin tool of te_bridge (/teadmin, and te_staff's Staff Center while it runs). A te_staff
    -- right that counts as well while te_staff runs: an IC right name, or '*' for the panel's group with all IC rights;
    -- false = only PresetAce.
    PresetStaffRight = false,

    -- Where an admin's change in game goes. 'auto': into the te_bridge config channel (block te_hud/layouts) once it
    -- holds a revision, otherwise as lines for this file (until the restart it applies in memory). 'channel': always
    -- the config channel, also without the panel. 'file': always the lines for this file. The config channel lies
    -- over this file the same way this file lies over the shipped presets; its default wins over Default.
    PresetStore = 'auto',

    -- Addresses on the card "voice server not connected".
    Discord   = '',
    TeamSpeak = '',

    -- Unit until the player picks another one: 'kmh' | 'mph'. Boats and aircraft always show knots.
    SpeedUnit = 'kmh',

    -- End of the speedometer scale for cars and motorbikes in km/h (converted for mph). Bicycles, boats and
    -- aircraft get theirs from the top speed of the vehicle.
    SpeedoMax = 300,

    -- Check intervals in milliseconds. Smaller values cost time on EVERY player; the defaults are made for
    -- ~0.01 ms on foot.
    Intervals = {
        flush   = 50,    -- collect changes this long, then ONE message
        slow    = 500,   -- health, armour, air, weapon, street, vehicle data
        compass = 250,   -- compass heading (only while the compass shows)
        fast    = 66,    -- speed, rpm, gear, only as the driver
        postal  = 2000,  -- nearest postal code
        minimap = 1000,  -- radar state (other scripts switch it)
        help    = 250,   -- HelpNotify hides this long after the last call
    },

    -- Default duration when the caller sends none.
    NotifyDuration   = 5000,
    AnnounceDuration = 8000,

    -- Sounds from the GTA frontend sounds (no file, no stream). enabled = false switches one off.
    Sound = {
        notify   = { enabled = true, name = 'ATM_WINDOW',         set = 'HUD_FRONTEND_DEFAULT_SOUNDSET' },
        announce = { enabled = true, name = 'CHALLENGE_UNLOCKED', set = 'HUD_AWARDS' },
    },

    -- State bags of the own player that other scripts set: bag name -> display and the value at which it is
    -- full (e.g. alcohol in per mille).
    StatusBags = {
        alcohol = { key = 'drunk',  max = 2.5 },
        high    = { key = 'high',   max = 1.0 },
        stress  = { key = 'stress', max = 100 },
    },

    -- Hide health, armour, hunger and the other status values while the player lies on the ground: medical scripts
    -- write "You will bleed out in …" / "Respawn in …" at the bottom of the screen, where the values may stand.
    HideStatusWhenDown = true,

    -- Postal codes: a JSON list [{ "code": "…", "x": …, "y": … }] in another resource, e.g. the file
    -- new-postals.json of a nearest-postal resource. Empty resource = no postal codes.
    Postals = {
        resource = 'nearest-postal',
        file     = 'new-postals.json',
    },

    -- Streamer mode (music of other players muted): these local client events are triggered with (on) when it
    -- changes, e.g. 'xsound:streamerMode' or the event of a DJ or TV script. te_hud:streamerMode always goes out.
    StreamerEvents  = {},

    -- Names of the chat commands hud (hide the HUD), cinema (black bars), hudmenu (settings window) and
    -- streamermode. Every command answers to its English name and to the name of the language (command.<name> in
    -- locales/). Here, keyed by the English name, a name of your own replaces the name of the language:
    -- { cinema = 'film' }, per language { cinema = { de = 'film' } }; false turns a command off (e.g.
    -- streamermode = false); _english = false drops the English names. (The older key settings is still read.)
    Commands = {},

    -- Radial menu. key: default key; every player can change it (ESC > Settings > Key Bindings > FiveM), FiveM
    -- keeps it per player, so a change here only counts for new players. canWalk: keep walking while it is open.
    -- hidden: ids of built-in entries to leave out (client/radial/items.lua), e.g. { 'radio' }.
    Radial = {
        key     = 'Z',
        canWalk = true,
        hidden  = {},
    },

    -- Other HUD resources that switch the minimap themselves (DisplayRadar). While one of them runs, te_hud leaves
    -- the minimap alone (on/off, shape, position, GTA bars) and the server console warns once: two HUDs switching
    -- the radar make it flicker. GTA's own money display is left to that HUD
    -- as well. Everything that HUD draws itself (qb-hud: money, speedometer, needs ...) stays on screen next to te_hud.
    -- Add the name of another HUD here; an empty list = te_hud always controls it.
    ForeignHuds = { 'qb-hud', 'qbx_hud', 'esx_hud', 'ps-hud' },

    -- Chat in the HUD look, a replacement for the cfx resource 'chat'. It takes the same events from other scripts
    -- (chat:addMessage, chat:addSuggestion(s), chat:removeSuggestion, chat:addTemplate, chat:clear, chatMessage) and
    -- the server event chatMessage, so they keep working unchanged. Remove 'ensure chat' from server.cfg to use it.
    --   enabled  'auto' = on while none of the resources in 'foreign' runs; true = always on; false = off, te_hud
    --            then registers nothing chat-related at all.
    --   foreign  chat resources that take precedence in 'auto'. While one of them runs, te_hud keeps out of the chat.
    --   key      default key to open the input (players can change it, ESC > Settings > Key Bindings > FiveM).
    --   maxLength, cooldown   longest message in characters, and milliseconds between two messages of a player
    --            (both checked by the server). maxMessages: lines kept in the window. fadeSeconds: the window fades
    --            this long after the last message (players pick fade / always / never in the HUD settings).
    --   timestamps   time of day in front of every line.
    --   unknownCommands   a command nobody registered: 'hint' = only the player gets "unknown command", 'chat' = it
    --            goes out as a chat line like with the cfx chat. Scripts that read commands from the chatMessage
    --            server event (and cancel it) get it first either way.
    --   joins    true = "joined" / "left" lines for everybody; the convars chat_showJoins / chat_showQuits 0 of the cfx
    --            chat then still switch one of them off.
    --   radius   0 = a normal message reaches everybody, > 0 = only players within this many metres (OneSync).
    --   roles    tag and colour of the name by ACE permission, the first entry the player has wins:
    --            { { ace = 'te_hud.chat.admin', tag = 'Admin', color = '#e0675a' } } with
    --            "add_ace group.admin te_hud.chat.admin allow" in server.cfg.
    --   rp       /me, /do and /ooc. radius 0 = everybody. false switches one command off; enabled = false all.
    -- Resources with "dependency 'chat'" in their manifest: see README.md (section Chat).
    Chat = {
        enabled         = 'auto',
        foreign         = { 'chat', 'okokChat', 'okokChatV2', 'qb-chat', 'ps-chat', 'rcore_chat', 'dtrx_chat',
                            'nox_chat', 'codem-chat', 'hsc_chat' },
        key             = 'T',
        maxLength       = 256,
        cooldown        = 800,
        maxMessages     = 100,
        fadeSeconds     = 10,
        timestamps      = false,
        unknownCommands = 'hint',
        joins           = false,
        radius          = 0,
        roles           = {},
        rp = {
            enabled = false,
            me      = { radius = 20.0, color = '#c9a4e0' },
            ['do']  = { radius = 20.0, color = '#8fb8de' },
            ooc     = { radius = 0,    color = '#a0a0a0' },
        },
    },

    -- Engine light: engine health (0-1000) below this value counts as damaged.
    EngineDamagedBelow = 300.0,

    -- Air under water in seconds (GTA default), for the percent display. The display 'stamina' only shows the
    -- air and only under water.
    UnderwaterSeconds = 10.0,

    -- txAdmin events. Switch off the own messages of txAdmin (Settings -> Game -> Notifications) so they do not
    -- show twice. The titles are texts (locales/), %s = author.
    TxAdmin = {
        restart       = { enabled = true, duration = 8000 },
        announcement  = { enabled = true, duration = 8000 },
        directMessage = { enabled = true, duration = 7000 },
    },
}
