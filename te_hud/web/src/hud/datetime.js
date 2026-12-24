import { hud } from '../store/hud'

/**
 * Date and time as text. The patterns come resolved from Lua (Config.Date,
 * shared/datetime.lua) as `config.datePattern` and `config.timePattern`.
 */
const DATE_TOKENS = /YYYY|YY|MM|M|DD|D/g
const TIME_TOKENS = /HH|H|hh|h|mm|A/g

export const DEFAULT_DATE = 'YYYY-MM-DD'
export const DEFAULT_TIME = 'HH:mm'

const two = (n) => String(n).padStart(2, '0')

export function dateText(date, pattern) {
  const parts = {
    YYYY: String(date.getFullYear()),
    YY: String(date.getFullYear()).slice(-2),
    MM: two(date.getMonth() + 1),
    M: String(date.getMonth() + 1),
    DD: two(date.getDate()),
    D: String(date.getDate()),
  }
  return (pattern || DEFAULT_DATE).replace(DATE_TOKENS, (token) => parts[token])
}

export function timeText(date, pattern) {
  const hours = date.getHours()
  const parts = {
    HH: two(hours),
    H: String(hours),
    hh: two(hours % 12 || 12),
    h: String(hours % 12 || 12),
    mm: two(date.getMinutes()),
    A: hours < 12 ? 'AM' : 'PM',
  }
  return (pattern || DEFAULT_TIME).replace(TIME_TOKENS, (token) => parts[token])
}

/** Does the pattern show AM/PM? */
export function hasDayHalf(pattern) {
  return String(pattern || '').includes('A')
}

/** Time of day in the pattern of the server, for places outside of React. */
export function timeNow() {
  return timeText(new Date(), hud.getKey('config').timePattern)
}
