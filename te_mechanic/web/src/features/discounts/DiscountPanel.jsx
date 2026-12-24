import { useCallback, useEffect, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { Icon } from '../../components/Icon'
import Select from '../../components/Select'
import { Empty, Foot } from '../../components/ui'
import { MeshField } from '../../components/Mesh'
import ReceiverPicker from '../estimate/ReceiverPicker'

// Agreed discounts.
//
// One row per contract, because every contract looks different: a faction
// negotiates other rates for its fleet than for its members' private cars,
// and both can apply side by side.

const KINDS = ['job', 'player']
const SCOPES = ['all', 'fleet', 'private']

const EMPTY = {
  kind: 'job',
  target: '',
  targetSource: null,
  targetName: '',
  scope: 'all',
  percent: 10,
  note: '',
}

/**
 * A contract in the list.
 *
 * Kind and scope are CATEGORIES, not states - so they do not belong in a
 * status chip but in the sub line (ch. 05). The rate stands on the right in
 * the number column.
 */
function Row({ entry, busy, onRemove }) {
  const kind = t(`discount.kind_${entry.kind}`)
  const scope = t(`discount.scope_${entry.scope}`)

  return (
    <div className="te-item">
      <Icon name={entry.kind === 'job' ? 'people' : 'person'} className="te-item__icon" />

      <div className="te-item__main">
        <div className="te-item__title">{entry.label ?? entry.note ?? '?'}</div>
        <div className="te-item__sub">
          <span className="te-item__sub-text">
            {[kind, scope, entry.note].filter(Boolean).join(' · ')}
          </span>
        </div>
      </div>

      <span className="te-item__figure">{entry.percent} %</span>

      <button
        className="te-btn te-btn--ghost te-btn--icon te-btn--sm"
        disabled={busy}
        title={t('discount.remove')}
        aria-label={t('discount.remove')}
        onClick={() => onRemove(entry.id)}
      >
        <Icon name="close" />
      </button>
    </div>
  )
}

export default function DiscountPanel() {
  const [entries, setEntries] = useState([])
  const [max, setMax] = useState(50)
  const [draft, setDraft] = useState(EMPTY)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)

  // The jobs come from the server. Their internal names ('ambulance') appear
  // nowhere in game - whoever enters a contract only knows the label.
  const [jobs, setJobs] = useState([])
  const [picking, setPicking] = useState(false)

  const load = useCallback(async () => {
    const response = await fetchNui('discounts')

    if (!response.ok) return setError(response.reason ?? 'app.error')

    setEntries(response.discounts ?? [])
    setMax(response.max ?? 50)
    setError(null)
  }, [])

  useEffect(() => { load() }, [load])

  useEffect(() => {
    fetchNui('jobList').then((response) => {
      setJobs(response.ok ? (response.jobs ?? []) : [])
    })
  }, [])

  const save = useCallback(async () => {
    // For a player the SELECTION counts, not the text field: the server
    // resolves the identifier from the server id.
    const chosen = draft.kind === 'player' ? draft.targetSource : draft.target.trim()
    if (!chosen) return setError('discount.no_target')

    setBusy(true)
    const response = await fetchNui('setAgreedDiscount', {
      ...draft,
      target: draft.kind === 'player' ? '' : draft.target.trim(),
      percent: Number(draft.percent) || 0,
    })
    setBusy(false)

    if (!response.ok) return setError(response.reason ?? 'app.error')

    setEntries(response.discounts ?? [])
    setDraft(EMPTY)
    setError(null)
  }, [draft])

  const remove = useCallback(async (id) => {
    setBusy(true)
    const response = await fetchNui('removeAgreedDiscount', { id })
    setBusy(false)

    if (!response.ok) return setError(response.reason ?? 'app.error')
    setEntries(response.discounts ?? [])
  }, [])

  return (
    <>
      {/* Every field sits in a '.te-field', every select in its own
          component: bare <input>/<select> bring the browser's border, height
          and focus ring, and those belong to no design system. */}
      {/* The input block is the head of this section and the only generous
          area in it - so it carries the mesh (ch. 04). The contract list
          below has none: dense list. Density as in the service book and the
          diagnosis, because it is the same width (the tablet at 60rem) -
          wider than the guide values of the preview, so a smaller density
          for the same node count. */}
      <MeshField className="te-mesh-field" density={2.0}>
      <div className="mech-form">
        <span className="te-label">{t('discount.new')}</span>

        <div className="mech-form__row">
          <div className="mech-form__cell mech-form__cell--kind">
            <Select
              value={draft.kind}
              options={KINDS.map((kind) => ({ value: kind, label: t(`discount.kind_${kind}`) }))}
              label={t('discount.new')}
              onChange={(kind) => setDraft({ ...draft, kind })}
            />
          </div>

          {draft.kind === 'job' ? (
            <div className="mech-form__cell mech-form__cell--kind">
              <Select
                value={draft.target}
                options={[
                  { value: '', label: t('discount.target_job') },
                  ...jobs.map((job) => ({ value: job.name, label: job.label })),
                ]}
                label={t('discount.target_job')}
                onChange={(target) => setDraft({ ...draft, target })}
              />
            </div>
          ) : (
            <button
              className="te-btn te-btn--ghost"
              disabled={busy}
              onClick={() => setPicking(true)}
            >
              <span>{draft.targetName || t('discount.target_player')}</span>
            </button>
          )}

          <div className="mech-form__cell mech-form__cell--scope">
            <Select
              value={draft.scope}
              options={SCOPES.map((scope) => ({ value: scope, label: t(`discount.scope_${scope}`) }))}
              onChange={(scope) => setDraft({ ...draft, scope })}
            />
          </div>

          <label className="te-field te-field--num mech-form__cell--percent">
            <input
              type="number"
              min={0}
              max={max}
              value={draft.percent}
              aria-label="%"
              onChange={(e) => setDraft({ ...draft, percent: e.target.value })}
            />
            <span className="te-dim">%</span>
          </label>
        </div>

        <div className="mech-form__row">
          <label className="te-field">
            <input
              placeholder={t('discount.note')}
              value={draft.note}
              onChange={(e) => setDraft({ ...draft, note: e.target.value })}
            />
          </label>

          <button className="te-btn te-btn--primary" disabled={busy} onClick={save}>
            <span>{t('discount.save')}</span>
          </button>
        </div>
      </div>
      </MeshField>{/* /te-mesh-field */}

      <div className="te-rail" />

      <div className="te-list mech-list">
        {entries.length === 0 && <Empty icon="receipt" title={t('discount.none')} />}
        {entries.map((entry) => (
          <Row key={entry.id} entry={entry} busy={busy} onRemove={remove} />
        ))}
      </div>

      <Foot note={error ? t(error) : t('discount.hint', { max })} bad={!!error} />

      {picking && (
        <ReceiverPicker
          busy={busy}
          onPick={(source, name) => {
            setDraft((current) => ({
              ...current,
              targetSource: source,
              targetName: name,
            }))
            setPicking(false)
          }}
          onCancel={() => setPicking(false)}
        />
      )}
    </>
  )
}
