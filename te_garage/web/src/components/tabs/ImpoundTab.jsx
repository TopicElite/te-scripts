import { useEffect, useState } from "react";
import { fetchNui, useStockVersion } from "../../hooks/useNui";
import { useVehicleSelection } from "../../hooks/useVehicleSelection";
import VehicleItem from "../VehicleItem";
import { Empty, SkeletonList } from "../ui";
import { formatDate, formatMoney, isTrue, releaseState } from "../../impound";
import { t } from "../../hooks/useLocale";

/**
 * Which of your own vehicles stand in this impound, the player's view.
 * Nobody may release them here, but you can pick them up once the period
 * has expired or an officer has released the vehicle.
 */
export default function ImpoundTab({ garageId, onClose }) {
  const stock = useStockVersion();
  const [loading, setLoading] = useState(true);
  const [vehicles, setVehicles] = useState([]);
  const [busy, setBusy] = useState(false);
  // Seconds since the list was loaded. The remaining times come computed
  // from the server (the DB knows the time zone, the client does not); here
  // we only count on locally, so "3 min left" does not freeze with the panel
  // open and unlocks by itself when the period ends.
  const [elapsed, setElapsed] = useState(0);
  const { plate, toggle } = useVehicleSelection(vehicles);

  useEffect(() => {
    let alive = true;
    fetchNui("list", { garageId }).then((res) => {
      if (!alive) return;
      setVehicles(res?.ok ? res.vehicles : []);
      setElapsed(0);
      setLoading(false);
    });
    return () => {
      alive = false;
    };
  }, [garageId, stock]);

  // Hangs on unmount: a closed panel stops ticking.
  useEffect(() => {
    const timer = setInterval(() => setElapsed((e) => e + 1), 1000);
    return () => clearInterval(timer);
  }, []);

  function stateOf(v) {
    return releaseState(v, (Number(v.seconds_left) || 0) - elapsed, garageId);
  }

  async function release(v) {
    setBusy(true);
    onClose();
    await fetchNui("impoundRelease", { garageId, plate: v.plate });
  }

  if (loading) return <SkeletonList rows={2} />;
  if (vehicles.length === 0) {
    return (
      <Empty
        icon="lock"
        title={t("ui_impound_empty_title")}
        text={t("ui_impound_empty_text")}
      />
    );
  }

  return (
    <div className="te-list garage-list">
      {vehicles.map((v) => {
        const state = stateOf(v);
        const fee = Number(v.fee) || 0;
        return (
          <VehicleItem
            key={v.plate}
            v={v}
            expanded={v.plate === plate}
            status={{ text: state.tag, tone: state.tone, title: state.text }}
            onToggle={toggle}
            action={{
              label: fee > 0 ? t("ui_impound_pay", { fee: formatMoney(fee) }) : t("ui_impound_free"),
              busyLabel: t("ui_impound_releasing"),
              busy,
              disabled: !state.free,
              // The reason belongs to the button: whoever points at a locked
              // button looks for the explanation there.
              title: state.free ? undefined : state.text,
              onClick: () => release(v),
            }}
          >
            <dl className="te-kv">
              {v.reason && (
                <>
                  <dt>{t("ui_field_reason")}</dt>
                  <dd>{v.reason}</dd>
                </>
              )}
              <dt>{t("ui_col_status")}</dt>
              <dd>{state.text}</dd>
              {v.impound_garage_label && (
                <>
                  <dt>{t("ui_col_location")}</dt>
                  <dd>{v.impound_garage_label}</dd>
                </>
              )}
              {!state.free && !isTrue(v.permanent) && isTrue(v.has_record) && (
                <>
                  <dt>{t("ui_field_free_from")}</dt>
                  <dd className="te-num">{formatDate(v.release_at)}</dd>
                </>
              )}
              <dt>{t("ui_field_fee")}</dt>
              {fee > 0 ? (
                <dd className="te-num">{formatMoney(fee)}</dd>
              ) : (
                <dd>{t("ui_none")}</dd>
              )}
            </dl>
          </VehicleItem>
        );
      })}
    </div>
  );
}
