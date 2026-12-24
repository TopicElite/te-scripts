import { formatMoney, t } from '../../hooks/useLocale'
import { Foot, Masthead } from '../../components/ui'
import ColorPicker from './ColorPicker'
import PaletteOptions from './PaletteOptions'
import WheelOptions from './WheelOptions'
import ExtraOptions from './ExtraOptions'

function FinishChoice({ finishes, value, onPick }) {
  if (!finishes?.length) return null

  return (
    <section className="mech-section">
      <span className="te-label">{t('catalog.paint_finish')}</span>
      <div className="te-segment mech-opts">
        <button className={!value ? 'is-active' : ''} onClick={() => onPick(null)}>
          {t('catalog.finish_stock')}
        </button>
        {finishes.map((entry) => (
          <button
            key={entry.id}
            className={value === entry.id ? 'is-active' : ''}
            onClick={() => onPick(entry.id)}
          >
            {entry.label}
          </button>
        ))}
      </div>
    </section>
  )
}

function swatch(rgb) {
  return `rgb(${rgb.r}, ${rgb.g}, ${rgb.b})`
}

// Named standard colours for the slots without a factory palette: tyre
// smoke, neon and xenon. An entry with 'index' sends the index to the game
// (xenon has its own colour list), all others send the RGB itself.
function PresetOptions({ presets, value, onPick }) {
  const active = (entry) =>
    entry.index !== undefined
      ? value?.color === entry.index
      : Boolean(value?.rgb)
        && value.rgb.r === entry.rgb.r
        && value.rgb.g === entry.rgb.g
        && value.rgb.b === entry.rgb.b

  return (
    <section className="mech-section">
      <span className="te-label">{t('catalog.standard_colors')}</span>
      <div className="te-segment mech-opts">
        {presets.map((entry) => (
          <button
            key={entry.index ?? entry.label}
            className={active(entry) ? 'is-active' : ''}
            onClick={() => onPick(entry)}
          >
            {entry.rgb && (
              <span className="mech-swatch" style={{ background: swatch(entry.rgb) }} />
            )}
            <span>{entry.label}</span>
          </button>
        ))}
      </div>
    </section>
  )
}

function ColorOptions({ variants, value, fitted, onChange }) {
  const finish = value?.finish ?? null

  // Every block only stands where GTA accepts it - Config.ColorTargets says
  // what that is. A paint finish on tyre smoke or the factory palette on the
  // xenon light would look as if it did something.
  return (
    <>
      <FinishChoice
        finishes={variants.finishes}
        value={finish}
        onPick={(next) => onChange({ ...value, finish: next ?? undefined })}
      />

      {variants.presets && (
        <PresetOptions
          presets={variants.presets}
          value={value}
          onPick={(entry) =>
            onChange(entry.index !== undefined ? { color: entry.index } : { rgb: entry.rgb })
          }
        />
      )}

      {variants.rgb && (
        <section className="mech-section">
          <span className="te-label">{t('catalog.free_color')}</span>
          <div className="mech-section__body">
            <ColorPicker
              rgb={value?.rgb}
              bright={variants.light === true}
              onChange={(rgb) => onChange({ finish, rgb })}
            />
          </div>
        </section>
      )}

      {variants.groups && (
        <section className="mech-section">
          <span className="te-label">{t('catalog.factory_colors')}</span>
          <PaletteOptions
            groups={variants.groups}
            finish={finish}
            value={value}
            fitted={fitted}
            onSelect={(index) => onChange({ finish, color: index })}
          />
        </section>
      )}
    </>
  )
}

function ChameleonOptions({ variants, value, fitted, onChange }) {
  const paints = variants.paints ?? []

  return (
    <>
      {fitted && <p className="mech-section__note">{t('catalog.chameleon_fitted')}</p>}

      <div className="mech-section">
        <div className="te-segment mech-opts">
          {paints.map((paint) => (
            <button
              key={paint.index}
              className={value?.color === paint.index ? 'is-active' : ''}
              onClick={() => onChange({ color: paint.index })}
            >
              <span>{paint.label}</span>
              {fitted?.color === paint.index && (
                <span className="te-meta">{t('catalog.fitted')}</span>
              )}
            </button>
          ))}
        </div>
      </div>

      {variants.groups && (
        <section className="mech-section">
          <span className="te-label">{t('catalog.chameleon_remove')}</span>
          <PaletteOptions
            groups={variants.groups}
            value={value}
            onSelect={(index) => onChange({ color: index })}
          />
        </section>
      )}
    </>
  )
}

function Members({ group, activeId, fittedId, onPick }) {
  if (!group) return null

  return (
    <section className="mech-section">
      <span className="te-label">{group.hint ?? t('catalog.choose_variant')}</span>
      <div className="te-segment mech-opts">
        {group.members.map((member) => (
          <button
            key={member.id}
            className={member.id === activeId ? 'is-active' : ''}
            aria-disabled={member.installed || undefined}
            onClick={() => !member.installed && onPick(member)}
          >
            <span>{member.label}</span>
            <span className="te-meta">
              {member.id === fittedId || member.installed
                ? t('catalog.fitted')
                : formatMoney(member.price)}
            </span>
          </button>
        ))}
      </div>
    </section>
  )
}

export default function VariantPanel({
  service, variants, value, fitted, group, fittedMemberId, picked,
  onChange, onPickMember, onRemove, onBack, onClose,
}) {
  return (
    <>
      <Masthead
        title={group ? group.label : service.label}
        sub={<span className="te-num">{formatMoney(service.price)}</span>}
        onBack={onBack}
        onClose={onClose}
      />

      <div className="mech-scroll">
            <Members
              group={group}
              activeId={service.id}
              fittedId={fittedMemberId}
              onPick={onPickMember}
            />

            {variants?.kind === 'color' && (
              <ColorOptions
                variants={variants}
                value={value}
                fitted={fitted}
                onChange={onChange}
              />
            )}
            {variants?.kind === 'chameleon' && (
              <ChameleonOptions
                variants={variants}
                value={value}
                fitted={fitted}
                onChange={onChange}
              />
            )}
            {variants?.kind === 'toggles' && (
              <ExtraOptions
                variants={variants}
                value={value}
                fitted={fitted}
                onChange={onChange}
              />
            )}
            {variants?.kind === 'wheels' && (
              <WheelOptions
                variants={variants}
                value={value}
                fitted={fitted}
                onChange={onChange}
              />
            )}
      </div>

      <Foot note={picked ? null : t('catalog.pick_hint')}>
        <div className="mech-foot__actions">
          {picked && (
            <button className="te-btn te-btn--danger te-btn--sm" onClick={onRemove}>
              <span>{t('catalog.remove')}</span>
            </button>
          )}
          <button className="te-btn te-btn--primary te-btn--sm" onClick={onBack}>
            <span>{t('app.confirm')}</span>
          </button>
        </div>
      </Foot>
    </>
  )
}
