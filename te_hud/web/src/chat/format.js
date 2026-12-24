/**
 * Turning a chat message into HTML, and the command suggestions. Pure
 * functions without React, so web/test/chat.test.js can check them.
 *
 * Messages follow the public format of the cfx chat (chat:addMessage):
 *   { args: ['Name', 'Text'], color: [r, g, b], template?, templateId?,
 *     params?: { key: value }, multiline? }
 * plus the te_hud fields tag and tagColor (a small badge before the line).
 *
 * Everything that comes from args or params is escaped. Templates are HTML on
 * purpose (scripts register them with chat:addTemplate), as with the cfx chat;
 * players never send templates, only args.
 */

const ESC = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }

export function escapeHtml(value) {
  return String(value == null ? '' : value).replace(/[&<>"']/g, (c) => ESC[c])
}

// The ten colour codes ^0 to ^9 of the cfx chat, in the TE palette where one
// fits and otherwise close to the GTA colours scripts expect.
const CODE_COLOURS = {
  0: 'var(--te-chalk-100)',
  1: 'var(--te-rust-400)',
  2: '#7fc97f',
  3: 'var(--te-ochre-400)',
  4: '#6f9fe0',
  5: '#6fc7dc',
  6: '#b98be0',
  7: 'var(--te-chalk-100)',
  8: '#c0504d',
  9: '#d873a7',
}

const CODE = /\^([0-9*_~=r])/g

/**
 * Colour and style codes in already escaped text: ^0-^9 colour, ^* bold,
 * ^_ underline, ^~ strike-through, ^= both, ^r reset. Every span is closed
 * inside the piece, so the result is always well-formed.
 */
export function colourCodes(escaped) {
  if (escaped.indexOf('^') < 0) return escaped
  const style = { color: null, bold: false, under: false, strike: false }
  let out = ''
  let last = 0

  function flush(end) {
    const piece = escaped.slice(last, end)
    if (!piece) return
    const css = []
    if (style.color) css.push('color:' + style.color)
    if (style.bold) css.push('font-weight:600')
    const lines = []
    if (style.under) lines.push('underline')
    if (style.strike) lines.push('line-through')
    if (lines.length) css.push('text-decoration:' + lines.join(' '))
    out += css.length ? '<span style="' + css.join(';') + '">' + piece + '</span>' : piece
  }

  CODE.lastIndex = 0
  let match
  while ((match = CODE.exec(escaped))) {
    flush(match.index)
    last = match.index + match[0].length
    const code = match[1]
    if (code === 'r') {
      style.color = null
      style.bold = style.under = style.strike = false
    } else if (code === '*') style.bold = true
    else if (code === '_') style.under = true
    else if (code === '~') style.strike = true
    else if (code === '=') style.under = style.strike = true
    else style.color = CODE_COLOURS[code]
  }
  flush(escaped.length)
  return out
}

/** Codes removed, for places that show plain text (suggestions, tests). */
export function stripCodes(text) {
  return String(text == null ? '' : text).replace(CODE, '')
}

/**
 * Built-in templates. A script may replace any of them with chat:addTemplate
 * under the same id. 'default' and 'defaultAlt' are the ids the cfx chat
 * documents; the te: ones are used by te_hud itself (server/chat.lua).
 */
export const BUILTIN_TEMPLATES = {
  default: '<span class="chat-name">{0}</span><span class="chat-sep">:</span> {1}',
  defaultAlt: '{0}',
  print: '<span class="chat-pre">{0}</span>',
  'te:system': '<span class="chat-system">{0}</span>',
  'te:action': '<span class="chat-name">{0}</span> <span class="chat-action">{1}</span>',
}

/** Colour codes only in the text between tags, never inside a tag. */
function colourTemplateText(html) {
  return html
    .split(/(<[^>]*>)/)
    .map((part) => (part.charAt(0) === '<' ? part : colourCodes(part)))
    .join('')
}

/** {0}, {1} … from args, {name} from params; a placeholder without a value becomes empty. */
export function fillTemplate(template, args, params) {
  const list = Array.isArray(args) ? args : []
  const named = params && typeof params === 'object' ? params : {}
  // Placeholders out first, so a code inside an argument cannot reach into the template.
  const marks = []
  const skeleton = String(template).replace(/\{(\w+)\}/g, (all, key) => {
    const value = /^\d+$/.test(key) ? list[Number(key)] : named[key]
    marks.push(value == null ? '' : colourCodes(escapeHtml(value)))
    return '\u0000' + (marks.length - 1) + '\u0000'
  })
  return colourTemplateText(skeleton).replace(/\u0000(\d+)\u0000/g, (all, i) => marks[Number(i)])
}

function rgb(color) {
  if (!Array.isArray(color) || color.length < 3) return null
  const parts = color.slice(0, 3).map((v) => Math.max(0, Math.min(255, Math.round(Number(v)))))
  if (parts.some((v) => !Number.isFinite(v))) return null
  return 'rgb(' + parts.join(',') + ')'
}

/**
 * A message from Lua → what the chat window shows:
 * { html, color, solo, multiline, tag, tagColor }.
 */
export function renderMessage(message, templates) {
  const msg = message && typeof message === 'object' ? message : { args: [String(message)] }
  const args = Array.isArray(msg.args) ? msg.args.map((a) => (a == null ? '' : String(a))) : []
  const known = { ...BUILTIN_TEMPLATES, ...(templates || {}) }

  let template = typeof msg.template === 'string' ? msg.template : null
  if (!template && msg.templateId && known[msg.templateId]) template = known[msg.templateId]
  // An empty author (chatMessage with '') counts as a line without a name.
  const named = args.length >= 2 && args[0] !== ''
  const own = !!template
  if (!template) template = named ? known.default : known.defaultAlt
  let fill = args
  if (!own && !named && args.length >= 2) fill = [args.slice(1).join(' ')]
  // More arguments than the default template has places: the rest is text too.
  else if (!own && named && args.length > 2) fill = [args[0], args.slice(1).join(' ')]

  return {
    html: fillTemplate(template, fill, msg.params),
    color: rgb(msg.color),
    solo: !named,
    multiline: msg.multiline === true,
    tag: msg.tag ? stripCodes(msg.tag) : '',
    tagColor: rgb(msg.tagColor),
  }
}

// ---------------------------------------------------------------------------
// Suggestions
// ---------------------------------------------------------------------------

/**
 * Suggestions for what is typed. `custom` are the entries from
 * chat:addSuggestion (with help and parameters), `commands` the bare names of
 * registered commands; a custom entry wins over the bare name.
 *
 * Returns { list, param }: up to `max` matches, and while the player is
 * already typing the arguments of an exact match, the index of the parameter
 * at the cursor (else -1).
 */
export function suggest(input, custom, commands, max = 6) {
  const text = String(input || '')
  if (text.charAt(0) !== '/') return { list: [], param: -1 }
  const space = text.indexOf(' ')
  const typed = (space < 0 ? text : text.slice(0, space)).toLowerCase()

  const byName = {}
  ;(commands || []).forEach((name) => {
    if (typeof name === 'string') byName[name.toLowerCase()] = { name, help: '', params: [] }
  })
  Object.keys(custom || {}).forEach((key) => {
    const entry = custom[key]
    if (entry && typeof entry.name === 'string') byName[entry.name.toLowerCase()] = entry
  })

  if (space >= 0) {
    const exact = byName[typed]
    if (!exact) return { list: [], param: -1 }
    const words = text.slice(space + 1).split(' ')
    return { list: [exact], param: words.length - 1 }
  }

  const list = Object.keys(byName)
    .filter((key) => key.indexOf(typed) === 0)
    .sort((a, b) => a.length - b.length || (a < b ? -1 : 1))
    .slice(0, max)
    .map((key) => byName[key])
  return { list, param: -1 }
}
