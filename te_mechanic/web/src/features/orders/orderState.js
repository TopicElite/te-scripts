import { t } from '../../hooks/useLocale'

// Labels come from the locale files ('orders.state.*', 'orders.payment.*').
const STATES = ['open', 'accepted', 'working', 'done', 'billed', 'cancelled']
const PAYMENTS = ['pending', 'paid', 'declined', 'recalled']

export const STATE_TONE = {
  open: 'neutral',
  accepted: 'neutral',
  working: 'neutral',
  done: 'good',
  billed: 'good',
  cancelled: 'bad',
}

export const PAYMENT_TONE = {
  pending: 'warn',
  paid: 'good',
  declined: 'bad',
  recalled: 'bad',
}

export function stateLabel(order) {
  if (order.state === 'billed' && PAYMENTS.includes(order.payment)) return t(`orders.payment.${order.payment}`)
  return STATES.includes(order.state) ? t(`orders.state.${order.state}`) : order.state
}

export function stateTone(order) {
  if (order.state === 'billed' && PAYMENT_TONE[order.payment]) return PAYMENT_TONE[order.payment]
  return STATE_TONE[order.state]
}

export const STEP_TONE = {
  pending: '',
  active: 'active',
  done: 'done',
  skipped: 'skipped',
  blocked: 'blocked',
}

export function progress(steps) {
  if (!steps?.length) return 0

  const finished = steps.filter(
    (step) => step.state === 'done' || step.state === 'skipped',
  ).length

  return Math.round((finished / steps.length) * 100)
}

export function isEditable(order) {
  return order.state !== 'billed' && order.state !== 'cancelled'
}

// How long an action "runs" at most before the card can be used again
// (milliseconds).
//
// fetchNui waits for Lua's answer and has NO time limit. If a Lua callback
// hangs - it waits itself for another resource that does not answer -, that
// answer never comes, 'busy' stays true and every button of the card is
// greyed out. That is how "Bill again" was not clickable although the order
// was DONE.
//
// Measured generously: completing bills in one go, with several server
// calls back and forth. The limit is the emergency exit, not the rule.
const ACTION_TIMEOUT_MS = 20000
const TICK_MS = 1000

// A page that shows this one in a frame (the workshop app of te_tablet) may ask
// the player before it passes the call on, and says so in window.teHostAsking.
// The player's thinking time is not silence of the server.
function silence(ms) {
  let timer = null
  const over = new Promise((resolve) => {
    let quiet = 0
    timer = setInterval(() => {
      quiet = globalThis.teHostAsking ? 0 : quiet + TICK_MS
      if (quiet >= ms) resolve({ ok: false, reason: 'app.no_answer', timedOut: true })
    }, TICK_MS)
  })
  return { over, stop: () => clearInterval(timer) }
}

/**
 * Run an action and release 'busy' under ALL circumstances - even when Lua
 * does not answer or the call throws.
 *
 * @param {(value: boolean) => void} setBusy
 * @param {() => Promise<any>} run
 * @returns {Promise<any>} the answer, or a substitute answer with a reason
 */
export async function withBusy(setBusy, run) {
  setBusy(true)

  const limit = silence(ACTION_TIMEOUT_MS)

  try {
    return await Promise.race([run(), limit.over])
  } catch (error) {
    return { ok: false, reason: 'app.error' }
  } finally {
    limit.stop()
    setBusy(false)
  }
}

// The first step still open - or null when everything is done.
//
// The index counts from 1, because that is where it goes back to: Lua tables
// start at 1, and the server looks the step up with exactly that.
//
// It lives here and not in one of the two views because BOTH need it - the
// order board in the tablet and the order card at the vehicle.
export function firstOpenStep(order) {
  const steps = order?.steps ?? []

  for (let i = 0; i < steps.length; i += 1) {
    if (steps[i].state !== 'done' && steps[i].state !== 'skipped') return i + 1
  }

  return null
}
