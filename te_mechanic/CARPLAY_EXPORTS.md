# te_mechanic – exports for a car-play UI

With these exports a car-play UI can take over from the vehicle menu on **X**:
the driver controls underglow (neon), xenon and antilag from the car-play UI,
which calls the exports below. All exports are **client-side**. They are
defined at the end of `client/vehicle/carmenu.lua`.

```lua
local mech = exports.te_mechanic
```

## Ground rules

- **Always call them from a thread.** The exports that change something wait
  for the server's answer. An NUI callback and `CreateThread` both count as
  threads.
- Only the **driver** can change anything, and only on the vehicle they are
  sitting in. Reading (`GetVehicleTuning`) also works for passengers.
- The server checks every change again. The car-play UI therefore cannot
  enable anything that is not installed.
- **Every driver may switch things on and off.** Neon, xenon and antilag can be
  switched on and off freely (`Config.Tuning.customerMayDisable = true`). If
  this option is set to `false` in the config, only illegal tuners on duty may
  switch them off. Customers then get `locked`. Whether the player may
  currently switch things off is in `mayDisable`.
- Every function that changes something returns `ok, reason`. `reason` is
  empty when `ok == true`, otherwise one of these values:

| reason | Meaning |
|---|---|
| `not_in_vehicle` | The player is not in a vehicle |
| `driver_only` | The player is not in the driver's seat |
| `not_installed` | The part is not installed on this vehicle |
| `locked` | Switching off is not allowed (only with `customerMayDisable = false`); deselecting all tubes counts as switching off |
| `needs_controlunit` | Pops & bangs (internally `antilag`) need a control unit |
| `needs_rgb` | Colour, tube selection, saved colours and patterns require RGB control |
| `neon_off` | Patterns only work while the neon is on |
| `invalid` | Invalid value (slot, colour, pattern) |
| `rejected` | The server rejected the change |

## Reading

### `GetVehicleTuning()` → `table | nil`

Returns the state of the vehicle the player is sitting in. If they are not in
a vehicle, it returns `nil`.

```lua
{
  plate = 'ABC 123',
  isDriver = true,
  mayDisable = true,           -- may switch off neon/xenon/antilag
  neon = {
    installed = true,
    rgb = true,          -- RGB control installed; false = fixed colour, on/off only
    enabled = true,
    color = { r = 120, g = 255, b = 86 },
    zones = { left = true, right = true, front = false, rear = false },
    activeSlot = 1,
    savedColors = {            -- saved colours, slots '1'..'4'
      ['1'] = { label = 'Leaf green', color = { r = 120, g = 255, b = 86 } },
      -- ...
    },
    animations = {             -- fixed patterns from the config
      { id = 'blink', label = 'Blink' },
      -- ...
    },
    patterns = {               -- custom patterns, slots '5'..'8'
      ['5'] = { label = 'Pattern 5', steps = { ... } },
    },
    patternSettings = {        -- limits for a pattern editor
      slots = { '5', '6', '7', '8' },
      maxSteps = 24,
      durationMs = { min = 50, max = 5000, default = 400 },
      pauseMs = { min = 0, max = 5000, default = 0 },
    },
    running = 'blink',         -- running pattern or nil
  },
  xenon = {
    installed = true,
    enabled = true,
    color = 2,                 -- 255 = factory colour, 0-12 = game colours
    colors = {                 -- available choices, factory colour first
      { index = 255, label = 'Default', rgb = { r = 214, g = 226, b = 255 } },
      { index = 0,   label = 'White',   rgb = { r = 245, g = 247, b = 255 } },
      -- ...
    },
  },
  antilag = {
    installed = true,
    enabled = false,
    needsControlUnit = false,  -- true: cannot be switched on
  },
}
```

### Event `te_mechanic:tuningChanged`

When the state of the vehicle the player is sitting in changes, this event
fires with the same content as `GetVehicleTuning()`. This includes changes
made elsewhere (keys U/K, workshop, admin). The car-play UI therefore does not
need to poll.

```lua
AddEventHandler('te_mechanic:tuningChanged', function(state)
    SendNUIMessage({ action = 'tuning', state = state })
end)
```

## Underglow

### `SetNeon(fields)` → `ok, reason`

All fields are optional. Anything left out stays as it is.

```lua
mech:SetNeon({ enabled = true })
mech:SetNeon({ color = { r = 255, g = 0, b = 128 } })   -- brightness is always raised to full
mech:SetNeon({ zones = { front = false } })             -- only the tubes named change
```

### `UseNeonColor(slot)` → `ok, reason`

Applies a saved colour (`'1'`–`'4'` or `1`–`4`) to the neon.

### `SaveNeonColor(slot, color?, label?)` → `ok, reason`

Saves a colour to a slot. Without `color`, the colour currently shown is
saved. `label` may be at most 24 characters long.

### `PlayNeonAnimation(id)` → `ok, reason`

Plays a pattern. `id` is an ID from `neon.animations` or `'custom:5'` for a
custom pattern. Calling it again with the same ID, or with `nil`, stops the
pattern. Patterns only run on the player's own client (other players see the
base colour) and only while the neon is on. They stop when the player leaves
the vehicle.

### `StopNeonAnimation()` → `true`

### `SaveNeonPattern(slot, pattern)` → `ok, reason`

Saves a custom pattern to a slot from `patternSettings.slots`. With
`pattern = nil` the slot is cleared.

```lua
mech:SaveNeonPattern('5', {
    label = 'Police',                                     -- at most 24 characters
    steps = {
        { color = { r = 255, g = 0, b = 0 }, zones = { left = true, front = true },
          durationMs = 300, pauseMs = 0 },
        { color = { r = 0, g = 0, b = 255 }, zones = { right = true, rear = true },
          durationMs = 300, pauseMs = 100 },
    },
})
```

Values outside `patternSettings` are clamped to the limits. Steps beyond
`maxSteps` are dropped.

### `PreviewNeonPattern(pattern)` → `ok, reason`

Plays a pattern without saving it. This is meant for a pattern editor. The
format is the same as for `SaveNeonPattern`. Stop it with
`StopNeonAnimation()`.

## Xenon

### `SetXenon(fields)` → `ok, reason`

```lua
mech:SetXenon({ enabled = true })
mech:SetXenon({ color = 3 })      -- only values from xenon.colors
```

## Antilag

### `SetAntilag(on)` → `ok, reason`

```lua
mech:SetAntilag(true)
```

## What stays as it is

- The keys **U** (neon on/off) and **K** (antilag on/off) remain, as do
  **G** (engine) and the arrow keys (indicators).
- The editors for suspension (stancer), exhaust, purge and backfires are
  **not** part of this interface. They are workshop jobs for illegal tuners,
  who open them from outside the vehicle via the eye (ox_target), in their own
  workshop.
