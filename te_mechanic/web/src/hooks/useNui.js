import { useEffect, useRef } from 'react'
import { mockOrders, mockWorkshop, mockMissingParts, mockColleagues, mockStorage, mockServiceBook, mockDiscounts, mockVehicleMenu, mockTows } from '../mock/mockData'

export function isEnvBrowser() {
  return !window.invokeNative
}

function resourceName() {
  return window.GetParentResourceName ? window.GetParentResourceName() : 'te_mechanic'
}

const MOCKS = {
  listOrders: () => ({ ok: true, orders: mockOrders }),
  myOrders: () => ({ ok: true, orders: mockOrders.slice(0, 1) }),
  acceptOrder: ({ orderId }) => ({ ok: true, order: patch(orderId, { state: 'accepted' }) }),
  releaseOrder: ({ orderId }) => ({ ok: true, order: patch(orderId, { state: 'open', mechanic: null }) }),
  completeOrder: ({ orderId }) => ({ ok: true, order: patch(orderId, { state: 'done' }) }),
  cancelOrder: ({ orderId }) => ({ ok: true, order: patch(orderId, { state: 'cancelled' }) }),
  handOverOrder: ({ orderId }) => ({ ok: true, order: patch(orderId, {}) }),
  missingParts: () => ({ ok: true, missing: mockMissingParts }),
  orderForPlate: ({ plate }) => {
    const order = mockOrders.find((entry) => entry.plate === plate) ?? mockOrders[0]
    return order ? { ok: true, order } : { ok: false, reason: 'order.none_for_vehicle' }
  },
  stepAction: ({ action, orderId, index }) => mockStepAction(action, orderId, index),
  workshop: () => ({ ok: true, workshop: mockWorkshop }),
  colleagues: () => ({ ok: true, colleagues: mockColleagues }),
  storage: () => ({ ok: true, ...mockStorage }),
  orderSupply: () => ({ ok: true, order: { id: 9, cost: 4000, deliveryMin: 15 } }),
  collectSupply: () => ({ ok: true, items: {} }),
  serviceBook: ({ plate }) => ({ ok: true, plate, ...mockServiceBook }),
  discounts: () => ({ ok: true, discounts: mockDiscounts, max: 50 }),
  setAgreedDiscount: (entry) => ({
    ok: true,
    discounts: [...mockDiscounts, { ...entry, id: mockDiscounts.length + 1 }],
  }),
  removeAgreedDiscount: ({ id }) => ({
    ok: true,
    discounts: mockDiscounts.filter((entry) => entry.id !== id),
  }),
  nearestPlate: () => ({ ok: true, plate: 'TE 12 345' }),
  drafts: () => ({ ok: true, drafts: [] }),
  saveDraft: () => ({ ok: true, draft: { id: 1, code: 'AB23CD45' } }),
  loadDraftCode: () => ({ ok: true, services: ['spoiler'] }),
  catalogPreview: () => ({ ok: true }),
  catalogCompare: () => ({ ok: true }),
  catalogSubmit: () => ({ ok: true }),
  catalogClose: () => ({ ok: true }),
  close: () => ({ ok: true }),
  // Vehicle menu in the browser: what Lua sends after an action
  // ('vehicleMenuUpdate') is sent by the mock here - otherwise no switch
  // moves.
  carTuning: ({ fields }) => {
    Object.assign(mockVehicleMenu.tuning, fields ?? {})
    pushVehicleMenu()
    return { ok: true }
  },
  carNeonAnimation: ({ id }) => {
    const running = mockVehicleMenu.neonAnimation
    mockVehicleMenu.neonAnimation = !id || id === running ? null : id
    pushVehicleMenu()
    return { ok: true, running: mockVehicleMenu.neonAnimation }
  },
  // The tow flow in the browser. 'towAccept' and 'towRelease' send the new
  // state back AND as 'update' afterwards - in game Lua does exactly that
  // (client/ui/nui.lua, Nui.refresh).
  towAccept: ({ plate }) => {
    mockTowState.carrying = plate
    mockTows.forEach((tow) => { tow.mine = tow.plate === plate })
    pushTows()
    return { ok: true, tows: mockTows, carrying: plate }
  },
  towRelease: () => {
    mockTowState.carrying = null
    mockTows.forEach((tow) => { tow.mine = false })
    pushTows()
    return { ok: true, tows: mockTows, carrying: null }
  },
  towSubmit: () => ({ ok: true }),
  towCallClose: () => ({ ok: true }),
  openStash: () => ({ ok: true }),
  carNeonPreview: () => {
    if (!mockVehicleMenu.tuning.rgb_state?.enabled) return { ok: false, reason: 'vehicle.neon_off_hint' }
    mockVehicleMenu.neonAnimation = 'preview'
    pushVehicleMenu()
    return { ok: true, running: 'preview' }
  },
}

// What the mechanic is dragging in the browser right now. In game Lua knows.
const mockTowState = { carrying: null }

function pushTows() {
  const tows = mockTows.map((tow) => ({ ...tow }))
  setTimeout(() => window.postMessage({
    action: 'update',
    tows,
    carrying: mockTowState.carrying,
    workshop: { atStorage: true },
  }, '*'), 0)
}

function pushVehicleMenu() {
  const menu = { ...mockVehicleMenu, tuning: { ...mockVehicleMenu.tuning } }
  setTimeout(() => window.postMessage({ action: 'vehicleMenuUpdate', menu }, '*'), 0)
}

function patch(orderId, fields) {
  const order = mockOrders.find((entry) => entry.id === orderId)
  if (!order) return null
  Object.assign(order, fields)
  return { ...order }
}

const NEXT_STATE = {
  start: 'active',
  finish: 'done',
  reset: 'pending',
  skip: 'skipped',
}

function mockStepAction(action, orderId, index) {
  const order = mockOrders.find((entry) => entry.id === orderId)
  if (!order) return { ok: false, reason: 'order.not_found' }

  const step = order.steps[index - 1]
  if (!step) return { ok: false, reason: 'general.internal_error' }

  step.state = NEXT_STATE[action] ?? step.state
  return { ok: true, order: { ...order }, step: { ...step } }
}

export async function fetchNui(eventName, data = {}) {
  if (isEnvBrowser()) {
    await new Promise((resolve) => setTimeout(resolve, 140))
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
