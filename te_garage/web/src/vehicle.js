import { getLocaleTag } from "./hooks/useLocale";

// Label of a vehicle – in one place, so list, detail and impound
// management show the same.
//
// The fields come from two directions: `displayName`/`make`/`spawnName`
// the client resolves from the model hash (client/utils.lua), `model_name`
// is in the DB. Sometimes one is there, sometimes the other.

/** Heading: the vehicle's own name, otherwise the model. */
export function vehicleTitle(v) {
  if (!v) return "";
  return v.nickname || v.displayName || v.spawnName || v.model_name || v.plate;
}

/** Model including make ("Vapid Police Cruiser"), or null. */
export function vehicleModel(v) {
  if (!v) return null;
  const name = v.displayName || v.spawnName || v.model_name;
  if (!name) return null;
  return [v.make, name].filter(Boolean).join(" ");
}

/**
 * Second line below the title: model and plate.
 *
 * The model is left out if it already is the title – otherwise every
 * vehicle without a nickname would show the same twice. The plate always
 * stays, that is what people look for in the list.
 */
export function vehicleSubline(v) {
  if (!v) return "";
  const model = vehicleModel(v);
  const parts = [];
  if (model && model !== vehicleTitle(v)) parts.push(model);
  if (v.plate) parts.push(v.plate);
  return parts.join(" · ");
}

/**
 * Rank of the status in the list: stored first, then what is out right
 * now, impounded last. On top is what you can work with at once.
 *
 * Anything unknown goes to the back – a value we do not know should not
 * lead the list.
 */
function statusRank(v) {
  if (v?.stored === 1) return 0;
  if (v?.stored === 0) return 1;
  if (v?.stored === 2) return 2;
  return 3;
}

/**
 * Name to sort by: the own name, otherwise the model's spawn name.
 *
 * Deliberately `spawnName` and not `displayName` as in vehicleTitle: the
 * sorting follows the model ("police2" stays with "police"), not the
 * translated label. `model_name` as the last resort – that is the spawn
 * name as the DB knows it, in case the client cannot resolve the model.
 */
function sortName(v) {
  return v?.nickname || v?.spawnName || v?.model_name || "";
}

/**
 * Order in the garage list: status first, then name (spawn name as a
 * substitute), then plate.
 *
 * Deliberately here and not via ORDER BY: the DB does not reliably know the
 * spawn name. The client resolves it from the model hash (client/utils.lua),
 * `model_name` is empty for older vehicles. Sorting in SQL would misplace
 * exactly the vehicles without a name of their own.
 *
 * `numeric` sorts "Patrol 2" before "Patrol 10"; `sensitivity: 'base'`
 * ignores case and accents, so "asbo" and "Asbo" end up together.
 *
 * Vehicles without any name collect at the end of their status group: an
 * empty sort value would otherwise come before everything else.
 *
 * Plate last, so the order is fixed – two vehicles of the same model without
 * a name would otherwise swap places on every opening.
 */
export function compareVehicles(a, b) {
  // Favourites always on top, across all status groups.
  //
  // Deliberately BEFORE the status: whoever marks a vehicle wants to find it
  // without knowing whether it is stored or out. Within the favourites the
  // normal order applies.
  const favA = a?.favourite ? 0 : 1;
  const favB = b?.favourite ? 0 : 1;
  if (favA !== favB) return favA - favB;

  const byStatus = statusRank(a) - statusRank(b);
  if (byStatus !== 0) return byStatus;

  const na = sortName(a);
  const nb = sortName(b);
  if (na && !nb) return -1;
  if (!na && nb) return 1;

  const locale = getLocaleTag();
  const byName = na.localeCompare(nb, locale, {
    sensitivity: "base",
    numeric: true,
  });
  if (byName !== 0) return byName;

  return (a?.plate || "").localeCompare(b?.plate || "", locale);
}

/**
 * Does a vehicle match the search term?
 *
 * Searched is everything a player would call their car by: own name,
 * display name of the model, spawn name and plate.
 *
 * Spaces in the plate are ignored on both sides – GTA pads short plates to
 * eight characters, and nobody types "ABD 111" with exactly the number of
 * spaces that happens to be stored. Whoever searches "abd111" finds it anyway.
 *
 * Several words are AND-combined: "patrol 2" finds "Patrol 02",
 * regardless of the order in the name.
 */
export function matchesSearch(v, query) {
  const q = (query || "").trim().toLowerCase();
  if (!q) return true;

  const noSpaces = (s) => (s || "").toLowerCase().replace(/\s+/g, "");

  const fields = [
    (v?.nickname || "").toLowerCase(),
    (v?.displayName || "").toLowerCase(),
    (v?.spawnName || "").toLowerCase(),
    (v?.model_name || "").toLowerCase(),
    (v?.plate || "").toLowerCase(),
    noSpaces(v?.plate),
  ];

  return q
    .split(/\s+/)
    .every((word) =>
      fields.some((f) => f.includes(word) || f.includes(noSpaces(word))),
    );
}
