import { useEffect, useState } from "react";
import { fetchNui, useStockVersion } from "../hooks/useNui";
import { useEntered, useToast } from "../hooks/useTe";
import SearchField from "./SearchField";
import { Empty, Masthead, StatusChip, Toasts } from "./ui";
import { formatDate, formatDuration, formatMoney, isTrue } from "../impound";
import { vehicleModel, vehicleTitle } from "../vehicle";
import { t } from "../hooks/useLocale";

const EMPTY = {
  vehicles: [],
  total: 0,
  page: 1,
  pages: 1,
  canSearchModel: false,
};

const COLUMNS = 8;

/** Release status of a row, same order as on the server. */
function statusOf(v) {
  if (isTrue(v.released)) return { text: t("ui_release_released_tag") };
  if (isTrue(v.permanent)) return { text: t("ui_release_permanent_tag"), tone: "alert" };
  const left = Number(v.seconds_left) || 0;
  if (left <= 0) return { text: t("ui_admin_period_over") };
  return { text: t("ui_release_waiting_tag", { duration: formatDuration(left) }), tone: "warn" };
}

/**
 * Impound management: full-screen window with a table instead of a column
 * next to the vehicle preview.
 *
 * Several hundred vehicles collect here quickly. This is a table to search
 * and page through, not a showcase: the preview is paused while this window
 * is open, and the list comes page by page from the database
 * (server/impound.lua).
 */
export default function ImpoundAdminPanel({ garageId, onClose }) {
  const [data, setData] = useState(EMPTY);
  const stock = useStockVersion();
  const [loading, setLoading] = useState(true);
  const [search, setSearch] = useState("");
  const [query, setQuery] = useState("");
  const [page, setPage] = useState(1);
  const [busyPlate, setBusyPlate] = useState(null);
  const [toast, showToast] = useToast();
  const entered = useEntered();

  // Pause the preview while this window is open and resume it on leaving,
  // no matter how it was closed.
  useEffect(() => {
    fetchNui("previewPaused", { paused: true });
    return () => {
      fetchNui("previewPaused", { paused: false });
    };
  }, []);

  // ESC leads back to the garage instead of leaving the NUI focus hanging.
  useEffect(() => {
    function onKey(e) {
      if (e.key === "Escape") onClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  // Debounce the search input: a query over the whole impound table on
  // every key press loads the DB for nothing.
  useEffect(() => {
    const timer = setTimeout(() => {
      setPage(1);
      setQuery(search.trim());
    }, 300);
    return () => clearTimeout(timer);
  }, [search]);

  useEffect(() => {
    let alive = true;
    setLoading(true);
    fetchNui("impoundAdminList", { garageId, page, search: query }).then(
      (res) => {
        if (!alive) return;
        if (res?.ok) {
          setData(res);
          // The server corrects the page when the number of hits shrinks
          // (e.g. because someone released a vehicle meanwhile).
          if (res.page && res.page !== page) setPage(res.page);
        } else {
          setData(EMPTY);
        }
        setLoading(false);
      },
    );
    return () => {
      alive = false;
    };
  }, [garageId, page, query, stock]);

  async function release(v) {
    setBusyPlate(v.plate);
    await fetchNui("impoundReleaseByCop", { plate: v.plate });
    setBusyPlate(null);
    setData((d) => ({
      ...d,
      vehicles: d.vehicles.map((x) =>
        x.plate === v.plate ? { ...x, released: 1 } : x,
      ),
    }));
    showToast(t("ui_admin_released", { plate: v.plate }), "success");
  }

  // Take the vehicle out to work on it (trunk, moving it). It stays
  // impounded: whoever leaves it in the lot again parks it back into the
  // impound.
  async function unpark(v) {
    setBusyPlate(v.plate);
    onClose();
    await fetchNui("impoundCopUnpark", { garageId, plate: v.plate });
  }

  /**
   * Is the vehicle in the lot where the officer is right now?
   * Taking it out only works there, the list shows everything.
   * Without a lot (old data) it can be picked up anywhere.
   */
  function sameLot(v) {
    return !v.impound_garage_id || v.impound_garage_id === garageId;
  }

  const { vehicles, total, pages, canSearchModel } = data;
  const from = total === 0 ? 0 : (page - 1) * (data.pageSize || 25) + 1;
  const to = Math.min(total, from + vehicles.length - 1);
  const firstLoad = loading && vehicles.length === 0;

  return (
    <div className="garage-center">
      <section
        className={`te-panel te-panel--wide te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={t("ui_admin_title")}
      >
        <Masthead
          icon="shield"
          title={t("ui_admin_title")}
          sub={
            firstLoad
              ? t("ui_admin_loading")
              : t(total === 1 ? "ui_admin_count_one" : "ui_admin_count_many", { count: total })
          }
          onClose={onClose}
          closeLabel={t("ui_back_to_garage")}
        />

        <div className="garage-toolbar">
          <SearchField
            value={search}
            onChange={setSearch}
            autoFocus
            label={t("ui_admin_search_label")}
            placeholder={
              canSearchModel
                ? t("ui_admin_search_model")
                : t("ui_admin_search")
            }
          />
          {search && (
            <button
              type="button"
              className="te-btn te-btn--ghost"
              onClick={() => setSearch("")}
            >
              <span>{t("ui_search_clear")}</span>
            </button>
          )}
        </div>

        <div className="te-table-wrap" aria-busy={loading}>
          {!loading && vehicles.length === 0 ? (
            <Empty
              icon={query ? "search" : "lock"}
              title={
                query
                  ? t("ui_search_no_hit", { query })
                  : t("ui_admin_empty_title")
              }
              text={
                query
                  ? t("ui_admin_no_hit_text")
                  : t("ui_admin_empty_text")
              }
            />
          ) : (
            <table className="te-table">
              <thead>
                <tr>
                  <th>{t("ui_col_plate")}</th>
                  <th>{t("ui_col_vehicle")}</th>
                  <th>{t("ui_col_location")}</th>
                  <th>{t("ui_field_reason")}</th>
                  <th>{t("ui_col_impounded")}</th>
                  <th>{t("ui_col_status")}</th>
                  <th className="garage-td-num">{t("ui_field_fee")}</th>
                  <th aria-label={t("ui_col_actions")} />
                </tr>
              </thead>
              <tbody>
                {firstLoad
                  ? Array.from({ length: 8 }, (_, i) => (
                      <tr key={i}>
                        {Array.from({ length: COLUMNS }, (_, j) => (
                          <td key={j}>
                            <div
                              className="te-skeleton"
                              style={{ height: "0.75rem", width: `${[4.5, 8, 6, 9, 7, 5.5, 3.5, 9][j]}rem` }}
                            />
                          </td>
                        ))}
                      </tr>
                    ))
                  : vehicles.map((v) => {
                      const st = statusOf(v);
                      const released = isTrue(v.released);
                      const model = vehicleModel(v);
                      const title = vehicleTitle(v);
                      const busy = busyPlate === v.plate;
                      return (
                        <tr key={v.plate}>
                          <td>
                            <span className="te-plate">{v.plate}</span>
                          </td>
                          <td>
                            <div className="te-table__primary">{title}</div>
                            {/* Always show the model: with a nickname the
                                heading says nothing about what the officer
                                has to look for. */}
                            {model && model !== title && (
                              <div className="te-table__secondary">{model}</div>
                            )}
                          </td>
                          <td>{v.impound_garage_label || <span className="garage-td-muted">{t("ui_admin_no_lot")}</span>}</td>
                          <td>
                            <div className="garage-td-reason" title={v.reason}>
                              {v.reason}
                            </div>
                          </td>
                          <td className="te-num">{formatDate(v.impounded_at)}</td>
                          <td>
                            <StatusChip
                              {...st}
                              title={v.release_at ? t("ui_admin_free_from", { date: formatDate(v.release_at) }) : undefined}
                            />
                          </td>
                          <td className="garage-td-num">
                            {v.fee != null ? (
                              <span className="te-num">{formatMoney(v.fee)}</span>
                            ) : (
                              <span className="garage-td-muted">{t("ui_drive_default")}</span>
                            )}
                          </td>
                          <td>
                            <div className="te-table__actions">
                              <button
                                type="button"
                                className="te-btn te-btn--ghost te-btn--sm"
                                disabled={busy || !sameLot(v)}
                                title={
                                  sameLot(v)
                                    ? t("ui_admin_unpark_title")
                                    : t("ui_garage_in_impound_at", { where: v.impound_garage_label || t("ui_release_other_impound") })
                                }
                                onClick={() => unpark(v)}
                              >
                                <span>{t("ui_unpark")}</span>
                              </button>
                              {/* Secondary per row: green exists exactly once
                                  per view, not twenty-five times. */}
                              <button
                                type="button"
                                className="te-btn te-btn--secondary te-btn--sm"
                                disabled={released || busy}
                                onClick={() => release(v)}
                              >
                                <span>
                                  {busy ? t("ui_admin_releasing") : released ? t("ui_release_released_tag") : t("ui_admin_release")}
                                </span>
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

        <footer className="garage-foot">
          <span className="te-meta">
            {total > 0 ? (
              <>
                <span className="te-num">
                  {from}–{to}
                </span>{" "}
                {t("ui_admin_of")} <span className="te-num">{total}</span>
              </>
            ) : (
              t("ui_admin_no_entries")
            )}
          </span>
          <div className="garage-pager">
            <button
              type="button"
              className="te-btn te-btn--secondary te-btn--sm"
              disabled={page <= 1 || loading}
              onClick={() => setPage((p) => Math.max(1, p - 1))}
            >
              <span>{t("ui_back")}</span>
            </button>
            <span className="te-meta">
              {t("ui_admin_page")} <span className="te-num">{page} / {pages}</span>
            </span>
            <button
              type="button"
              className="te-btn te-btn--secondary te-btn--sm"
              disabled={page >= pages || loading}
              onClick={() => setPage((p) => Math.min(pages, p + 1))}
            >
              <span>{t("ui_next")}</span>
            </button>
          </div>
        </footer>

        <Toasts toast={toast} />
      </section>
    </div>
  );
}
