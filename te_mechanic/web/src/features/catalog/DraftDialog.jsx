import { useEffect, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Icon } from '../../components/Icon'
import { Empty, Modal } from '../../components/ui'

/**
 * Saved drafts.
 *
 * A modal above the catalog: it is an intermediate step in the same
 * decision, not a place of its own. The code stands on the right in the
 * number column - that is what you look for when someone passed a draft on.
 */
export default function DraftDialog({ selected, values, onApply, onClose }) {
  const [drafts, setDrafts] = useState([])
  const [code, setCode] = useState('')
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  // The name when saving and the draft being renamed. Left empty, it is
  // named "Draft N" as before.
  const [name, setName] = useState('')
  const [renaming, setRenaming] = useState(null)
  const [newName, setNewName] = useState('')

  useEscape(() => onClose())

  async function reload() {
    const response = await fetchNui('drafts')
    setDrafts(response.ok ? response.drafts : [])
  }

  useEffect(() => {
    reload()
  }, [])

  async function save() {
    if (selected.length === 0) return

    setBusy(true)
    setError(null)

    const response = await fetchNui('saveDraft', {
      label: name.trim() || t('catalog.draft_name_default', { n: drafts.length + 1 }),
      services: selected,
      values,
    })

    setBusy(false)

    // Evaluate the answer instead of blindly reloading: otherwise a failed save
    // looks exactly like a successful one - the list simply stays as it was.
    if (!response?.ok) return setError(response?.reason ?? 'app.error')

    setName('')
    reload()
  }

  function startRename(event, draft) {
    event.stopPropagation()
    setError(null)
    setRenaming(draft.id)
    setNewName(draft.label)
  }

  async function rename() {
    const label = newName.trim()
    if (!label) return setRenaming(null)

    setBusy(true)
    const response = await fetchNui('renameDraft', { id: renaming, label })
    setBusy(false)

    if (!response?.ok) return setError(response?.reason ?? 'app.error')

    setRenaming(null)
    reload()
  }

  async function loadCode() {
    if (code.length !== 8) return

    setBusy(true)
    const response = await fetchNui('loadDraftCode', { code })
    setBusy(false)

    if (!response?.ok) return setError(response?.reason ?? 'catalog.draft_unknown')

    onApply(response.services, response.values)
    onClose()
  }

  function apply(draft) {
    onApply(draft.services, draft.values)
    onClose()
  }

  return (
    <Modal
      title={t('catalog.drafts')}
      desc={error ? t(error) : t('catalog.draft_count', { n: drafts.length })}
      onClose={onClose}
      actions={
        <>
          <button className="te-btn te-btn--ghost te-btn--sm" onClick={onClose}>
            <span>{t('app.cancel')}</span>
          </button>
          <button
            className="te-btn te-btn--primary te-btn--sm"
            disabled={busy || selected.length === 0}
            onClick={save}
          >
            <span>{t('catalog.save_draft')}</span>
          </button>
        </>
      }
    >
      {selected.length > 0 && (
        <div className="mech-draft__name">
          <span className="te-label">{t('catalog.draft_name')}</span>
          <label className="te-field">
            <input
              maxLength={64}
              placeholder={t('catalog.draft_name_default', { n: drafts.length + 1 })}
              value={name}
              onChange={(event) => setName(event.target.value)}
              onKeyDown={(event) => {
                if (event.key === 'Enter') save()
                if (event.key === 'Escape' && name) {
                  event.stopPropagation()
                  setName('')
                }
              }}
            />
          </label>
        </div>
      )}

      {drafts.length === 0 && <Empty icon="case" title={t('catalog.no_drafts')} />}

      {drafts.length > 0 && (
        <div className="te-list mech-handover">
          {drafts.map((draft) => (
            <div
              key={draft.id}
              className="te-item"
              role="button"
              tabIndex={0}
              onClick={() => apply(draft)}
              onKeyDown={(event) => event.key === 'Enter' && apply(draft)}
            >
              <Icon name="case" className="te-item__icon" />
              <div className="te-item__main">
                {renaming === draft.id ? (
                  <label className="te-field" onClick={(event) => event.stopPropagation()}>
                    <input
                      autoFocus
                      maxLength={64}
                      value={newName}
                      onChange={(event) => setNewName(event.target.value)}
                      onKeyDown={(event) => {
                        event.stopPropagation()
                        if (event.key === 'Enter') rename()
                        if (event.key === 'Escape') setRenaming(null)
                      }}
                    />
                  </label>
                ) : (
                  <div className="te-item__title">{draft.label}</div>
                )}
                <div className="te-item__sub">
                  <span className="te-item__sub-text">
                    {t('catalog.variant_count', { n: draft.services?.length ?? 0 })}
                  </span>
                </div>
              </div>
              <span className="te-plate">{draft.code}</span>
              {renaming === draft.id ? (
                <button
                  className="te-btn te-btn--ghost te-btn--sm"
                  title={t('catalog.rename_draft')}
                  disabled={busy}
                  onClick={(event) => { event.stopPropagation(); rename() }}
                >
                  <Icon name="check" />
                </button>
              ) : (
                <button
                  className="te-btn te-btn--ghost te-btn--sm"
                  title={t('catalog.rename_draft')}
                  onClick={(event) => startRename(event, draft)}
                >
                  <Icon name="edit" />
                </button>
              )}
            </div>
          ))}
        </div>
      )}

      <div className="mech-draft__code">
        <span className="te-label">{t('catalog.share_code')}</span>
        <div className="mech-form__row">
          <label className="te-field te-field--num">
            <input
              placeholder={t('catalog.paste_code')}
              maxLength={8}
              value={code}
              onChange={(event) => setCode(event.target.value.toUpperCase())}
              onKeyDown={(event) => {
                if (event.key === 'Enter') loadCode()
                if (event.key === 'Escape' && code) {
                  event.stopPropagation()
                  setCode('')
                }
              }}
            />
          </label>
          <button
            className="te-btn te-btn--secondary"
            disabled={busy || code.length !== 8}
            onClick={loadCode}
          >
            <span>{t('catalog.load_draft')}</span>
          </button>
        </div>
      </div>
    </Modal>
  )
}
