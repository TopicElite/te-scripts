import { useEffect, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Gauge, Switch } from '../../components/ui'
import ColorPicker from '../catalog/ColorPicker'
import NeonPatternEditor from './NeonPatternEditor'
import {
  EngineIcon, HazardIcon, ArrowLeftIcon, ArrowRightIcon,
  DoorIcon, WindowIcon, SeatIcon, HoodIcon, TrunkIcon, TuningIcon,
} from './VehicleIcons'

// The vehicle controls at the wheel.
//
// A bar at the bottom edge, not a column: you operate your car while looking
// at it. A side column takes half the screen and covers exactly what it is
// about.
//
// Only what this vehicle has is shown - a motorcycle gets no door row, a car
// without nitrous no nitrous block.

// Same order as in the pattern editor.
const ZONES = [
  { id: 'front', key: 'zone_front' },
  { id: 'rear', key: 'zone_rear' },
  { id: 'left', key: 'zone_left' },
  { id: 'right', key: 'zone_right' },
]

// Short enough for a tile. The full name is in the tooltip.
const SHORT = { 0: 'FL', 1: 'FR', 2: 'RL', 3: 'RR' }

/**
 * A switch of the bar.
 *
 * A component of its own and no system class: the system knows buttons with
 * text and buttons with an icon, but no switch with both that holds a state -
 * a bar of twenty of them only exists here. It is built from the same tokens
 * as .te-btn, so it stands next to one without standing out; the on state
 * takes the register of the active tab.
 */
function Tile({ icon, label, active, disabled, wide, onClick, title, hint }) {
  return (
    <button
      type="button"
      className={`mech-ctl ${active ? 'is-active' : ''} ${wide ? 'mech-ctl--wide' : ''}`}
      disabled={disabled}
      title={title}
      onClick={onClick}
    >
      {hint && <kbd className="te-key mech-ctl__key">{hint}</kbd>}
      <span className="mech-ctl__icon">{icon}</span>
      <span className="mech-ctl__label">{label}</span>
    </button>
  )
}

function Group({ children }) {
  return <div className="mech-vbar__group">{children}</div>
}

function rgbCss(color) {
  const c = color ?? { r: 255, g: 255, b: 255 }
  return `rgb(${c.r}, ${c.g}, ${c.b})`
}

/**
 * The colours of the xenon light as swatches: the factory colour and the
 * game's thirteen. No free RGB - GTA only knows this list for headlights.
 *
 * The selected colour is marked neutrally (bright ring), not green: selection
 * is not a status. The name stands below, because "Electric blue" and "Blue"
 * can hardly be told apart as a surface.
 */
function XenonColors({ colors, value, disabled, onPick }) {
  const picked = colors.find((entry) => entry.index === value)

  return (
    <div className="mech-xenon">
      <div className="mech-xenon__swatches" role="radiogroup" aria-label={t('vehicle.xenon_color')}>
        {colors.map((entry) => (
          <button
            key={entry.index}
            type="button"
            role="radio"
            aria-checked={entry.index === value}
            aria-label={entry.label}
            title={entry.label}
            disabled={disabled}
            className={`mech-xenon__swatch ${entry.index === value ? 'is-picked' : ''}`}
            style={{ background: rgbCss(entry.rgb) }}
            onClick={() => onPick(entry.index)}
          />
        ))}
      </div>
      <span className="te-meta">
        {disabled ? t('vehicle.xenon_off_hint') : (picked?.label ?? '')}
      </span>
    </div>
  )
}

export default function VehiclePanel({ menu, onClose }) {
  const [drawer, setDrawer] = useState(false)
  const [patterns, setPatterns] = useState(false)
  const [neonNote, setNeonNote] = useState(null)
  // The colour picker holds its colour itself (otherwise the dot jumps while
  // dragging as soon as the server answers). Only when the colour comes from
  // OUTSIDE - a saved colour recalled - does it start over.
  const [pickerRev, setPickerRev] = useState(0)

  // What IS selected right now, even before the server confirmed it: the
  // neon colour, the active colour slot and the colours just saved.
  //
  // All three otherwise only stand in the state Lua sends - and that lags one
  // server call behind. Whoever chose a colour slot and right away clicked
  // "Save colour" therefore saved the OLD slot with the OLD colour: the
  // button looked as if it did nothing, and only the second click hit. The
  // server answer now only confirms - and takes the anticipation back if it
  // refuses.
  const [pickedColor, setPickedColor] = useState(null)
  const [pickedSlot, setPickedSlot] = useState(null)
  // Same principle as 'pickedColor', only for the xenon colour: the click
  // colours RIGHT AWAY, and the state from Lua replaces the anticipation once
  // it has caught up.
  //
  // Without this anticipation the picker still showed the old colour until
  // Lua answered. The first click looked as if it had not arrived, and people
  // clicked a second time.
  const [pickedXenon, setPickedXenon] = useState(null)
  const [savedColors, setSavedColors] = useState({})

  useEscape(() => {
    // ESC first takes back the pattern editor, then the panel. A running
    // preview stops with it - it belonged to the editor.
    if (patterns) return closePatterns()
    onClose()
  })

  const tuning = menu.tuning ?? {}
  const neon = tuning.rgb_state ?? {}
  const xenon = tuning.xenon_state ?? {}
  const profiles = tuning.rgb_profiles ?? { active: 1, profiles: {} }
  const xenonColors = menu.xenonColors ?? []

  // Light, antilag and the editors are only switched by whoever drives - the
  // server checks the same. A passenger sees the state but no switches that
  // silently do nothing when pressed.
  const isDriver = menu.isDriver !== false

  // The fixed patterns from the config and the custom ones that are saved.
  // They only run on this machine; only the custom ones are saved.
  const animations = menu.neonAnimations ?? []
  const customPatterns = Object.entries(tuning.rgb_profiles?.custom_presets ?? {})
    .sort(([a], [b]) => Number(a) - Number(b))
  const runningAnimation = menu.neonAnimation ?? null

  // There is no antilag without a control unit. Comes as a flag from Lua, so
  // the rule stands in ONE place (Config.Tuning.controlUnitRequired).
  const needsControlUnit = menu.controlUnitRequired === true && !tuning.controlunit

  // The editors (suspension, exhaust, purge, backfires) are work for illegal
  // tuners on duty. The switches above belong to every driver.
  const canTune = menu.canTune === true && isDriver
  const editors = canTune ? [
    tuning.stancer && 'stancer',
    tuning.antilag && 'exhaust',
    tuning.antilag && 'burst',
    tuning.nos && 'purge',
  ].filter(Boolean) : []

  // Switching off is not up to the customer: what is fitted AND on
  // stays on (Config.Tuning.customerMayDisable). Switching on still works -
  // so the lock depends on the current state and not on the switch as such.
  // Changing (colour, tubes, pattern) is not affected. A tuner on duty gets
  // 'mayDisable' as true.
  const mayDisable = menu.mayDisable !== false
  const neonFixed = !mayDisable && neon.enabled === true
  const xenonFixed = !mayDisable && xenon.enabled === true
  const antilagFixed = !mayDisable && tuning.antilag_enabled === true

  // ESP counts too: its drift mode sits on a key nobody would otherwise learn
  // about - the drawer names it.
  const drift = tuning.esp && menu.driftKey ? menu.driftKey : null

  // Xenon only counts when it is FITTED ('enabled !== undefined' is always
  // true for every car with any tuning).
  const hasXenon = xenon.installed === true
  const hasNeon = tuning.rgb === true

  const hasTuningBlock = Boolean(
    tuning.antilag || tuning.nos || drift || editors.length > 0,
  )
  const hasTuning = hasNeon || hasXenon || hasTuningBlock

  // No lock: it would swallow the next click while the previous one is still
  // on its way - and because every action fetches the state anew, it would
  // look as if everything had to be pressed twice.
  function call(name, data) {
    return fetchNui(name, data ?? {})
  }

  function store(fields) {
    return call('carTuning', { fields })
  }

  // The colour and slot that apply right now: the local anticipation, and
  // otherwise the state from Lua.
  const neonColor = pickedColor ?? neon.color
  const activeSlot = pickedSlot ?? String(profiles.active)

  // As soon as the state has caught up, it applies again: otherwise the panel
  // would never show a change from another source (workshop, admin).
  const sameColor = (a, b) => Boolean(a && b && a.r === b.r && a.g === b.g && a.b === b.b)

  useEffect(() => {
    if (pickedColor && sameColor(pickedColor, neon.color)) setPickedColor(null)
    if (pickedSlot && pickedSlot === String(profiles.active)) setPickedSlot(null)
    if (pickedXenon !== null && pickedXenon === xenon.color) setPickedXenon(null)

    const caughtUp = Object.keys(savedColors).filter((slot) =>
      sameColor(savedColors[slot], profiles.profiles?.[slot]?.color))

    if (caughtUp.length > 0) {
      setSavedColors((current) => {
        const next = { ...current }
        caughtUp.forEach((slot) => delete next[slot])
        return next
      })
    }
  })

  function storeNeon(fields) {
    setNeonNote(null)
    if (fields.color) setPickedColor(fields.color)

    // The colour just chosen as the base, not the one from the state:
    // otherwise a click on a tube takes back the colour just dragged.
    return store({ rgb_state: { ...neon, color: neonColor, ...fields } })
  }

  /** Put the current colour on the selected slot. One click is enough. */
  async function rememberColor() {
    const slot = activeSlot
    const color = neonColor

    setNeonNote(null)
    setSavedColors((current) => ({ ...current, [slot]: color }))

    const response = await store({
      rgb_profiles: {
        ...profiles,
        active: Number(slot),
        profiles: {
          ...profiles.profiles,
          [slot]: { ...profiles.profiles?.[slot], color },
        },
      },
    })

    if (response?.ok) return

    // Refused (not at the wheel, lighting removed): the anticipation has no
    // business here, otherwise the slot shows a colour that stands nowhere.
    setSavedColors((current) => {
      const next = { ...current }
      delete next[slot]
      return next
    })
    setNeonNote(t('vehicle.neon_save_failed'))
  }

  async function playAnimation(id) {
    setNeonNote(null)
    const response = await call('carNeonAnimation', { id })
    if (!response?.ok && response?.reason) setNeonNote(t(response.reason))
  }

  function closePatterns() {
    if (runningAnimation === 'preview') call('carNeonAnimation', {})
    setPatterns(false)
  }

  const doors = menu.doors ?? []
  const windows = menu.windows ?? []
  const seats = menu.seats ?? []

  return (
    <div className="mech-vehicle">

      {/* The drawer lies ABOVE the bar, not next to it: it comes out when
          needed and frees the screen afterwards. */}
      {drawer && hasTuning && (
        <div className="mech-vdrawer">
          {patterns && hasNeon && isDriver ? (
            <NeonPatternEditor
              menu={menu}
              neon={neon}
              profiles={profiles}
              store={store}
              call={call}
              onBack={closePatterns}
            />
          ) : (
            <>
              {/* Passenger: name the reason instead of showing switches the
                  server rejects. */}
              {!isDriver && (hasNeon || hasXenon || tuning.antilag) && (
                <div className="mech-vdrawer__block">
                  <span className="te-label">{t('vehicle.lighting')}</span>
                  <span className="te-meta mech-vdrawer__hint">{t('vehicle.driver_only')}</span>
                </div>
              )}

              {hasNeon && isDriver && (
                <div className="mech-vdrawer__block">
                  <div className="mech-vdrawer__head">
                    <span className="te-label">{t('vehicle.neon')}</span>
                    {/* The key stands next to the switch it flips - otherwise
                        nobody learns that it exists. If the switch is fixed,
                        it flips nothing any more and is therefore left out;
                        the hint below says why. */}
                    <span className="mech-vdrawer__row">
                      <Switch
                        label={t('vehicle.neon_toggle')}
                        checked={neon.enabled === true}
                        disabled={neonFixed}
                        title={neonFixed ? t('vehicle.neon_fixed_hint') : undefined}
                        onChange={(on) => storeNeon({ enabled: on })}
                      />
                      {menu.neonKey && !neonFixed && (
                        <kbd className="te-key">{menu.neonKey}</kbd>
                      )}
                    </span>
                  </div>

                  <div className="te-segment mech-opts" aria-label={t('vehicle.neon_zones')}>
                    {ZONES.map((zone) => (
                      <button
                        key={zone.id}
                        type="button"
                        aria-pressed={neon.zones?.[zone.id] === true}
                        className={neon.zones?.[zone.id] ? 'is-active' : ''}
                        onClick={() => storeNeon({
                          zones: { ...neon.zones, [zone.id]: !neon.zones?.[zone.id] },
                        })}
                      >
                        <span>{t(`vehicle.${zone.key}`)}</span>
                      </button>
                    ))}
                  </div>

                  <ColorPicker
                    bright
                    key={pickerRev}
                    rgb={neonColor}
                    onChange={(color) => storeNeon({ color })}
                  />

                  {/* Saved colours: one click recalls them, 'Save colour' puts
                      the current one on the selected slot. */}
                  <div className="mech-vdrawer__row">
                    <div className="te-segment mech-opts" aria-label={t('vehicle.neon_profiles')}>
                      {Object.entries(profiles.profiles ?? {}).map(([key, entry]) => {
                        // The colour just saved counts, not the one from the
                        // state: otherwise the field only changes colour with
                        // the next state and the click looks ineffective.
                        const color = savedColors[key] ?? entry.color

                        return (
                          <button
                            key={key}
                            type="button"
                            className={activeSlot === key ? 'is-active' : ''}
                            onClick={() => {
                              setPickedSlot(key)
                              setPickedColor(color)
                              store({
                                rgb_profiles: { ...profiles, active: Number(key) },
                                rgb_state: { ...neon, color },
                              }).then(() => setPickerRev((rev) => rev + 1))
                            }}
                          >
                            <span className="mech-swatch" style={{ background: rgbCss(color) }} />
                            <span>{entry.label}</span>
                          </button>
                        )
                      })}
                    </div>
                    <button
                      type="button"
                      className="te-btn te-btn--secondary te-btn--sm"
                      title={t('vehicle.neon_save_hint')}
                      onClick={rememberColor}
                    >
                      <span>{t('vehicle.neon_save')}</span>
                    </button>
                  </div>

                  {/* The patterns do not go through 'store': they only run
                      here and are not saved. A second click on the same
                      pattern switches it off again. With neon switched off
                      they do not run - the switch applies. */}
                  <span className="te-label mech-vdrawer__sub">{t('vehicle.neon_patterns')}</span>
                  <div className="mech-vdrawer__row">
                    {(animations.length > 0 || customPatterns.length > 0) && (
                      <div className="te-segment mech-opts">
                        {animations.map((entry) => (
                          <button
                            key={entry.id}
                            type="button"
                            disabled={neon.enabled !== true}
                            className={runningAnimation === entry.id ? 'is-active' : ''}
                            onClick={() => playAnimation(entry.id)}
                          >
                            <span>{entry.label}</span>
                          </button>
                        ))}
                        {customPatterns.map(([slot, entry]) => (
                          <button
                            key={slot}
                            type="button"
                            disabled={neon.enabled !== true}
                            className={runningAnimation === `custom:${slot}` ? 'is-active' : ''}
                            onClick={() => playAnimation(`custom:${slot}`)}
                          >
                            <span>{entry.label}</span>
                          </button>
                        ))}
                      </div>
                    )}
                    <button
                      type="button"
                      className="te-btn te-btn--secondary te-btn--sm"
                      onClick={() => { setNeonNote(null); setPatterns(true) }}
                    >
                      <span>{t('vehicle.patterns_edit')}</span>
                    </button>
                  </div>

                  {(neonNote || neon.enabled !== true || neonFixed) && (
                    <span className="te-meta mech-vdrawer__hint">
                      {neonNote
                        ?? (neon.enabled !== true
                          ? t('vehicle.neon_off_hint')
                          : t('vehicle.neon_fixed_hint'))}
                    </span>
                  )}
                </div>
              )}

              {hasXenon && isDriver && (
                <div className="mech-vdrawer__block mech-vdrawer__block--fixed">
                  <div className="mech-vdrawer__head">
                    <span className="te-label">{t('vehicle.xenon')}</span>
                    <Switch
                      label={t('vehicle.xenon_toggle')}
                      checked={xenon.enabled === true}
                      disabled={xenonFixed}
                      title={xenonFixed ? t('vehicle.xenon_fixed_hint') : undefined}
                      // The colour selected RIGHT NOW, not the one from Lua.
                      //
                      // Without 'pickedXenon' a click on the switch would have
                      // written back the colour just clicked as long as Lua had
                      // not answered - and the reset further below would never
                      // have applied afterwards: ring on the new colour,
                      // headlights in the old one, until the menu closed. For
                      // neon the same has always been covered ('storeNeon').
                      onChange={(on) => store({
                        xenon_state: { ...xenon, color: pickedXenon ?? xenon.color, enabled: on },
                      })}
                    />
                  </div>

                  {xenonColors.length > 0 && (
                    <XenonColors
                      colors={xenonColors}
                      value={pickedXenon ?? xenon.color ?? 255}
                      disabled={xenon.enabled !== true}
                      onPick={(color) => {
                        setPickedXenon(color)
                        store({ xenon_state: { ...xenon, color } })
                      }}
                    />
                  )}

                  {/* Why the switch is fixed. The colour below stays free -
                      the hint says both in one sentence. */}
                  {xenonFixed && (
                    <span className="te-meta mech-vdrawer__hint">
                      {t('vehicle.xenon_fixed_hint')}
                    </span>
                  )}
                </div>
              )}

              {hasTuningBlock && (
                <div className="mech-vdrawer__block">
                  <span className="te-label">{t('vehicle.tuning')}</span>

                  {/* Real switches instead of segment buttons: a segment
                      chooses between values, it switches nothing on. */}
                  {tuning.antilag && isDriver && (
                    <div className="mech-vdrawer__switches">
                      {/* Without a control unit antilag cannot be switched on -
                          the server checks that too. The switch says why here
                          instead of silently flipping back when pressed. */}
                      <span className="mech-vdrawer__row">
                        <Switch
                          label={t('vehicle.antilag_toggle')}
                          checked={tuning.antilag_enabled === true}
                          disabled={needsControlUnit || antilagFixed}
                          title={needsControlUnit
                            ? t('vehicle.needs_controlunit')
                            : (antilagFixed ? t('vehicle.antilag_fixed_hint') : undefined)}
                          onChange={(on) => store({ antilag_enabled: on })}
                        />
                        {!needsControlUnit && !antilagFixed && menu.antilagKey && (
                          <kbd className="te-key">{menu.antilagKey}</kbd>
                        )}
                      </span>
                    </div>
                  )}

                  {/* Why the switch is fixed - below the switch row and not
                      in it: the row is horizontal, a sentence would wrap it.
                      Same place as the reason for the control unit. */}
                  {tuning.antilag && isDriver && antilagFixed && !needsControlUnit && (
                    <span className="te-meta mech-vdrawer__hint">
                      {t('vehicle.antilag_fixed_hint')}
                    </span>
                  )}

                  {/* The fill level is a VALUE, not a switch - it does not
                      belong between the buttons. And the reason antilag is
                      locked stands below instead of in the button: otherwise
                      the button grows by half a sentence and the row wraps. */}
                  {(tuning.nos || (needsControlUnit && tuning.antilag) || drift) && (
                    <dl className="te-kv mech-vdrawer__facts">
                      {tuning.nos && (
                        <>
                          <dt>{t('vehicle.nos_level')}</dt>
                          <dd className="te-num">{Math.floor(tuning.nos_level ?? 0)} %</dd>
                        </>
                      )}
                      {needsControlUnit && tuning.antilag && (
                        <>
                          <dt>{t('vehicle.antilag_toggle')}</dt>
                          <dd>{t('vehicle.needs_controlunit')}</dd>
                        </>
                      )}
                      {drift && (
                        <>
                          <dt>{t('vehicle.drift_mode')}</dt>
                          <dd><kbd className="te-key">{drift}</kbd></dd>
                        </>
                      )}
                    </dl>
                  )}

                  {/* Entries to the editors. Actions, not a choice - hence
                      buttons and no segment. Secondary: the drawer has no main
                      action, those only come in the editor. */}
                  {editors.length > 0 && (
                    <div className="mech-vdrawer__actions">
                      {editors.map((mode) => (
                        <button
                          key={mode}
                          type="button"
                          className="te-btn te-btn--secondary te-btn--sm"
                          onClick={() => call('tuneEditorOpen', { mode })}
                        >
                          <span>{t(`editor.title_${mode}`)}</span>
                        </button>
                      ))}
                    </div>
                  )}
                </div>
              )}
            </>
          )}
        </div>
      )}

      <div className="mech-vbar__wrap">
        <div className="te-hint mech-vbar__close">
          <kbd className="te-key">ESC</kbd>
          <span>{t('app.close')}</span>
        </div>

        <div className="mech-vbar">
        <Group>
          {/* Not locked, even though only the driver may: a dead button does
              not say why it is dead. The rule stands in Lua, in one place -
              and the key hint says it also works without. */}
          <Tile
            icon={<EngineIcon />}
            label={t('vehicle.engine_toggle')}
            active={menu.engineOn}
            hint={menu.engineKey}
            wide
            onClick={() => call('carEngine')}
          />
        </Group>

        <Group>
          {menu.indicators && (
            <Tile
              icon={<ArrowLeftIcon />}
              label={t('vehicle.left')}
              active={menu.indicators.left}
              onClick={() => call('carIndicator', { side: 'left' })}
            />
          )}

          {/*
            No light button: SetVehicleLights sets a FORCED state that the H
            key cannot override, so the driver could not switch his light off.
            Lights are done with H.
          */}
          {menu.indicators && (
            <div className="mech-vbar__stack">
              <Tile
                icon={<HazardIcon />}
                label={t('vehicle.warn')}
                active={menu.indicators.left && menu.indicators.right}
                onClick={() => call('carIndicator', { side: 'hazard' })}
              />
            </div>
          )}

          {menu.indicators && (
            <Tile
              icon={<ArrowRightIcon />}
              label={t('vehicle.right')}
              active={menu.indicators.right}
              onClick={() => call('carIndicator', { side: 'right' })}
            />
          )}
        </Group>

        {doors.length > 0 && (
          <Group>
            {/* Two fixed rows instead of a grid: on a two-door car the
                windows would otherwise slip next to the doors. */}
            <div className="mech-vbar__rows">
              <div className="mech-vbar__row">
                {doors.map((door) => (
                  <Tile
                    key={`d${door.index}`}
                    icon={<DoorIcon />}
                    label={SHORT[door.index] ?? door.label}
                    title={door.label}
                    active={door.open}
                    onClick={() => call('carDoor', { index: door.index })}
                  />
                ))}
              </div>
              {windows.length > 0 && (
                <div className="mech-vbar__row">
                  {windows.map((window) => (
                    <Tile
                      key={`w${window.index}`}
                      icon={<WindowIcon />}
                      label={SHORT[window.index] ?? window.label}
                      title={window.label}
                      active={window.open}
                      onClick={() => call('carWindow', { index: window.index })}
                    />
                  ))}
                </div>
              )}
            </div>
          </Group>
        )}

        {(menu.hood || menu.trunk) && (
          <Group>
            {/* Short form on the tile, the full name in the tooltip: a word
                like "Bonnet" does not fit into a tile next to eight others in
                every language. */}
            {menu.hood && (
              <Tile
                icon={<HoodIcon />}
                label={t('vehicle.hood_short')}
                title={t('vehicle.hood')}
                active={menu.hood.open}
                onClick={() => call('carDoor', { index: 4 })}
              />
            )}
            {menu.trunk && (
              <Tile
                icon={<TrunkIcon />}
                label={t('vehicle.trunk_short')}
                title={t('vehicle.trunk')}
                active={menu.trunk.open}
                onClick={() => call('carDoor', { index: 5 })}
              />
            )}
          </Group>
        )}

        {seats.length > 1 && (
          <Group>
            <div className="mech-vbar__grid">
              {seats.map((seat) => (
                <Tile
                  key={seat.index}
                  icon={<SeatIcon />}
                  label={String(seat.index + 2)}
                  title={seat.label}
                  active={seat.current}
                  disabled={seat.occupied && !seat.current}
                  onClick={() => call('carSeat', { index: seat.index })}
                />
              ))}
            </div>
          </Group>
        )}

        {hasTuning && (
          <Group>
            <Tile
              icon={<TuningIcon />}
              label={t('vehicle.tuning')}
              active={drawer}
              wide
              onClick={() => setDrawer(!drawer)}
            />
          </Group>
        )}

        {/* The condition colours the bar by severity - exactly what the
            system's condition bar is for. */}
        <div className="mech-vbar__stats">
          <Gauge label={t('vehicle.engine')} percent={menu.condition?.engine ?? 0} />
          <Gauge label={t('vehicle.body')} percent={menu.condition?.body ?? 0} />
          <Gauge label={t('vehicle.fuel')} percent={menu.condition?.fuel ?? 0} />
        </div>
        </div>
      </div>
    </div>
  )
}
