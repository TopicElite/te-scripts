import { useEffect, useState } from "react";
import { useEntered } from "../hooks/useTe";
import { Masthead, StatusChip } from "./ui";
import { t } from "../hooks/useLocale";

const place = (n) => t("ui_slot_short", { slot: String(n).padStart(2, "0") });

function freeText(free, total) {
  if (free <= 0) return t("ui_full");
  return t("ui_free_of", { free, total });
}

export default function HallDrivePicker({ pick, onPick, onClose }) {
  const entered = useEntered();
  const floors = pick.floors || [{ floor: 1, free: 1, total: 1 }];
  const drives = pick.drives || [];
  const chooseFloor = floors.length > 1;
  const [floorIdx, setFloorIdx] = useState(chooseFloor ? null : 0);

  useEffect(() => {
    function onKey(e) {
      if (e.key !== "Escape") return;
      if (chooseFloor && floorIdx !== null) setFloorIdx(null);
      else onClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose, chooseFloor, floorIdx]);

  const pickFloor = (idx) => {
    if (drives.length < 2) onPick({ floor: floors[idx].floor, index: 0 });
    else setFloorIdx(idx);
  };

  const floor = floorIdx !== null ? floors[floorIdx] : null;
  const title = floor ? t("ui_drive_pick_entrance") : t("ui_drive_pick_floor");
  const sub = floor && chooseFloor ? `${pick.hall} · ${t("ui_floor", { floor: floor.floor })}` : pick.hall;

  return (
    <div className="garage-center">
      <section
        className={`te-panel te-panel--hall te-panel--halltool te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={title}
      >
        <Masthead icon="car" title={title} sub={sub} onClose={onClose}>
          {floor && chooseFloor && (
            <button type="button" className="te-btn te-btn--ghost te-btn--sm" onClick={() => setFloorIdx(null)}>
              {t("ui_back")}
            </button>
          )}
        </Masthead>
        <div className="te-panel__body">
          <div className="te-panel__content">
            <div className="te-list hall-visitors__list">
              {!floor &&
                floors.map((f, idx) => {
                  const full = f.free <= 0;
                  return (
                    <button
                      key={f.floor}
                      type="button"
                      className="te-item hall-tool__row"
                      disabled={full}
                      aria-disabled={full}
                      onClick={() => pickFloor(idx)}
                    >
                      <div className="te-item__main">
                        <div className="te-item__title te-truncate">{t("ui_floor", { floor: f.floor })}</div>
                        <div className="te-muted te-truncate">{f.new ? t("ui_drive_new_floor") : freeText(f.free, f.total)}</div>
                      </div>
                      <StatusChip text={full ? t("ui_full") : t("ui_free", { free: f.free })} tone={full ? "alert" : undefined} />
                    </button>
                  );
                })}
              {floor && (
                <>
                  <button
                    type="button"
                    className="te-item hall-tool__row"
                    onClick={() => onPick({ floor: floor.floor, index: 0 })}
                  >
                    <div className="te-item__main">
                      <div className="te-item__title te-truncate">{t("ui_drive_auto")}</div>
                      <div className="te-muted te-truncate">{t("ui_drive_auto_text")}</div>
                    </div>
                    <StatusChip text={t("ui_drive_default")} />
                  </button>
                  {drives.map((d) => {
                    const free = d.free ? d.free[floorIdx] || 0 : 0;
                    const full = d.count > 0 && free <= 0;
                    const range = d.count
                      ? d.from === d.to
                        ? place(d.from)
                        : t("ui_slot_range", { from: place(d.from), to: place(d.to) })
                      : t("ui_drive_no_slots");
                    return (
                      <button
                        key={d.index}
                        type="button"
                        className="te-item hall-tool__row"
                        disabled={full}
                        aria-disabled={full}
                        onClick={() => onPick({ floor: floor.floor, index: d.index })}
                      >
                        <div className="te-item__main">
                          <div className="te-item__title te-truncate">{d.label}</div>
                          <div className="te-muted te-truncate">{range}</div>
                        </div>
                        {d.count > 0 && <StatusChip text={full ? t("ui_full") : t("ui_free", { free })} tone={full ? "alert" : undefined} />}
                      </button>
                    );
                  })}
                </>
              )}
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
