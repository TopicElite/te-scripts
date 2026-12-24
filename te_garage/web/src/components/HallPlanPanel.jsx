import { useCallback, useEffect, useMemo, useState } from "react";
import { fetchNui } from "../hooks/useNui";
import { useEntered, useToast } from "../hooks/useTe";
import { reasonMessage } from "../reasonMessages";
import { Icon } from "./icons";
import { Empty, Masthead, Toasts } from "./ui";
import HallStyleView from "./HallStyleView";
import HallVisitorsView from "./HallVisitorsView";
import { formatMoney as money } from "../impound";
import { t } from "../hooks/useLocale";

const slotLabel = (slot) => t("ui_slot_short", { slot: String(slot).padStart(2, "0") });

export default function HallPlanPanel({ plan: initial, onClose }) {
  const entered = useEntered();
  const [toast, showToast] = useToast();
  const [plan, setPlan] = useState(initial);
  const [floor, setFloor] = useState(initial.floor || 1);
  const [picked, setPicked] = useState(null);
  const [over, setOver] = useState(null);
  const [busy, setBusy] = useState(false);
  const [view, setView] = useState("slots");

  const views = useMemo(() => {
    const list = [{ id: "slots", label: t("ui_plan_slots") }];
    if (plan.styles) list.push({ id: "style", label: t("ui_plan_style") });
    if (plan.owner && !plan.shared) list.push({ id: "visitors", label: t("ui_plan_visitors") });
    return list;
  }, [plan.owner, plan.styles, plan.shared]);

  useEffect(() => {
    function onKey(e) {
      if (e.key !== "Escape") return;
      if (picked) setPicked(null);
      else onClose();
    }
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [picked, onClose]);

  const bySlot = useMemo(() => {
    const map = {};
    for (const s of plan.slots) if (s.floor === floor) map[s.slot] = s;
    return map;
  }, [plan, floor]);

  const countOn = useCallback(
    (f) => plan.slots.filter((s) => s.floor === f).length,
    [plan],
  );

  const arrange = useCallback(
    async (plate, slot) => {
      if (!plate || busy) return;
      setBusy(true);
      const res = await fetchNui("hallArrange", { plate, floor, slot });
      setBusy(false);
      setPicked(null);
      setOver(null);
      if (res?.ok && res.plan) setPlan((p) => ({ ...p, ...res.plan, floor }));
      else showToast(reasonMessage(res?.reason), "error");
    },
    [busy, floor, showToast],
  );

  const buyFloor = async () => {
    if (busy) return;
    setBusy(true);
    const res = await fetchNui("hallBuyFloor");
    setBusy(false);
    if (res?.ok && res.plan) {
      setPlan((p) => ({ ...p, ...res.plan, floor }));
      showToast(t("ui_plan_floor_bought", { floor: res.plan.floors }), "success");
    } else {
      showToast(reasonMessage(res?.reason), "error");
    }
  };

  const onTile = (slot) => {
    const car = bySlot[slot];
    if (picked) {
      if (picked !== car?.plate) arrange(picked, slot);
      else setPicked(null);
    } else if (car) {
      setPicked(car.plate);
    }
  };

  const dragProps = (plate) => ({
    draggable: true,
    onDragStart: (e) => {
      e.dataTransfer.setData("text/plain", plate);
      e.dataTransfer.effectAllowed = "move";
      setPicked(plate);
    },
    onDragEnd: () => setOver(null),
  });

  const dropProps = (slot) => ({
    onDragOver: (e) => {
      e.preventDefault();
      if (over !== slot) setOver(slot);
    },
    onDragLeave: () => setOver((o) => (o === slot ? null : o)),
    onDrop: (e) => {
      e.preventDefault();
      arrange(e.dataTransfer.getData("text/plain"), slot);
    },
  });

  const slots = Array.from({ length: plan.slotCount }, (_, i) => i + 1);

  return (
    <div className="garage-center">
      <section
        className={`te-panel te-panel--hall te-enter ${entered ? "te-enter--in" : ""}`}
        aria-label={t("ui_plan_slots")}
      >
        <Masthead
          icon="car"
          title={plan.title}
          sub={plan.hall || t("ui_garage")}
          onClose={onClose}
        >
          {views.length > 1 && (
            <div className="te-segment" role="tablist">
              {views.map((v) => (
                <button
                  key={v.id}
                  type="button"
                  role="tab"
                  aria-selected={v.id === view}
                  className={v.id === view ? "is-active" : ""}
                  onClick={() => setView(v.id)}
                >
                  {v.label}
                </button>
              ))}
            </div>
          )}
        </Masthead>
        {view === "style" && (
          <div className="te-panel__body">
            <div className="te-panel__content">
              <HallStyleView
                plan={plan}
                onPlan={(p) => setPlan((old) => ({ ...old, ...p, floor }))}
                showToast={showToast}
              />
            </div>
          </div>
        )}
        {view === "visitors" && (
          <div className="te-panel__body">
            <div className="te-panel__content">
              <HallVisitorsView showToast={showToast} />
            </div>
          </div>
        )}
        {view === "slots" && (
        <div className="te-panel__body">
          <aside className="te-sidebar">
            <div className="te-sidebar__head">
              <span className="te-label">{t("ui_plan_loose")}</span>
              <span className="te-sidebar__count">{plan.loose.length}</span>
            </div>
            {plan.loose.length === 0 ? (
              <Empty icon="check" title={t("ui_plan_loose_empty")} />
            ) : (
              <div className="te-list hall-loose">
                {plan.loose.map((v) => (
                  <div
                    key={v.plate}
                    role="button"
                    tabIndex={0}
                    className={`te-item ${picked === v.plate ? "is-selected" : ""}`}
                    onClick={() => setPicked(picked === v.plate ? null : v.plate)}
                    {...dragProps(v.plate)}
                  >
                    <div className="te-item__main">
                      <div className="te-item__title te-truncate">{v.name}</div>
                      <div className="te-item__sub">
                        <span className="te-plate">{v.plate}</span>
                        {v.big && <span className="te-item__sub-text">{t("ui_plan_too_big")}</span>}
                      </div>
                    </div>
                  </div>
                ))}
              </div>
            )}
          </aside>

          <div className="te-panel__content">
            {(plan.floors > 1 || typeof plan.floorPrice === "number") && (
              <div className="te-tabs hall-floors" role="tablist">
                {Array.from({ length: plan.floors }, (_, i) => i + 1).map((f) => (
                  <button
                    key={f}
                    type="button"
                    role="tab"
                    className="te-tab"
                    aria-selected={f === floor}
                    onClick={() => {
                      setFloor(f);
                      setOver(null);
                    }}
                  >
                    {t("ui_floor", { floor: f })}
                    <span className="te-tab__count">{countOn(f)}</span>
                  </button>
                ))}
                {typeof plan.floorPrice === "number" && (
                  <button
                    type="button"
                    className="te-btn te-btn--secondary te-btn--sm hall-floors__buy"
                    disabled={busy}
                    onClick={buyFloor}
                  >
                    {t("ui_plan_buy_floor", { price: money(plan.floorPrice) })}
                  </button>
                )}
              </div>
            )}

            {plan.slotCount === 0 ? (
              <Empty
                icon="pin"
                title={t("ui_plan_no_slots_title")}
                text={t("ui_plan_no_slots_text")}
              />
            ) : (
              <div className="te-tiles hall-slots" aria-busy={busy}>
                {slots.map((slot) => {
                  const car = bySlot[slot];
                  const cls = [
                    "te-tile",
                    "hall-slot",
                    car ? "" : "is-free",
                    car && picked === car.plate ? "is-selected" : "",
                    over === slot ? "is-target" : "",
                  ]
                    .filter(Boolean)
                    .join(" ");
                  return (
                    <div
                      key={slot}
                      role="button"
                      tabIndex={0}
                      className={cls}
                      onClick={() => onTile(slot)}
                      {...dropProps(slot)}
                      {...(car ? dragProps(car.plate) : {})}
                    >
                      <div className="te-tile__body">
                        <div className="hall-slot__head">
                          <span className="te-num hall-slot__no">{slotLabel(slot)}</span>
                          {car && <span className="te-plate">{car.plate}</span>}
                        </div>
                        <div className="te-tile__name te-truncate">
                          {car ? car.name : t("ui_plan_free")}
                        </div>
                      </div>
                    </div>
                  );
                })}
              </div>
            )}

            <div className="garage-foot">
              <span className="te-muted">
                {picked ? (
                  <>
                    <Icon name="transfer" /> {t("ui_plan_pick_target")}
                  </>
                ) : (
                  t("ui_plan_hint")
                )}
              </span>
            </div>
          </div>
        </div>
        )}
        <Toasts toast={toast} />
      </section>
    </div>
  );
}
