// Several services the customer chooses between share one tile. Four engine
// tiers are one decision, not four - and factory paint, chameleon and custom
// colour are the paint type of the primary paint.
//
// The group is pure presentation: what is ordered is always the single
// service the customer clicked in the group.

export function buildEntries(services, groupDefs) {
  const entries = []
  const seen = new Map()

  for (const service of services) {
    if (!service.group) {
      entries.push({ kind: 'service', id: service.id, service })
      continue
    }

    const existing = seen.get(service.group)

    if (existing) {
      existing.members.push(service)
      continue
    }

    const definition = groupDefs?.[service.group] ?? {}
    const entry = {
      kind: 'group',
      id: service.group,
      label: definition.label ?? service.group,
      hint: definition.hint,
      members: [service],
    }

    seen.set(service.group, entry)
    entries.push(entry)
  }

  return entries
}

/** Which member of a group is in the order right now, if any. */
export function selectedMember(entry, selection) {
  if (entry.kind !== 'group') return null
  return entry.members.find((member) => selection[member.id] !== undefined) ?? null
}

/** Which member is already fitted to the vehicle, if any. */
export function fittedMember(entry, fitted) {
  if (entry.kind !== 'group') return null
  return entry.members.find((member) => fitted[member.id] !== undefined) ?? null
}

/** The cheapest starting price - a group has none of its own. */
export function entryPrice(entry) {
  if (entry.kind === 'service') return entry.service.price
  return Math.min(...entry.members.map((member) => member.price))
}

/** A value counts as unchanged when it matches what is already on the car. */
export function sameValue(a, b) {
  if (a === b) return true
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object') return false

  if ((a.finish ?? null) !== (b.finish ?? null)) return false

  if (a.rgb || b.rgb) {
    return Boolean(a.rgb && b.rgb
      && a.rgb.r === b.rgb.r && a.rgb.g === b.rgb.g && a.rgb.b === b.rgb.b)
  }

  if (a.color !== undefined || b.color !== undefined) return a.color === b.color

  // Extras are the only value without 'index': a mapping number -> on/off
  // where any number can be set at once.
  //
  // Without this branch an extras value fell into the line below, where
  // 'a.index === b.index' compared 'undefined' twice - so ALWAYS equal. Every
  // choice counted as "changes nothing", and 'changeValue' in
  // CatalogPanel.jsx deleted it the same moment. To the customer it looked as
  // if nothing could be clicked.
  if (a.extras || b.extras) {
    const left = a.extras ?? {}
    const right = b.extras ?? {}

    for (const key of new Set([...Object.keys(left), ...Object.keys(right)])) {
      if (Boolean(left[key]) !== Boolean(right[key])) return false
    }

    return true
  }

  return a.index === b.index && (a.wheelType ?? null) === (b.wheelType ?? null)
}

/** A choice that changes nothing does not belong on the invoice. */
export function isNoChange(value, fitted) {
  if (sameValue(value, fitted)) return true

  // "Stock" on a slot where nothing is fitted anyway is no work.
  return !fitted && typeof value === 'object' && value?.index === -1
}
