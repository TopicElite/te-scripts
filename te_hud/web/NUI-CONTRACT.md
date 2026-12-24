# te_hud – NUI contract

Binding interface between Lua and the UI. Whoever changes one side changes this
file as well.

Principles:

- Lua → UI: `SendNUIMessage({ action = '<name>', ... })`. The payload lies
  **flat next to `action`**, not in a `data` field (exception: `state` and
  `init`, see there).
- UI → Lua: `fetchNui('<name>', body)` → `RegisterNUICallback`. Every callback
  answers with JSON, at least `{ ok = true }`.
- Lua only sends what changed. The UI keeps the last state.
- Percentages are integers 0–100. Money is integers. `false` means "does not
  exist right now", never `nil` (JSON has no `nil`).

---

## 1 Start

| Direction | Name | Content |
|---|---|---|
| UI → Lua | `ready` | `{}` – the UI is mounted. Answer: `{ ok, theme, layout, presets, config }` |
| Lua → UI | `te:theme` | `{ theme }` – the TE UI 5 theme of te_bridge changed (`TE.onUiTheme`), applied by `TEUI.listen()` |

`layout` is the player's saved JSON **string** or `false` (then the server's default
layout applies, section 5a). `presets` is the last `presets` message (section 5a) the client has. `config` is
`{ currency = '', locale = 'en', datePattern = 'YYYY-MM-DD', timePattern = 'HH:mm', serverName = 'SERVER', speedUnit = 'kmh', chat = { … } }` (`chat` see section 9); an empty `currency` formats
amounts with `TEUI.fmt.money` (currency and number locale of the theme), a sign puts it before the amount.
`theme` is `TE.uiTheme()` of te_bridge (missing before te_bridge 1.2.0, then the TE UI defaults apply).
`locale` (from `Config.Locale`) picks the language of the UI texts: `en` or
`de`, a region suffix counts as its base language (`de-DE` → `de`), anything
else falls back to English.
`datePattern` and `timePattern` come resolved from `Config.Date`
(`shared/datetime.lua`; tokens `YYYY YY MM M DD D` and `HH H hh h mm A`) and
apply to the clock, the date and the chat times (`src/hud/datetime.js`).
After `ready` Lua sends the full state as one `state` message.

## 2 State (slow values)

`{ action = 'state', data = { <key> = <value>, ... } }` – a subset of the
following keys; only what changed. `STATE_KEYS` (`src/store/bridge.js`) drops
every other key, and each needs a start value in `src/store/hud.js`; the build
checks both (`test/state.test.js`).

| Key | Type | Meaning |
|---|---|---|
| `visible` | bool | HUD visible as a whole (pause menu, `HideHud`, not loaded → `false`) |
| `cinema` | bool | cinema mode active (black bars, HUD off) |
| `health` | 0–100 | health |
| `armor` | 0–100 | armour |
| `hunger` | 0–100 | food |
| `thirst` | 0–100 | drink |
| `drunk` | 0–100 | alcohol, 0 = sober |
| `stress` | 0–100 | stress, 0 = hidden |
| `stamina` | 0–100 | stamina; under water the air supply instead |
| `underwater` | bool | `stamina` currently shows the air supply |
| `down` | bool | the player lies on the ground (`isPlayerDown` of te_bridge); the status values are hidden meanwhile |
| `id` | number | server id of the player |
| `job` | `{ label, grade }` | job name and grade |
| `cash` / `bank` / `black` | number | accounts `money`, `bank`, `black_money` |
| `compass` | `{ dir, deg }` | `dir` = the direction text from `locales/` (N, NE, E, SE, S, SW, W, NW in English); `deg` 0–359 |
| `street` | string | street name |
| `area` | string | district |
| `postal` | string \| false | nearest postal code |
| `voice` | object | see below |
| `weapon` | `{ label, clip, reserve }` \| false | armed or not; without `clip` and `reserve` for melee weapons |
| `veh` | object \| false | see below; `false` = on foot |
| `mech` | object \| false | workshop data of the current vehicle, see below |
| `ext` | `{ [id] = module }` | displays registered by other resources, see 7 |

`voice`:
`{ plugin = 'CONNECTED' | 'NOT_CONNECTED' | 'OUTDATED_VERSION' | 'WRONG_TS_SERVER' | 'IN_INGAME_CHANNEL' | 'IN_EXCLUDED_CHANNEL',
   range = 2, ranges = 4, meters = 3, talking = false, muted = false,
   radio = '12.5' | false, radioTalking = false, megaphone = false,
   supports = { talking, micMuted, megaphone, range, radio, plugin } }`
`range` is 1-based. The UI shows the card "voice server not connected" itself
as long as `supports.plugin` is true and `plugin` is neither `IN_INGAME_CHANNEL`
nor `IN_EXCLUDED_CHANNEL` (`src/hud/voiceCard.js`). `supports.plugin` comes from
te_bridge `getVoiceFeatures().pluginState`: only voice scripts with a client
plugin (yaca-voice, SaltyChat) have a connection the player can fix.

`veh` (changes rarely, hence in the state):
`{ type = 'car' | 'bike' | 'bicycle' | 'boat' | 'plane' | 'heli',
   driver = true, fuel = 64, engineOn = true, engineDamaged = false,
   lights = 0 | 1 | 2, locked = false, cruise = false, belt = false | true | nil,
   indL = false, indR = false, maxSpeed = 260 }`
`belt = nil` means: the vehicle type has no seatbelt or no seatbelt script is
running → leave out the symbol. `maxSpeed` is the top of the speedometer scale
in the display unit.

`mech`:
`{ plate = 'LS 4821', km = 48213.4,
   wear = { { part = 'brakes', label = 'Brakes', percent = 22, state = 'crit' | 'warn' }, ... },
   inspection = false | { state = 'none' | 'expired' | 'soon', days = 7 },
   nos = 72 | false, antilag = true | false | nil, drift = false, neon = false | true | nil }`
`nil` for `antilag`/`neon` means "not installed" → leave out the badge.

Vehicle inspection: if `'inspection'` is in `config.disabled` (te_mechanic does not set
`GlobalState["te_mechanic:inspection"]` to `true`), the speedometer shows no inspection sticker and the option
is only called "Wear". If the value changes after `ready`, `{ action = 'disabled', list = { … } }` comes with the
whole list.

## 3 Driving (fast values)

`{ action = 'veh', s = 87, r = 0.62, g = 4, alt = 2340 }`

`s` speed in the display unit (km/h, knots for boats/aircraft), `r` rpm 0–1,
`g` gear (0 = R, left out for boats/aircraft), `alt` altitude in feet (only
plane/heli). Comes as the driver and, if `speedoPassenger` is on, as a
passenger, about 15 times per second and only on a change. The UI smooths via
`requestAnimationFrame` and writes directly into the DOM, not through React
state.

## 4 Messages

| action | Fields |
|---|---|
| `notify` | `id?`, `title?`, `text`, `kind = 'info' \| 'success' \| 'warning' \| 'error'`, `duration` (ms, default 5000), `sound?` bool |
| `notifyRemove` | `id` |
| `announce` | `title`, `text`, `duration` (ms, default 8000) |
| `ad` | `from`, `title`, `text` (`**bold**`, `*italic*`), `logo?`, `round?`, `bg?`, `titleColor?`, `labelColor?` (`#rrggbb` or `R, G, B`). Adverts, e.g. from a social media app through `exports.te_hud:AdAll`; the UI shows one after the other (at most 5 waiting), duration from `layout.g.adDur` (12/20/30/45 s, default 20). Lua: `exports.te_hud:Ad{…}`, discarded if the player has adverts switched off. |
| `adsPref` | `on`. Saved setting of the player from the server: the UI shows or hides the display `ads` and saves the layout. |
| `textui` | `text`, `key?` (e.g. `'E'`) or `show = false` to hide |
| `progress` | `label`, `duration` (ms), `canCancel` bool, `style = 'bar' \| 'circle'` or `show = false` to cancel |
| `timer` | `id`, `label`, `remaining` (s), `paused` bool, `warn` (text or false) or `id` + `show = false`. Several at once, one per `id` (Lua: the default is the resource name). The UI counts down by itself. |
| `aim` | `on` bool – show the crosshair. Only comes on a change, without the 50 ms of collecting. |
| `fade` | `on` bool – fade with logo while a script darkens the screen (`DoScreenFadeOut`). |

In the `textui` text, further keys in square brackets (`[X]`, up to 6
characters) are drawn as key caps.

A `notify` with a known `id` replaces the existing message instead of stacking
a second one. Texts may contain GTA colour codes (`~r~`, `~s~`, `~n~`); Lua
removes them before sending.

## 5 Edit mode and settings

| Direction | Name | Content |
|---|---|---|
| Lua → UI | `edit` | `open = true/false` – settings window and moving on/off. Lua sets the focus for it. |
| UI → Lua | `saveLayout` | `{ layout = '<json-string>' \| false, settings = { ... } }` – stored in KVP; `false` removes the own layout: the player follows the server's default (sent while the layout still equals that default) |
| UI → Lua | `closeEdit` | `{}` – release the focus |
| UI → Lua | `settings` | `{ settings = { ... } }` – without saving, for the live preview (minimap, cinema mode) |

`settings` is the part of the layout Lua has to know:

```
{ minimapShape = 'sharp' | 'soft' | 'round',
  minimapMode  = 'always' | 'vehicle' | 'off',
  hideGtaBars  = true,                 -- GTA health/armour below the minimap
  speedUnit    = 'kmh' | 'mph',
  speedoPassenger = true,             -- speed/gear as a passenger too
  modules      = { health = true, compass = false, ... } }   -- visible modules
```

Lua checks nothing for hidden modules. The JSON string `layout` belongs to the
UI alone; Lua does not read it.

Positions in `layout.w` (`ax`, `ay`, `x`, `y`) are stage units at 100 % HUD size: above 100 % (`g.scale`) the
offset from the anchor grows with the displays, below it stays (`hud/spread.js`); the minimap keeps its offset.
Layouts of version 2 stored screen offsets; `migrate()` divides them by the HUD size (version 3).

A display in `layout.w` may carry its own size `w`/`h` in stage units (only the
chat: `w.chat.w` 280–900, `w.chat.h` 80–600 = message lines without the input).
Missing = 480 × 264. The size belongs to the look: presets, overrides and share codes carry it.

## 5a Presets and default layout

One list of presets. te_hud ships `classic`, `strip`, `edge`, `round` and `minimal` (one per base layout, default
`strip`); `Presets`/`Default` of `config.lua` and then the block `te_hud/layouts` of the te_bridge config channel lie
over them (`server/presets.lua`, rules in `server/layouts.lua`). A layer keeps only its difference: an entry with an
id from below overrides label and/or layout, `{ id, hidden = true }` hides it, a new id adds a preset; resetting
removes the layer's entry. The server sends the visible list and the resolved default to every client.

| Direction | Name | Content |
|---|---|---|
| Lua → UI | `presets` | `presets = [{ id, label?, layout, shipped, changed }]` (no `label` = name from the texts `hud.preset.<id>`), `default = <layout> \| { use = '<id>' }` (never pointing to a missing preset), `admin = bool`, `store = 'channel' \| 'file'` |
| UI → Lua | `savePreset` | `{ label, layout = '<json-string>' }` – admin: a new preset (id from the label, same id as an own one = replaced, a shipped name gets `_server`); with `id` instead: save the current layout into that preset, a shipped one too |
| UI → Lua | `renamePreset` | `{ id, label }` – admin: new name of a preset |
| UI → Lua | `setDefault` | `{ id }` – admin: the preset players without an own layout get (`{ layout }` still accepted) |
| UI → Lua | `deletePreset` | `{ id, default? }` – admin: remove an own preset or hide a shipped one (or one of `config.lua` from the channel); deleting the default needs the new one in `default`; the last preset stays |
| UI → Lua | `resetPreset` | `{ id }` – admin: drop the layer's change to a preset from below (shipped, or `config.lua` under the channel) |
| Lua → UI | `presetResult` | `ok`, `message` (result code: `saved`, `defaultSet`, `deleted`, `reset`, `notAllowed`, `invalid`, `tooMany`, `notFound`, `lastPreset`, `isDefault`, `busy`, `failed`), `id?`, `snippet?` (lines `Presets = …`/`Default = …` for `config.lua` when `store = 'file'`) |

A `layout` here has the shape of section 5 (`{ v, preset, g, w }`); missing fields come from the built-in base
`preset`. The server checks the rights again (ACE `Config.PresetAce`) for every action and only shape and size of a
layout; the UI cleans every value with `migrate()`. Earlier ids (`bisher`, `leiste`, `kante`, `rund`) load as the new
ones everywhere: as preset id, `preset` and `use` (`LEGACY_PRESETS` in `layoutModel.js`, `Layouts.LEGACY` in
`server/layouts.lua`). Ids made by earlier versions (`kante_server`, `police`) stay ordinary ids.

A layout taken from a preset carries `sp = '<id>'` (editor marker only). A player's saved layout is a copy: it never
follows later changes of its preset, and stays as it is when the preset is hidden or deleted (the base layouts are
code and never go away; the editor then shows it as the player's own). Only players without a saved layout follow
the default, also when it moves to another preset.

## 6 Surfaces (ox_lib replacement)

All of them run through **one** message and **one** callback:

- Lua → UI: `{ action = 'surface', name = '<kind>', open = true, id = <n>, props = { ... } }`
  or `{ action = 'surface', name = '<kind>', open = false }`
- UI → Lua: `fetchNui('surface', { name = '<kind>', id = <n>, event = '<what>', value = <...> })`

Lua counts `id` up; the UI sends it back, so a late answer to a window that is
already closed can be discarded.

| name | props | Events (event → value) |
|---|---|---|
| `context` | `title`, `canClose`, `menu?` (back target), `options[]` with `key`, `title`, `description?`, `icon?`, `arrow?`, `disabled?`, `readOnly?`, `progress?`, `metadata?`, `image?` | `select` → `key`; `back` → –; `close` → – |
| `menu` | `title`, `position`, `canClose`, `items[]` with `label`, `description?`, `icon?`, `values?`, `checked?`, `progress?`, `defaultIndex?`; `startIndex` | `confirm` → `{ index, scroll, checked }`; `select` → `{ index, scroll }`; `scroll` → `{ index, scroll }`; `check` → `{ index, checked }`; `close` → `'Escape' \| 'Backspace'` (indices 0-based as in ox_lib) |
| `input` | `heading`, `rows[]` (fields as in ox_lib: `type`, `label`, `description`, `placeholder`, `default`, `required`, `min`, `max`, `step`, `options`, `password`, `disabled`, `checked`, …), `allowCancel` | `submit` → array of the values; `cancel` → – |
| `alert` | `header`, `content`, `centered?`, `cancel?`, `labels?` | `close` → `'confirm' \| 'cancel'` |
| `skill` | `difficulty` (as in ox_lib), `inputs[]` | `done` → bool |
| `radial` | `items[]` with `label`, `icon?`, `description?`, `menu?`; `sub` bool; `option?`; `title?` (name of the menu, in the centre) | `click` → index (0-based); `back`; `close` |

Keyboard: `menu`, `skill` and `radial` are used without a mouse cursor; the UI
listens to the keys itself.

## 6a Skill games

Lua: `client/games/games.lua`, UI:
`web/src/games/`.

`{ action = 'game', open = true, data = { run, game, setup, title } }` starts,
`{ action = 'game', open = false, run }` tears down (Lua has already ended it
itself). Answer exactly once per start: `POST game/done { run, won, score, why }`.

Exports (client): `PlayGame(round, opts) -> { won, score, why }` (waits, so call
it in a thread), `StopGame(why)`, `IsGameRunning()`. `round = { id, game, setup }`
is dealt by the caller's server, which also checks the result (minimum duration,
place, highest score). Reasons: lost, quit, time, dead, left, stopped, busy,
silent.

**A game** is a file `web/src/games/<name>.js`:

```js
import { make, calm } from './session'
export default function name(game) {
  // game.setup, game.num(key, fallback, min, max), game.stage (DOM node),
  // game.wide(), game.sub(text), game.lives(n), game.spend(), game.left(),
  // game.keys([[['A','D'], 'Text'], ...]), game.secondsLeft(),
  // game.after(ms, fn), game.every((dt, now) => ...) -> stop(),
  // game.listen(target, type, fn), game.shake(node),
  // game.win(score), game.fail('lost'|'time'|'quit', note)
  return { keydown(e) {}, keyup(e) {}, blur() {} }
}
```

Register it in `web/src/games/catalogue.js`. It draws directly into the DOM,
not through React state. The frame handles Esc (give up), clock, time running
out and the result display (950 ms, counts towards the minimum duration).
Preview in the browser: `npm run dev`, then `?game=<name>` or
`teGame('<name>', setup)`.

## 7 Displays of other resources

`exports.te_hud:RegisterModule(id, def)` registers a display,
`exports.te_hud:SetModule(id, values)` changes it, `RemoveModule(id)` removes
it. `def`:

```
{ label = 'Nitro',                 -- name in edit mode
  kind  = 'bar' | 'ring' | 'chip' | 'text',
  icon  = 'bolt',                  -- name from the HUD icon set
  color = '#6fb7c9',               -- suggested colour, the player can change it
  value = 72,                      -- 0–100 for bar/ring
  text  = '72 %',                  -- for chip/text
  visible = true }
```

Ends up in the state under `ext[id]`.

## 8 Browser preview

Without the game (`!window.invokeNative`), `src/mock/` fills the state with
sample data and answers all callbacks. `?edit` opens edit mode,
`?surface=context|menu|input|alert|skill|radial` the respective surface,
`?chat` the chat with sample lines and the input open.

## 9 Chat

Lua: `client/chat/chat.lua` (events of the cfx chat), server `server/chat.lua`;
UI: `web/src/chat/` with its own store. Everything Lua → UI comes as
`{ action = 'chat', op = '<op>', ... }`.

| op | Fields |
|---|---|
| `sync` | `config`, `suggestions[]`, `templates` (`{ id = html }`), `commands[]` (`'/name'`), `hidden` – everything at once, after `ready` and when the chat switches on or off |
| `message` | `message = { args[], color? {r,g,b}, template?, templateId?, multiline, params?, tag?, tagColor? }` – format of `chat:addMessage`, cleaned by Lua (strings only) |
| `template` | `id`, `html` |
| `suggest` | `list[]` of `{ name = '/cmd', help, params = { { name, help } } }` |
| `unsuggest` | `name` |
| `commands` | `list[]` – registered commands the player may run (client + server, ACE `command.<name>`), replaces the list |
| `clear` | – |
| `hidden` | `on` – pause menu or cinema: no lines unless the input is open |
| `open` / `close` | input on / off; Lua holds the focus `chat` (keyboard, no cursor) while it is open |

`config = { on, maxLength, maxMessages, fadeSeconds, timestamps }` (also in
the answer to `ready` as `config.chat`). `on = false`: te_hud does not run the
chat (Config.Chat off or a foreign chat runs); then `disabled` contains
`chat` and the display does not exist.

UI → Lua: `chatSend` `{ text }` (closes; `/…` runs through `ExecuteCommand`,
anything else goes to the server as `_chat:messageEntered`) and `chatClose`
`{}`. Both answer `{ ok = true }`.

The UI escapes `args` and `params`; templates are HTML from scripts. Colour
codes `^0`–`^9`, `^*` `^_` `^~` `^=` `^r` become closed spans
(`web/src/chat/format.js`, test `web/test/chat.test.js`). Display mode is
`layout.g.chatMode` = `fade` | `always` | `never` (player setting, the UI
alone uses it).
