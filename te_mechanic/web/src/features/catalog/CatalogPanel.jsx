import { useCallback, useEffect, useMemo, useState } from 'react'
import { fetchNui } from '../../hooks/useNui'
import { formatMoney, t } from '../../hooks/useLocale'
import { useEscape } from '../../hooks/useEscape'
import { Empty, Foot, Masthead, Panel, Scene, Tabs } from '../../components/ui'
import { MeshField } from '../../components/Mesh'
import ServiceTile, { isComplex } from './ServiceTile'
import VariantPanel from './VariantPanel'
import DraftDialog from './DraftDialog'
import Stage from './Stage'
import StageControls from './StageControls'
import { buildEntries, selectedMember, fittedMember, isNoChange } from './grouping'

// 'removal' collects every removal, whichever service file it comes from
// (catalogCategory in the config). It comes last: removing is rare, and the
// page only exists when there is something to remove on the vehicle.
const CATEGORY_ORDER = ['cosmetic', 'paint', 'performance', 'maintenance', 'special', 'illegal', 'removal']

// Is the base part of a colour service fitted? Neon has a yes/no column,
// xenon only the state in 'xenon_state' (see shared/tuning.lua).
function baseInstalled(tuning, feature) {
  if (!tuning) return false
  if (feature === 'xenon') return tuning.xenon_state?.installed === true
  return tuning[feature] === true
}

// What a service starts at when it is picked. Anything already on the vehicle
// wins: opening a fitted part should show what is fitted, not jump to the first
// entry in the list.
function defaultValue(variants, fitted) {
  if (!variants) return true
  if (fitted) return fitted

  if (variants.kind === 'color') {
    // Where named standard colours exist, the first of them is the start - a
    // white RGB value would not even be a valid value for xenon.
    const preset = variants.presets?.[0]
    if (preset) return preset.index !== undefined ? { color: preset.index } : { rgb: preset.rgb }

    return variants.rgbOnly ? { rgb: { r: 255, g: 255, b: 255 } } : { color: 0 }
  }
  if (variants.kind === 'chameleon') {
    return { color: variants.paints?.[0]?.index ?? 0 }
  }
  if (variants.kind === 'wheels') {
    const group = variants.groups?.[0]
    return group ? { index: 0, wheelType: group.wheelType } : true
  }
  return { index: 0 }
}

export default function CatalogPanel({ payload, onClose }) {
  const [selection, setSelection] = useState({})
  const [category, setCategory] = useState(CATEGORY_ORDER[0])
  const [expanded, setExpanded] = useState(null)
  const [detail, setDetail] = useState(null)
  const [drafts, setDrafts] = useState(false)
  const [comparing, setComparing] = useState(false)
  const [hover, setHover] = useState(-1)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState(null)
  const [rush, setRush] = useState(false)

  const variants = payload.variants ?? {}
  const fitted = payload.fitted ?? {}
  const tuning = payload.tuning ?? null
  // Fixed tiers (armour, engine, ...): if the model has the index, it is
  // already fitted. See client/ui/catalog.lua, 'fixedMods'.
  const fixedMods = useMemo(() => payload.fixedMods ?? {}, [payload.fixedMods])

  // /admintuning: no business, no price, and the button fits instead of
  // ordering. Everything else - tiles, variants, preview, camera - is the
  // same, because it is the same decision.
  const admin = payload.admin === true

  // Surcharges and discounts that depend on the customer, not on the service.
  // The server computes; only what the customer should see is here.
  const pricing = payload.pricing ?? {}
  const rushPercent = pricing.rushPercent ?? 0

  // A removal tile on a vehicle that does not have the part would be a
  // service without a subject. Xenon has no yes/no - there it counts whether
  // a colour other than the factory colour is set.
  const isRemovable = useCallback((service) => {
    const entry = service.tuning
    const fixed = fixedMods[service.id]

    // Removal via the mod slot (armour): it counts whether something sits in the slot.
    if (fixed?.removes) return admin || fixed.occupied === true

    if (!entry?.remove) return true
    // In admin mode the removal tile stays even when the part is not fitted:
    // whoever works without an order often does so to clean up after a bug -
    // and then what the table claims about the vehicle is exactly what cannot
    // be trusted.
    if (admin) return true
    if (!tuning) return false

    if (entry.feature === 'xenon') {
      return tuning.xenon_state?.installed === true
    }

    // Suspension: the three services share the column, so the unlock in the
    // profile decides - otherwise "Remove tyre profile" would also show on a
    // car that only has the stance kit.
    if (entry.feature === 'stancer' && entry.unlocks?.length) {
      const unlocked = tuning.stancer_profile?.unlocked ?? {}
      return entry.unlocks.some((part) => unlocked[part] === true)
    }

    return tuning[entry.feature] === true
  }, [tuning, fixedMods, admin])

  // Is this installation already done? Then there is nothing to order -
  // otherwise the control unit could be sold twice. The server checks the
  // same rule (Availability.isInstalled), this is only so the tile shows it.
  //
  // Not in admin mode: there parts are also fitted to repair when the table
  // and the vehicle contradict each other.
  const isInstalled = useCallback((service) => {
    if (admin) return false
    if (fixedMods[service.id]?.fitted) return true

    const entry = service.tuning
    if (!entry || entry.remove || !tuning) return false
    // Colour services (neon, xenon colour): fitted only means a colour is on
    // it - ordering another one is a colour change.
    if (entry.colorOnly) return false
    // Underglow and xenon headlights are installations like any other. Xenon
    // has no yes/no column in the state.
    if (entry.feature === 'xenon') return tuning.xenon_state?.installed === true

    // Suspension: fitted only once ALL sliders of this service are unlocked.
    // Whoever has the stance kit can still buy the lift kit.
    if (entry.feature === 'stancer' && entry.unlocks?.length) {
      if (tuning.stancer !== true) return false
      const unlocked = tuning.stancer_profile?.unlocked ?? {}
      return entry.unlocks.every((part) => unlocked[part] === true)
    }

    return tuning[entry.feature] === true
  }, [tuning, fixedMods, admin])

  useEscape(() => {
    if (detail) return setDetail(null)
    onClose()
  })
  // Which services fit a base part (underglow, xenon headlights) - per
  // feature. The colour for it can only be ordered when the part is already
  // in or comes in the same order. The server checks the same rule
  // (Availability, 'catalog.needs_base').
  const baseServices = useMemo(() => {
    const result = {}
    for (const services of Object.values(payload.catalog ?? {})) {
      for (const service of services) {
        const entry = service.tuning
        if (entry && !entry.colorOnly && !entry.remove) {
          if (!result[entry.feature]) result[entry.feature] = []
          result[entry.feature].push(service.id)
        }
      }
    }
    return result
  }, [payload.catalog])

  const missesBase = useCallback((service, picked) => {
    const entry = service.tuning
    if (admin || !entry?.colorOnly) return false
    if (baseInstalled(tuning, entry.feature)) return false
    return !(baseServices[entry.feature] ?? []).some((id) => picked[id] !== undefined)
  }, [admin, tuning, baseServices])

  const missingRequirement = useCallback((service, picked) => {
    const entry = service.tuning
    if (admin || !entry || entry.remove || !Array.isArray(entry.requires)) return null
    for (const feature of entry.requires) {
      if (baseInstalled(tuning, feature)) continue
      if ((baseServices[feature] ?? []).some((id) => picked[id] !== undefined)) continue
      return feature
    }
    return null
  }, [admin, tuning, baseServices])

  // If the base part drops out of the selection, its colour goes with it -
  // otherwise the order would hold a colour without a light, and the server
  // would reject everything.
  function withoutOrphans(next) {
    for (const services of Object.values(payload.catalog ?? {})) {
      for (const service of services) {
        if (next[service.id] !== undefined && (missesBase(service, next) || missingRequirement(service, next))) {
          delete next[service.id]
        }
      }
    }
    return next
  }


  // Anything this vehicle has no parts for, or this workshop does not offer, is
  // left out entirely. A slot with nothing behind it would come back as a
  // rejected order anyway.
  const offered = useMemo(() => {
    const result = {}

    for (const [id, services] of Object.entries(payload.catalog ?? {})) {
      result[id] = services
        .filter(
          (service) => service.available
            && (!service.needsVariant || variants[service.id])
            // A fixed tier the model does not have (armour 100 % on a small
            // car) is silently not fitted by GTA.
            && fixedMods[service.id]?.exists !== false
            && isRemovable(service),
        )
        // Fitted parts stay visible but locked: the customer should see that
        // the part exists and why he does not get it again.
        .map((service) => {
          if (isInstalled(service)) {
            return { ...service, available: false, installed: true, reason: 'catalog.already_installed' }
          }
          if (missesBase(service, selection)) {
            return { ...service, available: false, reason: `catalog.needs_${service.tuning.feature}` }
          }
          const required = missingRequirement(service, selection)
          if (required) {
            return { ...service, available: false, reason: `catalog.requires_${required}` }
          }
          return service
        })
    }

    return result
  }, [payload.catalog, variants, fixedMods, isRemovable, isInstalled, missesBase, missingRequirement, selection])

  const categories = useMemo(
    () => CATEGORY_ORDER.filter((id) => offered[id]?.length > 0),
    [offered],
  )

  const activeCategory = categories.includes(category) ? category : categories[0]

  const entries = useMemo(
    () => buildEntries(offered[activeCategory] ?? [], payload.groups),
    [offered, activeCategory, payload.groups],
  )

  const selectedIds = Object.keys(selection)

  // How many positions an order holds (Config.Catalog.maxServices). The
  // server rejects anything beyond - the customer should see that before,
  // not only when sending.
  const maxServices = payload.maxServices ?? 0
  const overLimit = maxServices > 0 && selectedIds.length > maxServices

  // The price comes from the server (te_mechanic:catalogQuote → Billing.quote), the same rule the order is
  // created with: employees pay the purchase price, others the sale price with rush and discount. The page
  // only shows it; a second copy of the rule here showed employees the sale price.
  const [quote, setQuote] = useState(null)
  const [quoteRound, setQuoteRound] = useState(0)
  const selectedKey = selectedIds.join(',')
  useEffect(() => {
    if (admin) return undefined
    let live = true
    const services = selectedKey ? selectedKey.split(',') : []
    if (services.length === 0) {
      setQuote({ ok: true, total: 0, retail: 0 })
      return undefined
    }
    setQuote(null)
    fetchNui('catalogQuote', { services, rush }).then((response) => {
      if (live) setQuote(response?.ok ? response : null)
    })
    return () => { live = false }
  }, [selectedKey, rush, admin, quoteRound])
  const total = quote?.total
  const reduced = quote && quote.retail > quote.total

  const pushPreview = useCallback((next) => {
    fetchNui('catalogPreview', { selection: next })
  }, [])

  function commit(wanted) {
    const next = withoutOrphans(wanted)
    setSelection(next)
    pushPreview(next)
  }

  // A tile without variants is the whole decision: the click puts it into the
  // order or takes it out again. Everything with variants only expands, the
  // version is chosen there.
  function toggle(entry) {
    if (entry.kind === 'group') {
      return setExpanded(expanded === entry.id ? null : entry.id)
    }

    const service = entry.service
    const options = variants[service.id]

    if (options) {
      if (isComplex(options) && selection[service.id] === undefined) {
        const next = { ...selection }
        next[service.id] = defaultValue(options, fitted[service.id])
        commit(next)
      }

      return setExpanded(expanded === entry.id ? null : entry.id)
    }

    const next = { ...selection }
    if (next[service.id] !== undefined) delete next[service.id]
    else next[service.id] = true

    commit(next)
  }

  // Within a group only one service can be ordered: engine tier 2 and tier 3
  // on the same car do not exist.
  function pickMember(entry, member) {
    if (member.installed) return

    const next = { ...selection }
    for (const sibling of entry.members) delete next[sibling.id]

    next[member.id] = defaultValue(variants[member.id], fitted[member.id])
    commit(next)
  }

  // Choosing the variant that is already fitted orders nothing - the service
  // drops out of the order.
  function changeValue(serviceId, value) {
    const next = { ...selection }

    if (isNoChange(value, fitted[serviceId])) delete next[serviceId]
    else next[serviceId] = value

    commit(next)
  }

  function removeService(serviceId) {
    const next = { ...selection }
    delete next[serviceId]

    commit(next)
    setDetail(null)
  }

  // A draft can be older than the installation. What is fitted by now drops
  // out - otherwise the server rejects the whole order.
  const installedIds = useMemo(() => {
    const ids = new Set()
    for (const services of Object.values(offered)) {
      for (const service of services) {
        if (service.installed) ids.add(service.id)
      }
    }
    return ids
  }, [offered])

  function applyDraft(services, values) {
    const next = {}
    for (const id of services) {
      if (installedIds.has(id)) continue
      next[id] = values?.[id] ?? defaultValue(variants[id], fitted[id])
    }
    commit(next)
  }

  function toggleCompare() {
    const next = !comparing
    setComparing(next)
    fetchNui('catalogCompare', { showDraft: !next, selection })
  }

  // Only the picked variants travel as values - a plain toggle has nothing to
  // send, and the server discards it anyway.
  function pickedValues() {
    const values = {}
    for (const [id, value] of Object.entries(selection)) {
      if (value !== true) values[id] = value
    }
    return values
  }

  async function submit() {
    setBusy(true)
    setError(null)

    const response = await fetchNui(admin ? 'catalogAdminSubmit' : 'catalogSubmit', {
      services: Object.keys(selection),
      values: pickedValues(),
      rush,
      deposit: quote?.deposit ?? 0,
    })

    setBusy(false)

    if (response.ok) return onClose()

    if (response.reason === 'quote.deposit_changed') setQuoteRound((round) => round + 1)

    // The reason alone is not enough: with twenty selected positions "This
    // business does not offer this" does not say WHICH one is meant. The
    // server sends the name along (server/catalog/api.lua).
    setError({ reason: response.reason ?? 'app.error', service: response.service })
  }

  // The refusal as a finished line - with the service, where there is one.
  const errorText = error
    ? (error.service
      ? t('catalog.rejected_for', { service: error.service, reason: t(error.reason) })
      : t(error.reason))
    : null

  const detailEntry = detail ? entries.find((entry) => entry.id === detail) : null
  const detailGroup = detailEntry?.kind === 'group' ? detailEntry : null
  const detailService = detailGroup
    ? (selectedMember(detailGroup, selection) ?? detailGroup.members[0])
    : detailEntry?.service ?? null

  return (
    <>
      {/* Scene and column in ONE row: the scene carries 'flex:1' and pushes
          the column to the right. As a sibling next to the showroom the column
          would stick to the left screen edge above the vehicle. */}
      <Stage />

      <Scene align="left">
        <Panel className="te-panel--catalog">

          {detailService ? (
            <VariantPanel
              service={detailService}
              variants={variants[detailService.id]}
              value={selection[detailService.id]}
              fitted={fitted[detailService.id]}
              group={detailGroup}
              fittedMemberId={fittedMember(detailGroup ?? {}, fitted)?.id}
              picked={selection[detailService.id] !== undefined}
              onChange={(value) => changeValue(detailService.id, value)}
              onPickMember={(member) => pickMember(detailGroup, member)}
              onRemove={() => removeService(detailService.id)}
              onBack={() => setDetail(null)}
              onClose={onClose}
            />
          ) : (
            <>
              <Masthead
                accent
                icon="wrench"
                title={admin ? t('catalog.admin_title') : t('catalog.title')}
                sub={<span className="te-plate">{payload.plate}</span>}
                onClose={onClose}
              />

              {/* Wrapping: six categories do not fit into one row of the
                  narrow column, and a row that does not wrap simply cuts off
                  the last one. */}
              <Tabs
                className="mech-tabs--wrap"
                tabs={categories.map((id) => ({
                  id,
                  label: t(`catalog.category.${id}`),
                }))}
                active={activeCategory}
                onSelect={(next) => {
                  setCategory(next)
                  setExpanded(null)
                }}
              />

              {/* ONE mesh area over control zone AND discount row, not one
                  each: two neighbouring blocks with their own canvas let the
                  mesh break at the separator (ch. 04). Because merging halves
                  the node count, the density is raised - and at 30rem the
                  column is narrower than the order card, which sits at 2.6
                  for the same look.

                  The tile grid below deliberately has none: "Not on dense
                  lists, tables or tile grids - there is no free space, and
                  the mesh would come across as noise." */}
              <MeshField className="te-mesh-field" density={2.8}>
              <div className="mech-catalog__controls">
                <StageControls />

                <div className="te-segment mech-opts">
                  {/* The switch also says what is visible right now: the
                      highlighted part is the state on the vehicle. */}
                  <button className={comparing ? 'is-active' : ''} onClick={toggleCompare}>
                    {t('catalog.compare_before')}
                  </button>
                  <button className={comparing ? '' : 'is-active'} onClick={toggleCompare}>
                    {t('catalog.compare_after')}
                  </button>
                </div>

                {/* Rush order and discount stand together: both change the
                    price without changing the order. In admin mode there is
                    no price, so none of this either. */}
                {!admin && rushPercent > 0 && (
                  <div className="te-segment mech-opts">
                    <button className={rush ? 'is-active' : ''} onClick={() => setRush(!rush)}>
                      {t('catalog.rush')} +{rushPercent} %
                    </button>
                  </div>
                )}

                <button className="te-btn te-btn--secondary te-btn--sm"
                  onClick={() => setDrafts(true)}>
                  <span>{t('catalog.drafts')}</span>
                </button>
              </div>

              {!admin && quote?.discountKind && (
                <p className="mech-section__note mech-catalog__discount">
                  {quote.atCost
                    ? t('catalog.discount_employee_price')
                    : <>{t(`catalog.discount_${quote.discountKind}`)} −{quote.discount} %</>}
                </p>
              )}
              </MeshField>{/* /te-mesh-field */}

              <div className="te-rail" />

              <div className="te-tiles mech-catalog__tiles" onMouseLeave={() => setHover(-1)}>
                {entries.length === 0 && <Empty icon="box" title={t('app.empty')} />}

                {entries.map((entry, index) => (
                  <ServiceTile
                    key={entry.id}
                    entry={entry}
                    category={activeCategory}
                    variants={variants}
                    selection={selection}
                    fitted={fitted}
                    expanded={expanded === entry.id}
                    onToggle={toggle}
                    onPick={pickMember}
                    onChange={changeValue}
                    onRemove={removeService}
                    onDetail={setDetail}
                    onHover={() => setHover(index)}
                  />
                ))}
              </div>

              {/* In admin mode there is no price there. A struck-through total
                  or "0 $" would claim something is being charged - but
                  nothing is billed at all. */}
              <Foot
                bad={!!error || overLimit}
                note={errorText
                  ? errorText
                  : overLimit
                    ? t('catalog.limit_reached', { max: maxServices })
                    : admin
                      ? t('catalog.admin_free')
                      : total == null
                        ? <>{t('catalog.total')} <span className="te-num">…</span></>
                        : <>{t('catalog.total')} <span className="te-num">{formatMoney(total)}</span>
                          {reduced && <> <span className="te-meta">{t('catalog.total_normal', { price: formatMoney(quote.retail) })}</span></>}
                          {quote.towing > 0 && <> <span className="te-meta">· {t('catalog.total_towing', { price: formatMoney(quote.towing) })}</span></>}
                          {quote.deposit > 0 && <> <span className="te-meta">· {t('quote.deposit_due', { price: formatMoney(quote.deposit) })}</span></>}</>}
              >
                <div className="mech-foot__actions">
                  {/* The upper limit, as long as it is within reach. It used
                      to exist only on the server: the customer put an order
                      together and only learned on sending that it was too much. */}
                  {!!maxServices && selectedIds.length > maxServices * 0.8 && (
                    <span className="te-meta">
                      {t('catalog.limit', { n: selectedIds.length, max: maxServices })}
                    </span>
                  )}
                  <button
                    className="te-btn te-btn--primary te-btn--sm"
                    disabled={busy || selectedIds.length === 0 || overLimit}
                    onClick={submit}
                  >
                    <span>{admin ? t('catalog.admin_install') : t('catalog.submit_order')}</span>
                  </button>
                </div>
              </Foot>
            </>
          )}
        </Panel>
      </Scene>

      {drafts && (
        <DraftDialog
          selected={selectedIds}
          values={pickedValues()}
          onApply={applyDraft}
          onClose={() => setDrafts(false)}
        />
      )}
    </>
  )
}
