import { useCallback, useEffect, useState } from "react";
import {
  mockFleetList,
  mockImpoundAdminList,
  mockMyVehicles,
  mockResolveModel,
  mockVehicles,
} from "../mock/mockData";

export function isEnvBrowser() {
  return !window.invokeNative;
}

function resourceName() {
  return window.GetParentResourceName
    ? window.GetParentResourceName()
    : "te_garage";
}

// Mock answers per NUI callback name, so `npm run dev` fills all tabs
// with plausible data without FiveM.
const MOCKS = {
  locale: () => ({ language: "en" }),
  list: () => ({ ok: true, vehicles: mockVehicles }),
  myVehicles: () => ({ ok: true, vehicles: mockMyVehicles }),
  setWaypoint: () => ({ ok: true }),
  preview: () => ({ ok: true }),
  fleetList: () => mockFleetList,
  fleetResolveModel: (data) => mockResolveModel(data.model),
  fleetAdd: (data) => ({
    ok: true,
    plates: Array.from(
      { length: Number(data.count) || 1 },
      (_, i) =>
        `${(data.platePrefix || "FLT").slice(0, 5)}${String(i + 1).padStart(3, "0")}`,
    ),
  }),
  fleetUpdate: () => ({ ok: true }),
  fleetMove: () => ({ ok: true }),
  fleetRemove: () => ({ ok: true }),
  impoundAdminList: (data) => mockImpoundAdminList(data),
  impoundReleaseByCop: () => ({ ok: true }),
  previewPaused: () => ({ ok: true }),
  rename: (data) => ({ ok: true, nickname: data.nickname || null }),
  unpark: () => ({ ok: true }),
  park: () => ({ ok: true }),
  impoundRelease: () => ({ ok: true }),
  close: () => ({ ok: true }),
};

/**
 * Calls a NUI callback in Lua (counterpart of RegisterNUICallback).
 * In the browser (no FiveM) the matching mock answer is returned instead,
 * after a short artificial delay.
 */
export async function fetchNui(eventName, data = {}) {
  if (isEnvBrowser()) {
    await new Promise((r) => setTimeout(r, 180));
    const mock = MOCKS[eventName];
    return mock ? mock(data) : {};
  }

  const resp = await fetch(`https://${resourceName()}/${eventName}`, {
    method: "POST",
    headers: { "Content-Type": "application/json; charset=UTF-8" },
    body: JSON.stringify(data),
  });
  return await resp.json();
}

/**
 * Subscribes to `SendNUIMessage({ action, ... })` messages from Lua.
 * handler is called with the whole message.data object when
 * data.action === action.
 */
export function useNuiEvent(action, handler) {
  useEffect(() => {
    function onMessage(event) {
      const data = event.data;
      if (!data || data.action !== action) return;
      handler(data);
    }
    window.addEventListener("message", onMessage);
    return () => window.removeEventListener("message", onMessage);
  }, [action, handler]);
}

/**
 * Counts the stock changes the server reports for the open garage. As an
 * effect dependency it loads the list again.
 */
export function useStockVersion() {
  const [version, setVersion] = useState(0);
  useNuiEvent(
    "stockChanged",
    useCallback(() => setVersion((v) => v + 1), []),
  );
  return version;
}
