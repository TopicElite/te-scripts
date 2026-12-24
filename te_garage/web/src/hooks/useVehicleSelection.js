import { useCallback, useEffect, useMemo, useState } from "react";
import { fetchNui } from "./useNui";

/**
 * Selection in a vehicle list + live preview in the world.
 *
 * When the list changes (tab switch, reload) the first vehicle is selected
 * automatically, so there is never an empty stage on the right. If the
 * selected plate is still in the new list we keep it – otherwise e.g. the
 * selection would jump away after renaming.
 */
export function useVehicleSelection(vehicles, isSelectable) {
  const [plate, setPlate] = useState(null);

  const select = useCallback((v) => {
    if (!v) return;
    setPlate(v.plate);
    fetchNui("preview", { plate: v.plate });
  }, []);

  useEffect(() => {
    if (!vehicles || vehicles.length === 0) {
      setPlate(null);
      return;
    }
    // Skip rows that cannot be selected (e.g. vehicles taken out) –
    // otherwise the preselection lands on an entry you could not even click,
    // and the action below is locked from the start.
    const usable = isSelectable ? vehicles.filter(isSelectable) : vehicles;
    if (usable.length === 0) {
      setPlate(null);
      return;
    }

    const stillThere = plate && usable.some((v) => v.plate === plate);
    if (!stillThere) select(usable[0]);
    // plate deliberately not in the dependencies: otherwise every
    // selection would trigger the effect again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [vehicles, select]);

  // Expand/collapse: a second click on the same card closes it.
  const toggle = useCallback(
    (v) => {
      if (!v) return;
      if (v.plate === plate) {
        setPlate(null);
        return;
      }
      select(v);
    },
    [plate, select],
  );

  const selected = useMemo(
    () => (vehicles || []).find((v) => v.plate === plate) || null,
    [vehicles, plate],
  );

  return { selected, plate, select, toggle };
}
