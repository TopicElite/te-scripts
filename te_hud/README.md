# te_hud

HUD for FiveM: status, vehicle, voice, money and location displays that every player can move and colour, messages,
announcements, help text, progress bars, timers, dialogs (input, confirmation, skill check, list menu), a radial
menu, skill games and an optional chat that replaces the cfx `chat` resource. Built on te_bridge and its provider for the te_bridge areas `hud`, `notify`, `announce`,
`textui`, `progress`, `input`, `skillcheck`, `menu` and `minigame` - every script that uses te_bridge draws in
te_hud as soon as it runs.

## Requirements

- [te_bridge](https://github.com/TopicElite/te-admin-panel/tree/main/te_bridge) 1.2.0 or newer (character, job,
  money, hunger/thirst, voice). Framework ESX, QBCore or Qbox through te_bridge; te_hud calls no framework directly.

Nothing else is needed: the TE Admin Panel and te_staff are optional. Without the panel every setting comes from
`config/config.lua`; with it, the HUD look follows the panel's game UI theme and server presets can also be edited
on its config page. te_hud reads no ConVar of its own (only `chat_showJoins`/`chat_showQuits` of the cfx chat, see
Chat).

## Setup

1. `ensure te_hud` after `te_bridge`.
2. Copy the lines you want to change from `config/config.default.lua` into `config/config.lua`: language
   (`Locale`), server name, logo, displays the server does not have, postal code list, commands.
3. Language: `Locale` (`'en'` or `'de'`) sets both the texts sent from Lua (`locales/en.json`, `locales/de.json`)
   and the texts of the web UI (settings window, menus, dialogs, games). Any other code falls back to English.
4. Radial menu: key and hidden built-in entries under `Radial` in the config; own entries from your resource with
   `AddRadialItem` (the built-in ones are in `client/radial/items.lua`).
5. Another HUD (`qb-hud`, `qbx_hud`, `esx_hud`, `ps-hud`): stop it. While one of `ForeignHuds` runs, te_hud leaves
   the minimap alone and warns once in the server console.
6. Admins who may edit the presets for everybody: `add_ace group.admin te_hud.presets allow` (see below).

### Settings

All keys with their defaults and comments are in `config/config.default.lua`:

| Key | What |
|---|---|
| `Locale`, `ServerName`, `Currency`, `Logo`, `FadeLogo` | language, name and logo in the HUD, currency sign (empty = format of the te_bridge UI theme) |
| `Date` | date display, clock and chat times: `format` `auto` (by `Locale`: `de` 22.12.2026, `en` 2026-12-22, `en-US` 12/22/2026), `iso`, `eu`, `us` or a pattern of `YYYY` `YY` `MM` `M` `DD` `D`; `time` `auto` (`en-US` 12 hours, else 24), `24h`, `12h` or a pattern of `HH` `H` `hh` `h` `mm` `A` (AM/PM). An own pattern has only placeholders and separators, e.g. `DD/MM/YYYY`; an unusable one counts as `auto` with a console warning. The same for every player; with AM/PM the clock shows no symbol, so saved layouts keep their places |
| `Disabled` | displays the server does not have (e.g. `stress`, `belt`); they vanish from the settings window too. With `cash` and `bank` both listed te_hud no longer hides GTA's own money display (for scripts that use it) |
| `Presets`, `Default`, `PresetAce`, `PresetStaffRight`, `PresetStore` | the presets and the default look (below) |
| `Discord`, `TeamSpeak` | addresses on the card "voice server not connected" |
| `SpeedUnit`, `SpeedoMax`, `EngineDamagedBelow`, `UnderwaterSeconds` | vehicle and status displays |
| `Intervals`, `NotifyDuration`, `AnnounceDuration`, `Sound` | update rates, durations, sounds |
| `StatusBags`, `Postals`, `StreamerEvents` | extra status values from state bags, postal code list, events of streamer mode |
| `Commands`, `Radial` | command names, radial menu |
| `ForeignHuds` | other HUDs te_hud gives the minimap and GTA's own money display to |
| `Chat` | the chat (below) |
| `TxAdmin` | announcements of txAdmin events |

## HUD presets and the default look

Players pick a preset in the settings window (`/hudmenu`) and change it to their liking. There is one list:
te_hud ships `classic`, `strip`, `edge`, `round` and `minimal` (default `strip`), and the server changes, renames,
hides or adds to it. A preset is a whole look (positions and sizes including the chat window's, which displays show, font, colours); a player's
unit, grid and the displays of other resources stay when they pick one. The shipped ones keep the top left free for a chat window.
No display of a shipped preset covers another on 16:9 and 21:9 screens at any HUD size (70–140 %) or on 4:3 up
to 100 %: the distances to the screen edges grow with the HUD size, so displays in one corner grow apart.

- **In `config/config.lua`**: `Presets` holds only the server's difference to what te_hud ships: `{ id, label?,
  layout? }` with a shipped id changes that preset, `{ id, hidden = true }` hides it, a new id adds a preset. Remove
  an entry and the shipped preset is back, so updates of te_hud reach every preset you never changed. `Default` is
  `{ use = '<id>' }` (or a layout). Works without the admin panel. Examples in `config/config.default.lua`.
- **In game**: whoever has the ACE `PresetAce` (default `te_hud.presets`, e.g.
  `add_ace group.admin te_hud.presets allow`; asked again each time the window opens, so a new ACE needs no restart) sees "For everybody" in the settings window for the selected preset:
  "Save changes", "Rename", "Save as new preset", "Set as default", "Reset" (a changed shipped preset, back to how
  te_hud ships it) and "Delete" (an own preset is removed, a shipped one hidden). Delete and reset ask first;
  deleting the default asks for the new one, and the last preset cannot be deleted. The server checks the ACE for
  every action. The editor is also listed as admin tool "presets" of te_bridge (`/teadmin`, and te_staff's bottom
  bar while it runs); `PresetStaffRight` lets a te_staff right count as well while te_staff runs.
- **Where an in-game change goes** (`PresetStore`): into the te_bridge config channel (block `te_hud/layouts`, at
  once for every player and kept over restarts) when the server uses it, otherwise it applies until the restart
  and the editor and the server console show the lines `Presets = …`/`Default = …` to paste into `config.lua`.
  `'auto'` (default) uses the channel once it holds a revision; `'channel'` always uses it, also without the
  panel (needs te_bridge 1.2.0); `'file'` never.
- **Both together**: the channel lies over `config.lua` the same way `config.lua` lies over the shipped presets (it
  can change, hide or reset a preset of `config.lua` too); the default of the channel wins over `Default`. A default
  naming a hidden or missing preset falls back to `strip`, else the first preset, with a warning in the console.

**Players' layouts.** A saved layout is the player's own copy: it stays as it is when its preset is changed later,
hidden or deleted (the settings window then shows it as their own look), and share codes keep working. Players who
never saved one follow the default, also when an admin changes it or moves it to another preset. Earlier ids
(`bisher`, `leiste`, `kante`, `rund`) and ids made by earlier versions such as `kante_server` keep loading.

## Commands

Every command answers to its English name and, with `Locale = 'de'`, also to the German one in brackets. The
English name always works. Your own names go into `Commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

| Command | What |
|---|---|
| `/hud` | hide or show the HUD |
| `/cinema` (de `/kino`) | cinema mode: HUD hidden, black bars |
| `/hudmenu` (de `/hudmenue`) | settings window |
| `/streamermode` (de `/streamermodus`) | streamer mode on/off |

The radial menu opens with a key (`Radial.key`, binding `teradial`); that name is no chat command and is never
translated, so a player's own key binding stays.

## Exports (client)

| Export | |
|---|---|
| `NotifyData({ id, title, text, kind, duration, sound })`, `Notify(title, text, kind, duration)`, `RemoveNotify(id)` | messages |
| `AnnounceData({ title, text, duration })`, `Announce(title, text, duration)` | announcement |
| `HelpNotify(text, key)` (every frame), `ShowTextUI(text, key)`, `HideTextUI()` | help text |
| `Progress(data)`, `StopProgress()` (display only), `RunProgress(data)`, `CancelProgress()` (waits, blocks controls) | progress bar |
| `Timer({ id, label, remaining, paused, warn })`, `Timer(false, id)` | countdowns |
| `InputDialog(title, fields)`, `ConfirmDialog({ title, text })`, `SkillCheck(rounds)`, `ShowMenu(menu)` | dialogs |
| `PlayGame(round, options)`, `StopGame(why)`, `IsGameRunning()` | skill games |
| `RegisterModule(id, def)`, `SetModule(id, values)`, `RemoveModule(id)` | small displays of other scripts |
| `SetStatus(name, percent)`, `SetVeh(fields)`, `SetMech(fields)` | values from other scripts |
| `HideHud(hidden)`, `IsHudHidden()`, `ToggleCinema(on)`, `OpenSettings()`, `GetPostal()` | visibility |
| `AddRadialItem(item)`, `RemoveRadialItem(id)`, `CloseRadial()`, `IsRadialOpen()` | radial menu |
| `SetStreamerMode(on)`, `ToggleStreamerMode()`, `IsStreamerMode()` | streamer mode |

Server: `Notify(src, title, text, kind, duration)`, `Announce(src or -1, title, text, duration)`,
`AdAll(advert)`, `GetAdsPref(src)`, `SetAdsPref(src, on)`. Events: `te_hud:notify` (table), `te_hud:announce`.

## Chat

te_hud has a chat in the same look (`Chat` in the config). It takes the interface of the cfx `chat` resource, so
scripts written for that chat keep working:

- client events `chat:addMessage` (`args`, `color`, `template`, `templateId`, `params`, `multiline`; a string
  works too), the older `chatMessage(author, color, text)`, `chat:addTemplate`, `chat:addSuggestion`,
  `chat:addSuggestions`, `chat:removeSuggestion`, `chat:clear`; colour codes `^0`-`^9`, `^*`, `^_`, `^~`, `^r`
- server event `chatMessage(source, author, text)` before every player line (`CancelEvent()` drops it) and for
  commands nobody registered; the client sends `_chat:messageEntered` like the cfx chat
- command suggestions for every command the player may run (ACE `command.<name>`; commands that exist only for a key
  binding, `TE.keybind` of any resource and `+name`/`-name`, are left out), input history with the arrow
  keys, Tab to complete, PageUp/PageDown to scroll. They stand below the input, which does not move while typing;
  with the window at the bottom of the screen or above the minimap it moves up once when the input opens, so the list fits.
  After `restart te_hud` the help texts other scripts sent earlier come back (te_bridge keeps them since the join)
- the window is a display of the HUD: players move and scale it in the settings window (the overall HUD size
  leaves it as it is), set its width and height (drag the corner or use the sliders) and pick whether the lines
  fade out (`fadeSeconds`), always show or only while typing

Optional, all in `Chat`: timestamps, a radius for normal messages (proximity, needs OneSync), name tags and colours
by ACE (`roles`), `/me` `/do` `/ooc` (`rp`), join/leave lines (`joins = true`, off by default; the convars
`chat_showJoins`/`chat_showQuits` of the cfx chat still switch one of them off), a spam guard (`cooldown`, `maxLength`) and what happens with unknown commands (`unknownCommands`).
qb-core and qbx_core cancel `chatMessage` for every text with `/`; te_hud notices that and still shows the hint. A
script that only listens to `chatMessage` for its command works there, but the player gets the hint as well: use
`RegisterCommand`.

**Turning it on.** With `enabled = 'auto'` (default) the chat runs as soon as none of the chat resources in
`foreign` is started - remove `ensure chat` (and chat themes) from `server.cfg`. While one of them runs, te_hud
registers no key, draws nothing and relays nothing, and tells the log script once (te_bridge area `log`, level
`info`). `enabled = false` turns
the chat off completely; `true` runs it even next to another chat (then both show every line).

**`dependency 'chat'`.** Some resources declare `dependency 'chat'` in their `fxmanifest.lua`; FiveM then refuses to
start them without a resource named `chat`. te_hud does not claim that name by default, because the chat can be
off: a `provide 'chat'` would then satisfy the dependency with no chat behind it. Two ways:

1. Remove the line from that resource (the events it sends are answered by te_hud anyway). Preferred.
2. Running te_hud's chat for good and never the cfx `chat`? Uncomment `provide 'chat'` in te_hud's
   `fxmanifest.lua`. Keep `Chat.enabled` on in that case.

Exports with the names of the cfx chat exist on te_hud, not on `chat`: client `exports.te_hud:addMessage(message)`,
`addSuggestion(name, help, params)`, `removeSuggestion(name)`, `clearChat()`, `isChatOpen()`, `isChatActive()`;
server `exports.te_hud:addMessage(target, message)` and `registerMessageHook(fn(source, message, hookRef))` with
`hookRef.updateMessage(fields)`, `cancel()`, `setRouting(target or list)`, `setSeObject(ace)`. A script calling
`exports.chat:…` needs that name changed. Not there: chat modes/channels (`registerMode`, `chat:addMode`), chat
themes (`chat_theme`).

The key is `T` (`Chat.key`, binding `techat`); players change it in the FiveM key bindings.

## Web UI

The UI is React + Vite in `web/` and builds into `html/` (`npm ci`, `npm run build`; the build runs the layout
and text tests first). `web/NUI-CONTRACT.md` describes the messages between Lua and the UI.

The bundled fonts (Barlow, Chakra Petch, Exo 2, Fira Sans, Fira Mono, Inter, Orbitron, Oswald, Rajdhani) are
under the SIL Open Font License 1.1; the license text with each family's copyright line lies next to the font files
(`OFL-<family>.txt`).

Written by TopicElite. Licensed like the TE Admin Panel (AGPL-3.0).
