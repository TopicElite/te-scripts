import { useEffect, useRef } from 'react'

// Does the page run in the game or in a normal browser (preview)?
//
// Do NOT rely on 'window.invokeNative' alone: FiveM does not always inject
// the function before the page's scripts run; the NUI would then load as
// "browser", with the sample scene and mocks instead of Lua. In game the page
// always lives under
// https://cfx-nui-<resource>/ or nui://; that is there from the start.
const IN_GAME =
  /^cfx-nui-/.test(window.location.hostname) ||
  window.location.protocol === 'nui:' ||
  !!window.invokeNative ||
  typeof window.GetParentResourceName === 'function'

export function isEnvBrowser() {
  return !IN_GAME
}

function resourceName() {
  return window.GetParentResourceName ? window.GetParentResourceName() : 'te_hud'
}

// Answers for the browser, one entry per callback.
const MOCKS = {}

export function registerMock(name, handler) {
  MOCKS[name] = handler
}

export async function fetchNui(eventName, data = {}) {
  if (isEnvBrowser()) {
    const mock = MOCKS[eventName]
    return mock ? mock(data) : { ok: true }
  }

  const response = await fetch(`https://${resourceName()}/${eventName}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json; charset=UTF-8' },
    body: JSON.stringify(data),
  })
  return await response.json()
}

export function useNuiEvent(action, handler) {
  const savedHandler = useRef(handler)
  savedHandler.current = handler

  useEffect(() => {
    function onMessage(event) {
      const data = event.data
      if (!data || data.action !== action) return
      savedHandler.current(data)
    }

    window.addEventListener('message', onMessage)
    return () => window.removeEventListener('message', onMessage)
  }, [action])
}

// For the browser and for tests: feed in a message the way Lua would send it.
export function emitNui(action, payload = {}) {
  window.postMessage({ action, ...payload }, '*')
}
