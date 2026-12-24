// Mock data for the Vite dev server (no FiveM present).
// The structure follows exactly what server/*.lua delivers through the NUI callbacks.

export const mockGarage = {
  garageId: "mission_row_pd",
  garage: { label: "Mission Row PD Garage", type: "car", kind: "job" },
  canImpoundAdmin: true,
  canManageFleet: true,
};

export const mockVehicles = [
  {
    plate: "ABC1234",
    vehicle: "{}",
    type: "car",
    stored: 1,
    garage_id: "mission_row_pd",
    fuel: 78,
    engine: 950,
    body: 1000,
    nickname: "Patrol 12",
    owner: "job:police",
    min_grade: 0,
    fleet: true,
    spawnName: "police",
    displayName: "Police Cruiser",
    make: "Vapid",
  },
  {
    plate: "XYZ9988",
    vehicle: "{}",
    type: "car",
    stored: 1,
    garage_id: "mission_row_pd",
    fuel: 42,
    engine: 610,
    body: 480,
    nickname: null,
    owner: "job:police",
    min_grade: 0,
    fleet: true,
    spawnName: "police3",
    displayName: "Police Interceptor",
    make: "Vapid",
  },
  {
    plate: "LSPD007",
    vehicle: "{}",
    type: "car",
    stored: 0,
    garage_id: "mission_row_pd",
    fuel: 100,
    engine: 1000,
    body: 1000,
    nickname: "Chief's car",
    owner: "job:police",
    min_grade: 0,
    fleet: true,
    spawnName: "police2",
    displayName: "Police Buffalo",
    make: "Bravado",
  },
];

// "My vehicles": own vehicles across all garages, with location and
// coordinates for the waypoint.
export const mockMyVehicles = [
  {
    ...mockVehicles[0],
    owner: "char1:abc123",
    fleet: false,
    stored: 1,
    locationLabel: "Legion Square",
    locationX: 215.09,
    locationY: -805.17,
  },
  {
    ...mockVehicles[1],
    owner: "char1:abc123",
    fleet: false,
    stored: 0,
    locationLabel: "On the road",
    locationX: 1032.84,
    locationY: -765.1,
  },
  {
    ...mockVehicles[2],
    owner: "char1:abc123",
    fleet: false,
    stored: 2,
    locationLabel: "Impound Sandy",
    locationX: 1649.71,
    locationY: 3789.61,
  },
  {
    plate: "LOST001",
    vehicle: "{}",
    type: "car",
    stored: 0,
    garage_id: null,
    fuel: 12,
    engine: 400,
    body: 300,
    nickname: null,
    owner: "char1:abc123",
    min_grade: 0,
    fleet: false,
    spawnName: "asbo",
    displayName: "Asbo",
    make: "Maxwell",
    locationLabel: "Location unknown",
  },
];

export const mockFleetList = {
  ok: true,
  jobs: ["police"],
  garageType: "car",
  garages: [
    { id: "mission_row_pd", label: "Mission Row PD Garage", type: "car" },
    { id: "vespucci_pd", label: "Vespucci PD Garage", type: "car" },
  ],
  vehicles: [
    { ...mockVehicles[0], min_grade: 0, fleet: true },
    { ...mockVehicles[1], min_grade: 2, fleet: true, stored: 0 },
    { ...mockVehicles[2], min_grade: 3, fleet: true },
  ],
};

// Mimics the client side GarageResolveModel: everything that looks like a
// spawn name counts as valid in the browser.
export function mockResolveModel(model) {
  const clean = String(model || "")
    .trim()
    .toLowerCase();
  if (!/^[a-z0-9_-]+$/.test(clean))
    return { ok: false, reason: "unknown_model" };
  return {
    ok: true,
    model: clean,
    spawnName: clean,
    displayName: clean.charAt(0).toUpperCase() + clean.slice(1),
    make: "Vapid",
    vehicleType: "automobile",
    garageType: "car",
  };
}

// Enough entries to test paging and search in the browser.
const IMPOUND_MODELS = [
  { spawnName: "sultan", displayName: "Sultan", make: "Karin" },
  { spawnName: "buffalo", displayName: "Buffalo", make: "Bravado" },
  { spawnName: "asbo", displayName: "Asbo", make: "Maxwell" },
  { spawnName: "kuruma", displayName: "Kuruma", make: "Karin" },
  { spawnName: "dominator", displayName: "Dominator", make: "Vapid" },
];

const IMPOUND_LOTS = [
  { id: "impound_city", label: "Impound city" },
  { id: "impound_sandy", label: "Impound Sandy" },
  { id: "impound_paleto", label: "Impound Paleto" },
];

export const mockImpoundVehicles = Array.from({ length: 63 }, (_, i) => {
  const model = IMPOUND_MODELS[i % IMPOUND_MODELS.length];
  const lot = IMPOUND_LOTS[i % IMPOUND_LOTS.length];
  const permanent = i % 7 === 0;
  return {
    impound_garage_id: lot.id,
    impound_garage_label: lot.label,
    plate: `SEIZ${String(i + 1).padStart(3, "0")}`,
    vehicle: "{}",
    type: "car",
    nickname: i % 5 === 0 ? "Getaway car" : null,
    owner: `char${(i % 4) + 2}:mock${i}`,
    model_name: model.spawnName,
    reason: permanent
      ? "Involved in an armed robbery"
      : "Street racing downtown",
    impounded_by: "char1:abc123",
    impounded_at: "2026-07-01 18:30:00",
    release_at: permanent ? null : "2026-08-08 18:30:00",
    permanent: permanent ? 1 : 0,
    released: i % 11 === 0 ? 1 : 0,
    fee: i % 3 === 0 ? null : 500 + i * 10,
    seconds_left: permanent ? null : 3600 * (i + 1),
    ...model,
  };
});

/** Mimics the server side search + pagination for the dev server. */
export function mockImpoundAdminList({ page = 1, search = "" } = {}) {
  const pageSize = 25;
  const q = String(search || "")
    .trim()
    .toLowerCase();
  const hits = q
    ? mockImpoundVehicles.filter((v) =>
        [v.plate, v.nickname, v.model_name, v.impound_garage_label].some(
          (f) => f && String(f).toLowerCase().includes(q),
        ),
      )
    : mockImpoundVehicles;

  const pages = Math.max(1, Math.ceil(hits.length / pageSize));
  const current = Math.min(Math.max(1, page), pages);

  return {
    ok: true,
    vehicles: hits.slice((current - 1) * pageSize, current * pageSize),
    total: hits.length,
    page: current,
    pages,
    pageSize,
    search: q,
    canSearchModel: true,
  };
}
