-- Settings with their defaults. Copy only the lines you change into a config.lua next to this file (it returns
-- a table as well); te_bridge merges it in key by key, a list replaces the default list as a whole. A key that
-- is not in this file is ignored with a warning.
--
-- Frequencies are text ("911.0"). A range is { from = "…", to = "…" }; a single frequency has from == to.

return {
    -- Language of the texts in the game and in the radio window: "en" or "de".
    locale = "en",

    -- Radio channels 1 to `channels` are received at the same time; channel `shortwaveChannel` of the voice
    -- script is kept for the short-wave radio.
    channels = 4,
    shortwaveChannel = 5,

    -- Colour of each channel in the radio window and the overlay, and of the short-wave radio.
    colours = { "#00b600", "#5dade2", "#e8b339", "#b07cc6" },
    shortwaveColour = "#ff6b6b",

    -- Range that is locked for everybody; the groups below get parts of it.
    securedRange = { from = "911.0", to = "992.0" },

    -- Pool for the short-wave radio: every group gets one frequency of it, it is locked as well.
    shortwavePool = { from = "2000.0", to = "2999.0" },

    -- Factions. `jobs`: the jobs that belong to it. `frequencies`: the ranges of `securedRange` it may use.
    -- `shortwave`: it may use the short-wave radio (send and receive).
    groups = {
        { name = "police", jobs = { "police" }, shortwave = true,
          frequencies = { { from = "911.0", to = "960.0" }, { from = "961.0", to = "992.0" } } },
        { name = "ambulance", jobs = { "ambulance" }, shortwave = true,
          frequencies = { { from = "961.0", to = "992.0" } } },
    },

    -- Members of a group lock free frequencies outside the fixed ranges for their group until the server
    -- restarts. `jobs`: empty = every group may, else only these job names.
    tempBlock = {
        enabled = true,
        jobs = {},
        maxPerGroup = 3,
    },

    -- Without this item no channel can be joined; losing it leaves every channel.
    requireItem = true,
    itemName = "radio",

    shortwave = {
        -- Who is within this distance of the sender (metres) hears the short-wave radio.
        radius = 100.0,
        -- Default key for sending; empty = every player sets it in the FiveM key bindings. Do not pick one with a
        -- modifier (ALT/CTRL/SHIFT): if the focus moves to the F8 console while the key is held, the release
        -- never arrives.
        key = "",
        -- Emergency stop when the release gets lost after all (milliseconds).
        maxDuration = 30000,
    },

    -- Keys that switch the channel to talk in (only between channels with a frequency).
    keys = {
        nextChannel = "DOWN",
        prevChannel = "UP",
    },

    -- Names of the chat commands: radio (/radio [channel] [frequency], without arguments a dialog), radiomenu (opens
    -- the radio), radioui (arrange the windows), radiofocus (frees the mouse when it stays caught), shortwave
    -- (short-wave radio on/off), radioblock / radiounblock <frequency>, radiolist (locked frequencies).
    -- Every command answers to its English name and to the name of the language (command.<name> in locales/).
    -- Here, keyed by the English name, a name of your own replaces the name of the language: { radio = "funk" },
    -- per language { radio = { de = "funk" } }; false turns a command off; _english = false drops the English
    -- names. (The older keys device, layout, focus, block, unblock and blocks are still read.)
    commands = {},

    -- Animations while talking on the radio; `prop` = the radio in the hand. Ids are text.
    animations = {
        { id = "0", label = "ear", dict = "cellphone@", anim = "cellphone_call_listen_base", flag = 49, prop = true },
        { id = "1", label = "shoulder", dict = "random@arrests", anim = "generic_radio_chatter", flag = 49, prop = false },
    },
    defaultAnimation = "0",

    -- The radio in the hand, fits the cellphone animations.
    prop = {
        model = "prop_cs_hand_radio",
        bone = 57005,
        position = { 0.160, 0.060, -0.010 },
        rotation = { -119.52, -157.824, 46.041 },
    },
}
