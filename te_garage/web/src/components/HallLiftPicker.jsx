import { useEffect } from "react";
import { useEntered } from "../hooks/useTe";
import { Masthead, StatusChip } from "./ui";
import { t } from "../hooks/useLocale";

export default function HallLiftPicker({ lift, onPick, onClose }) {
  const entered = useEntered();

  useEffect(() => {
    function onKey(e) {
      if (e.key === "Escape") onClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [onClose]);

  const floors = Array.from({ length: lift.floors }, (_, i) => i + 1);

  return (
    <div className="garage-center">
      <section
        className={`te-panel te-panel--hall te-panel--halltool te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={t("ui_lift_title")}
      >
        <Masthead icon="car" title={t("ui_lift_title")} sub={t("ui_floor_of", { floor: lift.current, floors: lift.floors })} onClose={onClose} />
        <div className="te-panel__body">
          <div className="te-panel__content">
            <div className="te-list hall-visitors__list">
              {floors.map((f) => {
                const here = f === lift.current;
                const count = lift.counts?.[f] || 0;
                return (
                  <button
                    key={f}
                    type="button"
                    className={`te-item hall-tool__row ${here ? "is-selected" : ""}`}
                    disabled={here}
                    onClick={() => onPick(f)}
                  >
                    <div className="te-item__main">
                      <div className="te-item__title te-truncate">{t("ui_floor", { floor: f })}</div>
                      <div className="te-muted te-truncate">
                        {t(count === 1 ? "ui_vehicles_one" : "ui_vehicles_many", { count })}
                      </div>
                    </div>
                    {here && <StatusChip text={t("ui_lift_you_are_here")} />}
                  </button>
                );
              })}
            </div>
          </div>
        </div>
      </section>
    </div>
  );
}
