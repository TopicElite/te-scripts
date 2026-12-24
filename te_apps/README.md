# te_apps

Apps for **te_phone** and **te_tablet**: Life Invader (posts, pages, ads), Instapic, YellowPages, Marketplace,
Spark, DarkChat, Trendy (short videos), Mail, Notes, Photos (gallery), Garage, "Dienste" (company directory with messages and
calls) and Fleeca (bank account). Each app is a page in `web/apps/<id>/` that runs as a frame inside the phone and the tablet; the
server answers its requests. Works with ESX, QBCore and Qbox through **te_bridge**.

## Requirements
- `te_bridge`, `oxmysql`, and at least one of `te_phone` / `te_tablet` (the apps register themselves there)
- optional: `te_hud` (ads as HUD announcement), `te_garage` and `te_mechanic` (garage names, vehicles at a
  workshop, mileage), a job resource for the company directory (setting `Services.resource`)

## Setup
1. `ensure te_apps` after `te_bridge`, `oxmysql` and `te_phone`. The tables `te_apps_*` are created on start.
2. Change settings in a `config.lua` next to `config.default.lua` (only the keys you change), at least the
   mail domain `Mail.domain`, and the language `Locale` (`en` or `de`, texts in `locales/`).
3. The server answers an app only for players who have it: te_phone and te_tablet decide with their app settings (jobs,
   switched off).
4. Pictures come from `PhotoHosts` or the player's own gallery: everybody who sees a picture contacts its host.
5. Moderators of an app need the ACE `te_apps.moderate.<app>` (`lifeinvader`, `instapic`, `pages`, `market`).

## Look
Accent, font and currency follow the UI theme of te_bridge. The corners come from the device: round in te_phone whatever
the theme says, in te_tablet the same as its own apps. Light or dark is the setting of the device.

## Fleeca (bank)
The bank app uses te_bridge only (areas `banking` and `billing`, see the te_bridge API documentation): the
balance is the framework's bank money, transfers go to an account number (Renewed-Banking, qb-banking: the
citizen id) or to a server id written as `#12`, the receiver must be online. The
confirmation names the receiver only when they stand nearby (`Bank.selectDistance`). Parts the chosen banking script
cannot do (PIN, history, invoices) are hidden. On the tablet Fleeca replaces the built-in bank app.

## Taking over accounts of the old phone
Life Invader can take over the Birdy accounts of lb-phone (`phone_twitter_*`). Only from the server console:
`apps_birdy check` (counts), `apps_birdy import` (takes over what is missing, can run again),
`apps_birdy undo` (removes the imported accounts that have no confirmed mail). lb-phone stays unchanged.
With `Locale = 'de'` the command also answers to `birdyimport`; the English name always works. Your own names go into `Commands` of the config, keyed by the English name (per language `{ de = '…' }`, `false` turns a command off, `_english = false` drops the English names); see Command names in the te_bridge documentation.

Trendy takes over the lb-phone tables `phone_tiktok_*` (accounts, videos, follows, likes, saves, views,
comments) by itself, once: on start, when those tables exist and `te_apps_trendy_accounts` is still empty.
Turn it off with `Trendy = { import = false }` in `config.lua`. Accounts keep their passwords; lb-phone stays
unchanged.

## Mail from outside the game
te_apps runs no HTTP server of its own: another program reaches it through two signed routes of te_bridge.
Set `Mail.api.enabled = true` and list the allowed sender names in `Mail.api.senders`. The caller signs like the
panel (scheme `TE1` with the te_bridge key of the server, its address in `te_bridge_allowed_ips`) and calls
`GET <bridge URL>/v1/apps/mail/address?address=…` (does the address exist, who owns it) and
`GET <bridge URL>/v1/apps/mail/send?sender=…&to=…&subject=…&message=…&key=…` (`key` = optional idempotency key, kept
2 days; a repeat answers `{ ok = true, duplicate = true }`). Both answer `403` while `Mail.api.enabled` is off and
`503` while te_apps does not run. Inside the game use the export `SendMail` instead.

## Exports
Server: `SendMail({ to, sender, subject, message })`, `ActiveAccount(src, app)` (the account the apps open
with), `HomeWidgets(src, ids)` (what the home screen of te_tablet shows of `email` and `lifeinvader`), `MapFirms()`, `CompanyInfo(job)`, `MailApiAddress(address)` and `MailApiSend({ sender, to, subject, message, key })`
(the te_bridge mail routes; answer `{ status, body }`).
