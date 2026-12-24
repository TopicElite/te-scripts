import { useEffect, useState } from "react";
import { fetchNui } from "../hooks/useNui";
import { useEntered, useToast } from "../hooks/useTe";
import { Icon } from "./icons";
import { Empty, Masthead, StatusChip, Toasts } from "./ui";
import { vehicleModel, vehicleTitle } from "../vehicle";
import { t } from "../hooks/useLocale";

// Locale keys, resolved at render time.
const STATUS = {
  0: { key: "ui_status_out" },
  1: { key: "ui_status_stored" },
  2: { key: "ui_status_impounded", tone: "alert" },
};

function hasSpot(v) {
  return typeof v?.locationX === "number" && typeof v?.locationY === "number";
}

/**
 * Overview of all own vehicles, full-screen window with a table like the
 * impound management.
 *
 * Answers "where is my car?" without driving across half the map. No taking
 * out here: for that you have to go to the right garage anyway. Instead
 * "Set waypoint" puts a marker there.
 */
export default function MyVehiclesPanel({ onClose }) {
  const [loading, setLoading] = useState(true);
  const [vehicles, setVehicles] = useState([]);
  const [toast, showToast] = useToast();
  const entered = useEntered();

  // Without preview: this is an overview to look things up, and the window
  // takes the whole screen anyway.
  useEffect(() => {
    fetchNui("previewPaused", { paused: true });
    return () => {
      fetchNui("previewPaused", { paused: false });
    };
  }, []);

  useEffect(() => {
    function onKey(e) {
      if (e.key === "Escape") onClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  useEffect(() => {
    let alive = true;
    fetchNui("myVehicles", {}).then((res) => {
      if (!alive) return;
      setVehicles(res?.ok ? res.vehicles : []);
      setLoading(false);
    });
    return () => {
      alive = false;
    };
  }, []);

  async function setWaypoint(v) {
    if (!hasSpot(v)) return;
    await fetchNui("setWaypoint", {
      x: v.locationX,
      y: v.locationY,
      label: v.locationLabel,
    });
    showToast(t("ui_waypoint_set", { location: v.locationLabel }), "success");
  }

  return (
    <div className="garage-center">
      <section
        className={`te-panel te-panel--wide te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={t("ui_tab_my_vehicles")}
      >
        <Masthead
          icon="pin"
          title={t("ui_tab_my_vehicles")}
          sub={
            loading
              ? t("ui_mine_loading")
              : t(vehicles.length === 1 ? "ui_mine_count_one" : "ui_mine_count_many", { count: vehicles.length })
          }
          onClose={onClose}
          closeLabel={t("ui_back_to_garage")}
        />

        <div className="te-table-wrap" aria-busy={loading}>
          {!loading && vehicles.length === 0 ? (
            <Empty
              icon="car"
              title={t("ui_mine_empty_title")}
              text={t("ui_mine_empty_text")}
            />
          ) : (
            <table className="te-table">
              <thead>
                <tr>
                  <th>{t("ui_col_plate")}</th>
                  <th>{t("ui_col_vehicle")}</th>
                  <th>{t("ui_col_status")}</th>
                  <th>{t("ui_col_location")}</th>
                  <th aria-label={t("ui_col_actions")} />
                </tr>
              </thead>
              <tbody>
                {loading
                  ? Array.from({ length: 5 }, (_, i) => (
                      <tr key={i}>
                        {[4.5, 9, 6, 8, 7].map((w, j) => (
                          <td key={j}>
                            <div className="te-skeleton" style={{ height: "0.75rem", width: `${w}rem` }} />
                          </td>
                        ))}
                      </tr>
                    ))
                  : vehicles.map((v) => {
                      const status = STATUS[v.stored] || { key: "ui_status_unknown" };
                      const st = { text: t(status.key), tone: status.tone };
                      const model = vehicleModel(v);
                      const title = vehicleTitle(v);
                      return (
                        <tr key={v.plate}>
                          <td>
                            <span className="te-plate">{v.plate}</span>
                          </td>
                          <td>
                            <div className="te-table__primary">{title}</div>
                            {model && model !== title && (
                              <div className="te-table__secondary">{model}</div>
                            )}
                          </td>
                          <td>
                            <StatusChip {...st} />
                          </td>
                          <td>
                            {hasSpot(v) ? (
                              v.locationLabel
                            ) : (
                              <span className="garage-td-muted">{v.locationLabel || t("ui_location_unknown")}</span>
                            )}
                          </td>
                          <td>
                            <div className="te-table__actions">
                              <button
                                type="button"
                                className="te-btn te-btn--secondary te-btn--sm"
                                disabled={!hasSpot(v)}
                                title={
                                  hasSpot(v)
                                    ? t("ui_waypoint_title", { location: v.locationLabel })
                                    : t("ui_waypoint_unknown")
                                }
                                onClick={() => setWaypoint(v)}
                              >
                                <Icon name="pin" />
                                <span className="te-btn__sep" />
                                <span>{t("ui_waypoint")}</span>
                              </button>
                            </div>
                          </td>
                        </tr>
                      );
                    })}
              </tbody>
            </table>
          )}
        </div>

        <Toasts toast={toast} />
      </section>
    </div>
  );
}
