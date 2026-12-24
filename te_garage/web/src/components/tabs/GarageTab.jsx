import { useEffect, useMemo, useState } from "react";
import { fetchNui, useStockVersion } from "../../hooks/useNui";
import { useVehicleSelection } from "../../hooks/useVehicleSelection";
import VehicleItem from "../VehicleItem";
import SearchField from "../SearchField";
import { Empty, SkeletonList } from "../ui";
import { compareVehicles, matchesSearch, vehicleModel } from "../../vehicle";
import { reasonMessage } from "../../reasonMessages";
import { t } from "../../hooks/useLocale";

/**
 * Only what stands here can be taken out. Vehicles taken out are already
 * in the world, impounded ones in the impound.
 */
const isAvailable = (v) => v.stored === 1;

// Locale keys, resolved at render time.
const FILTERS = [
  { id: "all", label: "ui_filter_all" },
  { id: "stored", label: "ui_status_stored" },
  { id: "out", label: "ui_status_out" },
];

function passesFilter(v, filter) {
  if (filter === "stored") return v.stored === 1;
  if (filter === "out") return v.stored !== 1;
  return true;
}

/** State of the row. Impounded is the only one that needs attention. */
function statusOf(v) {
  if (v.stored === 1) return { text: t("ui_status_stored") };
  if (v.stored === 2) {
    return {
      text: t("ui_status_impounded"),
      tone: "alert",
      title: v.impound_garage_label
        ? t("ui_garage_in_impound_at", { where: v.impound_garage_label })
        : t("ui_garage_in_impound"),
    };
  }
  return { text: t("ui_status_out"), title: t("ui_garage_already_out") };
}

/**
 * Contents of a garage: everything stored here (stored = 1) and everything
 * from here that is out right now (stored = 0). In faction garages also what
 * ended up in the impound (stored = 2).
 *
 * Unavailable vehicles stay visible, dimmed and not expandable: an entry is
 * exactly one physical car, and if one is missing the faction looks for it.
 */
export default function GarageTab({
  garageId,
  onClose,
  showToast,
  canManageFleet,
}) {
  const stock = useStockVersion();
  const [loading, setLoading] = useState(true);
  const [vehicles, setVehicles] = useState([]);
  const [busy, setBusy] = useState(false);
  const [query, setQuery] = useState("");
  const [filter, setFilter] = useState("all");
  // Comes with the list answer: the value hangs on
  // Config.FleetRenameByMembers and only changes with a restart.
  const [fleetRenameByMembers, setFleetRenameByMembers] = useState(false);

  // Favourites, status, name, plate (compareVehicles).
  // Copy instead of sort() on the state, otherwise React would see the same array.
  const sorted = useMemo(() => [...vehicles].sort(compareVehicles), [vehicles]);

  // Filtering happens AFTER sorting: the order should not change while
  // typing, only rows should drop out.
  const shown = useMemo(
    () =>
      sorted.filter((v) => passesFilter(v, filter) && matchesSearch(v, query)),
    [sorted, filter, query],
  );

  const { plate, toggle } = useVehicleSelection(shown, isAvailable);

  useEffect(() => {
    let alive = true;
    fetchNui("list", { garageId }).then((res) => {
      if (!alive) return;
      setVehicles(res?.ok ? res.vehicles : []);
      setFleetRenameByMembers(res?.fleetRenameByMembers === true);
      setLoading(false);
    });
    return () => {
      alive = false;
    };
  }, [garageId, stock]);

  async function unpark(v) {
    setBusy(true);
    onClose();
    await fetchNui("unpark", { garageId, plate: v.plate });
  }

  async function favourite(p, value) {
    // Toggle optimistically: the star should react at once. If the server
    // refuses, we revert it below.
    setVehicles((vs) =>
      vs.map((v) => (v.plate === p ? { ...v, favourite: value } : v)),
    );
    const res = await fetchNui("favourite", { plate: p, value });
    if (!res?.ok) {
      setVehicles((vs) =>
        vs.map((v) => (v.plate === p ? { ...v, favourite: !value } : v)),
      );
      showToast(reasonMessage(res?.reason), "error");
    }
  }

  async function rename(p, nickname) {
    const res = await fetchNui("rename", {
      plate: p,
      nickname: nickname || null,
    });
    if (!res?.ok) {
      showToast(reasonMessage(res?.reason), "error");
      return false;
    }
    setVehicles((vs) =>
      vs.map((v) => (v.plate === p ? { ...v, nickname: res.nickname } : v)),
    );
    showToast(res.nickname ? t("ui_renamed", { name: res.nickname }) : t("ui_name_reset"), "success");
    return true;
  }

  if (loading) return <SkeletonList />;
  if (sorted.length === 0) {
    return (
      <Empty
        icon="car"
        title={t("ui_garage_empty_title")}
        text={t("ui_garage_empty_text")}
      />
    );
  }

  let emptyResult = null;
  if (shown.length === 0) {
    emptyResult = query.trim() ? (
      <Empty
        icon="search"
        title={t("ui_search_no_hit", { query: query.trim() })}
        text={t("ui_search_no_hit_text")}
      >
        <button type="button" className="te-btn te-btn--ghost te-btn--sm" onClick={() => setQuery("")}>
          <span>{t("ui_search_clear")}</span>
        </button>
      </Empty>
    ) : (
      <Empty
        icon="car"
        title={
          filter === "stored"
            ? t("ui_garage_none_stored")
            : t("ui_garage_none_out")
        }
      >
        <button type="button" className="te-btn te-btn--ghost te-btn--sm" onClick={() => setFilter("all")}>
          <span>{t("ui_show_all")}</span>
        </button>
      </Empty>
    );
  }

  return (
    <>
      <div className="garage-filter">
        <SearchField
          value={query}
          onChange={setQuery}
          count={shown.length}
          total={sorted.length}
        />
        <div className="te-segment" role="group" aria-label={t("ui_filter_label")}>
          {FILTERS.map((f) => (
            <button
              key={f.id}
              type="button"
              aria-pressed={filter === f.id}
              className={filter === f.id ? "is-active" : ""}
              onClick={() => setFilter(f.id)}
            >
              {t(f.label)}
            </button>
          ))}
        </div>
      </div>

      <div className="te-rail" />

      {emptyResult || (
        <div className="te-list garage-list">
          {shown.map((v) => {
            // Fleet vehicles belong to the faction: only the management
            // renames them. The server refuses anyway; hide it here, so
            // nobody runs into an error message.
            const mayRename = !v.fleet || canManageFleet || fleetRenameByMembers;
            const model = vehicleModel(v);
            return (
              <VehicleItem
                key={v.plate}
                v={v}
                expanded={v.plate === plate}
                status={statusOf(v)}
                sub={
                  v.stored === 2 && v.impound_garage_label
                    ? v.impound_garage_label
                    : undefined
                }
                disabled={!isAvailable(v)}
                onToggle={toggle}
                onRename={mayRename ? rename : undefined}
                onFavourite={favourite}
                action={{
                  label: t("ui_unpark"),
                  busyLabel: t("ui_unparking"),
                  busy,
                  title: model ? t("ui_unpark_title", { model }) : undefined,
                  onClick: () => unpark(v),
                }}
              />
            );
          })}
        </div>
      )}
    </>
  );
}
