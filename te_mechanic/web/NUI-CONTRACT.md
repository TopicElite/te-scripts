# NUI contract of te_mechanic

This list is the complete contract between the Lua client and the UI in `web/`.
Every entry must keep working when the UI changes - if one goes missing, a
feature goes missing. The UI adapts to the Lua side, not the other way round.

## What Lua sends to the UI (`SendNUIMessage`)

| action | Payload | Source |
|---|---|---|
| `catalog` | `admin`, `catalog`, `fitted`, `groups`, `plate`, `pricing`, `tuning`, `variants`, `vehicleClass`, `workshop` | client/ui/catalog.lua:80 |
| `close` | `isOpen` | client/ui/nui.lua:120 |
| `closeCatalog` | – | client/ui/catalog.lua:156 |
| `dialog` | `dialog`: `kind` (`confirm`/`number`), `title`, `text`, `lines`, `confirm`, `cancel`, `danger`; for `number` also `field` (`label`, `hint`, `default`, `min`, `max`) | client/ui/dialog.lua |
| `diagnosis` | `faults`, `plate`, `services`, `total` | client/work/diagnosis.lua:101 |
| `dynoClose` | – | client/stations/dyno.lua:99 |
| `dynoResult` | – | client/stations/dyno.lua:120 |
| `dynoStart` | – | client/stations/dyno.lua:56 |
| `hud` | `hud` | client/work/hud.lua:41 |
| `hud:progress` | `progress` | client/work/progress.lua:92, client/work/progress.lua:99 |
| `hud:vehicle` | `current` | client/vehicle/condition.lua:71 |
| `inspection` | `plate`, `vin` (may be missing), `inspection` (answer of `te_mechanic:checkInspection`: `none`/`expired`/`valid`, `until_`, `expiresAt`, `days`/`hours`/`minutes`, `remaining`, `expiringSoon`, `suspicious`) | client/police/inspection.lua |
| `notify` | `kind` (`success`/`inform`/`warning`/`error`), `title`, `text` — the text arrives already translated from Lua | client/core/notify.lua |
| `open` | `identifier`, `workshop` (including `atStorage`), `tows`, `carrying` | client/ui/nui.lua |
| `te:theme` | `theme` (TE UI 5 theme of te_bridge, applied by `TEUI.listen()`) | client/ui/nui.lua (`TE.onUiTheme`) |
| `orderUpdated` | `id` — a colleague changed the order; open cards and the board read anew | client/ui/nui.lua |
| `towCall` | `tow`: `mode` (`call`/`move`), `plate`, `fee`, `workshops` (`id`, `label`, `kind`, `onDuty`, `staff`, `distance`), `share` (`name`, `phone`) | client/work/towing.lua |
| `update` | `workshop` (`atStorage`), `tows`, `carrying` (missing = towing nothing, `boardUpdate.js`) — sent while the tablet is open; a tow with `colleague` (name) is accepted by a colleague, only the management gets it and may only end it (`towAbort` with `plate`) | client/ui/nui.lua (`Nui.refresh`) |
| `orbit` | – | client/camera/orbit.lua:181 |
| `tuneEditor` | `editor`: `mode` (`stancer`/`exhaust`/`purge`/`burst`); suspension: `stancer`, `limits`, `unlocked`, `wheels` (`ok`/`stock`/`none`); points: `offsets`, `selected`, `bounds` (`x`/`y`/`z`/`rot`, each `min`/`max`), `maxPoints`; backfires: `burst`, `limits` (`pops`/`delay`/`jitter`/`rpm`) | client/vehicle/editor.lua (`TuneEditor.push`) |
| `tuneEditorClose` | – | client/vehicle/editor.lua:205 |
| `vehicleMenu` | `menu` (among others `canTune`, `driftKey`, `isDriver`, `xenonColors` (`index`/`label`/`rgb`, default 255 first), `neonPatterns` (`slots`, `maxSteps`, `durationMs`/`pauseMs`, each `min`/`max`/`default`), `neonAnimation` also `custom:<slot>` or `preview`; `tuning.rgb_profiles.custom_presets` = custom patterns in te_tuner format; `antilagKey` and `neonKey` = default binding of the two toggle keys, like `engineKey`; `mayDisable` = whether this player may switch OFF installed neon/xenon/antilag (`Config.Tuning.customerMayDisable` or tuner on duty; if the field is missing, treat it as yes)) | client/vehicle/carmenu.lua |
| `vehicleMenuClose` | `tuningOverride` | client/vehicle/carmenu.lua:177 |
| `vehicleMenuUpdate` | – | client/vehicle/carmenu.lua:205 |
| `vehicleOrder` | `identifier`, `order`, `workshop` | client/ui/nui.lua:183 |

## What the UI may call in Lua (`RegisterNUICallback`)

| Callback | Source |
|---|---|
| `acceptOrder` | client/ui/nui.lua |
| `cancelOrder` | client/ui/nui.lua |
| `carDoor` | client/ui/nui.lua |
| `carEngine` | client/ui/nui.lua |
| `carIndicator` | client/ui/nui.lua |
| `carLights` | client/ui/nui.lua |
| `carNeonAnimation` | client/ui/nui.lua (`id` = config ID or `custom:<slot>`, without `id` = stop; driver only; answer `ok`, `running`, on rejection `reason` `vehicle.neon_off_hint`/`vehicle.driver_only`) |
| `carNeonPreview` | client/ui/nui.lua (`slot`, `pattern` = `{ steps }`, played without saving; answer as for `carNeonAnimation`) |
| `carSeat` | client/ui/nui.lua |
| `carTuning` | client/ui/nui.lua (`xenon_state.color` 0–12/255 allowed for the driver; `rgb_profiles.custom_presets` = custom patterns, if the field is missing the saved ones are kept) |
| `carWindow` | client/ui/nui.lua |
| `catalogAdminSubmit` | client/ui/nui.lua |
| `catalogClose` | client/ui/nui.lua |
| `catalogCompare` | client/ui/nui.lua |
| `catalogPreview` | client/ui/nui.lua |
| `catalogQuote` | client/ui/nui.lua (`services`, `rush`; answer `ok`, `total` = what will be charged, `retail` = normal price, `atCost` for staff, `discountKind`, `discount`; server `te_mechanic:catalogQuote` → `Billing.quote`) |
| `catalogSubmit` | client/ui/nui.lua |
| `close` | client/ui/nui.lua |
| `dialogAnswer` | client/ui/dialog.lua — `confirmed`, `value`; ESC and a click outside must answer too, otherwise Lua waits forever |
| `towAccept` | client/ui/nui.lua (`plate`; answer `ok`, `tows`, `carrying`) |
| `towCallClose` | client/ui/nui.lua |
| `towList` | client/ui/nui.lua (answer `ok`, `tows`, `carrying`) |
| `towRelease` | client/ui/nui.lua (answer `ok`, `tows`, `carrying`) |
| `towSubmit` | client/ui/nui.lua (`workshop`) |
| `colleagues` | client/ui/nui.lua |
| `completeOrder` | client/ui/nui.lua (`again` = the order is done and only billed again; te_tablet picks its question by it) |
| `createRepairOrder` | client/ui/nui.lua |
| `diagnosisClose` | client/ui/nui.lua |
| `discounts` | client/ui/nui.lua |
| `drafts` | client/ui/nui.lua |
| `handOverOrder` | client/ui/nui.lua |
| `handOverVehicle` | client/ui/nui.lua |
| `inspectionClose` | client/ui/nui.lua (returns the focus of the inspection window, `Inspect.close`) |
| `listOrders` | client/ui/nui.lua |
| `loadDraftCode` | client/ui/nui.lua |
| `missingParts` | client/ui/nui.lua |
| `myOrders` | client/ui/nui.lua |
| `nearestPlate` | client/ui/nui.lua |
| `openStash` | client/ui/nui.lua |
| `orbitFocus` | client/ui/nui.lua |
| `orbitInterior` | client/ui/nui.lua |
| `orbitTurn` | client/ui/nui.lua |
| `orbitZoom` | client/ui/nui.lua |
| `orderForPlate` | client/ui/nui.lua |
| `releaseOrder` | client/ui/nui.lua |
| `releasePickup` | client/ui/nui.lua |
| `removeAgreedDiscount` | client/ui/nui.lua |
| `saveDraft` | client/ui/nui.lua |
| `sendQuote` | client/ui/nui.lua |
| `serviceBook` | client/ui/nui.lua |
| `setAgreedDiscount` | client/ui/nui.lua |
| `setDiscount` | client/ui/nui.lua |
| `stepAction` | client/ui/nui.lua |
| `theme` (answer: the theme of te_bridge, `TE.uiTheme()`, `{}` before te_bridge 1.2.0) | client/ui/nui.lua |
| `tuneEditorAdd` | client/ui/nui.lua |
| `tuneEditorClose` | client/ui/nui.lua |
| `tuneEditorCopy` | client/ui/nui.lua |
| `tuneEditorField` | client/ui/nui.lua |
| `tuneEditorMirror` | client/ui/nui.lua (adds a mirrored point, x and rotY negated) |
| `tuneEditorMove` | client/ui/nui.lua (relative; the UI uses `tuneEditorSetPoint` instead) |
| `tuneEditorOpen` | client/ui/nui.lua |
| `tuneEditorPreview` | client/ui/nui.lua (optional `burst`: slider values, for "Test") |
| `tuneEditorRemove` | client/ui/nui.lua |
| `tuneEditorSave` | client/ui/nui.lua (optional `burst`; answer `ok`, on rejection `reason`) |
| `tuneEditorSelect` | client/ui/nui.lua |
| `tuneEditorSetPoint` | client/ui/nui.lua (`index`, `axis` x/y/z/rotX/rotY, `value` absolute; no push back. `rotX` is the pitch (lateral axis), `rotY` the sideways turn (vertical axis) - both in degrees; `ptfxRotation` in client/vehicle/effects.lua maps them to the particle angles) |
| `vehicleDoor` | client/ui/nui.lua |
| `vehicleHorn` | client/ui/nui.lua |
| `vehicleMenuClose` | client/ui/nui.lua |
