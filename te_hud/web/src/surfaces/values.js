/**
 * Conversion between the fields of the input dialog and what scripts get back
 * from `lib.inputDialog`.
 *
 * The forms are those of ox_lib, so existing scripts keep working:
 *   date        timestamp in milliseconds (midnight local time)
 *   date-range  { timestamp, timestamp }
 *   time        timestamp in milliseconds (today's date with the time)
 *   color       text in the requested 'format' (hex, hexa, rgb, rgba, hsl, hsla)
 * With 'returnString' the date comes as text in the pattern 'format'
 * (default 'DD/MM/YYYY').
 */

function pad(value, length = 2) {
  return String(value).padStart(length, '0')
}

function toDate(source) {
  if (source === true) return new Date()
  if (source === undefined || source === null || source === false || source === '') return null

  const date = new Date(source)
  return Number.isNaN(date.getTime()) ? null : date
}

/** Default value -> 'YYYY-MM-DD' for <input type="date">. */
export function toDateField(source) {
  const date = toDate(source)
  if (!date) return ''
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`
}

/** Default value -> 'HH:MM' for <input type="time">. */
export function toTimeField(source) {
  if (typeof source === 'string' && /^\d{1,2}:\d{2}/.test(source)) {
    const [hours, minutes] = source.split(':')
    return `${pad(hours)}:${pad(minutes.slice(0, 2))}`
  }

  const date = toDate(source)
  if (!date) return ''
  return `${pad(date.getHours())}:${pad(date.getMinutes())}`
}

const TOKENS = /YYYY|YY|MM|M|DD|D|HH|H|mm|m|ss|s/g

/** Date as text, pattern like dayjs (only the numeric tokens). */
export function formatDate(date, pattern) {
  const parts = {
    YYYY: String(date.getFullYear()),
    YY: String(date.getFullYear()).slice(-2),
    MM: pad(date.getMonth() + 1),
    M: String(date.getMonth() + 1),
    DD: pad(date.getDate()),
    D: String(date.getDate()),
    HH: pad(date.getHours()),
    H: String(date.getHours()),
    mm: pad(date.getMinutes()),
    m: String(date.getMinutes()),
    ss: pad(date.getSeconds()),
    s: String(date.getSeconds()),
  }

  return pattern.replace(TOKENS, (token) => parts[token])
}

/** 'YYYY-MM-DD' -> return value of the row or `null`. */
export function dateOutput(field, row) {
  if (!field) return null

  const [year, month, day] = field.split('-').map(Number)
  const date = new Date(year, month - 1, day)
  if (Number.isNaN(date.getTime())) return null

  if (row.returnString) return formatDate(date, typeof row.format === 'string' ? row.format : 'DD/MM/YYYY')
  return date.getTime()
}

/** 'HH:MM' -> return value of the row or `null`. */
export function timeOutput(field, row) {
  if (!field) return null

  const [hours, minutes] = field.split(':').map(Number)
  const date = new Date()
  date.setHours(hours, minutes, 0, 0)

  if (row.returnString) return `${pad(hours)}:${pad(minutes)}`
  return date.getTime()
}

// ---------------------------------------------------------------------------
// Colour
// ---------------------------------------------------------------------------

const HEX = /^#?([0-9a-f]{6}|[0-9a-f]{3})$/i

export function isHex(value) {
  return typeof value === 'string' && HEX.test(value.trim())
}

/** '#abc' or 'AABBCC' -> '#aabbcc'. */
export function normalizeHex(value) {
  let hex = value.trim().replace(/^#/, '').toLowerCase()
  if (hex.length === 3) hex = hex.split('').map((digit) => digit + digit).join('')
  return `#${hex}`
}

function hexToRgb(value) {
  const hex = normalizeHex(value).slice(1)
  return {
    r: parseInt(hex.slice(0, 2), 16),
    g: parseInt(hex.slice(2, 4), 16),
    b: parseInt(hex.slice(4, 6), 16),
  }
}

export function hexToHsl(value) {
  const { r, g, b } = hexToRgb(value)
  const red = r / 255
  const green = g / 255
  const blue = b / 255
  const max = Math.max(red, green, blue)
  const min = Math.min(red, green, blue)
  const delta = max - min
  const l = (max + min) / 2

  let h = 0
  let s = 0

  if (delta !== 0) {
    s = delta / (1 - Math.abs(2 * l - 1))

    if (max === red) h = ((green - blue) / delta) % 6
    else if (max === green) h = (blue - red) / delta + 2
    else h = (red - green) / delta + 4

    h *= 60
    if (h < 0) h += 360
  }

  return { h, s: s * 100, l: l * 100 }
}

export function hslToHex({ h, s, l }) {
  const saturation = s / 100
  const lightness = l / 100
  const chroma = (1 - Math.abs(2 * lightness - 1)) * saturation
  const second = chroma * (1 - Math.abs(((h / 60) % 2) - 1))
  const base = lightness - chroma / 2

  let rgb = [0, 0, 0]
  if (h < 60) rgb = [chroma, second, 0]
  else if (h < 120) rgb = [second, chroma, 0]
  else if (h < 180) rgb = [0, chroma, second]
  else if (h < 240) rgb = [0, second, chroma]
  else if (h < 300) rgb = [second, 0, chroma]
  else rgb = [chroma, 0, second]

  return `#${rgb.map((part) => pad(Math.round((part + base) * 255).toString(16))).join('')}`
}

/** Colour value in the format the row requests. Opacity is always 1. */
export function colorOutput(value, format) {
  if (!isHex(value)) return value

  const hex = normalizeHex(value)
  const { r, g, b } = hexToRgb(hex)
  const hsl = hexToHsl(hex)
  const h = Math.round(hsl.h)
  const s = Math.round(hsl.s)
  const l = Math.round(hsl.l)

  switch (format) {
    case 'hexa':
      return `${hex}ff`
    case 'rgb':
      return `rgb(${r}, ${g}, ${b})`
    case 'rgba':
      return `rgba(${r}, ${g}, ${b}, 1)`
    case 'hsl':
      return `hsl(${h}, ${s}%, ${l}%)`
    case 'hsla':
      return `hsla(${h}, ${s}%, ${l}%, 1)`
    default:
      return hex
  }
}
