# te_phone

A smartphone for FiveM: calls (conference calls, company lines, phone booths), messages with groups, camera
and gallery, clock, calculator, map, weather, voice memos, music, an app store and a home screen with folders.
Apps of other resources run inside the phone (see `te_apps`). Works with ESX, QBCore and Qbox through
**te_bridge**.

## Requirements
- `te_bridge`, `oxmysql`
- optional: a voice script te_bridge knows (yaca-voice, SaltyChat, pma-voice, mumble-voip) for calls, `screenshot-basic` for photos, `te_hud`
  (streamer mode), `te_economy` (booth price), a weather script through the te_bridge area `weather`
  (te_weather, qb-weathersync; weather app), `te_apps` (more apps)

## Setup
1. `ensure te_phone` after `te_bridge` and `oxmysql`. The tables `te_phone_*` are created on start.
2. Add an inventory item named like `item` in the config (default `phone`, see [Items](#items)).
3. Photos, videos and voice memos are uploaded to Fivemanage: `set te_phone_media_key "<api key>"` in the
   server config (not `setr`).
4. Change settings in a `config.lua` next to `config.default.lua` (only the keys you change).
5. Map app: no picture of the GTA map comes with te_phone (the map artwork belongs to Rockstar Games). Without
   one the app shows a neutral grid with your position, saved places and companies. To use a map picture you are
   allowed to use, put it into `web/img/`, add a line `'web/img/<file>'` to `files` in `fxmanifest.lua` and set `map = { image = 'map.jpg', bounds = { minX, maxX, minY, maxY } }`
   (GTA coordinates of the picture's edges).

## Live streams
Streams of the camera (shown in Instapic) go from player to player. Without a relay both sides could see the other one's
IP address, so they need a TURN server of yours: `set te_phone_turn_urls "turn:turn.example.com:3478"`,
`set te_phone_turn_user "<name>"`, `set te_phone_turn_password "<password>"` in the server config (`set`, never `setr`).
Players who stream or watch receive this account. Without a relay there are no live streams, unless
`live = { direct = true }` allows the direct connection; `live = { enabled = false }` turns them off.

Pictures in chats come from `media.hosts` or the sender's own gallery: everybody who sees a picture contacts its host.

## Items

`install/items/` holds the items of te_phone (`phone`, it must not stack; the number belongs to the character, not to the item: whoever opens a phone sees their own number, the metadata only labels the item with the number of the first one who opened it): `ox_inventory.lua` for ox_inventory (also Qbox and ESX with
ox_inventory), `esx.sql` for the own inventory of ESX and `qbcore.lua` for `qb-core/shared/items.lua`. Add the ones
your server does not have yet. Item images are not included. With the TE Admin Panel you can create the items
there instead (FiveM config → Items), also straight into the game database through te_bridge.

## Commands and keys
Every command answers to its English name and, with `locale = 'de'`, also to the German one in brackets; the
English name always works. Your own names go into `commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.
- `/te_phone_open` (de `/handy`): opens the phone, key `key` in the config.
- Keys only, never translated (players change them in the game settings): `te_phone_answer` (answer a call,
  `call.answerKey`), `te_phone_hangup` (hang up or decline, `call.hangupKey`).
- Server console only: `te_phone_import` (de `handyimport`, below),
  `te_phone_apps` (de `handyapps`, lists the apps other resources registered), and the phone support commands
  `te_phone_number`, `te_phone_pin`, `te_phone_reset` (below).

## Coming from lb-phone
The data of lb-phone can be taken over from the server console (lb-phone itself is only read):
`te_phone_import check` (counts), `te_phone_import run` (takes over what is missing; phones, contacts,
blocked numbers, the last 90 days of calls, chats with messages and reactions, places, alarms, voice memos,
photos; can run again), `te_phone_import undo yes` (removes what the import brought). Stop lb-phone first.
The Life Invader accounts of Birdy are taken over by te_apps (`apps_birdy`).

## Exports
Server: `Notify(target, { app, title, text })`, `HasPhone(src)`, `GetNumber(src | identifier)`,
`SetNumber(src, number)`, `GetSourceFromNumber(number)`, `IsFlightMode(src)`, `RegisterApp(def)`,
`UnregisterApp(id)`, `StartCall`, `EndCall`, `GetCall`, `IsInCall`, `SendMessage`, `GetSignal(src)`,
`LiveList`, `LiveAvailable()` (live streams are possible), `CanUseApp(src, id)` (the player has the app right now: jobs,
switched off); for te_apps: `CompanyCall`, `SetDispatch`, `GetDispatch`, `SetFirmCalls`, `GetFirmCalls`.
Client: `Call(number)`, `Close()`, `IsOpen()`, `CurrentApp()`, `SendApp(id, payload)`,
`SetDisabled(state, reason)`, `IsDisabled()`, `IsInCall()`.

A page registered with `RegisterApp` gets the look of the device in its address: `phone=1`, `theme` (dark/light), `text`
(text size in %) and `radii` (`panel:16px,ctrl:11px,…`, the corners of the phone); after a change of the UI theme it
gets the message `{ action: 'te:theme', theme, radii }`. An app that is always dark can post `{ phoneKit: 'tone', dark: true }`
to its parent, then the home bar stays visible on a light phone.

Events: `te_phone:ready`, `te_phone:callStarted`, `te_phone:callAnswered`, `te_phone:callEnded` (server),
`te_phone:client:appChanged` (client).

## Managing apps and phones
Everything works without the admin panel.

**Apps on/off and job limits:** `appAccess` in `config.lua`, keyed by app id (built-in apps and those of other
resources, `te_phone_apps` lists the latter):

```lua
appAccess = {
    weather = { enabled = false },                     -- nobody sees it
    fleeca  = { jobs = { police = 0, ambulance = 2 } }, -- only these jobs from this grade on
},
```

System apps (phone, messages, settings, store) always stay. The other jobs of a multijob script count too.

**Phone support** (server console; a bare number is a server id, anything else a character id):

| Command (German name) | Does |
|---|---|
| `te_phone_number <id> [number]` (`handynummer`) | gives the phone a new number, a random free one without `[number]`; contacts, chats and calls move along. Refused while the player is on a call |
| `te_phone_pin <id>` (`handycode`) | removes the screen lock code |
| `te_phone_reset <id>` (`handyzuruecksetzen`) | resets the phone settings to the defaults |

The TE Admin Panel does the same through two tables, which other tools may use as well: a row in `te_phone_apps`
(`id`, `enabled`, `jobs` as JSON `{"police":0}`) wins over `appAccess` and is read every 60 seconds; an order in
`te_phone_actions` (`action` = `number` | `pin` | `settings`, `owner` = character id, `value` = new number or empty,
`state` = `pending`) runs within 5 seconds and gets `state` `done` or `failed` with `result`. `te_phone_app_list` is
written by the phone: every app it knows, for such tools to choose from.

## Languages
`locale = 'en'` or `'de'`: server texts in `locales/*.json`, window texts in `web/js/locales.js`.
